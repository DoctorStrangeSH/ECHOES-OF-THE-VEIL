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


func check_agnes_outcome(answer: String, outcome: String) -> void:
	var keepers_before := Society.get_standing(&"keepers")
	var open_before := Society.get_standing(&"open_hand")
	var civic_before := Society.get_standing(&"civic")
	var relation_before := GameState.get_relationship(&"mara_venn")
	await use_key()
	expect(await choose(answer), "Mara offers " + outcome)
	await finish_dialogue()
	var published := outcome == "published"
	var sealed := outcome == "sealed"
	var hidden := outcome == "hidden"
	expect(Journal.cases[&"case_eleventh"].get("outcome") == outcome and Inventory.count(&"agnes_file") == int(hidden), outcome + " records the choice and handles the file")
	expect(GameState.has_flag(&"world.records_published") == published and GameState.has_flag(&"world.records_sealed") == sealed and GameState.has_flag(&"mara.lied") == hidden, outcome + " keeps its distinct world consequence")
	expect(Society.get_standing(&"open_hand") == open_before + (2 if published else 0)
		and Society.get_standing(&"civic") == civic_before - (2 if published else 0)
		and Society.get_standing(&"keepers") == keepers_before + (2 if sealed else 0), outcome + " grants only the intended faction changes")
	expect(Journal.has_evidence(&"e_rosalind_archived") and Inventory.count(&"paper_lantern") == 1, outcome + " leaves Rosalind's handoff intact")
	expect(SaveService.save_game(2) == OK and SaveService.load_game(2) and await entered(&"municipal_archive"), outcome + " can be saved and loaded")
	expect(Journal.cases[&"case_eleventh"].get("outcome") == outcome and Inventory.count(&"agnes_file") == int(hidden)
		and Journal.has_evidence(&"e_rosalind_archived"), outcome + " and both clues persist after loading")
	if hidden:
		# Fixture: the fact reaches Mara after the lie, not as an immediate choice effect.
		Society.tell(&"mara_venn", &"agnes_signed")
	DialogueService.start(&"mara", {"npc": &"mara_venn"})
	expect(not await choose(answer), outcome + " cannot be chosen a second time after loading")
	if hidden:
		expect(DialogueService._node.get("text") == "MARA_LIE_FOUND", "Mara confronts the lie only after learning the fact")
	DialogueService.end()
	expect(GameState.get_relationship(&"mara_venn") == clampi(relation_before + (2 if published else (1 if sealed else -4)), -10, 10),
		outcome + " only applies the intended relationship consequence")
	if hidden:
		var after_confrontation := GameState.get_relationship(&"mara_venn")
		DialogueService.start(&"mara", {"npc": &"mara_venn"})
		expect(DialogueService._node.get("text") != "MARA_LIE_FOUND" and GameState.get_relationship(&"mara_venn") == after_confrontation,
			"Mara’s confrontation is a one-off reaction")
		DialogueService.end()
	if published:
		# The saved public decision has a one-off reaction outside Mara’s dialogue.
		GameState.set_flag(&"met.ivo_calder")
		var ivo_before := GameState.get_relationship(&"ivo_calder")
		DialogueService.start(&"ivo", {"npc": &"ivo_calder"})
		expect(DialogueService._node.get("text") == "IVO_RECORDS" and GameState.has_flag(&"ivo.reacted_records"),
			"Ivo reacts to published records after loading")
		await finish_dialogue()
		DialogueService.start(&"ivo", {"npc": &"ivo_calder"})
		expect(DialogueService._node.get("text") != "IVO_RECORDS" and GameState.get_relationship(&"ivo_calder") == ivo_before - 1,
			"Ivo’s reaction cannot trigger a second relationship change")
		DialogueService.end()
	expect(SaveService.load_game(1) and await entered(&"municipal_archive"), "the original pre-choice checkpoint is restored")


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
	var street := SceneFlow.current_location as Location
	var street_door := street.get_node("Entities/ArchiveDoor") as DoorInteractable
	var street_player := SceneFlow.open_world.player
	street_door.interact(street_player)
	expect(not SceneFlow.is_transitioning, "the street door still requires the archive key")
	await finish_dialogue()
	# Prior friendship and Door outcome are the story prerequisites; the
	# appointment, quest stage and key must come from the playable dialogue.
	WorldClock.wait_until_hour(13)
	Journal.complete_case(&"case_door", &"opened")
	GameState.set_flag(&"met.mara_venn")
	GameState.set_flag(&"door.decided")
	GameState.change_relationship(&"mara_venn", 3)
	for i in 240:
		await get_tree().process_frame
	# Both targets are on the north side. Follow the clear strip between
	# the plaza furniture and the first lane; do not walk along the lane.
	var kerb_y: float = street.global_position.y + float(street.traffic["top"])
	await walk_axis(street_player, 1, kerb_y)
	await walk_axis(street_player, 0, street.global_position.x + 364)
	await walk_axis(street_player, 1, street.global_position.y + 269)
	expect(await focus(street_player, &"talk_mara_venn"), "walk from the archive frontage to Mara in the square")
	await use_key()
	expect(DialogueService._node.get("text") == "MARA_ELEVENTH_1", "Mara offers Agnes's case during a regular talk")
	await finish_dialogue()
	expect(Journal.case_stage(&"case_eleventh") == &"start" and GameState.has_flag(&"archive.key"), "Mara's invitation itself grants the key and starts the case")
	await use_key()
	expect(DialogueService._node.get("text") != "MARA_ARCH_IN_1", "daytime Mara does not act as though the player has entered the archive")
	await finish_dialogue()
	DialogueService.end()
	expect(Journal.case_stage(&"case_eleventh") == &"start", "a repeated daytime talk does not skip the appointment")
	await walk_axis(street_player, 1, kerb_y)
	await walk_axis(street_player, 0, street.global_position.x + 208)
	await walk_axis(street_player, 1, street.global_position.y + 259)
	WorldClock.wait_until_hour(23)
	expect(await focus(street_player, &"door_archive_street"), "walk to the named archive door with the key")
	await use_key()
	if not await entered(&"municipal_archive"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	expect(SceneFlow.open_world == null and room.ground.get_used_rect().size == Vector2i(17, 14), "the archive has its own full interior")
	expect(room._npcs.has(&"mara_venn"), "Mara still keeps her night appointment")
	var stairs := room.get_node("Entities/KeepersStairs") as DoorInteractable
	expect(not stairs.enabled, "stairs stay inaccessible before Act III")

	await walk_axis(pl, 1, 103)
	await walk_axis(pl, 0, 176)
	expect(await focus(pl, &"talk_mara_venn"), "approach Mara at the archive desk")
	await use_key()
	expect(DialogueService._node.get("text") == "MARA_ARCH_IN_1" and Journal.case_stage(&"case_eleventh") == &"search", "the archive conversation leads to the real cabinet")
	await finish_dialogue()

	await walk_axis(pl, 0, 100)
	await walk_axis(pl, 1, 100)
	await walk_axis(pl, 1, 93)
	expect(await focus(pl, &"inspect_census_cabinet"), "ordinary walking reaches the cabinet")
	await use_key()
	expect(DialogueService.current_id == &"census_cabinet", "the census cabinet opens the right dialogue")
	await finish_dialogue()
	expect(Inventory.count(&"agnes_file") == 1, "the records yield the correct case item")
	var followup := QuestGuide.target(&"case_eleventh")
	expect(QuestGuide.scene_of(followup) == &"municipal_archive" and followup.get("period") == "night" and QuestGuide.when_ok(followup), "the case points back to the night meeting, not Mara’s daytime position")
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
	expect(agnes_answers == ["MARA_FILE_SHOW", "MARA_FILE_SEAL", "MARA_FILE_LIE", "MARA_FILE_LATER"], "three outcomes and a way to step away")
	expect(TranslationServer.get_translation_object("ru").get_message("MARA_FILE_SEAL").contains("запереть")
		and TranslationServer.get_translation_object("en").get_message("MARA_FILE_SEAL").contains("lock"), "both languages disclose the irreversible seal")
	expect(await choose("MARA_FILE_LATER") and not DialogueService.is_active, "step away without forcing a choice")
	DialogueService.end()
	expect(Journal.case_stage(&"case_eleventh") == &"choice" and Inventory.has(&"agnes_file") and Journal.has_evidence(&"e_rosalind_archived"), "deferring leaves the handoff and original decision intact")
	await check_agnes_outcome("MARA_FILE_SHOW", "published")
	await check_agnes_outcome("MARA_FILE_SEAL", "sealed")
	await check_agnes_outcome("MARA_FILE_LIE", "hidden")
	room = SceneFlow.current_location as Location
	pl = room.player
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
