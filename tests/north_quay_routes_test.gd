extends Node
## Exercise the north_quay on foot, from the west entrance to the steps.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("QUAY OK: " if ok else "QUAY FAIL: ") + label)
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
	SaveService.save_dir = "user://north_quay-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Quay fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	WorldClock.wait_until_hour(10)
	GameState.set_flag(&"act.act3")
	Journal.start_case(&"case_kindness")
	Journal.set_case_stage(&"case_kindness", &"quay")
	await get_tree().physics_frame
	var gate := SceneFlow.current_location.get_node("Entities/QuayPath") as DoorInteractable
	gate.interact(SceneFlow.open_world.player)
	if not await entered(&"north_quay"):
		expect(false, "entry from Greyford")
		get_tree().quit(1)
		return
	var loc := SceneFlow.current_location as Location
	var pl := SceneFlow.open_world.player
	var rows := (loc.get_node("Ground") as TilePainter).layout.split("\n")
	for path in ["Entities/MeridianAnnexLook", "NpcAnchors/A_annex", "SpawnPoints/UnderpassFront", "Entities/UnderpassDoor", "Entities/UnderpassLook", "Entities/UnderpassSteps"]:
		var p := (loc.get_node(path) as Node2D).position
		expect(rows[int(p.y / 16)][int(p.x / 16)] == "s", path + " on pavement")
	var origin: Vector2 = loc.global_position - pl.get_parent().global_position
	await walk_axis(pl, 0, origin.x + 176)
	pl._face(Vector2.UP)
	expect(await focus(pl, &"inspect_meridian_annex"), "annex visible along the entrance walk")
	await walk_axis(pl, 0, origin.x + 540)
	pl._face(Vector2.UP)
	expect(await focus(pl, &"inspect_underpass_closed"), "closed stairs reachable without crossing road")
	Journal.set_case_stage(&"case_kindness", &"underpass")
	await walk_axis(pl, 0, origin.x + 488)
	await walk_axis(pl, 0, origin.x + 540)
	pl._face(Vector2.UP)
	var open := await focus(pl, &"door_quay_underpass")
	expect(open, "quest unlocks the same steps")
	if open:
		pl._focused.interact(pl)
		expect(await entered(&"flooded_underpass"), "enter underpass")
	get_tree().quit(int(failed > 0))
