extends Node
## An Act II fixture: enter independently, meet the Ward, and report back.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("WARD OK: " if ok else "WARD FAIL: ") + label)
	failed += int(not ok)


func choose_current(key: String) -> bool:
	for i in 12:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == key:
				DialogueService.choose(j)
				return true
		if not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
	return false


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func talk_to(ward: Location, id: StringName) -> bool:
	var npc := ward._npcs.get(id) as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(ward.player)
	return DialogueService.is_active


func walk_to(pl: Player, action: StringName, axis: int, target: float) -> void:
	var positive := pl.position[axis] < target
	Input.action_press(action)
	for i in 440:
		if (pl.position[axis] >= target) if positive else (pl.position[axis] <= target):
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 8:
		await get_tree().physics_frame


func door_key(pl: Player, id: StringName, destination: StringName) -> bool:
	if not is_instance_valid(pl._focused) or pl._focused.interaction_id != id:
		print("WARD door diagnostic: ", id, " at ", pl.position, " has ", pl._focused)
		return false
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = &"interact"
	event.pressed = false
	Input.parse_input_event(event)
	return await entered(destination)


func cross_depot(ward: Location) -> bool:
	# The fixture has already resolved the encounter. Exercise ordinary walking,
	# not combat, from Ward Hall to the depot, between its doors, and back.
	var pl := ward.player
	pl.place(Vector2(136, 286), Vector2.RIGHT)
	await walk_to(pl, &"move_right", 0, 584)
	await walk_to(pl, &"move_up", 1, 274)
	if not await door_key(pl, &"door_ward_depot", &"ward_depot"):
		return false
	for i in 12:
		await get_tree().process_frame
	await finish_dialogue()
	var depot := SceneFlow.current_location as Location
	pl = depot.player
	await walk_to(pl, &"move_up", 1, 145)
	await walk_to(pl, &"move_right", 0, 469)
	if not await door_key(pl, &"door_depot_platform", &"depot_platform"):
		return false
	await finish_dialogue()
	return true


