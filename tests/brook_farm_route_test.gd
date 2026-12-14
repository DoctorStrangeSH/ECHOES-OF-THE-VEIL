extends Node
## Physical walk from the Brook Farm bus into the farmhouse and home again.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("BROOK ROUTE OK: " if ok else "BROOK ROUTE FAIL: ") + label)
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
	print("BROOK ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func exercise() -> void:
	SaveService.save_dir = "user://brook-route-%s" % Time.get_ticks_usec()
	var root := ROOT.instantiate()
	add_child(root)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Brook Farm route fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game")
		finish()
		return
	await finish_dialogue()
	WorldClock.wait_until_hour(10)
	Journal.start_case(&"case_brook_farm")
	Journal.set_case_stage(&"case_brook_farm", &"pump")
	GameState.set_flag(&"farm.route_known")
	Livelihood.take(&"farm_pump")
	var cash := Inventory.money
	expect(CityMap.ride("brookside"), "starts the existing bus trip")
	if not await entered(&"brook_farm"):
		expect(false, "bus arrives in Brook Farm")
		finish()
		return
	var farm := SceneFlow.current_location as Location
	expect(Inventory.money == cash - CityMap.fare_to("brookside") and GameState.current_spawn_id == &"bus_stop",
		"arrives at the bus stop and pays the original fare")
	await walk_local(farm, 0, 398)
	await walk_local(farm, 1, 238)
	await walk_local(farm, 0, 320)
	await walk_local(farm, 1, 222)
	expect(await focus(farm.player, &"repair_farm_well"), "bus approach and west branch reach the well on foot")
	await use_key()
	var repair := root.get_node("Repair") as RepairMinigame
	expect(repair.visible and repair.job_id == &"farm_pump", "interaction opens the existing repair gauge")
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
	expect(GameState.has_flag(&"farm.well_fixed") and Journal.case_stage(&"case_brook_farm") == &"dusk",
		"actual well repair unlocks the dusk step")
	var mended := farm.get_node("Entities/WellMended") as WorldProp
	var broken := farm.get_node("Entities/WellBroken") as WorldProp
	expect(mended.visible and not broken.visible, "mended well replaces broken well on screen")
	await walk_local(farm, 1, 236)
	await walk_local(farm, 0, 412)
	await walk_local(farm, 1, 174)
	expect(await focus(farm.player, &"door_brook_farmhouse"), "stone threshold leads to the real house door")
	await use_key()
	if not await entered(&"brook_farmhouse"):
		expect(false, "can enter house through real door")
		finish()
		return
	var house := SceneFlow.current_location as Location
	await walk_local(house, 0, 42)
	expect(not await focus(house.player, &"rest_farm_bed"), "ownership still gates the bed")
	# Skip the property-sale dialogue only for this fixture.
	GameState.set_flag(&"farm.owned")
	expect(await focus(house.player, &"rest_farm_bed"), "can use owned bed without walking through furnishings")
	await use_key()
	expect(DialogueService.is_active, "rest menu opens from the bed")
	await finish_dialogue()
	if DialogueService.is_active:
		DialogueService.choose(0)
		await finish_dialogue()
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"brook_farmhouse"),
		"can save and resume in the house")
	house = SceneFlow.current_location as Location
	expect(Farm.owned() and GameState.has_flag(&"farm.well_fixed"), "well and property state survives reload")
	await walk_local(house, 1, 143)
	await walk_local(house, 0, 120)
	await walk_local(house, 1, 150)
	expect(await focus(house.player, &"door_farmhouse_exit"), "open route returns to the house door")
	await use_key()
	if not await entered(&"brook_farm"):
		expect(false, "can exit house")
		finish()
		return
	farm = SceneFlow.current_location as Location
	expect(GameState.current_spawn_id == &"farmhouse_front", "returns to same porch")
	# Both districts are in the same exterior. The legacy portal is disabled;
	# take the actual southern road, not the old stand-alone room door.
	await walk_local(farm, 0, 396)
	await walk_local(farm, 1, 508)
	await walk_local(farm, 0, 792)
	var before := SceneFlow.open_world
	await walk_local(farm, 0, 842)
	expect(await entered(&"millwood") and SceneFlow.open_world == before,
		"the signed road enters Millwood without a portal")
	finish()
