extends Node
## A normal doorway, walking/focus, three uses of a station and both save formats.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("GYM OK: " if ok else "GYM FAIL: ") + label)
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


func exercise() -> void:
	SaveService.save_dir = "user://gym-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Gym fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"market_street", &"gym_front")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	var gym_door := SceneFlow.current_location.get_node("Entities/GymDoor") as DoorInteractable
	expect(is_instance_valid(gym_door) and gym_door.enabled, "street gym door accessible while open")
	gym_door.interact(SceneFlow.open_world.player)
	if not await entered(&"gym"):
		get_tree().quit(1)
		return
	var gym := SceneFlow.current_location as Location
	var pl := gym.player
	expect(SceneFlow.open_world == null and gym.ground.get_used_rect().size == Vector2i(25, 16), "gym has compact 25×16 layout")
	expect((gym._npcs[&"sol_okafor"] as Npc).anchor_id == &"coach", "Sol is at the desk in the morning")
	var runner := gym._npcs.get(&"gym_runner") as Npc
	var second_treadmill := gym.get_node("Entities/SecondTreadmillLook") as InspectInteractable
	var second_bag := gym.get_node("Entities/SecondBagLook") as InspectInteractable
	expect(is_instance_valid(runner) and runner._sprite.animation == &"run" and not second_treadmill.enabled,
		"morning runner uses the right treadmill; player has a free treadmill")
	if is_instance_valid(runner):
		var run_at := runner.position
		expect(runner._sprite.z_index > (gym.get_node("Entities/NpcTreadmill") as WorldProp)._sprite.z_index,
			"runner is visible above the treadmill housing")
		var motions: Array[int] = []
		runner._sprite.animation_frame_changed.connect(func(anim: StringName, frame: int) -> void:
			if anim == &"run": motions.append(frame))
		for i in 20:
			await get_tree().process_frame
		expect(runner.position == run_at and motions.size() >= 3, "the gait advances without drifting off the belt")
		runner._talk.interact(pl)
		expect(DialogueService.current_id == &"gym_runner" and runner._sprite.animation == &"idle", "runner stops to talk")
		DialogueService.end()
		expect(runner._sprite.animation == &"run", "runner resumes after the conversation")
	for node in ["WindowWide_52_55", "Window_111_55"]:
		var window := gym.get_node("FloorDecor/" + node) as WorldProp
		var frame := window.prop_texture()
		if frame != null:
			var right := AssetLibrary.load_texture(window.texture_path.get_base_dir().path_join(
				WorldProp.WINDOW_ENDS[window.texture_path.get_file()]))
			if right != null:
				var rendered := frame.get_image().get_region(Rect2i(16, 0, 16, 48))
				var source := right.get_image()
				source.convert(Image.FORMAT_RGBA8)
				expect(rendered.get_data() == source.get_data(), node + " has its right curtain")
	var palette := TilePainter.load_palette("gym")
	expect(palette["f"] == palette["l"] and palette["f"] == palette["m"], "continuous wood through foyer and studio")
	expect(palette["r"] == palette["e"] and palette["b"] == palette["d"], "each training mat has one material")
	expect(palette["r"] != palette["f"] and palette["b"] != palette["r"], "distinct rubber and boxing pads")
	var layer := gym.ground.get_node_or_null("FloorInlay") as TilePainter.FloorInlay
	if is_instance_valid(layer):
		var film := layer.texture.get_image()
		expect(film.get_pixel(128, 99).a == 0 and film.get_pixel(127, 99).a > 0, "mat piping stops on the pad side of the aisle")
		expect(film.get_pixel(288, 99).a == 0, "no seam between b and d boxing cells")
	else:
		expect(false, "indoor edging missing")
	await walk_axis(pl, 0, 315)
	await walk_axis(pl, 1, 233)
	expect(await focus(pl, &"inspect_gym_stretch"), "stretching area can be reached from the foyer")
	await walk_axis(pl, 0, 200)
	await walk_axis(pl, 1, 149)
	await walk_axis(pl, 0, 48)
	await walk_axis(pl, 1, 121)
	expect(await focus(pl, &"inspect_gym_treadmill"), "walk from entrance to treadmill with normal input and focus")
	await use_key()
	expect(DialogueService.current_id == &"gym_cardio", "interact opens the actual run choice")
	var m := WorldClock.minute_of_day
	var xp := Progression.xp
	DialogueService.choose(1)
	expect(WorldClock.minute_of_day == m and Progression.xp == xp and not GameState.has_flag(&"gym.trained_day"), "cancel doesn't spend time, XP or daily slot")
	await use_key()
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day == m + 30 and Progression.xp == xp + 10, "run spends 30 minutes and grants 10 XP")

	await walk_axis(pl, 1, 149)
	await walk_axis(pl, 0, 293)
	await walk_axis(pl, 1, 134)
	expect(await focus(pl, &"inspect_gym_bag"), "boxing bay is connected and the bag has normal focus")
	await use_key()
	expect(DialogueService.current_id == &"gym_bag", "boxer's choice is available")
	m = WorldClock.minute_of_day
	xp = Progression.xp
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day == m and Progression.xp == xp, "boxing cannot bypass the shared daily cap")
	WorldClock.advance_minutes(1440 + 13 * 60 - WorldClock.minute_of_day)
	expect((gym._npcs[&"sol_okafor"] as Npc).anchor_id == &"coach_strength", "Sol moves to weights in the afternoon")
	var boxer := gym._npcs.get(&"gym_boxer") as Npc
	var heavy_bag := gym.get_node("Entities/NpcHeavyBag") as WorldProp
	var swung := false
	if is_instance_valid(boxer):
		var boxing_at := boxer.position
		for i in 48:
			await get_tree().process_frame
			swung = swung or absf(heavy_bag._sprite.rotation) > 0.01
		expect(boxer.position == boxing_at and swung and not second_bag.enabled,
			"boxer stays in stance, connects and swings the occupied bag")
	else:
		expect(false, "boxer is scheduled in the afternoon")
	if DialogueService.is_active:
		DialogueService.end()
	await use_key()
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day in [13 * 60 + 45, 13 * 60 + 46] and Progression.xp == xp + 18, "next day boxing consumes 45 minutes and grants 18 XP")
	WorldClock.advance_minutes(1440 + 21 * 60 + 40 - WorldClock.minute_of_day)
	expect((gym._npcs[&"sol_okafor"] as Npc).anchor_id == &"coach_ring", "Sol moves to boxing in the evening")
	await use_key()
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day == 21 * 60 + 40 and int(GameState.get_flag(&"gym.trained_day")) != WorldClock.day, "no repeat or rollover exploit near closing")
	(gym.get_node("Entities/NoticeLook") as InspectInteractable).interact(pl)
	expect(DialogueService.current_id == &"gym_notice" and GameState.has_flag(&"gym.saw_notice"), "notice opens local story lead")
	DialogueService.end()
	pl.place(Vector2(293, 134), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"gym"), "save and restore new gym")
	gym = SceneFlow.current_location as Location
	pl = gym.player
	expect(pl.position.is_equal_approx(Vector2(293, 134)) and pl.facing == Vector2.LEFT, "new save retains local pose")
	GameState.set_flag(&"layout_version.gym", 2)
	pl.place(Vector2(40, 74), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"gym"), "load earlier floor plan")
	gym = SceneFlow.current_location as Location
	pl = gym.player
	expect(pl.position.is_equal_approx(Vector2(200, 225)) and GameState.has_flag(&"gym.saw_notice"), "old save safely reaches entrance without losing story flags")
	WorldClock.advance_minutes(30)
	expect(gym._npcs.is_empty(), "staff and athletes leave after closing")
	await walk_axis(pl, 1, 233)
	expect(await focus(pl, &"door_gym_exit"), "exit focus remains accessible after closing")
	await use_key()
	expect(await entered(&"market_street") and GameState.current_spawn_id == &"gym_front", "exit returns to the gym facade")
	print("GYM: %d failed" % failed)
	get_tree().quit(int(failed > 0))
