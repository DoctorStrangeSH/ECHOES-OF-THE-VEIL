extends Node
## Walk from the Millstone to the abbey, using the existing services and story doors.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MILLSTONE OK: " if ok else "MILLSTONE FAIL: ") + label)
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
	for i in 420:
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
	SaveService.save_dir = "user://millstone-test-%s" % Time.get_ticks_usec()
	var root := ROOT.instantiate()
	add_child(root)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Millstone fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	# Start as if the vicar has given the case and the encounter has been won.
	# Place the flags before walking near the abbey so streaming receives them.
	Journal.start_case(&"case_abbey_lights")
	Journal.set_case_stage(&"case_abbey_lights", &"ask")
	GameState.set_flag(&"abbey.cleared")
	GameState.set_flag(&"abbey.entered")
	for i in range(1, 7):
		GameState.set_flag(StringName("defeated.abbey_%d" % i))
	SceneFlow.travel(&"mill_hill", &"pub_front")
	if not await entered(&"mill_hill"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location as Location
	var outside := street.player
	var entrance := street.get_node("Entities/PubDoor") as DoorInteractable
	await walk_axis(outside, 1, entrance.position.y + 10)
	expect(await focus(outside, &"door_mh_pub"), "ordinary approach reaches the pub door")
	await use_key()
	if not await entered(&"mill_hill_pub"):
		expect(false, "physical entrance loads the Millstone")
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	var table := room.get_node_or_null("Entities/CardsTable") as WorldProp
	expect((room.ground as TilePainter).palette_id == "millstone_pub", "Millstone has its own dark plank palette")
	expect(table != null and table.texture_path.ends_with("Kitchen_Singles_Shadowless_336.png"), "the card table has a distinct cloth")
	var windows := DataFiles.read_json("res://data/tiles/window_frames.json") as Dictionary
	expect(windows.size() == 2, "the preview and game share the same two frame pairs")
	for name in ["Window_72_62", "Window_200_62"]:
		var window := room.get_node_or_null("FloorDecor/" + name) as WorldProp
		if window == null:
			expect(false, "window exists: " + name)
			continue
		var right := String(windows.get(window.texture_path.get_file(), ""))
		expect(not right.is_empty(), "window has a matching right jamb in the pack")
		if AssetLibrary.load_texture(window.texture_path) != null:
			var end := AssetLibrary.load_texture(window.texture_path.get_base_dir().path_join(right))
			var actual := window.prop_texture().get_image().get_region(Rect2i(16, 0, 16, 48))
			var expected: Image = end.get_image() if end != null else null
			if expected != null:
				expected.convert(Image.FORMAT_RGBA8)
			expect(expected != null and actual.get_data() == expected.get_data(),
				"the real displayed right jamb matches the pinned licensed sprite")
	var bar := room.get_node_or_null("Entities/MillstoneBar") as WorldProp
	var landlord := room._npcs.get(&"bess_thorne") as Npc
	expect(bar != null and landlord != null and bar.position.y - landlord.position.y >= 24,
		"the landlord stands in the service aisle, not inside the oak bar")
	var hearth := room.get_node_or_null("FloorDecor/SplitMillstone") as WorldProp
	expect(hearth != null and room.get_node_or_null("Entities/FireLook") != null,
		"the two millstone halves illustrate the original fireplace dialogue")
	await walk_axis(pl, 1, 119)
	expect(await focus(pl, &"use_mh_bar"), "the actual bar remains reachable")
	await use_key()
	var work := root.get_node("Work") as WorkScreen
	expect(work.is_open(), "the bar opens the existing shop")
	work.close()
	await walk_axis(pl, 1, 151)
	await walk_axis(pl, 0, 56)
	await walk_axis(pl, 1, 142)
	expect(await focus(pl, &"use_mh_cards"), "the cloth marks the reachable card table")
	await use_key()
	expect(root.cards.is_open(), "the card table opens the existing game")
	root.cards.close()
	await walk_axis(pl, 1, 155)
	await walk_axis(pl, 0, 136)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"mill_hill_pub"), "layout retains a walkable save position")
	room = SceneFlow.current_location as Location
	pl = room.player
	await walk_axis(pl, 1, 164)
	expect(await focus(pl, &"door_mh_pub_exit"), "the exit stays reachable after a reload")
	await use_key()
	expect(await entered(&"mill_hill") and GameState.current_spawn_id == &"pub_front", "returns to the same facade")
	if SceneFlow.current_location.location_id != &"mill_hill":
		get_tree().quit(1)
		return
	await check_abbey()
	print("MILLSTONE: %d failed" % failed)
	get_tree().quit(int(failed > 0))

func walk_local(loc: Location, axis: int, target: float) -> void:
	var base: Vector2 = loc.global_position - loc.player.global_position + loc.player.position
	await walk_axis(loc.player, axis, base[axis] + target)


func check_abbey() -> void:
	WorldClock.wait_until_hour(23)
	var village := SceneFlow.current_location as Location
	var pl := village.player
	await walk_local(village, 1, 297)
	await walk_local(village, 0, 725)
	await walk_local(village, 1, 328)
	await walk_local(village, 0, 824)
	var in_abbey := await entered(&"abbey_ruins")
	expect(in_abbey, "walks from the same pub facade into the abbey without using an edge prompt")
	if not in_abbey:
		return
	var abbey := SceneFlow.current_location as Location
	pl = abbey.player
	await walk_local(abbey, 0, 320)
	await walk_local(abbey, 1, 184)
	expect(await focus(pl, &"inspect_abbey_altar"), "turn from the lane onto the stone processional path")
	await use_key()
	await finish_dialogue()
	expect(Inventory.has(&"abbess_rosary") and Journal.case_stage(&"case_abbey_lights") == &"rosary",
		"the original altar interaction advances the case")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"abbey_ruins"),
		"save and reopen at the abbey without starting the fight again")
	abbey = SceneFlow.current_location as Location
	pl = abbey.player
	await walk_local(abbey, 1, 256)
	await walk_local(abbey, 0, -16)
	expect(await entered(&"mill_hill") and Inventory.has(&"abbess_rosary"),
		"walks back into the village with the saved clue")
