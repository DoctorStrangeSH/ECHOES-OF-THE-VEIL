extends Node
## Verify all ending choices and resuming a committed but unread epilogue.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ENDINGS OK: " if ok else "ENDINGS FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func finish_dialogue() -> void:
	for i in 8:
		await get_tree().process_frame
	for i in 10:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
		await get_tree().process_frame
	DialogueService.end()


func choose(key: String) -> bool:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == key:
			DialogueService.choose(i)
			return true
	return false


func exercise() -> void:
	SaveService.save_dir = "user://ending-fixture-%s" % Time.get_ticks_usec()
	var original_dir := SaveService.save_dir
	var root := ROOT.instantiate()
	add_child(root)
	var epi := root.get_node("Epilogue") as EpilogueScreen
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Ending fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"act.act5")
	GameState.set_flag(&"anchor.entered")
	Journal.start_case(&"case_anchor")
	Journal.set_case_stage(&"case_anchor", &"confront")
	SceneFlow.travel(&"the_anchor", &"entrance")
	expect(await entered(&"the_anchor"), "the physical Anchor room loads")
	await finish_dialogue()
	var loc := SceneFlow.current_location as Location
	var heart := loc.find_child("Heart", true, false) as InspectInteractable
	expect(heart != null and not heart.enabled, "there is no ending choice before defeating Wren")
	GameState.set_flag(&"boss.director.defeated")
	await get_tree().process_frame
	expect(heart != null and heart.enabled, "defeat opens the real Heart interaction")
	expect(SaveService.save_game() == OK, "saved a checkpoint before choosing")
	var outcomes := {"open_record": "ENDING_OPEN_CHOICE", "custodians": "ENDING_CUSTODIANS_CHOICE", "accord": "ENDING_ACCORD_CHOICE"}
	for outcome: String in outcomes:
		SaveService.save_dir = original_dir
		expect(SaveService.load_game() and await entered(&"the_anchor"), "reloaded the choice checkpoint: %s" % outcome)
		await finish_dialogue()
		expect(not epi.is_open() and Journal.case_status(&"case_anchor") == Journal.STATUS_ACTIVE, "the ending stays undecided before input")
		if outcome == "accord":
			for flag in [&"site.hospital.true", &"site.home.true", &"anchor.ally.mara_venn", &"anchor.ally.jonah_rook",
				&"anchor.ally.ivo_calder", &"rosalind.reunited", &"world.theo_remembers", &"world.lamp_counts"]:
				GameState.set_flag(flag)
			Society.change_standing(&"unwritten", 4)
		SaveService.save_dir = original_dir + "-" + outcome
		loc = SceneFlow.current_location as Location
		heart = loc.find_child("Heart", true, false) as InspectInteractable
		heart.interact(loc.player)
		for i in 8:
			if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
				break
			DialogueService.advance()
			await get_tree().process_frame
		var offered := DialogueService._visible_choices.map(func(choice: Dictionary) -> Variant: return choice.get("text"))
		expect(("ENDING_ACCORD_CHOICE" in offered) == (outcome == "accord") and ("ENDING_ACCORD_TRY" in offered) == (outcome != "accord"),
			"the Accord gate preserves the trust, memory and ally requirements")
		# Simulate closing the game between the durable choice and the epilogue.
		# Do not leave a UI callback from the previous session queued in the test.
		EventHub.screen_requested.disconnect(root._on_screen_requested)
		expect(choose(outcomes[outcome]), "player selects the intended ending: %s" % outcome)
		DialogueService.end()
		EventHub.screen_requested.connect(root._on_screen_requested)
		expect(SaveService.load_game() and await entered(&"the_anchor"), "the choice autosave can be reopened before the epilogue")
		for i in 8:
			await get_tree().process_frame
		expect(epi.is_open() and GameState.has_flag(StringName("ending." + outcome)), "the same epilogue resumes after loading: %s" % outcome)
		expect(Journal.cases[&"case_anchor"]["outcome"] == StringName(outcome), "the case records the chosen outcome")
		expect(not (root.get_node("PauseMenu") as PauseMenu)._can_open(), "pause cannot start another scene while the epilogue is up")
		for i in 50:
			if not epi.is_open():
				break
			epi.next()
			await get_tree().process_frame
		expect(await entered(&"rented_room"), "finishing the epilogue returns to the rented room")
		await finish_dialogue()
		expect(SaveService.load_game() and await entered(&"rented_room"), "the morning checkpoint survives another reload")
		expect(not epi.is_open() and GameState.has_flag(&"game.completed") and not GameState.has_flag(&"ending.epilogue_pending"),
			"the world continues without replaying the epilogue")
	print("ENDING RESUME: %d failed" % failed)
	get_tree().quit(int(failed > 0))
