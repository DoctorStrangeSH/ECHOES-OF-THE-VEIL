extends Node
## Exercise the harbour on foot, between the stalls and the water.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("HARBOUR OK: " if ok else "HARBOUR FAIL: ") + label)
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
	for i in 480:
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


func exercise() -> void:
	SaveService.save_dir = "user://harbour-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Harbour fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	WorldClock.wait_until_hour(10)
	SceneFlow.travel(&"greyford_harbour", &"office_front")
	if not await entered(&"greyford_harbour"):
		get_tree().quit(1)
		return
	var loc := SceneFlow.current_location as Location
	var pl := SceneFlow.open_world.player
	var rows := (loc.get_node("Ground") as TilePainter).layout.split("\n")
	for path in ["SpawnPoints/OfficeFront", "NpcAnchors/A_office", "Entities/OfficeDoor", "Entities/Fishmonger"]:
		var p := (loc.get_node(path) as Node2D).position
		expect(rows[int(p.y / 16)][int(p.x / 16)] == "s", path + " is on pavement, not the road")
	for path in ["Boat1", "Boat2", "Boat3", "Ferry"]:
		var boat := loc.get_node("FloorDecor/" + path) as WorldProp
		var left := int(boat.position.x) - boat.placeholder_size.x / 2
		var afloat := true
		for x in range(left, left + boat.placeholder_size.x):
			afloat = afloat and rows[int((boat.position.y - 1) / 16)][int(x / 16)] == "w"
		expect(afloat, path + " sits beside, not across, the pier")
	expect(await focus(pl, &"door_harbour_office"), "office steps still reach door")
	var origin: Vector2 = loc.global_position - pl.get_parent().global_position
	await walk_axis(pl, 1, origin.y + 296)
	await walk_axis(pl, 0, origin.x + 72)
	expect(await focus(pl, &"use_fishmonger"), "continuous pavement to fishmonger")
	await walk_axis(pl, 0, origin.x + 408)
	await walk_axis(pl, 1, origin.y + 250)
	expect(await focus(pl, &"read_ferry_board"), "can reach the closed ferry board")
	await walk_axis(pl, 0, origin.x + 336)
	await walk_axis(pl, 1, origin.y + 170)
	expect(loc.to_local(pl.global_position).y < 176, "ferry pier clear past the lifebuoy")
	await walk_axis(pl, 1, origin.y + 236)
	await walk_axis(pl, 0, origin.x + 112)
	await walk_axis(pl, 1, origin.y + 92)
	expect(await focus(pl, &"fish_harbour_pier"), "fishing reachable past both bollards")
	get_tree().quit(int(failed > 0))
