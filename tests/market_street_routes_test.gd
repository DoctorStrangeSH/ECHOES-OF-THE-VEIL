extends Node
## Exercise the same location load and physics focus used on arrival by city bus.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MARKET OK: " if ok else "MARKET FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func tap_interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = &"interact"
	Input.parse_input_event(event)
	await get_tree().process_frame


func check_notice(street: Location) -> void:
	var player := street.player
	var sign := street.get_node("Entities/NeighbourhoodNotice") as Interactable
	var spawn := street.get_node("SpawnPoints/CafeFront") as Node2D
	WorldClock.from_dict({"day": 7, "minute": 14 * 60, "weather": "clear"})
	player.place(spawn.global_position + Vector2(0, 3), Vector2.RIGHT)
	Input.action_press(&"move_right")
	for i in 150:
		if player.global_position.x >= sign.global_position.x - 12:
			break
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	await physics_frames(6)
	expect(player._focused == sign and street.to_local(player.global_position).y < int(street.traffic.top),
		"walk from the cafe to the notice without crossing traffic")
	var before := GameState.flags.duplicate(true)
	var money := Inventory.money
	var pin := Journal.pinned
	await tap_interact()
	var read := PackedStringArray()
	for i in 4:
		if not DialogueService.is_active:
			break
		read.append(String(DialogueService._node.get("text", "")))
		expect(DialogueService._node.get("speaker") == "GREYFORD_NOTICE_TITLE"
			and tr(read[-1]) != read[-1], "the posted note has a translated title and text")
		DialogueService.advance()
	expect(read == PackedStringArray(["GREYFORD_NOTICE_BOTH", "GREYFORD_NOTICE_PORT_NOW", "GREYFORD_NOTICE_CAFE_NOW"]),
		"dry afternoon lists both matches, available shift and open cafe")
	expect(not DialogueService.is_active and before == GameState.flags and money == Inventory.money and pin == Journal.pinned,
		"reading creates no task, flag, reward or lingering popup")

	WorldClock.from_dict({"day": 7, "minute": 10 * 60, "weather": "clear"})
	expect(GreyfordNotice.lines()[0] == "GREYFORD_NOTICE_KIT" and GreyfordNotice.lines()[2] == "GREYFORD_NOTICE_CAFE_LATER",
		"dry morning advertises Kit but not an open cafe")
	WorldClock.from_dict({"day": 7, "minute": 10 * 60, "weather": "rain"})
	expect(GreyfordNotice.lines()[0] == "GREYFORD_NOTICE_RAIN_MORNING", "wet morning gives a later meeting, not a match")
	WorldClock.from_dict({"day": 7, "minute": 14 * 60, "weather": "rain"})
	expect(GreyfordNotice.lines()[0] == "GREYFORD_NOTICE_RAIN_CAFE", "rain moves rivals indoors")
	GameState.set_flag(Livelihood.PORT_RECEIPT, {"day": 7})
	expect(GreyfordNotice.lines()[1] == "GREYFORD_NOTICE_PORT_DONE", "no second shift after a receipt today")
	GameState.set_flag(PostcardWalk.ALBUM, {"bakery": {}, "fountain": {}, "harbour": {}})
	expect(GreyfordNotice.lines()[2] == "GREYFORD_NOTICE_OFFER_PRINT", "notice points album owners to Lou")
	GameState.set_flag(PostcardWalk.EXHIBIT, "harbour")
	GameState.set_flag(PostcardWalk.EXHIBIT_DAY, 7)
	expect(GreyfordNotice.lines()[2] == "GREYFORD_NOTICE_PRINT_PENDING", "same-day notice does not promise a hung print")
	WorldClock.from_dict({"day": 8, "minute": 14 * 60, "weather": "clear"})
	expect(GreyfordNotice.lines()[2] == "GREYFORD_NOTICE_EXHIBIT" and GreyfordNotice.lines()[1] == "GREYFORD_NOTICE_PORT_NOW",
		"next day lists the display and a new shift")
	WorldClock.from_dict({"day": 8, "minute": 20 * 60, "weather": "clear"})
	expect(GreyfordNotice.lines()[0] == "GREYFORD_NOTICE_EVENING_CAFE" and GreyfordNotice.lines()[1] == "GREYFORD_NOTICE_PORT_LATER",
		"evening notes do not suggest an outdoor match or a closed shift")
	WorldClock.from_dict({"day": 8, "minute": 23 * 60, "weather": "clear"})
	expect(GreyfordNotice.lines()[2] == "GREYFORD_NOTICE_CAFE_LATER", "closed cafe is mentioned as opening at noon")

	WorldClock.from_dict({"day": 8, "minute": 14 * 60, "weather": "rain"})
	await physics_frames(6)
	await tap_interact()
	expect(DialogueService._node.get("text") == "GREYFORD_NOTICE_RAIN_CAFE",
		"reopening the same board reads the updated weather notice")
	var capture := OS.get_environment("ECHOES_MARKET_NOTICE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		var hud := get_node("GameRoot/Hud") as Hud
		hud._text_label.visible_ratio = 1.0
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture)
	DialogueService.end()



