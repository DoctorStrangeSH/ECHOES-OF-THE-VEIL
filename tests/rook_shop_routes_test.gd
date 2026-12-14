extends Node
## Exercise Rook Repairs through the normal story gate and controls.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ROOK SHOP OK: " if ok else "ROOK SHOP FAIL: ") + label)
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
	for i in 12:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == key:
				DialogueService.choose(j)
				await get_tree().process_frame
				return true
		if not DialogueService._visible_choices.is_empty():
			return false
		DialogueService.advance()
		await get_tree().process_frame
	return false


func resolve_rosalind(tell: bool) -> void:
	var room := SceneFlow.current_location as Location
	var pl := room.player
	await walk_axis(pl, 1, 142)
	await walk_axis(pl, 0, 121)
	await walk_axis(pl, 1, 120)
	expect(await focus(pl, &"talk_jonah_rook"), "the page can be brought to Jonah at his counter")
	await use_key()
	expect(DialogueService.current_id == &"jonah", "ordinary interaction starts Jonah's conversation")
	expect(await choose("JONAH_REPORT_ROSALIND"), "the radio reminder still gives access to the page")
	expect(await choose("JONAH_TELL_TRUTH" if tell else "JONAH_SPARE"), "the original Rosalind choice is available")
	# Do not advance arbitrary hub choices if a preceding check failed.
	if DialogueService._visible_choices.is_empty():
		await finish_dialogue()
	DialogueService.end()
	var expected := "told" if tell else "spared"
	expect(Journal.cases[&"case_rosalind"].get("outcome") == expected, "the journal records " + expected)
	expect(Journal.has_evidence(&"e_census_page") and Inventory.count(&"ledger_page") == int(not tell), "the evidence remains and only telling Jonah transfers the physical page")
	expect(Inventory.count(&"tram_token") == int(tell), "only telling the truth grants the tram token")
	expect(Journal.case_stage(&"case_radio") == &"deliver" and GameState.has_flag(&"has_radio"), "the separate delivery stays pending")


func inspect_storeroom_after_shift() -> void:
	await finish_dialogue()
	var road := SceneFlow.current_location as Location
	var hero := SceneFlow.open_world.player
	var origin := road.global_position
	var store_door := road.get_node("Entities/StoreroomDoor") as DoorInteractable
	Journal.start_case(&"case_storeroom")
	WorldClock.wait_until_hour(14)
	await get_tree().process_frame
	expect(not store_door.enabled, "the stockroom remains inaccessible during the day")
	WorldClock.wait_until_hour(19)
	# Restore the encounter's post-fight state, not the evidence or pickups.
	for id in ["storeroom_hollow", "storeroom_clinger_1", "storeroom_clinger_2"]:
		GameState.set_flag(StringName("defeated." + id))
	GameState.set_flag(&"storeroom.cleared")
	await walk_axis(hero, 0, origin.x + 422)
	await walk_axis(hero, 1, origin.y + 263)
	expect(await focus(hero, &"door_rook_storeroom"), "the rear doorway can be reached from the shop frontage")
	await use_key()
	if not await entered(&"rook_storeroom"):
		expect(false, "the actual evening door opens the stockroom")
		return
	await finish_dialogue()
	var pl := (SceneFlow.current_location as Location).player
	await walk_axis(pl, 1, 154)
	await walk_axis(pl, 0, 88)
	expect(await focus(pl, &"inspect_storeroom_ledger"), "the ledger table is reachable from the central lane")
	await use_key()
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_rook_ledger"), "the physical ledger adds the existing clue")
	await walk_axis(pl, 0, 163)
	await walk_axis(pl, 1, 146)
	expect(await focus(pl, &"inspect_storeroom_crate"), "the stamped crate remains approachable from the clear aisle")
	await use_key()
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_storeroom_mark"), "the physical crate adds its independent clue")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"rook_storeroom"),
		"the post-fight stockroom can be saved and loaded")
	pl = (SceneFlow.current_location as Location).player
	expect(Journal.has_evidence(&"e_rook_ledger") and Journal.has_evidence(&"e_storeroom_mark"),
		"both physical clues survive reload")
	await walk_axis(pl, 1, 155)
	await walk_axis(pl, 0, 128)
	await walk_axis(pl, 1, 158)
	expect(await focus(pl, &"door_storeroom_exit"), "the door is still reachable after collecting both clues")
	await use_key()
	expect(await entered(&"greyford_block") and GameState.current_spawn_id == &"storeroom_front",
		"the route returns to the rear exit, not the front display")


