extends Node
## Verify the visible mail clue and route through Cavenmouth post.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("POST OK: " if ok else "POST FAIL: ") + label)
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


func exercise() -> void:
	SaveService.save_dir = "user://post-route-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Post route fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	WorldClock.wait_until_hour(10)
	SceneFlow.travel(&"cavenmouth", &"post_front")
	if not await entered(&"cavenmouth"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var street := SceneFlow.current_location as Location
	var pl := street.player
	for i in 240:
		await get_tree().process_frame
	await walk_axis(pl, 1, street.global_position.y + 269)
	expect(await focus(pl, &"door_cavenmouth_post"), "the actual post office door can be used from the street")
	await use_key()
	if not await entered(&"cavenmouth_post"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	pl = room.player
	var sacks := room.get_node_or_null("Entities/ReturnedMailSacks") as WorldProp
	var parcels := room.get_node_or_null("Entities/OutgoingParcels") as WorldProp
	expect(sacks != null and sacks.texture_path.contains("Sack_Jute") and parcels != null
		and parcels.texture_path.contains("Multiple_Packages"), "returned sacks and outgoing parcels use distinct named sprites")
	var target := room.get_node("Entities/SackLook") as InspectInteractable
	expect(target.prompt_key == "PROMPT_CAV_SACKS" and sacks != null and absf(sacks.position.x - target.position.x) <= 1.0,
		"the named inspection is attached to visible sacks")
	await walk_axis(pl, 0, 208)
	await walk_axis(pl, 1, 135)
	expect(await focus(pl, &"inspect_cav_sacks"), "ordinary walking reaches the mail after entering")
	await use_key()
	expect(DialogueService.current_id == &"cav_sacks" and DialogueService._node.get("text") == "SACKS_PLAIN", "the original clue opens")
	await finish_dialogue()
	expect(Journal.case_status(&"case_dead_letters") == Journal.STATUS_NONE, "looking at the sacks does not start the delivery quest")
	await walk_axis(pl, 1, 141)
	await walk_axis(pl, 0, 120)
	await walk_axis(pl, 1, 149)
	expect(await focus(pl, &"door_cav_post_exit"), "parcels do not block the way back")
	await use_key()
	expect(await entered(&"cavenmouth") and GameState.current_spawn_id == &"post_front", "the door returns to the same facade")
	print("POST: %d failed" % failed)
	get_tree().quit(int(failed > 0))
