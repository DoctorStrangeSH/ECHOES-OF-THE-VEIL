extends Node
## Exercise archive clues, the physical doors and save migration.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ARCHIVE OK: " if ok else "ARCHIVE FAIL: ") + label)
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


func choose(key: String) -> bool:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == key:
			DialogueService.choose(i)
			await get_tree().process_frame
			return true
	return false


func exercise() -> void:
	SaveService.save_dir = "user://archive-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Archive fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"greyford_block", &"archive_front")
	await entered(&"greyford_block")
	var street := SceneFlow.current_location
	var street_door := street.get_node("Entities/ArchiveDoor") as DoorInteractable
	var street_player := SceneFlow.open_world.player
	street_door.interact(street_player)
	expect(not SceneFlow.is_transitioning, "the street door still requires the archive key")
	WorldClock.wait_until_hour(23)
	Journal.start_case(&"case_eleventh")
	Journal.set_case_stage(&"case_eleventh", &"search")
	GameState.set_flag(&"archive.key")
	street_door.interact(street_player)
	if not await entered(&"municipal_archive"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	expect(SceneFlow.open_world == null and room.ground.get_used_rect().size == Vector2i(17, 14), "the archive has its own full interior")
	expect(room._npcs.has(&"mara_venn"), "Mara still keeps her night appointment")
	var stairs := room.get_node("Entities/KeepersStairs") as DoorInteractable
	expect(not stairs.enabled, "stairs stay inaccessible before Act III")

	await walk_axis(pl, 1, 100)
	await walk_axis(pl, 0, 100)
	await walk_axis(pl, 1, 93)
	expect(await focus(pl, &"inspect_census_cabinet"), "ordinary walking reaches the cabinet")
	await use_key()
	expect(DialogueService.current_id == &"census_cabinet", "the census cabinet opens the right dialogue")
	await finish_dialogue()
	expect(Inventory.count(&"agnes_file") == 1, "the records yield the correct case item")
	await use_key()
	await finish_dialogue()
	expect(Inventory.count(&"agnes_file") == 1, "reading the cabinet again does not duplicate the file")

	# Simulate bringing the page kept after Jonah's decision into the archive.
	GameState.set_flag(&"met.mara_venn")
	Journal.start_case(&"case_rosalind")
	Inventory.add(&"ledger_page", 1)
	Journal.add_evidence(&"e_census_page")
	Journal.complete_case(&"case_rosalind", &"spared")
	await walk_axis(pl, 1, 103)
	await walk_axis(pl, 0, 176)
	expect(await focus(pl, &"talk_mara_venn"), "walk to Mara from the cabinet")
	await use_key()
	expect(DialogueService._node.get("text") == "MARA_FILE_ASK", "Mara still asks about Agnes's file first")
	expect(not await choose("MARA_GIVE_PAGE"), "the page cannot be offered before Jonah's spared flag")
	DialogueService.end()
	GameState.set_flag(&"rosalind.spared")
	await use_key()
	expect(await choose("MARA_GIVE_PAGE"), "Mara accepts the optional page without resolving Agnes's file")
	if DialogueService._visible_choices.is_empty():
		await finish_dialogue()
	DialogueService.end()
	expect(not Inventory.has(&"ledger_page") and Inventory.count(&"paper_lantern") == 1, "Mara keeps the physical page and gives one charm")
	expect(Journal.has_evidence(&"e_census_page") and Journal.has_evidence(&"e_rosalind_archived"), "both the clue and its fate are recorded in Rosalind's journal")
	expect(Journal.cases[&"case_rosalind"].get("outcome") == "spared" and Journal.case_stage(&"case_eleventh") == &"choice" and Inventory.has(&"agnes_file"), "neither original decision has been overwritten")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"municipal_archive"), "Mara's handoff survives loading")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(GameState.has_flag(&"rosalind.archived") and Journal.has_evidence(&"e_rosalind_archived"), "the archive note survives loading")
	await use_key()
	expect(DialogueService._node.get("text") == "MARA_FILE_ASK" and not await choose("MARA_GIVE_PAGE") and Inventory.count(&"paper_lantern") == 1, "Agnes's original choice remains and the charm cannot be repeated")
	var agnes_answers: Array = DialogueService._visible_choices.map(func(choice): return choice["text"])
	expect(agnes_answers == ["MARA_FILE_SHOW", "MARA_FILE_SEAL", "MARA_FILE_LIE"], "all three Agnes dispositions remain available in their original order")
	DialogueService.end()
	await walk_axis(pl, 0, 101)

	Journal.start_case(&"case_lighthouse")
	Journal.set_case_stage(&"case_lighthouse", &"watch")
	Journal.set_case_stage(&"case_lighthouse", &"registry")
	await walk_axis(pl, 1, 147)
	await walk_axis(pl, 0, 61)
	await walk_axis(pl, 1, 139)
	expect(await focus(pl, &"inspect_archive_shelves"), "the harbour shelf is reachable from its aisle")
	await use_key()
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_ship_register") and Journal.case_stage(&"case_lighthouse") == &"answer", "register gives Hester's lead")
	pl.place(Vector2(81, 146), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"municipal_archive"), "save reloads the new archive")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(81, 146)) and pl.facing == Vector2.LEFT, "new save retains the local pose")
	GameState.set_flag(&"layout_version.municipal_archive", 0)
	pl.place(Vector2(32, 60), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"municipal_archive"), "old save safely opens the new layout")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(136, 197)) and Inventory.has(&"agnes_file") and Journal.has_evidence(&"e_ship_register"), "old pose migrates to the entrance without losing both clues")
	GameState.set_flag(&"act.act3")
	await walk_axis(pl, 0, 51)
	expect(await focus(pl, &"door_archive_keepers"), "Act III reveals an accessible stair in the vestibule")
	await use_key()
	if not await entered(&"keepers_rooms"):
		expect(false, "stairs reach the Keepers' rooms")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location as Location
	(room.get_node("Entities/StairsUp") as DoorInteractable).interact(room.player)
	expect(await entered(&"municipal_archive") and GameState.current_spawn_id == &"keepers_return", "the reverse door returns beside the archive stairs")
	room = SceneFlow.current_location as Location
	pl = room.player
	await walk_axis(pl, 0, 136)
	await walk_axis(pl, 1, 204)
	expect(await focus(pl, &"door_archive_exit"), "the front exit is reachable from the stair return")
	await use_key()
	expect(await entered(&"greyford_block") and GameState.current_spawn_id == &"archive_front", "the front exit returns to the street")
	print("ARCHIVE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