func walk_to(player: Player, action: StringName, axis: int, target: float) -> void:
	var positive := player.global_position[axis] < target
	Input.action_press(action)
	for i in 180:
		if (player.global_position[axis] >= target) if positive else (player.global_position[axis] <= target):
			break
		await get_tree().physics_frame
	Input.action_release(action)
	await physics_frames(6)


func morning_shop_route() -> void:
	# Start at the bakery frontage; from here both doors, including the returns
	# to the street, must work by ordinary movement and the interact key.
	WorldClock.from_dict({"day": 7, "minute": 13 * 60, "weather": "clear"})
	SceneFlow.travel(&"market_street", &"bakery_front")
	if not await entered(&"market_street"):
		expect(false, "arrive at Pell's bakery frontage")
		return
	var current := SceneFlow.current_location as Location
	var pl := current.player
	await walk_to(pl, &"move_up", 1, current.to_global(Vector2(108, 267)).y)
	expect(pl._focused == current.get_node("Entities/BakeryDoor"), "frontage focuses the bakery door from the pavement")
	await tap_interact()
	if not await entered(&"bakery"):
		expect(false, "the bakery opens from the street")
		return
	current = SceneFlow.current_location as Location
	pl = current.player
	await walk_to(pl, &"move_down", 1, current.to_global(Vector2(136, 203)).y)
	await tap_interact()
	if not await entered(&"market_street"):
		expect(false, "the bakery exit returns to its facade")
		return
	current = SceneFlow.current_location as Location
	pl = current.player
	var front := current.get_node("Entities/CafeGround") as WorldProp
	var entry := current.get_node("Entities/CafeDoor") as DoorInteractable
	expect(front.texture_path.ends_with("mooring-storefront.png") and front.region == Rect2()
		and front.position.x == entry.position.x,
		"The Mooring storefront has an uncropped, centered entrance over the real door")

	var start_y := current.to_local(pl.global_position).y
	await walk_to(pl, &"move_right", 0, current.to_global(Vector2(200, 274)).x)
	expect(absf(current.to_local(pl.global_position).y - start_y) < 1 and current.to_local(pl.global_position).y < int(current.traffic.top),
		"both storefronts are connected by one continuous north pavement")
	await walk_to(pl, &"move_up", 1, current.to_global(Vector2(200, 267)).y)
	expect(pl._focused == current.get_node("Entities/CafeDoor"), "approaching from the bakery focuses The Mooring's door")
	await tap_interact()
	if not await entered(&"cafe"):
		expect(false, "the cafe opens from the street")
		return
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "save and resume inside The Mooring after the market walk")
	current = SceneFlow.current_location as Location
	pl = current.player
	await walk_to(pl, &"move_down", 1, current.to_global(Vector2(160, 221)).y)
	await tap_interact()
	expect(await entered(&"market_street") and GameState.current_spawn_id == &"cafe_front", "the cafe exit returns to the right shopfront")


func exercise() -> void:
	var locale := OS.get_environment("ECHOES_MARKET_LOCALE")
	if locale in ["ru", "en"]:
		Localization.set_locale(locale)
	SaveService.save_dir = "user://market-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Market fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	SceneFlow.travel(&"market_street", &"bus_stop")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location as Location
	var player := street.player
	var entities := street.get_node("Entities")
	var road_top := 19 * 16
	var road_bottom := 23 * 16
	for i in 5:
		await get_tree().physics_frame
	expect(entities.to_local(player.global_position).y < road_top, "bus leaves player on north pavement")
	expect(player._focused == entities.get_node("BusStopUse"), "travel prompt on arrival without stepping into traffic")
	for id in ["BusStopUse", "FarmNoticeRead"]:
		var use := entities.get_node(id) as Interactable
		expect(use.position.y + use.area_size.y / 2 <= road_top, id + " stays on pavement")
		player.global_position = use.global_position - Vector2(0, 14)
		player._face(Vector2.DOWN)
		for i in 5:
			await get_tree().physics_frame
		expect(player._focused == use, id + " reachable from shops")
	var rows := (street.get_node("Ground") as TilePainter).layout.split("\n")
	for id in ["ParkedCar", "MyCar"]:
		var car := entities.get_node(id) as WorldProp
		var top := car.position.y + car.collision_offset.y - car.collision_size.y / 2
		expect(top >= road_bottom, id + " footprint clear of moving lane")
		expect(rows[int(car.position.y / 16)][int(car.position.x / 16)] == "o", id + " sits in a stone parking bay")
	var use_car := entities.get_node("MyCarUse") as Interactable
	var own_car := entities.get_node("MyCar") as WorldProp
	expect(use_car.position.y >= road_bottom and use_car.position.distance_to(own_car.position) <= 10, "car accessible at south kerb")
	await check_notice(street)
	await morning_shop_route()
	print("MARKET failures: ", failed)
	get_tree().quit(int(failed > 0))
