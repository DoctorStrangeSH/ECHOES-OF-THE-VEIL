extends Node
## Exercises the streaming boundary on foot; no travel calls between districts.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const WEST: Array[StringName] = [&"market_street", &"greyford_block", &"greyford_harbour"]
const EAST: Array[StringName] = [&"greyford_harbour", &"greyford_block", &"market_street"]
const AVENUE_Y := 122.5 * 16.0
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("AVENUE OK: " if ok else "AVENUE FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func walk(route: Array[StringName], input: StringName, facing: Vector2) -> void:
	var world := SceneFlow.open_world
	var start := OpenWorld.region_origin(route[0])
	var start_x := start.x + (72.0 if input == &"move_left" else 608.0)
	world.player.place(Vector2(start_x, AVENUE_Y), facing)
	for i in 25:
		await get_tree().physics_frame
	var seen: Array[StringName] = [GameState.current_scene_id]
	Input.action_press(input)
	for i in 1850:
		await get_tree().physics_frame
		if DialogueService.is_active:
			DialogueService.end() # Close automatic scene-introduction lines; never open a case.
		var now := GameState.current_scene_id
		if seen.back() != now:
			seen.append(now)
		if now == route.back():
			break
	Input.action_release(input)
	expect(seen == route, "%s without teleport, got %s" % [input, str(seen)])
	expect(SceneFlow.open_world == world and world.player.global_position.y == AVENUE_Y, "same player and road after crossing")


func exercise() -> void:
	SaveService.save_dir = "user://greyford-avenue-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Greyford avenue fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	SceneFlow.travel(&"market_street", &"from_old_quarter")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	WorldClock.wait_until_hour(12)
	await walk(WEST, &"move_left", Vector2.LEFT)
	if GameState.current_scene_id != &"greyford_harbour":
		get_tree().quit(1)
		return
	expect(SaveService.save_game() == OK, "save on harbour avenue")
	expect(SaveService.load_game() and await entered(&"greyford_harbour"), "continue on the harbour side of the boundary")
	WorldClock.wait_until_hour(21)
	await walk(EAST, &"move_right", Vector2.RIGHT)
	print("AVENUE failures: %d" % failed)
	get_tree().quit(int(failed > 0))
