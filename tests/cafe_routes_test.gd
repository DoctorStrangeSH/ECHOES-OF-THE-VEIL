extends Node
## Exercise The Mooring café through its live door, shop dialogue and saves.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const BROADCAST := &"case_last_broadcast"
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("CAFE OK: " if ok else "CAFE FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var positive := pl.position[axis] < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 260:
		if (pl.position[axis] >= target) if positive else (pl.position[axis] <= target):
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
	SaveService.save_dir = "user://cafe-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Cafe fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"market_street", &"cafe_front")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location
	var street_player := SceneFlow.open_world.player
	var door := street.get_node("Entities/CafeDoor") as DoorInteractable
	WorldClock.wait_until_hour(23)
	expect(not door.enabled, "cafe still closes at night")
	WorldClock.wait_until_hour(15)
	expect(door.enabled, "cafe opens during the day")
	door.interact(street_player)
	if not await entered(&"cafe"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	expect(SceneFlow.open_world == null and room.ground.get_used_rect().size == Vector2i(21, 15), "the cafe has a dedicated interior")
	var west := room.get_node_or_null("FloorDecor/WestBay") as WorldProp
	var east := room.get_node_or_null("FloorDecor/EastBay") as WorldProp
	expect(west != null and east != null and west.region == Rect2() and east.region == Rect2()
		and west.placeholder_size == Vector2i(80, 44) and east.placeholder_size == Vector2i(80, 44)
		and west.position.y == east.position.y and west.texture_path != east.texture_path,
		"two whole level 80px windows use distinct complete art, not repeated atlas regions")
	if west != null and east != null:
		var town := west.prop_texture()
		var sea := east.prop_texture()
		expect(town != null and sea != null and town.get_image().get_data() != sea.get_image().get_data(),
			"town and sea views contain different rendered pixels")
		if town != null and sea != null:
			for img in [town.get_image(), sea.get_image()]:
				var bounds: Rect2i = img.get_used_rect()
				var wall_y: int = int(west.position.y) - img.get_height()
				expect(wall_y + bounds.position.y >= 16 and wall_y + bounds.end.y <= 55,
					"the casing starts below the wall crown and only the sill reaches the baseboard")

	var counter := room.get_node_or_null("Entities/ServingCounter") as WorldProp
	var back_bar := room.get_node_or_null("FloorDecor/CoffeeBackBar") as WorldProp
	expect(counter != null and counter.region == Rect2() and counter.placeholder_size == Vector2i(100, 40)
		and counter.collision_size.x <= 100 and not room.has_node("Entities/Till"),
		"one uncropped counter includes the till and footprint")
	expect(back_bar != null and back_bar.position.y < counter.position.y
		and back_bar.region == Rect2() and not room.has_node("Entities/CoffeeMaker"),
		"back bar includes its coffee equipment in the same complete sprite")
	var radio_west := room.get_node_or_null("Entities/RadioSeatWest") as WorldProp
	var radio_east := room.get_node_or_null("Entities/RadioSeatEast") as WorldProp
	var radio_table := room.get_node_or_null("Entities/RadioLowTable") as WorldProp
	expect(radio_west != null and radio_east != null and radio_table != null
		and radio_west.position.y == radio_table.position.y and radio_east.position.y == radio_table.position.y
		and radio_west.position.x + radio_west.placeholder_size.x / 2.0 < radio_table.position.x - radio_table.placeholder_size.x / 2.0
		and radio_table.position.x + radio_table.placeholder_size.x / 2.0 < radio_east.position.x - radio_east.placeholder_size.x / 2.0
		and radio_west.texture_path.ends_with("chair-east.png") and radio_east.texture_path.ends_with("chair-west.png"),
		"radio chairs face inward on one baseline with a gap at both ends of the table")
	var palette := TilePainter.load_palette("mooring_cafe")
	expect(palette["o"] != palette["c"] and palette["o"]["grid"] == [2.0, 2.0], "seating and service have separate continuous surfaces")
	expect(room._npcs.has(&"lou_ferrante"), "Lou is working the afternoon shift")
	await walk_axis(pl, 1, 196)
	await walk_axis(pl, 0, 221)
	await walk_axis(pl, 1, 124)
	expect(await focus(pl, &"talk_lou_ferrante"), "Lou is reachable from the main aisle")
	GameState.set_flag(&"met.lou")
	var screens: Array[String] = []
	var record := func(screen: String) -> void: screens.append(screen)
	EventHub.screen_requested.connect(record)
	await use_key()
	expect(DialogueService.current_id == &"lou", "normal interaction opens Lou's dialogue")
	DialogueService.choose(0)
	for i in 8:
		await get_tree().process_frame
	expect(screens.has("shop:cafe"), "Lou still opens the real cafe shop menu")
	EventHub.screen_requested.disconnect(record)
	(get_child(0).get_node("Work") as WorkScreen).close()
	DialogueService.end()
	pl.place(Vector2(220, 147), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "the new cafe reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(220, 147)) and pl.facing == Vector2.LEFT, "the current save preserves position and facing")
	await walk_axis(pl, 1, 134)
	await walk_axis(pl, 0, 285)
	await walk_axis(pl, 1, 152)
	expect(await focus(pl, &"inspect_cafe_radio"), "the radio is reachable beside the counter")
	await use_key()
	expect(DialogueService.current_id == &"last_broadcast" and DialogueService._node.text == "FLAVOR_CAFE_RADIO", "the radio keeps its first description")
	expect(choose_line("BOAT_STOP") and Journal.case_status(BROADCAST) == Journal.STATUS_NONE, "declining keeps the case available")
	await walk_axis(pl, 1, 139)
	await walk_axis(pl, 0, 100)
	expect(await focus(pl, &"inspect_cafe_board"), "the menu can be read from the customer side")
	await use_key()
	expect(DialogueService.current_id == &"_lines", "the menu opens its original text")
	await finish_dialogue()
	GameState.set_flag(&"layout_version.cafe", 3)
	pl.place(Vector2(96, 164), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "the version-three layout save reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(160, 214)) and GameState.has_flag(&"met.lou"), "migration preserves dialogue state and returns to the doorway")
	await walk_axis(pl, 1, 219)
	expect(await focus(pl, &"door_cafe_exit"), "the new entrance has a reachable exit")
	await use_key()
	expect(await entered(&"market_street") and GameState.current_spawn_id == &"cafe_front", "the exit returns to the original facade")
	await broadcast_route()
	print("CAFE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func choose_line(key: String) -> bool:
	for i in 12:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].text == key:
				DialogueService.choose(j)
				return true
		if not DialogueService._visible_choices.is_empty():
			return false
		DialogueService.advance()
	return false


func return_to_market(door: String, dest: StringName) -> bool:
	SceneFlow.travel(&"market_street", &"cafe_front")
	if not await entered(&"market_street"):
		return false
	var entrance := SceneFlow.current_location.get_node("Entities/" + door) as DoorInteractable
	entrance.interact(SceneFlow.open_world.player)
	return await entered(dest)


func ask(id: StringName, key: String, reply: String = "") -> bool:
	var place := SceneFlow.current_location as Location
	var npc := place._npcs.get(id) as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(SceneFlow.open_world.player if SceneFlow.open_world != null else place.player)
	var found: bool = choose_line(key) and (reply.is_empty() or DialogueService._node.get("text") == reply)
	DialogueService.end()
	return found


func tune() -> String:
	var room := SceneFlow.current_location as Location
	(room.get_node("Entities/CafeRadioLook") as InspectInteractable).interact(room.player)
	return DialogueService._node.get("text", "")


func broadcast_route() -> void:
	WorldClock.wait_until_hour(13)
	if not await return_to_market("CafeDoor", &"cafe"):
		expect(false, "can enter The Mooring again")
		return
	tune()
	expect(choose_line("BOAT_ACCEPT"), "a player can take the case at the radio")
	DialogueService.end()
	expect(SaveService.save_game(2) == OK, "keep a branch point before hearing witnesses")
	for share in [true, false]:
		if not share:
			expect(SaveService.load_game(2) and await entered(&"cafe"), "reload the unsolved case")
		for harbour in [share, not share]:
			if harbour:
				SceneFlow.travel(&"greyford_harbour", &"bus_stop")
				if not await entered(&"greyford_harbour"):
					expect(false, "reach harbour")
					return
				expect(await ask(&"nell_goodwin", "BOAT_ASK_NELL"), "Nell supplies the reply")
			else:
				if not await return_to_market("BakeryDoor", &"bakery"):
					expect(false, "enter bakery")
					return
				expect(await ask(&"martha_pell", "BOAT_ASK_MARTHA"), "Martha supplies the call")
			if harbour == share:
				expect(Journal.case_stage(BROADCAST) == &"listen", "one witness alone cannot solve the puzzle")
				var here: StringName = SceneFlow.current_location.location_id
				expect(SaveService.save_game(3) == OK and SaveService.load_game(3) and await entered(here), "save and restore one clue")
		expect(Journal.case_stage(BROADCAST) == &"dial", "both orders unlock the dial")
		if not await return_to_market("CafeDoor", &"cafe"):
			expect(false, "return to the radio")
			return
		expect(tune() == "BOAT_EARLY", "no afternoon transmission")
		DialogueService.end()
		WorldClock.wait_until_hour(19)
		expect(tune() == "BOAT_TUNE" and choose_line("BOAT_SHORT"), "wrong dial sequence")
		expect(choose_line("BOAT_LONG") and choose_line("BOAT_STOP"), "listen but decline to commit")
		expect(Journal.case_status(BROADCAST) == Journal.STATUS_ACTIVE, "walking away leaves the choice open")
		var before := GameState.get_relationship(&"nell_goodwin")
		var lou := GameState.get_relationship(&"lou_ferrante")
		var martha := GameState.get_relationship(&"martha_pell")
		expect(tune() == "BOAT_DECIDE" and Journal.case_stage(BROADCAST) == &"decision", "the recording resumes at the decision rather than requiring the same code again")
		expect(choose_line("BOAT_SHARE" if share else "BOAT_KEEP"), "commit to the chosen ending")
		DialogueService.end()
		expect(SaveService.save_game(3) == OK and SaveService.load_game(3) and await entered(&"cafe"), "restore completed broadcast")
		expect(tune() == ("BOAT_MUSIC" if share else "BOAT_QUIET") and DialogueService._visible_choices.is_empty(), "the radio remembers the outcome")
		DialogueService.end()
		expect(Journal.cases[BROADCAST].get("outcome") == ("public" if share else "private"),
			"the journal remembers where the recording went")
		expect(await ask(&"lou_ferrante", "BOAT_AFTER", "BOAT_LOU_PUBLIC" if share else "BOAT_LOU_PRIVATE"),
			"Lou’s reaction on a repeat visit recalls that specific choice")
		expect(GameState.get_relationship(&"nell_goodwin") == before + (0 if share else 2) and GameState.get_relationship(&"lou_ferrante") == lou + int(share) and GameState.get_relationship(&"martha_pell") == martha + int(share), "relationships change once, including after reload")
		await office_route()


func office_route() -> void:
	WorldClock.wait_until_hour(14)
	SceneFlow.travel(&"greyford_harbour", &"office_front")
	if not await entered(&"greyford_harbour"):
		expect(false, "arrive at the office")
		return
	var pl := SceneFlow.open_world.player
	expect(await focus(pl, &"door_harbour_office"), "the caravan steps focus the new office door")
	await use_key()
	if not await entered(&"harbour_office"):
		expect(false, "enter the harbour office")
		return
	expect(CityMap.district_of(&"harbour_office") == "harbour", "city map knows the office")
	pl = (SceneFlow.current_location as Location).player
	await walk_axis(pl, 1, 108)
	await walk_axis(pl, 0, 85)
	expect(await focus(pl, &"inspect_pilot_log"), "reach the open log from the entrance")
	var before := GameState.get_relationship(&"agatha_moss")
	await use_key()
	expect(choose_line("OFFICE_LEAVE") and not GameState.has_flag(&"air.correction"), "the log can be left untouched")
	await use_key()
	expect(choose_line("OFFICE_SIGN"), "record only the radio report")
	DialogueService.end()
	if not (SaveService.save_game(3) == OK and SaveService.load_game(3) and await entered(&"harbour_office")):
		expect(false, "reload inside the office")
		return
	pl = (SceneFlow.current_location as Location).player
	await use_key()
	expect(DialogueService._node.get("text") == "OFFICE_AMENDED" and DialogueService._visible_choices.is_empty(), "the annotation survives and cannot be submitted twice")
	DialogueService.end()
	await walk_axis(pl, 0, 96)
	await walk_axis(pl, 1, 143)
	expect(await focus(pl, &"door_office_exit"), "walk back to the door")
	await use_key()
	if not await entered(&"greyford_harbour"):
		expect(false, "exit back to the quay")
		return
	expect(GameState.current_spawn_id == &"office_front", "return to the same steps")
	expect(await ask(&"agatha_moss", "OFFICE_ASK") and GameState.get_relationship(&"agatha_moss") == before + 1, "Agatha acknowledges the log once")
	expect(await ask(&"agatha_moss", "AGATHA_ASK_FERRY"), "the original ferry topic is intact")
