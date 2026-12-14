extends Node
## Regression: exiting or loading must not discard Rosalind’s uncollected page.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PLATFORM PAGE OK: " if ok else "PLATFORM PAGE FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 650:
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
	for i in 650:
		if (player.global_position[axis] - target) * sign_dir >= 0:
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



func focused(player: Player, id: StringName) -> bool:
	return is_instance_valid(player._focused) and player._focused.interaction_id == id



func walk_local(player: Player, room: Location, action: StringName, axis: int, target: float, sign_dir: int) -> void:
	await walk(player, action, axis, room.global_position[axis] + target, sign_dir)



func choose(key: String) -> bool:
	for i in 12:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == key:
				DialogueService.choose(j)
				return true
		if not DialogueService._visible_choices.is_empty():
			return false
		DialogueService.advance()
		await get_tree().process_frame
	return false



func walk_platform(room: Location, x: float) -> void:
	var player := room.player
	await walk_local(player, room, &"move_up", 1, 202, -1)
	await walk_local(player, room, &"move_right", 0, x, 1)


func pickup(room: Location) -> ItemPickup:
	return room.get_node_or_null("Entities/CensusPage") as ItemPickup


func exercise() -> void:
	SaveService.save_dir = "user://platform-page-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Page fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	Journal.start_case(&"case_rosalind")
	WorldClock.wait_until_hour(18)
	WorldClock._set_weather("clear")
	SceneFlow.travel(&"phantom_platform", &"entrance")
	if not await entered(&"phantom_platform"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var room := SceneFlow.current_location as Location
	var boss := room.get_node("Entities/CensusTaker") as CensusTaker
	boss.set_physics_process(false)
	for node in get_tree().get_nodes_in_group(&"echo_enemy"):
		node.process_mode = Node.PROCESS_MODE_DISABLED
	var page := pickup(room)
	expect(page != null and not page.enabled and not Inventory.has(&"ledger_page"), "the physical clue is unavailable before the fight")
	await walk_platform(room, 405)
	expect(GameState.has_flag(&"boss.census_taker.engaged"), "ordinary walking reaches the fight")
	# Fixture damage runs the real defeat event without pretending to test combat balance.
	boss.health.take_damage(boss.health.max_health, room.player.global_position)
	for i in 55:
		await get_tree().physics_frame
	expect(GameState.has_flag(&"boss.census_taker.defeated") and not Inventory.has(&"ledger_page"), "the boss is defeated but the page is not yet collected")
	expect(page != null and page.enabled and page.prompt_key == "PROMPT_PLATFORM_CENSUS_PAGE", "the defeat reveals the named pickup")
	var player := room.player
	await walk_local(player, room, &"move_left", 0, 51, -1)
	await walk_local(player, room, &"move_down", 1, 262, 1)
	expect(focused(player, &"door_platform_exit"), "the return door can be reached without the page")
	await interact()
	if not await entered(&"greyford_block"):
		expect(false, "leave before collecting")
		get_tree().quit(1)
		return
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"greyford_block"), "the street checkpoint reloads before collecting the page")
	await finish_dialogue()
	room = SceneFlow.current_location
	player = SceneFlow.open_world.player
	WorldClock.wait_until_hour(18)
	WorldClock._set_weather("clear")
	await walk_local(player, room, &"move_down", 1, 68, 1)
	expect(focused(player, &"ghost_tram_stop"), "the original stop can be boarded again")
	await interact()
	if not await choose("TRAM_STOP_BOARD") or not await entered(&"phantom_platform"):
		expect(false, "the old stop takes the player back to the same platform")
		get_tree().quit(1)
		return
	await finish_dialogue()
	room = SceneFlow.current_location
	player = room.player
	page = pickup(room)
	expect(room.get_node_or_null("Entities/CensusTaker") == null and page != null and page.enabled, "boss stays defeated, but the missing page is restored")
	await walk_platform(room, 563)
	expect(focused(player, &"pickup_census_page"), "the recovered clue can be approached normally")
	await interact()
	expect(Inventory.count(&"ledger_page") == 1 and Journal.has_evidence(&"e_census_page") and Journal.case_stage(&"case_rosalind") == &"page", "the original evidence is acquired once and advances Rosalind's case")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"phantom_platform"), "the collected state survives save and load")
	await finish_dialogue()
	room = SceneFlow.current_location
	page = pickup(room)
	expect((page == null or not page.enabled) and Inventory.count(&"ledger_page") == 1, "the page cannot be collected a second time")
	# Old saves may already have handed off the item and therefore have evidence
	# but no new pickup flag. They must not receive another copy.
	GameState.clear_flag(&"pickup.census_page")
	Inventory.remove(&"ledger_page", 1)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"phantom_platform"), "the old collected-without-flag save loads")
	await finish_dialogue()
	room = SceneFlow.current_location
	page = pickup(room)
	expect(Journal.has_evidence(&"e_census_page") and (page == null or not page.enabled), "an old collection recorded in the journal does not respawn")
	print("PLATFORM PAGE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
