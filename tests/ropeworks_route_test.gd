extends Node
## Physical factory floor route using the real repair and report interactions.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ROPE ROUTE OK: " if ok else "ROPE ROUTE FAIL: ") + label)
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


func walk_local(loc: Location, axis: int, target: float) -> void:
	var base: Vector2 = loc.global_position - loc.player.global_position + loc.player.position
	await walk_axis(loc.player, axis, base[axis] + target)



func finish() -> void:
	print("ROPE ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func choose_post() -> bool:
	for i in 12:
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == "RW_POST_REPORT":
				DialogueService.choose(j)
				return true
		if not DialogueService.is_active:
			return false
		DialogueService.advance()
		await get_tree().process_frame
	return false


func exercise() -> void:
	SaveService.save_dir = "user://rope-route-%s" % Time.get_ticks_usec()
	var root := ROOT.instantiate()
	add_child(root)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Ropeworks fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game")
		finish()
		return
	await finish_dialogue()
	WorldClock.wait_until_hour(10)
	Journal.start_case(&"case_night_shift")
	Journal.set_case_stage(&"case_night_shift", &"rope")
	Livelihood.take(&"ropewalk_rope")
	SceneFlow.travel(&"ropeworks", &"from_office")
	if not await entered(&"ropeworks"):
		expect(false, "start at Ropeworks")
		finish()
		return
	var yard := SceneFlow.current_location as Location
	var marker := yard.get_node_or_null("Entities/ShedEntry") as WorldProp
	var doorway := yard.get_node("Entities/Shed2Door") as DoorInteractable
	expect(marker != null and marker.position.x == doorway.position.x and marker.collision_size == Vector2.ZERO,
		"the visible steel entrance lines up with the live door")
	var plaque := yard.get_node("Entities/Plaque") as WorldProp
	expect(not plaque.visible, "the memorial plate is not visible before reporting")
	await walk_local(yard, 1, 274)
	await walk_local(yard, 0, 312)
	await walk_local(yard, 1, 229)
	expect(await focus(yard.player, &"door_rw_shed"), "walks from the office apron to the actual shed door")
	await use_key()
	if not await entered(&"ropewalk_shed"):
		expect(false, "ropewalk opens through the door")
		finish()
		return
	var shed := SceneFlow.current_location as Location
	var pl := shed.player
	var line := shed.get_node_or_null("FloorDecor/WorkingHempLine") as WorldProp
	expect(line != null and line.collision_size == Vector2.ZERO and line.placeholder_size.x >= 600,
		"one continuous rope is visible without blocking the walkway")
	await walk_local(shed, 1, 121)
	expect(await focus(pl, &"inspect_rw_rope"), "the standing line is readable on foot")
	await use_key()
	await finish_dialogue()
	await walk_local(shed, 0, 560)
	await walk_local(shed, 1, 115)
	expect(await focus(pl, &"repair_ropewalk"), "the old repair spot stays reachable beside the line")
	await use_key()
	var repair := root.get_node("Repair") as RepairMinigame
	expect(repair.visible and repair.job_id == &"ropewalk_rope", "interaction opens the existing repair gauge")
	for i in 900:
		if not repair.visible:
			break
		if absf(repair._needle - repair._zone_center) < 0.036:
			var tap := InputEventAction.new()
			tap.action = &"interact"
			tap.pressed = true
			Input.parse_input_event(tap)
			var release := InputEventAction.new()
			release.action = &"interact"
			Input.parse_input_event(release)
		await get_tree().process_frame
	if repair.visible:
		var cancel := InputEventAction.new()
		cancel.action = &"pause"
		cancel.pressed = true
		Input.parse_input_event(cancel)
		await get_tree().process_frame
	expect(GameState.has_flag(&"ropeworks.rope_done") and Journal.case_stage(&"case_night_shift") == &"report",
		"timing the existing gauge advances the job to the report")
	await walk_local(shed, 1, 120)
	await walk_local(shed, 0, 328)
	await walk_local(shed, 1, 134)
	expect(await focus(pl, &"door_shed_exit"), "uncluttered aisle leads back to the shed exit")
	await use_key()
	if not await entered(&"ropeworks"):
		expect(false, "can leave the shed")
		finish()
		return
	yard = SceneFlow.current_location as Location
	expect(GameState.current_spawn_id == &"from_shed", "exits onto the connected shed forecourt")
	await walk_local(yard, 1, 274)
	await walk_local(yard, 0, 830)
	await walk_local(yard, 1, 235)
	expect(await focus(yard.player, &"door_rw_office"), "returns along the apron to the office without crossing traffic")
	await use_key()
	if not await entered(&"ropeworks_office"):
		expect(false, "can enter the office")
		finish()
		return
	var office := SceneFlow.current_location as Location
	pl = office.player
	await walk_local(office, 0, 183)
	await walk_local(office, 1, 84)
	expect(await focus(pl, &"inspect_rw_clock"), "the original clock-in text is now next to the visible card rack")
	await use_key()
	await finish_dialogue()
	await walk_local(office, 1, 127)
	await walk_local(office, 0, 52)
	await walk_local(office, 1, 85)
	expect(await focus(pl, &"inspect_rw_cabinet"), "the report cabinet is reachable across the room")
	await use_key()
	expect(await choose_post(), "the original posting choice is offered by the real cabinet")
	await finish_dialogue()
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"ropeworks_office"),
		"saves and resumes in the office after the decision")
	office = SceneFlow.current_location as Location
	pl = office.player
	await walk_local(office, 1, 124)
	await walk_local(office, 0, 104)
	await walk_local(office, 1, 134)
	await use_key()
	if not await entered(&"ropeworks"):
		expect(false, "office exit opens after a reload")
		finish()
		return
	yard = SceneFlow.current_location as Location
	plaque = yard.get_node("Entities/Plaque") as WorldProp
	expect(GameState.current_spawn_id == &"from_office" and plaque.visible and
		Journal.case_status(&"case_night_shift") == Journal.STATUS_DONE,
		"returns to the same office door and the earned memorial plaque stays visible")
	finish()
