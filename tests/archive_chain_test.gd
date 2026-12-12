extends Node
## One continuous physical traversal from the street down to the Anchor and back.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ARCHIVE CHAIN OK: " if ok else "ARCHIVE CHAIN FAIL: ") + label)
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


func door_focus(player: Player, id: StringName, prompt: String) -> void:
	expect(focused(player, id), "approach focuses %s" % id)
	expect(focused(player, id) and player._focused.prompt_key == prompt, "destination is named at %s" % id)


func exercise() -> void:
	SaveService.save_dir = "user://archive-chain-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Archive chain fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	# Only set up the route's initial street checkpoint. Every later transition
	# uses normal movement and the game's own interact action.
	SceneFlow.travel(&"greyford_block", &"archive_front")
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"keepers.entered")
	GameState.set_flag(&"anchor.entered")
	var room := SceneFlow.current_location as Location
	var player := SceneFlow.open_world.player
	await walk_local(player, room, &"move_up", 1, 257, -1)
	door_focus(player, &"door_archive_street", "PROMPT_ARCHIVE_FROM_STREET")
	await interact()
	expect(not SceneFlow.is_transitioning and GameState.current_scene_id == &"greyford_block" and DialogueService.is_active, "without the key the named door remains locked")
	await finish_dialogue()
	GameState.set_flag(&"archive.key")
	await interact()
	if not await entered(&"municipal_archive"):
		expect(false, "the key opens the municipal archive")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location
	player = room.player
	await finish_dialogue()
	await walk_local(player, room, &"move_left", 0, 51, -1)
	expect(not (room.get_node("Entities/KeepersStairs") as DoorInteractable).enabled and not focused(player, &"door_archive_keepers"), "the lower stair stays concealed before Act III")
	GameState.set_flag(&"act.act3")
	for i in 8:
		await get_tree().physics_frame
	door_focus(player, &"door_archive_keepers", "PROMPT_ARCHIVE_TO_KEEPERS")
	await interact()
	if not await entered(&"keepers_rooms"):
		expect(false, "the stair goes to the Keepers' rooms")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location
	player = room.player
	await finish_dialogue()
	await walk_local(player, room, &"move_right", 0, 333, 1)
	await walk_local(player, room, &"move_up", 1, 145, -1)
	expect(not focused(player, &"door_keepers_anchor"), "the last descent remains concealed before Act V")
	GameState.set_flag(&"act.act5")
	for i in 8:
		await get_tree().physics_frame
	door_focus(player, &"door_keepers_anchor", "PROMPT_ANCHOR")
	await interact()
	if not await entered(&"the_anchor"):
		expect(false, "the last descent goes to the Anchor")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location
	player = room.player
	await finish_dialogue()
	await walk_local(player, room, &"move_down", 1, 233, 1)
	door_focus(player, &"door_anchor_exit", "PROMPT_ANCHOR_TO_KEEPERS")
	await interact()
	if not await entered(&"keepers_rooms"):
		expect(false, "the exit returns to the Keepers' rooms")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location
	player = room.player
	expect(GameState.current_spawn_id == &"anchor_return", "the room return is beside the last descent")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"keepers_rooms"), "the route can resume from a mid-return save")
	room = SceneFlow.current_location
	player = room.player
	await finish_dialogue()
	await walk_local(player, room, &"move_down", 1, 168, 1)
	await walk_local(player, room, &"move_left", 0, 195, -1)
	await walk_local(player, room, &"move_down", 1, 175, 1)
	door_focus(player, &"door_keepers_up", "PROMPT_KEEPERS_TO_ARCHIVE")
	await interact()
	if not await entered(&"municipal_archive"):
		expect(false, "the upstairs door returns to the archive")
		get_tree().quit(1)
		return
	room = SceneFlow.current_location
	player = room.player
	expect(GameState.current_spawn_id == &"keepers_return", "the archive return is at the lower stairs")
	await walk_local(player, room, &"move_right", 0, 133, 1)
	await walk_local(player, room, &"move_down", 1, 202, 1)
	door_focus(player, &"door_archive_exit", "PROMPT_ARCHIVE_TO_QUARTER")
	await interact()
	expect(await entered(&"greyford_block") and GameState.current_spawn_id == &"archive_front", "the same front door returns to the Old Quarter pavement")
	expect(SceneFlow.open_world != null and GameState.has_flag(&"archive.key") and GameState.has_flag(&"act.act5"), "street streaming and the checkpoint progress survive the full round trip")
	print("ARCHIVE CHAIN: %d failed" % failed)
	get_tree().quit(int(failed > 0))
