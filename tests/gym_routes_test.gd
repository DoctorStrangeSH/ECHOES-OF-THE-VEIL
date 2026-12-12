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


const LAST_ROUND := &"case_last_round"


func choice_exists(key: String) -> bool:
	for c: Dictionary in DialogueService._visible_choices:
		if c.get("text") == key:
			return true
	return false


func choose_text(key: String) -> void:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == key:
			DialogueService.choose(i)
			return
	expect(false, "choice not present: " + key)


func coach(gym: Location) -> void:
	(gym._npcs[&"sol_okafor"] as Npc)._talk.interact(gym.player)
	DialogueService.advance()
	DialogueService.advance()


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
	expect(SceneFlow.open_world == null and gym.ground.get_used_rect().size == Vector2i(27, 19), "gym layout separates the training hall and two foyer rooms")
	expect((gym._npcs[&"sol_okafor"] as Npc).anchor_id == &"coach", "Sol is at the desk in the morning")
	coach(gym)
	choose_text("ROUND_ASK")
	DialogueService.advance()
	choose_text("ROUND_NOT_NOW")
	expect(Journal.case_status(LAST_ROUND) == Journal.STATUS_NONE, "declining Sol's invitation leaves the quest optional")
	choose_text("ROUND_ASK")
	DialogueService.advance()
	choose_text("ROUND_ACCEPT")
	DialogueService.end()
	expect(Journal.case_stage(LAST_ROUND) == &"practice", "Sol starts the new side case in the gym")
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
	var frames := DataFiles.read_json("res://data/tiles/window_frames.json") as Dictionary
	for node in ["CardioWindow", "LightWindow"]:
		var window := gym.get_node("FloorDecor/" + node) as WorldProp
		var frame := window.prop_texture()
		if frame != null:
			var right := AssetLibrary.load_texture(window.texture_path.get_base_dir().path_join(
				frames[window.texture_path.get_file()]))
			if right != null:
				var rendered := frame.get_image().get_region(Rect2i(16, 0, 16, 48))
				var source := right.get_image()
				source.convert(Image.FORMAT_RGBA8)
				expect(rendered.get_data() == source.get_data(), node + " has its right curtain")
	var lockers := gym.get_node_or_null("Entities/ChangingLockers") as WorldProp
	var changing_bench := gym.get_node_or_null("Entities/ChangingBench") as WorldProp
	var bag_mount := gym.get_node_or_null("FloorDecor/SharedBagMount") as WorldProp
	expect(lockers != null and changing_bench != null and changing_bench.position.x == lockers.position.x
		and changing_bench.position.y - lockers.position.y >= 28 and lockers.region == Rect2(),
		"changing alcove has a whole metal locker bank and room to sit on the facing bench")
	expect(bag_mount != null and bag_mount.region == Rect2() and bag_mount.collision_size == Vector2.ZERO,
		"both bags use one nonblocking wall mount")
	var palette := TilePainter.load_palette("gym")
	expect(palette["f"] != palette["l"] and palette["f"] != palette["m"] and palette["l"] != palette["m"], "changing room and stretch studio are visually distinct from the wood corridor")
	expect(palette["r"] != palette["e"] and palette["b"] != palette["e"], "cardio, weights and boxing have distinct surfaces")
	expect(palette["r"] != palette["f"] and palette["b"] != palette["r"], "distinct rubber and boxing pads")
	var layer := gym.ground.get_node_or_null("FloorInlay") as TilePainter.FloorInlay
	if is_instance_valid(layer):
		var film := layer.texture.get_image()
		expect(film.get_pixel(144, 99).a == 0 and film.get_pixel(143, 99).a > 0, "mat piping stops on the pad side of the aisle")
		expect(film.get_pixel(320, 99).a == 0, "no artificial seam across the boxing floor")
	else:
		expect(false, "indoor edging missing")
	await walk_axis(pl, 0, 114)
	await walk_axis(pl, 1, 247)
	expect(pl.position.x < 140 and pl.position.y < 257, "the changing alcove is reachable from the central entrance")
	await walk_axis(pl, 1, 270)
	await walk_axis(pl, 0, 216)
	await walk_axis(pl, 0, 340)
	await walk_axis(pl, 1, 277)
	expect(await focus(pl, &"inspect_gym_stretch"), "stretching area can be reached from the foyer")
	await walk_axis(pl, 0, 216)
	await walk_axis(pl, 1, 149)
	await walk_axis(pl, 0, 48)
	await walk_axis(pl, 1, 124)
	expect(await focus(pl, &"inspect_gym_treadmill"), "walk from entrance to treadmill with normal input and focus")
	await use_key()
	expect(DialogueService.current_id == &"gym_cardio", "interact opens the actual run choice")
	var m := WorldClock.minute_of_day
	var xp := Progression.xp
	DialogueService.choose(1)
	expect(WorldClock.minute_of_day == m and Progression.xp == xp and not GameState.has_flag(&"gym.trained_day"), "cancel doesn't spend time, XP or daily slot")
	await use_key()
	var run_start := WorldClock.minute_of_day
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day in [run_start + 30, run_start + 31] and Progression.xp == xp + 10, "run spends 30 minutes and grants 10 XP")

	expect(GameState.has_flag(&"gym.ran") and not GameState.has_flag(&"gym.boxed") and Journal.case_stage(LAST_ROUND) == &"practice", "only the completed cardio discipline counts")
	await walk_axis(pl, 1, 149)
	await walk_axis(pl, 0, 311)
	await walk_axis(pl, 1, 139)
	expect(await focus(pl, &"inspect_gym_bag"), "boxing bay is connected and the bag has normal focus")
	await use_key()
	expect(DialogueService.current_id == &"gym_bag", "boxer's choice is available")
	m = WorldClock.minute_of_day
	xp = Progression.xp
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day in [m, m + 1] and Progression.xp == xp and not GameState.has_flag(&"gym.boxed"), "boxing cannot bypass the shared daily cap or advance the quest")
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
	expect(GameState.has_flag(&"gym.boxed") and Journal.case_stage(LAST_ROUND) == &"return", "two disciplines on separate days unlock the return")
	var rel := GameState.get_relationship(&"sol_okafor")
	var speed := Inventory.stat("speed_mult")
	var dodge := Inventory.stat("dodge_cooldown_mult")
	expect(SaveService.save_game(2) == OK, "save before committing to a reward")
	for branch in ["runner", "boxer"]:
		if branch == "boxer":
			expect(SaveService.load_game(2) and await entered(&"gym"), "load the unresolved choice")
			gym = SceneFlow.current_location as Location
			pl = gym.player
			expect(Journal.case_stage(LAST_ROUND) == &"return" and not Inventory.has(&"last_round_laces"), "loading restores the unclaimed reward state")
		coach(gym)
		choose_text("ROUND_REPORT")
		choose_text("ROUND_RUN" if branch == "runner" else "ROUND_BOX")
		DialogueService.end()
		var item := &"last_round_laces" if branch == "runner" else &"last_round_wraps"
		var alternative := &"last_round_wraps" if branch == "runner" else &"last_round_laces"
		expect(String(Journal.cases[LAST_ROUND]["outcome"]) == branch and Inventory.has(item) and not Inventory.has(alternative), branch + " ends with one exclusive reward")
		expect(GameState.npc_remembers(&"sol_okafor", "last_round_" + branch) and GameState.get_relationship(&"sol_okafor") == rel + 2, branch + " records a personal memory and trust")
		Inventory.equip(item)
		if branch == "runner":
			expect(is_equal_approx(Inventory.stat("speed_mult"), speed * 1.06), "runner gear changes movement speed")
		else:
			expect(is_equal_approx(Inventory.stat("dodge_cooldown_mult"), dodge * 0.88), "boxing gear changes dodge recovery")
		coach(gym)
		expect(not choice_exists("ROUND_REPORT") and choice_exists("ROUND_AFTER"), branch + " cannot be claimed twice; Sol has a follow-up")
		DialogueService.end()
		(gym.get_node("Entities/NoticeLook") as InspectInteractable).interact(pl)
		expect(String(DialogueService._node.get("text")) == ("ROUND_BOARD_RUN" if branch == "runner" else "ROUND_BOARD_BOX"), branch + " changes the visible noticeboard text")
		DialogueService.end()
		var slot := 3
		expect(SaveService.save_game(slot) == OK and SaveService.load_game(slot) and await entered(&"gym"), branch + " outcome survives a save and reload")
		gym = SceneFlow.current_location as Location
		pl = gym.player
		expect(Inventory.count(item) == 1 and Inventory.equipped["trinket"] == item and GameState.get_relationship(&"sol_okafor") == rel + 2, branch + " restores gear and trust once")
	WorldClock.advance_minutes(1440 + 21 * 60 + 40 - WorldClock.minute_of_day)
	expect((gym._npcs[&"sol_okafor"] as Npc).anchor_id == &"coach_ring", "Sol moves to boxing in the evening")
	await use_key()
	DialogueService.choose(0)
	for i in 5:
		await get_tree().process_frame
	expect(WorldClock.minute_of_day == 21 * 60 + 40 and int(GameState.get_flag(&"gym.trained_day")) != WorldClock.day, "no repeat or rollover exploit near closing")
	(gym.get_node("Entities/NoticeLook") as InspectInteractable).interact(pl)
	expect(DialogueService.current_id == &"gym_notice" and GameState.has_flag(&"gym.saw_notice"), "notice remains inspectable after the case")
	DialogueService.end()
	pl.place(Vector2(311, 139), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"gym"), "save and restore new gym")
	gym = SceneFlow.current_location as Location
	pl = gym.player
	expect(pl.position.is_equal_approx(Vector2(311, 139)) and pl.facing == Vector2.LEFT, "new save retains local pose")
	GameState.set_flag(&"layout_version.gym", 3)
	pl.place(Vector2(40, 74), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"gym"), "load earlier floor plan")
	gym = SceneFlow.current_location as Location
	pl = gym.player
	expect(pl.position.is_equal_approx(Vector2(216, 270)) and GameState.has_flag(&"gym.saw_notice"), "old save safely reaches entrance without losing story flags")
	WorldClock.advance_minutes(30)
	expect(gym._npcs.is_empty(), "staff and athletes leave after closing")
	await walk_axis(pl, 1, 277)
	expect(await focus(pl, &"door_gym_exit"), "exit focus remains accessible after closing")
	await use_key()
	expect(await entered(&"market_street") and GameState.current_spawn_id == &"gym_front", "exit returns to the gym facade")
	print("GYM: %d failed" % failed)
	get_tree().quit(int(failed > 0))
