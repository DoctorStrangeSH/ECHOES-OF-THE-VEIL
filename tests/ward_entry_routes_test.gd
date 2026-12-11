extends Node
## An Act II fixture: refuse Ivo, discover another route, and use the real gate.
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
	print("WARD ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