func exercise() -> void:
	SaveService.save_dir = "user://rook-shop-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Rook Shop fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"greyford_block", &"shop_front")
	await entered(&"greyford_block")
	var street := SceneFlow.current_location
	var street_player := SceneFlow.open_world.player
	var door := street.get_node("Entities/ShopDoor") as DoorInteractable
	var sign_node := street.get_node("Entities/HardwareDoor") as InspectInteractable
	WorldClock.wait_until_hour(14)
	expect(not door.enabled and sign_node.enabled, "the notice, not the door, is available before first discovery")
	sign_node.interact(street_player)
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_rook_note") and door.enabled, "reading the notice preserves the evidence and opens the shop")
	door.interact(street_player)
	if not await entered(&"rook_shop"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	expect(SceneFlow.open_world == null and room.ground.get_used_rect().size == Vector2i(15, 13), "the shop has a dedicated interior")
	expect(room._npcs.has(&"jonah_rook"), "Jonah is on his afternoon shift")
	await walk_axis(pl, 1, 142)
	await walk_axis(pl, 0, 187)
	await walk_axis(pl, 1, 129)
	expect(await focus(pl, &"inspect_shop_workbench"), "the repair bench is reachable from the entrance")
	await use_key()
	expect(DialogueService.current_id == &"_lines", "the repair bench opens its real interaction")
	await finish_dialogue()
	await walk_axis(pl, 0, 121)
	await walk_axis(pl, 1, 120)
	expect(await focus(pl, &"talk_jonah_rook"), "Jonah is reachable on the customer side")
	await use_key()
	expect(DialogueService.current_id == &"jonah", "normal interaction opens Jonah's dialogue")
	DialogueService.end()
	pl.place(Vector2(155, 140), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"rook_shop"), "the new room reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(155, 140)) and pl.facing == Vector2.LEFT, "the new save preserves pose")
	GameState.set_flag(&"layout_version.rook_shop", 0)
	pl.place(Vector2(40, 62), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"rook_shop"), "the old layout save reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(119, 177)) and Journal.has_evidence(&"e_rook_note"), "migration returns to the doorway without losing the lead")
	# Set up the overlap without changing story choices or bypassing the actual
	# door, movement, dialogue and save paths under test.
	GameState.set_flag(&"met.jonah_rook", true)
	GameState.set_flag(&"has_radio", true)
	Journal.start_case(&"case_radio")
	Journal.start_case(&"case_rosalind")
	Inventory.add(&"ledger_page", 1)
	Journal.add_evidence(&"e_census_page")
	Journal.set_case_stage(&"case_rosalind", &"page")
	expect(SaveService.save_game() == OK, "the shared checkpoint is saved before choosing")
	await resolve_rosalind(true)
	expect(SaveService.load_game() and await entered(&"rook_shop"), "the checkpoint restores the original decision")
	await resolve_rosalind(false)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"rook_shop"), "the spared branch reloads")
	expect(Journal.cases[&"case_rosalind"].get("outcome") == "spared" and Journal.has_evidence(&"e_census_page") and Inventory.count(&"ledger_page") == 1, "the spared outcome and retained page survive reloading")
	pl = (SceneFlow.current_location as Location).player
	expect(await focus(pl, &"talk_jonah_rook"), "Jonah remains approachable after the story reloads")
	await use_key()
	expect(not await choose("JONAH_REPORT_ROSALIND"), "keeping the page does not reopen the resolved choice")
	DialogueService.end()

	await walk_axis(pl, 1, 183)
	expect(await focus(pl, &"door_shop_exit"), "the exit is reachable by normal movement")
	await use_key()
	expect(await entered(&"greyford_block") and GameState.current_spawn_id == &"shop_front", "the exit returns to the original facade")
	await inspect_storeroom_after_shift()
	print("ROOK SHOP: %d failed" % failed)
	get_tree().quit(int(failed > 0))
