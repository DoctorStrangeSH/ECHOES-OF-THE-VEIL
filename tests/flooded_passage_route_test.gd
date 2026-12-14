extends Node
## A continuous walk using the live player sensor and the bound interact action.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PASSAGE OK: " if ok else "PASSAGE FAIL: ") + label)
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
	for i in 8:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
		await get_tree().process_frame
	DialogueService.end()


func walk(player: Player, action: StringName, axis: int, limit: float, sign_dir: int) -> void:
	Input.action_press(action)
	for i in 650:
		if (player.global_position[axis] - limit) * sign_dir >= 0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 5:
		await get_tree().physics_frame


func focus(player: Player, id: StringName) -> bool:
	for i in 18:
		await get_tree().physics_frame
		if player._focused != null and player._focused.interaction_id == id:
			return true
	return false


func interact() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func fixture_stop_combat(loc: Location) -> void:
	# Navigation regression, not a balance test: let the real player walk without
	# new damage/knockback, and do not award any encounter flag here.
	var foes := ["Hollow1", "Hollow2", "Wailer1", "Wailer2", "Clinger1", "Archivist"]
	for name in foes:
		var enemy := loc.get_node_or_null("Entities/" + name) as Node2D
		if enemy != null:
			enemy.process_mode = Node.PROCESS_MODE_DISABLED


func exercise() -> void:
	SaveService.save_dir = "user://passage-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Underpass fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"act.act3")
	Journal.start_case(&"case_kindness")
	Journal.set_case_stage(&"case_kindness", &"quay")
	Journal.set_case_stage(&"case_kindness", &"underpass")
	SceneFlow.travel(&"north_quay", &"underpass_front")
	if not await entered(&"north_quay"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var quai := SceneFlow.current_location as Location
	(quai.get_node("Entities/UnderpassDoor") as DoorInteractable).interact(quai.player)
	if not await entered(&"flooded_underpass"):
		expect(false, "North Quay door enters the passage")
		get_tree().quit(1)
		return
	var loc := SceneFlow.current_location as Location
	fixture_stop_combat(loc)
	await finish_dialogue()
	var player := loc.player as Player
	var origin := loc.global_position
	var rows := (loc.get_node("Ground") as TilePainter).layout.split("\n")
	var bridges := rows[7].substr(3, 26)
	expect(bridges.replace("i", "p") == "p".repeat(26) and rows[7].substr(8, 2) == "ii"
		and rows[7].substr(19, 2) == "ii" and rows[8][8] == "w" and rows[6][19] == "w",
		"two iron bridges cross the intact channels along the dry stone band")
	var exit_door := loc.get_node("Entities/WayBack") as DoorInteractable
	var archive := loc.get_node("Entities/ToArchive") as DoorInteractable
	expect(exit_door.prompt_key == "PROMPT_UNDERPASS_TO_QUAY", "return sign names North Quay, not the plaza")
	expect(archive.required_flag == &"underpass.cleared" and not GameState.has_flag(archive.required_flag), "archive initially gated")
	await walk(player, &"move_up", 1, origin.y + 121, -1)
	await walk(player, &"move_right", 0, origin.x + 450, 1)
	expect(player.global_position.x >= origin.x + 450, "real collision movement across both channels")
	expect(await focus(player, &"door_underpass_archive") and archive.prompt_key == "PROMPT_UNDERPASS_ARCHIVE_ENTRANCE", "closed archive has an accurate prompt")
	await interact()
	expect(DialogueService.is_active, "interacting with the locked door explains why it is closed")
	await finish_dialogue()
	expect(GameState.current_scene_id == &"flooded_underpass", "inspect never bypasses the story gate")
	GameState.set_flag(&"underpass.cleared")
	expect(await focus(player, &"door_underpass_archive"), "focus remains on the same door after the clear")
	await interact()
	if not await entered(&"underpass_archive"):
		expect(false, "archive door travel")
		get_tree().quit(1)
		return
	loc = SceneFlow.current_location
	fixture_stop_combat(loc)
	await finish_dialogue()
	player = loc.player
	# The Archivist's existing turnstile may block a retreat once the fight begins.
	# Snapshot represents a defeated boss, without granting a resonator or altering the gate.
	GameState.set_flag(&"boss.archivist.defeated")
	player._face(Vector2.LEFT)
	expect((loc.get_node("Entities/WayBack") as DoorInteractable).prompt_key == "PROMPT_ARCHIVE_TO_UNDERPASS", "archive exit sign names the flooded passage")
	expect(await focus(player, &"door_archive_hall"), "archive exit focus after fight")
	await interact()
	if not await entered(&"flooded_underpass"):
		expect(false, "archive exit returns to indicated passage")
		get_tree().quit(1)
		return
	loc = SceneFlow.current_location
	fixture_stop_combat(loc)
	player = loc.player
	origin = loc.global_position
	await walk(player, &"move_down", 1, origin.y + 118, 1)
	await walk(player, &"move_left", 0, origin.x + 66, -1)
	await walk(player, &"move_down", 1, origin.y + 194, 1)
	expect(await focus(player, &"door_underpass_exit"), "return through dry lane to the quay stair")
	await interact()
	expect(await entered(&"north_quay"), "same doors return you to North Quay")
	print("PASSAGE failures: %d" % failed)
	get_tree().quit(int(failed > 0))
