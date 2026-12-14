extends Node
## Check the real resonator interaction and the optional proof after it.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("RESONATOR OK: " if ok else "RESONATOR FAIL: ") + label)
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


func walk(player: Player, action: StringName, axis: int, target: float, sign_dir: int) -> void:
	Input.action_press(action)
	for i in 300:
		if (player.position[axis] - target) * sign_dir >= 0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 6:
		await get_tree().physics_frame


func interact() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func inspect_resonator() -> InspectInteractable:
	return SceneFlow.current_location.find_child("ResonatorLook", true, false) as InspectInteractable


func exercise() -> void:
	SaveService.save_dir = "user://resonator-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Resonator fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	Journal.start_case(&"case_kindness")
	Journal.set_case_stage(&"case_kindness", &"quay")
	Journal.set_case_stage(&"case_kindness", &"underpass")
	GameState.set_flag(&"underpass.cleared")
	SceneFlow.travel(&"underpass_archive", &"from_hall")
	if not await entered(&"underpass_archive"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var loc := SceneFlow.current_location as Location
	var inspect := inspect_resonator()
	expect(inspect != null and not inspect.enabled, "the table can't be searched during the boss encounter")
	var displayed_device := loc.get_node("Entities/ShownResonator") as CanvasItem
	expect(not displayed_device.visible, "the table does not reveal the device before defeat")
	GameState.set_flag(&"boss.archivist.defeated")
	await get_tree().process_frame
	expect(inspect != null and inspect.enabled, "the real inspection unlocks on defeat")
	expect(displayed_device.visible, "the device becomes visible exactly where the search unlocks")
	if inspect == null:
		get_tree().quit(1)
		return
	var rows := (loc.get_node("Ground") as TilePainter).layout.split("\n")
	expect(rows[8].substr(2, 12) == "p".repeat(12), "a distinct aisle leads to the front of the files")
	expect(inspect.prompt_key == "PROMPT_ARCHIVE_RESONATOR", "the search prompt names the dry files")
	var player := loc.player as Player
	var boss := loc.get_node_or_null("Entities/Archivist")
	if is_instance_valid(boss):
		boss.process_mode = Node.PROCESS_MODE_DISABLED
	await walk(player, &"move_right", 0, 221, 1)
	await walk(player, &"move_up", 1, 133, -1)
	expect(player._focused == inspect, "ordinary movement reaches the files from the entrance")
	await interact()
	expect(DialogueService.current_id == &"resonator_found", "the interact action searches the files")
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_resonator") and Journal.case_stage(&"case_kindness") == &"truth",
		"the physical inspection records evidence and progresses the case")
	expect(Inventory.count(&"resonator") == 1, "the resonator is awarded once")
	expect(not displayed_device.visible, "the device no longer lies on the table after collection")
	await interact()
	await finish_dialogue()
	expect(not inspect.enabled and Inventory.count(&"resonator") == 1, "the second interaction cannot duplicate the item")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"underpass_archive"),
		"the scene can be saved and reloaded after taking the device")
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_resonator") and not inspect_resonator().enabled and Inventory.count(&"resonator") == 1,
		"the journal record and pickup stay consistent after reload")
	# Follow the same order as a player who reads the case after taking the device.
	expect(not Journal.can_form(&"flood_was_a_cover"), "the optional deduction still requires evidence")
	Journal.add_evidence(&"e_flood_records")
	Journal.add_evidence(&"e_ward_census")
	expect(not Journal.can_form(&"flood_was_a_cover"), "the flood records and one witness are insufficient")
	Journal.add_evidence(&"e_keepers_pact")
	var wallet := Inventory.money
	# Keep a second checkpoint before proving it so both timings can be tested.
	var undecided := SaveService.save_dir
	expect(SaveService.save_game() == OK, "the unreconciled clues can be saved")
	SaveService.save_dir = undecided + "-proved"
	expect(Journal.form_hypothesis(&"flood_was_a_cover"), "the independent facts support the deduction")
	await get_tree().process_frame
	expect(Inventory.money == wallet + 25 and GameState.has_flag(&"obj.case_kindness.cover"),
		"the optional objective pays during the truth stage, after obtaining the resonator")
	Journal.set_case_stage(&"case_kindness", &"decide")
	await get_tree().process_frame
	expect(Inventory.money == wallet + 25, "advancing to the Seal Engine does not pay a second time")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"underpass_archive"),
		"the late-stage proof can be saved")
	await finish_dialogue()
	expect(Inventory.money == wallet + 25 and not Journal.form_hypothesis(&"flood_was_a_cover"),
		"the proof reward does not repeat after reload")
	SaveService.save_dir = undecided
	expect(SaveService.load_game() and await entered(&"underpass_archive"), "the earlier proof checkpoint can reload")
	await finish_dialogue()
	Journal.set_case_stage(&"case_kindness", &"decide")
	expect(Journal.form_hypothesis(&"flood_was_a_cover"), "the player can still reason at the Seal Engine")
	await get_tree().process_frame
	expect(Inventory.money == wallet + 25 and GameState.has_flag(&"obj.case_kindness.cover"),
		"the reward is still available immediately before the final choice")
	print("RESONATOR ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
