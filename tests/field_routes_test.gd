extends Node
## Exercise the same keyboard, mouse and bootstrap actions as the live maps.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const Board := preload("res://scripts/ui/route_board.gd")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ROUTES OK: " if ok else "ROUTES FAIL: ") + label)
	failed += int(not ok)


func settle() -> void:
	for i in 6:
		await get_tree().process_frame


func press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event, true)


func click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = p
		event.pressed = down
		get_viewport().push_input(event, true)


func check_bounds(board: Board) -> bool:
	var boxes: Array[Rect2] = []
	for id: String in board.markers:
		for rect in [board.pin(id), board.banner(id)]:
			if not Board.CHART.encloses(rect) or board.hit(rect.get_center()) != id:
				print("outside or mispicked: ", id, rect)
				return false
			for old in boxes:
				if old.intersects(rect):
					print("overlap: ", id, rect, " vs ", old)
					return false
			boxes.append(rect)
	var screen := get_viewport().get_visible_rect()
	for part in [board.ticket, board.scroll, board.depart, board.back, board.hint, board.heading]:
		if part.visible and not screen.encloses(part.get_global_rect()):
			print("clipped: ", part.name, part.get_global_rect())
			return false
	return not board.depart.visible or not board.depart.get_global_rect().intersects(board.back.get_global_rect())


func wait_for(id: StringName) -> void:
	for i in 300:
		await get_tree().process_frame
		if GameState.current_scene_id == id and not SceneFlow.is_transitioning:
			break
	await settle()


func exercise() -> void:
	SaveService.save_dir = "user://field-routes-%s" % Time.get_ticks_usec()
	var game := ROOT.instantiate()
	add_child(game)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Atlas"})
	await wait_for(&"greyford_block")
	DialogueService.end()
	await settle()
	var city: MapScreen = game.city_map
	var coast: WorldMapScreen = game.world_map
	press(KEY_M)
	await settle()
	expect(city.is_open() and not city._root.markers.has("north_quay"), "M hides locked North Quay")
	press(KEY_ESCAPE)
	for d: Dictionary in CityMap.districts().values():
		GameState.set_flag(StringName("visited." + d["scenes"][0]))
	GameState.set_flag(&"act.act3")
	for size in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		get_window().size = size
		for locale in ["ru", "en"]:
			Localization.set_locale(locale)
			Inventory.money = 3
			await settle()
			press(KEY_M)
			await settle()
			expect(city._root.markers.size() == 10 and check_bounds(city._root), "%s %s: ten distinct pin and name targets" % [locale, size])
			click(city._root.banner("brookside").get_center())
			press(KEY_E)
			await settle()
			expect(city.selected == "brookside" and city.is_open() and not city.travel and Inventory.money == 3, "M never books a trip")
			press(KEY_I)
			await settle()
			expect(not city.is_open() and game.get_node("Inventory").is_open() and get_tree().paused, "map to inventory preserves pause")
			press(KEY_ESCAPE)
			await settle()
			EventHub.screen_requested.emit("map:travel")
			await settle()
			click(city._root.pin("brookside").get_center())
			await settle()
			expect(check_bounds(city._root) and city._root.depart.disabled and "£4" in city._root.ticket.text and "45" in city._root.ticket.text and "£1" in city._root.ticket.text, "Brookside fare, actual duration and shortfall")
			press(KEY_E)
			await settle()
			expect(city.is_open() and get_tree().paused and Inventory.money == 3, "insufficient fare leaves board open")
			click(city._root.pin("market").get_center())
			await settle()
			for code in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_LEFT]:
				click(city._root.pin("market").get_center(), code)
			await settle()
			expect(city.is_open() and city.selected == "market" and Inventory.money == 3 and not city._root.depart.disabled, "clicking, scrolling or right-clicking a pin does not spend")
			click(city._root.back.get_global_rect().get_center())
			await settle()
			expect(not city.is_open() and not get_tree().paused, "pointer back releases pause")
			EventHub.screen_requested.emit("world:travel")
			await settle()
			expect(coast.is_open() and check_bounds(coast._root) and coast._root.links == [["greyford", "cavenmouth"]], "coach shows only its direct route")
			click(coast._root.banner("ashbridge").get_center())
			await settle()
			expect(coast.selected == "ashbridge" and coast._root.depart.disabled, "no coach to the airfield destination")
			press(KEY_ESCAPE)
			await settle()
			EventHub.screen_requested.emit("world:ferry")
			await settle()
			expect(coast._root.links.is_empty() and coast._root.depart.disabled, "inactive ferry draws no route")
			press(KEY_ESCAPE)
			await settle()
	Inventory.money = 4
	EventHub.screen_requested.emit("map:travel")
	await settle()
	click(city._root.banner("market").get_center())
	await settle()
	click(city._root.depart.get_global_rect().get_center())
	await wait_for(&"market_street")
	expect(not city.is_open() and GameState.current_scene_id == &"market_street" and Inventory.money == 2, "explicit departure charges once and arrives")
	var loc := SceneFlow.current_location as Location
	if loc != null and loc.player != null:
		var r := Rect2(0, 0, 250, 150)
		var pin := MapScreen._street_pin(loc, r, 0.25)
		expect(pin.distance_to(loc.to_local(loc.player.global_position) * 0.25) < 1 and r.has_point(pin), "open-world pin uses local street coordinates")
	Inventory.money = 12
	EventHub.screen_requested.emit("world:travel")
	await settle()
	press(KEY_E)
	await wait_for(&"cavenmouth")
	expect(not coast.is_open() and GameState.current_scene_id == &"cavenmouth" and Inventory.money == 0, "keyboard departure buys one coach ticket")
	print("ROUTES failures: %d" % failed)
	get_tree().quit(int(failed > 0))
