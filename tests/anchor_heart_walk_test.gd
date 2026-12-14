extends Node
## Walk to the Heart, witness the real defeat event, then leave and return.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("HEART WALK OK: " if ok else "HEART WALK FAIL: ") + label)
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



# Optional native viewport evidence, disabled for headless and CI runs.
func capture(state: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-anchor=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--capture-anchor=").path_join(state + ".png")
			expect(get_viewport().get_texture().get_image().save_png(path) == OK, "saved " + state + " viewport")


func toward_heart(player: Player) -> void:
	await walk(player, &"move_left", 0, 181, -1)
	await walk(player, &"move_up", 1, 111, -1)
	await walk(player, &"move_right", 0, 205, 1)
	await walk(player, &"move_up", 1, 90, -1)


func exercise() -> void:
	SaveService.save_dir = "user://heart-walk-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Heart navigation fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"act.act5")
	GameState.set_flag(&"anchor.entered")
	GameState.set_flag(&"keepers.entered")
	Journal.start_case(&"case_anchor")
	Journal.set_case_stage(&"case_anchor", &"confront")
	SceneFlow.travel(&"the_anchor", &"entrance")
	if not await entered(&"the_anchor"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var loc := SceneFlow.current_location as Location
	var player := loc.player as Player
	var boss := loc.get_node("Entities/Director") as Director
	var frame := loc.get_node("Entities/Anchor") as WorldProp
	var heart := loc.get_node("Entities/Heart") as InspectInteractable
	var gate := loc.get_node("Entities/Gate") as WorldProp
	var light := threshold_light(frame)
	var engine_art := frame.prop_texture()
	expect(engine_art != null and engine_art.get_size() == Vector2(56, 42), "the authored Anchor sprite loads at its native size")
	# Suppress attacks to isolate navigation; the real Health.died signal still fires.
	boss.set_physics_process(false)
	var bed := loc.get_node("FloorDecor/AnchorBed") as WorldProp
	expect(bed.prop_texture() != null and bed.collision_size == Vector2.ZERO, "the native raster plinth is flat decoration, not a new obstacle")
	await capture("before-victory")
	await toward_heart(player)
	expect(player.position.y <= 90 and GameState.has_flag(&"boss.director.engaged") and gate.visible, "walking into the hall starts the encounter and raises the gate")
	expect(not heart.enabled and not focused(player, &"inspect_anchor_heart"), "the Heart cannot be used before victory")
	expect(frame.is_visible_in_tree() and light != null and not light.is_visible_in_tree(), "the device is already present, but not yet illuminated")
	await interact()
	expect(not DialogueService.is_active, "interacting at the Heart while the boss lives offers no ending")
	boss.health.take_damage(boss.health.max_health, player.global_position)
	for i in 40:
		await get_tree().physics_frame
	expect(GameState.has_flag(&"boss.director.defeated") and not gate.visible and gate.collision_layer == 0, "the defeat event removes the return gate and its collision")
	expect(focused(player, &"inspect_anchor_heart") and heart.prompt_key == "PROMPT_EXAMINE_ANCHOR_HEART", "victory activates the named prompt without moving")
	expect(light != null and light.is_visible_in_tree(), "victory lights the Heart")
	await capture("after-victory")
	await interact()
	expect(DialogueService.current_id == &"anchor_heart", "the interact action opens the original finale dialogue")
	for i in 10:
		if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
		await get_tree().process_frame
	var offered := DialogueService._visible_choices.map(func(choice: Dictionary) -> Variant: return choice.get("text"))
	expect("ENDING_OPEN_CHOICE" in offered and "ENDING_CUSTODIANS_CHOICE" in offered and not ("ENDING_ACCORD_CHOICE" in offered), "the base choices open, but the Accord still needs its prerequisites")
	DialogueService.end()
	await walk(player, &"move_down", 1, 233, 1)
	expect(focused(player, &"door_anchor_exit"), "after victory, the physical exit is reachable")
	await interact()
	if not await entered(&"keepers_rooms"):
		expect(false, "leave without committing to an ending")
		get_tree().quit(1)
		return
	expect(Journal.case_status(&"case_anchor") == Journal.STATUS_ACTIVE, "the ending stays undecided after leaving")
	loc = SceneFlow.current_location
	player = loc.player
	await walk(player, &"move_up", 1, 145, -1)
	await interact()
	if not await entered(&"the_anchor"):
		expect(false, "use the stairs to return")
		get_tree().quit(1)
		return
	await finish_dialogue()
	loc = SceneFlow.current_location
	expect(loc.get_node_or_null("Entities/Director") == null and (loc.get_node("Entities/Heart") as InspectInteractable).enabled, "reentering preserves the victory and the available choice")
	await toward_heart(loc.player)
	await interact()
	expect(DialogueService.current_id == &"anchor_heart", "the finale can be opened again by walking to the Heart")
	print("HEART WALK: %d failed" % failed)
	get_tree().quit(int(failed > 0))
