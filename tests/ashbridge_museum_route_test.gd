extends Node
## Walk from the passenger shelter to the museum; inspect all three real displays.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MUSEUM OK: " if ok else "MUSEUM FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var positive := pl.global_position[axis] < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 400:
		if (pl.global_position[axis] >= target) if positive else (pl.global_position[axis] <= target):
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 8:
		await get_tree().physics_frame


func focus(pl: Player, id: StringName) -> bool:
	for i in 8:
		await get_tree().physics_frame
	return is_instance_valid(pl._focused) and pl._focused.interaction_id == id


func use_key() -> void:
	for i in 5:
		await get_tree().physics_frame
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = &"interact"
	event.pressed = false
	Input.parse_input_event(event)
	for i in 5:
		await get_tree().process_frame


func finish_dialogue() -> void:
	for i in 12:
		if not DialogueService.is_active:
			return
		DialogueService.advance()
		await get_tree().process_frame


func exercise() -> void:
	SaveService.save_dir = "user://museum-route-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Museum route fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	WorldClock.wait_until_hour(10)
	SceneFlow.travel(&"ashbridge", &"passenger_gate")
	if not await entered(&"ashbridge"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var street := SceneFlow.current_location as Location
	var pl := street.player
	for i in 240:
		await get_tree().process_frame
	var facade := street.get_node("Entities/MuseumFacade") as WorldProp
	var entry := street.get_node("Entities/MuseumDoor") as DoorInteractable
	expect(facade.position.x == entry.position.x and entry.position.y == facade.position.y + 6.0 and
		facade.texture_path == "res://assets/original/ashbridge-museum-facade.png",
		"the central doorway in the full museum sprite matches the real entrance")
	for shop in ["Cafe", "Shop2"]:
		var shop_ground := street.get_node("Entities/" + shop + "Ground") as WorldProp
		var upper := street.get_node("Entities/" + shop + "Middle") as WorldProp
		expect(upper.position.y > shop_ground.position.y - float(shop_ground.placeholder_size.y) + 18.0 and
			upper.position.y < shop_ground.position.y - 40.0, shop + " upper wall joins the storefront behind its sign")
	await walk_axis(pl, 1, street.global_position.y + 432)
	await walk_axis(pl, 0, street.global_position.x + 200)
	await walk_axis(pl, 1, street.global_position.y + 302)
	pl._face(Vector2.UP)
	expect(await focus(pl, &"door_ash_museum"), "the museum entrance is reachable from its facade")
	await use_key()
	if not await entered(&"ashbridge_museum"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	pl = room.player
	var renders := []
	for id in ["CoastalExhibit", "CensusDisplay", "TownModel"]:
		var exhibit := room.get_node_or_null("Entities/" + id) as WorldProp
		if exhibit != null:
			renders.append(exhibit.texture_path)
	expect((room.ground as TilePainter).palette_id == "ashbridge_museum" and renders.size() == 3 and renders[0] != renders[1] and renders[1] != renders[2], "three distinct exhibits and the museum floor")
	expect(renders.size() == 3 and renders[1].ends_with("ashbridge-census-display.png") and
		renders[2].ends_with("ashbridge-town-model.png"), "census and town model use complete native PNGs")
	var census := room.get_node("Entities/CaseB") as InspectInteractable
	expect(census.prompt_key == "PROMPT_MUSEUM_CENSUS", "the census is identified by year before interaction")
	await walk_axis(pl, 0, 56)
	await walk_axis(pl, 1, 126)
	expect(await focus(pl, &"inspect_mus_a"), "follow visitor aisle to the coastal collection")
	await use_key()
	expect(DialogueService._node.get("text") == "FLAVOR_MUS_A", "coastal display describes the collection")
	await finish_dialogue()
	await walk_axis(pl, 1, 143)
	await walk_axis(pl, 0, 104)
	await walk_axis(pl, 1, 126)
	expect(await focus(pl, &"inspect_mus_b"), "walk to the census display")
	await use_key()
	expect(DialogueService._node.get("text") == "MUS_CENSUS_PLAIN" and Journal.case_status(&"case_original_card") == Journal.STATUS_NONE, "a first-time visitor cannot recognize Agnes early")
	await finish_dialogue()
	Journal.complete_case(&"case_eleventh", &"sealed")
	await use_key()
	expect(DialogueService._node.get("text") == "MUS_CENSUS_AGNES_1", "the same display reveals Agnes after her case")
	await finish_dialogue()
	expect(Journal.case_stage(&"case_original_card") == &"ask", "the original-card lead starts without giving the card away")
	await walk_axis(pl, 1, 143)
	await walk_axis(pl, 0, 200)
	await walk_axis(pl, 1, 126)
	expect(await focus(pl, &"inspect_mus_c"), "walk to Ashbridge’s model")
	await use_key()
	expect(DialogueService._node.get("text") == "FLAVOR_MUS_C", "model has its own description")
	await finish_dialogue()
	await walk_axis(pl, 1, 143)
	await walk_axis(pl, 0, 152)
	await walk_axis(pl, 1, 108)
	expect(await focus(pl, &"talk_imogen_hale"), "the curator is reachable from the museum aisle")
	await use_key()
	expect(DialogueService._node.get("text") == "IMOGEN_ASK_1" and not Inventory.has(&"agnes_card"), "the existing negotiation is available and the original is not awarded")
	DialogueService.end()
	GameState.set_flag(&"layout_version.ashbridge_museum", 0)
	pl.place(Vector2(102, 102), Vector2.UP)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"ashbridge_museum"), "a legacy museum save loads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(136, 156)) and Journal.case_stage(&"case_original_card") == &"ask", "the legacy pose is moved to the free doorway, keeping the lead")
	await walk_axis(pl, 1, 166)
	expect(await focus(pl, &"door_ash_museum_exit"), "the doorway remains available")
	await use_key()
	expect(await entered(&"ashbridge") and GameState.current_spawn_id == &"museum_front", "exit returns to the museum facade")
	print("MUSEUM: %d failed" % failed)
	get_tree().quit(int(failed > 0))
