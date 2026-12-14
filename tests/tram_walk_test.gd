extends Node
## Read the tram clue and board through the actual stop in dry and rainy weather.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TRAM WALK OK: " if ok else "TRAM WALK FAIL: ") + label)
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


func exercise() -> void:
	SaveService.save_dir = "user://tram-walk-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Tram route fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	Journal.complete_case(&"case_door", &"reported")
	Journal.start_case(&"case_two_maps")
	GameState.set_flag(&"met.jonah_rook")
	DialogueService.start(&"jonah")
	await finish_dialogue()
	expect(Journal.case_status(&"case_rosalind") == Journal.STATUS_ACTIVE, "Jonah's real dialogue opens Rosalind's case")
	SceneFlow.travel(&"greyford_block", &"harbor_stop")
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	WorldClock.wait_until_hour(12)
	WorldClock._set_weather("clear")
	var room := SceneFlow.current_location as Location
	var player := SceneFlow.open_world.player
	var stop := room.get_node("Entities/GhostTramStopUse") as InspectInteractable
	# Let the Act I title clear before physical interaction.
	for i in 240:
		await get_tree().process_frame
	await walk_local(player, room, &"move_down", 1, 68, 1)
	expect(not stop.enabled and not focused(player, &"ghost_tram_stop"), "the stop is absent at dry noon")
	WorldClock.wait_until_hour(18)
	WorldClock._set_weather("clear")
	for i in 8:
		await get_tree().physics_frame
	expect(focused(player, &"ghost_tram_stop") and stop.prompt_key == "PROMPT_GHOST_TRAM_STOP", "a named stop can be used on a dry evening")
	expect(QuestGuide.when_ok(QuestGuide.target(&"case_rosalind")), "journal and real stop agree about a dry evening")
	expect(SaveService.save_game() == OK, "the route can be checkpointed before visiting the tram")
	await interact()
	expect(DialogueService.current_id == &"ghost_tram" and DialogueService._node.get("text") == "TRAM_STOP_DRY", "the dry first arrival does not narrate rainfall")
	expect(await choose("TRAM_STOP_WAIT") and not SceneFlow.is_transitioning, "the player can read the sign and wait instead of boarding")
	expect(Journal.has_evidence(&"e_tram_stop"), "reading the sign registers the original clue")
	for i in 8:
		await get_tree().physics_frame
	await interact()
	expect(DialogueService._node.get("text") == "TRAM_STOP_AGAIN" and await choose("TRAM_STOP_BOARD"), "a repeat interaction still allows boarding")
	if not await entered(&"phantom_platform"):
		expect(false, "boarding leads to the real platform")
		get_tree().quit(1)
		return
	await finish_dialogue()
	room = SceneFlow.current_location
	player = room.player
	await walk_local(player, room, &"move_down", 1, 262, 1)
	expect(focused(player, &"door_platform_exit"), "the return door is accessible by normal walking")
	await interact()
	expect(await entered(&"greyford_block") and GameState.current_spawn_id == &"harbor_stop", "return leads to the actual stop")
	expect(SaveService.load_game() and await entered(&"greyford_block"), "the checkpoint can be reopened before the first arrival")
	await finish_dialogue()
	room = SceneFlow.current_location
	player = SceneFlow.open_world.player
	WorldClock.wait_until_hour(12)
	WorldClock._set_weather("rain")
	for i in 8:
		await get_tree().physics_frame
	expect(QuestGuide.when_ok(QuestGuide.target(&"case_rosalind")) and focused(player, &"ghost_tram_stop"), "rain allows the same interaction even at noon")
	await interact()
	expect(DialogueService.current_id == &"ghost_tram" and DialogueService._node.get("text") == "TRAM_STOP_1", "the rainy first arrival keeps its original description")
	expect(await choose("TRAM_STOP_BOARD") and await entered(&"phantom_platform"), "boarding on the rainy route works too")
	print("TRAM WALK: %d failed" % failed)
	get_tree().quit(int(failed > 0))