func exercise() -> void:
	SaveService.save_dir = "user://ward-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Ward fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	Journal.start_case(&"case_misplaced")
	var block := SceneFlow.current_location
	var gate := block.find_child("WardGate", true, false) as DoorInteractable
	var timetable := block.find_child("HarbourTimetableRead", true, false) as InspectInteractable
	if gate == null or timetable == null:
		get_tree().quit(1)
		return

	WorldClock.wait_until_hour(15)
	await get_tree().process_frame
	expect(QuestGuide.target(&"case_misplaced").get("npc") == "ivo_calder", "the guide starts with the available Ivo")
	GameState.set_flag(&"act1.ivo_tends_halloway")
	GameState.set_flag(&"met.ivo_calder")
	DialogueService.start(&"ivo", {"npc": &"ivo_calder"})
	expect(choose_current("IVO_ASK_WARD") and choose_current("IVO_WARD_SUNDAYS"), "Ivo actually refuses after the Act I confrontation")
	DialogueService.end()
	expect(GameState.has_flag(&"ward.ivo_refused") and QuestGuide.target(&"case_misplaced").get("npc") == "nadiya_sol", "the guide does not send the player back to Ivo after he refuses")

	timetable.interact(null)
	DialogueService.end()
	expect(not GameState.has_flag(&"ward.timetable") and not gate.enabled, "reading in daylight does not grant entrance")
	WorldClock.wait_until_hour(23)
	await get_tree().process_frame
	expect(QuestGuide.scene_of(QuestGuide.target(&"case_misplaced")) == &"greyford_block" and not gate.enabled, "the way in still needs a clue at night")
	timetable.interact(null)
	DialogueService.end()
	await get_tree().process_frame
	var guide := QuestGuide.target(&"case_misplaced")
	expect(GameState.has_flag(&"ward.timetable") and not GameState.has_flag(&"ward.nadiya_invite"), "the real timetable provides a fully independent clue")
	expect(gate.enabled and guide.get("node") == "WardGate" and QuestGuide.world_target(block, guide) == gate, "a known route points at the live door")
	WorldClock.wait_until_hour(12)
	await get_tree().process_frame
	guide = QuestGuide.target(&"case_misplaced")
	expect(guide.get("node") == "WardGate" and not QuestGuide.when_ok(guide) and not gate.enabled, "by day the guide keeps the known route and tells the player to wait")
	WorldClock.wait_until_hour(18)
	await get_tree().process_frame
	expect(gate.enabled and QuestGuide.when_ok(QuestGuide.target(&"case_misplaced")), "the door and guidance both open at dusk")
	gate.interact(SceneFlow.open_world.player)
	expect(await entered(&"echo_ward"), "the actual door leads into the Ward")
	for i in 10:
		await get_tree().process_frame
	for i in 10:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
	expect(GameState.has_flag(&"ward.open") and Journal.case_stage(&"case_misplaced") == &"residents", "arrival continues the quest without either faction invitation")
	DialogueService.end()

	var ward := SceneFlow.current_location as Location
	var depot := ward.find_child("DepotGate", true, false) as DoorInteractable
	var alderman := ward._npcs.get(&"alderman_penhallow") as Npc
	expect(depot != null and not depot.enabled, "the depot is closed while the town is still being heard")
	expect(talk_to(ward, &"alderman_penhallow") and not choose_current("ALD_HEARD"), "reporting has no shortcut before the three accounts")
	DialogueService.end()
	for resident: StringName in [&"ellie_marsh", &"bea_halloway"]:
		expect(talk_to(ward, resident) and choose_current("BYE"), "a real conversation can end without an optional answer: %s" % resident)
		DialogueService.end()
	expect(QuestGuide.target(&"case_misplaced").get("note") == "GUIDE_NOTE_RESIDENTS", "two accounts still leave the search open")
	expect(talk_to(ward, &"abel_crane") and choose_current("BYE"), "the last account can be heard in a different order")
	DialogueService.end()
	await get_tree().process_frame
	guide = QuestGuide.target(&"case_misplaced")
	expect(guide.get("npc") == "alderman_penhallow" and alderman != null and QuestGuide.world_target(ward, guide) == alderman,
		"after all accounts, guidance points back to the real Alderman")
	expect(not GameState.has_flag(&"obj.case_misplaced.answered"), "optional choices haven't been made for the player")
	expect(talk_to(ward, &"alderman_penhallow") and choose_current("ALD_HEARD"), "the true report choice is now available")
	for i in 8:
		if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
	DialogueService.end()
	await get_tree().process_frame
	expect(Journal.case_stage(&"case_misplaced") == &"depot" and depot != null and depot.enabled, "reporting opens the depot without any optional choices")
	# Reproduce the actual persisted post-fight state, including the individual
	# removals that stop live actors from attacking a path-only test.
	for id in ["depot_hollow_1", "depot_hollow_2", "depot_wailer", "depot_clinger_1", "depot_clinger_2"]:
		GameState.set_flag(StringName("defeated." + id))
	GameState.set_flag(&"depot.cleared")
	GameState.set_flag(&"boss.conductor.defeated")
	GameState.set_flag(&"met.jonah_rook")
	WorldClock.wait_until_hour(23)
	var crossed := await cross_depot(ward)
	expect(crossed, "a continuous walk from Ward Hall crosses both depot doors")
	if not crossed:
		get_tree().quit(1)
		return
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"depot_platform"),
		"the platform returns to the same entry after saving")
	var pl := (SceneFlow.current_location as Location).player
	await walk_to(pl, &"move_left", 0, 9)
	var returned := await door_key(pl, &"door_platform_hall", &"ward_depot")
	expect(returned, "the way back remains walkable after reload")
	if not returned:
		get_tree().quit(1)
		return
	pl = (SceneFlow.current_location as Location).player
	await walk_to(pl, &"move_right", 0, 469)
	var reopened := await door_key(pl, &"door_depot_platform", &"depot_platform")
	expect(reopened, "the platform can be revisited without Jonah")
	if not reopened:
		get_tree().quit(1)
		return
	await finish_dialogue()
	expect(talk_to(SceneFlow.current_location as Location, &"rosalind_rook") and choose_current("ROS_SAY_BRING"),
		"Rosalind lets the player choose to bring Jonah after arriving alone")
	await finish_dialogue()
	guide = QuestGuide.target(&"case_misplaced")
	expect(guide.get("npc") == "jonah_rook" and not QuestGuide.when_ok(guide) and guide.get("note") == "GUIDE_NOTE_FIND_JONAH",
		"at night the guide gives the next available time and place rather than a dead end")
	expect(QuestGuide.scene_of(guide) == &"" and Party.companion == &"", "no false marker or automatic recruitment at night")
	WorldClock.wait_until_hour(6)
	SceneFlow.travel(&"greyford_block", &"ward_return")
	expect(await entered(&"greyford_block"), "the harbour can be reached in the morning")
	await finish_dialogue()
	var morning_target := QuestGuide.target(&"case_misplaced")
	expect(QuestGuide.when_ok(morning_target) and QuestGuide.scene_of(morning_target) == &"greyford_block",
		"at six the guide points to Jonah's actual morning location")
	expect(talk_to(SceneFlow.current_location as Location, &"jonah_rook") and choose_current("COMPANION_ASK"),
		"Jonah can be invited through dialogue without having done his side quests")
	await finish_dialogue()
	guide = QuestGuide.target(&"case_misplaced")
	expect(Party.is_companion(&"jonah_rook") and guide.get("npc") == "rosalind_rook" and not guide.has("note"),
		"once Jonah joins, the marker returns to Rosalind without asking to recruit him again")
	SceneFlow.travel(&"depot_platform", &"from_hall")
	expect(await entered(&"depot_platform"), "both can return to the platform")
	await finish_dialogue()
	expect(talk_to(SceneFlow.current_location as Location, &"rosalind_rook"), "reunion starts through the real Rosalind interaction")
	await finish_dialogue()
	expect(Journal.case_status(&"case_misplaced") == Journal.STATUS_DONE and GameState.has_flag(&"rosalind.reunited"),
		"delayed reunion completes the case")
	print("WARD ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func finish_dialogue() -> void:
	for i in 12:
		if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
		await get_tree().process_frame
	DialogueService.end()
	await get_tree().process_frame
