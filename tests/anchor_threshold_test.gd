extends Node
## Walk both directions across the Act V threshold using normal player actions.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ANCHOR WALK OK: " if ok else "ANCHOR WALK FAIL: ") + label)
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



func focused(player: Player, id: StringName) -> bool:
	return is_instance_valid(player._focused) and player._focused.interaction_id == id



func threshold_light(frame: Node) -> PointLight2D:
	for child in frame.get_children(true):
		if child is PointLight2D:
			return child as PointLight2D
	return null


func exercise() -> void:
	SaveService.save_dir = "user://anchor-threshold-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Anchor threshold fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"keepers.entered")
	GameState.set_flag(&"anchor.entered")
	SceneFlow.travel(&"keepers_rooms", &"stairs")
	if not await entered(&"keepers_rooms"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var loc := SceneFlow.current_location as Location
	var player := loc.player as Player
	var frame := loc.get_node("Entities/AnchorFrame") as WorldProp
	var door := loc.get_node("Entities/AnchorDescent") as DoorInteractable
	var light := threshold_light(frame)
	await walk(player, &"move_right", 0, 333, 1)
	await walk(player, &"move_up", 1, 145, -1)
	expect(player.position.y <= 145 and not door.enabled and not frame.visible, "the route is walkable but the threshold is hidden before Act V")
	expect(light != null and not light.is_visible_in_tree(), "no light gives away the closed threshold")
	expect(not focused(player, &"door_keepers_anchor"), "invisible door has no interaction focus")
	await interact()
	expect(not SceneFlow.is_transitioning and GameState.current_scene_id == &"keepers_rooms", "using the concealed spot does not travel")

	# This is an Act V checkpoint fixture, not a playthrough of Acts I–IV.
	GameState.set_flag(&"act.act5")
	for i in 10:
		await get_tree().physics_frame
	expect(door.enabled and frame.is_visible_in_tree() and light != null and light.is_visible_in_tree(), "only the unlocked frame lights its landing")
	expect(focused(player, &"door_keepers_anchor"), "opening the threshold makes it usable without walking away and back")
	GameState.clear_flag(&"act.act5")
	for i in 6:
		await get_tree().physics_frame
	expect(not door.enabled and not focused(player, &"door_keepers_anchor") and not frame.is_visible_in_tree(), "a hidden door loses focus while the player stands still")
	GameState.set_flag(&"act.act5")
	for i in 6:
		await get_tree().physics_frame
	await interact()
	if not await entered(&"the_anchor"):
		expect(false, "pressing interact enters the Anchor")
		get_tree().quit(1)
		return
	expect(GameState.current_spawn_id == &"entrance", "the entrance places the player on the landing")
	loc = SceneFlow.current_location
	player = loc.player
	await finish_dialogue()
	await walk(player, &"move_down", 1, 233, 1)
	var back := loc.get_node("Entities/WayBack") as DoorInteractable
	expect(focused(player, &"door_anchor_exit") and back.prompt_key == "PROMPT_ANCHOR_TO_KEEPERS", "the accessible return prompt names the Keepers' rooms")
	await interact()
	if not await entered(&"keepers_rooms"):
		expect(false, "the return stair leads to the Keepers' rooms")
		get_tree().quit(1)
		return
	expect(GameState.current_spawn_id == &"anchor_return", "the room reopens beside the threshold, not at the municipal stairs")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"keepers_rooms"), "the return landing can be saved and loaded")
	loc = SceneFlow.current_location
	expect((loc.get_node("Entities/AnchorDescent") as DoorInteractable).enabled and loc.player.position.distance_to(Vector2(336, 148)) < 2, "reload preserves the revealed door and the player's position")
	print("ANCHOR WALK: %d failed" % failed)
	get_tree().quit(int(failed > 0))
