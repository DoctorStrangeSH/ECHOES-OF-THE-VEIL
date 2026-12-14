extends Node
## A fixture owns the car so this exercises driving rather than the purchase quest.
## Street movement, car interactions and save/load go through player-facing controls.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const ROAD_Y := 122.5 * 16.0
const OUT: Array[StringName] = [&"greyford_block", &"greyford_harbour"]
const BACK: Array[StringName] = [&"greyford_harbour", &"greyford_block"]
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("CAR OK: " if ok else "CAR FAIL: ") + label)
	checks += 1
	failed += int(not ok)


func wait_frames(count := 5) -> void:
	for i in count:
		await get_tree().physics_frame


func ready_on(id: StringName) -> bool:
	for i in 300:
		if GameState.current_scene_id == id and is_instance_valid(SceneFlow.current_location) and not SceneFlow.is_transitioning:
			await wait_frames()
			return true
		await get_tree().process_frame
	return false


func click(target: Control) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.pressed = down
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = target.get_global_rect().get_center()
		get_viewport().push_input(e, true)
	await wait_frames()


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.physical_keycode = code
		e.keycode = code
		get_viewport().push_input(e, true)
	await wait_frames()


func drive(route: Array[StringName], action: StringName, frames_after := 18) -> void:
	var world := SceneFlow.open_world
	var seen: Array[StringName] = [GameState.current_scene_id]
	Input.action_press(action)
	for i in 600:
		await get_tree().physics_frame
		if DialogueService.is_active:
			DialogueService.end()
		if GameState.current_scene_id != seen.back():
			seen.append(GameState.current_scene_id)
		if seen.back() == route.back():
			await wait_frames(frames_after)
			break
	Input.action_release(action)
	await wait_frames(18)
	expect(seen == route and SceneFlow.open_world == world and world.player.driving, "one continuous trip: %s to %s (%s)" % [route[0], route[1], seen])


func load_via_menu() -> void:
	var pause := game.get_node("PauseMenu") as PauseMenu
	await key(KEY_ESCAPE)
	await click(pause._actions["MENU_LOAD"])
	await click(pause._proceed)


func exercise() -> void:
	SaveService.save_dir = "user://car-trip-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await wait_frames(60)
	SceneFlow.begin_new_game({"name": "Car route fixture"})
	if not await ready_on(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	WorldClock.wait_until_hour(12)
	var world := SceneFlow.open_world
	var pl := world.player
	var car_at := Vector2(OpenWorld.region_origin(&"greyford_block").x + 112, ROAD_Y)
	GameState.set_flag(&"car.owned")
	EventHub.car_parked.emit(car_at, "Left")
	pl.place(car_at + Vector2(0, 10), Vector2.UP)
	await wait_frames()
	await key(KEY_E)
	expect(pl.driving and world._parked == null, "interact enters the parked car")
	var hud := game.get_node("Hud") as Hud
	expect(hud._prompt_panel.visible and hud._prompt_label.text.ends_with(tr("PROMPT_CAR_PARK")), "persistent parking control is visible while driving")
	if not pl.driving:
		get_tree().quit(1)
		return
	await drive(OUT, &"move_left")
	expect(not pl.sprite.visible and is_instance_valid(pl._car), "per-frame blink never redraws the driver below the car")
	var in_motion_at := pl.global_position
	var pause := game.get_node("PauseMenu") as PauseMenu
	await key(KEY_ESCAPE)
	await click(pause._actions["MENU_SAVE"])
	expect(SaveService.has_save() and GameState.get_flag(&"car.spot") == null, "saving behind the wheel does not write a parked car into live state")
	await load_via_menu()
	if not await ready_on(&"greyford_harbour"):
		get_tree().quit(1)
		return
	world = SceneFlow.open_world
	pl = world.player
	expect(pl.driving and world._parked == null and pl._car_dir == "Left" and pl.global_position.is_equal_approx(in_motion_at), "resume behind the wheel at the saved coordinates, no duplicate car")
	# A deliberately tight spot: the four exits are blocked, not the car itself.
	var obstacles: Array[StaticBody2D] = []
	for offset: Vector2 in [Vector2(0, 7), Vector2(0, -13), Vector2(27, -3), Vector2(-27, -3)]:
		var body := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = Vector2(4, 4)
		shape.shape = rectangle
		body.add_child(shape)
		world.add_child(body)
		body.global_position = in_motion_at + offset
		obstacles.append(body)
	await wait_frames()
	await key(KEY_E)
	expect(pl.driving and world._parked == null and pl.global_position == in_motion_at, "blocked exits don't strand the player or create a car")
	for body in obstacles:
		body.queue_free()
	await wait_frames()
	await key(KEY_E)
	expect(not pl.driving and is_instance_valid(world._parked) and pl.sprite.visible, "E parks and restores the pedestrian sprite")
	if not is_instance_valid(world._parked):
		get_tree().quit(1)
		return
	var parked := world._parked.global_position
	expect(parked.is_equal_approx(in_motion_at) and pl.global_position.distance_to(parked) >= 10.0, "car remains at its stopping point; player starts outside its body")
	expect(is_instance_valid(pl._focused) and pl._focused.interaction_id == &"use_parked_car", "from the free side, return prompt is immediately reachable")
	# Fixture at the real harbour door, then E in and out through normal controls.
	var origin := OpenWorld.region_origin(&"greyford_harbour")
	pl.place(origin + Vector2(552, 292), Vector2.UP)
	await wait_frames()
	await key(KEY_E)
	if not await ready_on(&"harbour_office"):
		expect(false, "real office door opens")
		get_tree().quit(1)
		return
	var parked_spot: Array = GameState.get_flag(&"car.spot")
	expect(Vector2(parked_spot[0], parked_spot[1]) == parked, "entering a real interior keeps the outdoor parking spot")
	await key(KEY_ESCAPE)
	await click(pause._actions["MENU_SAVE"])
	await load_via_menu()
	if not await ready_on(&"harbour_office"):
		expect(false, "resume from an indoor save")
		get_tree().quit(1)
		return
	pl = get_tree().get_first_node_in_group(&"player") as Player
	pl.place(Vector2(96, 142), Vector2.DOWN)
	await wait_frames()
	await key(KEY_E)
	if not await ready_on(&"greyford_harbour"):
		expect(false, "real office exit opens after loading")
		get_tree().quit(1)
		return
	world = SceneFlow.open_world
	pl = world.player
	expect(not pl.driving and is_instance_valid(world._parked) and world._parked.global_position == parked, "leaving the restored office reconstructs the same parked car")
	expect(GameState.get_flag(&"car.spot") == parked_spot, "parking location and heading survive the trip inside and the reload")
	Input.action_press(&"move_down")
	for i in 100:
		if is_instance_valid(pl._focused) and pl._focused.interaction_id == &"use_parked_car":
			break
		await get_tree().physics_frame
	Input.action_release(&"move_down")
	await wait_frames()
	expect(is_instance_valid(pl._focused) and pl._focused.interaction_id == &"use_parked_car", "walk from office door to the car without moving the fixture")
	await key(KEY_E)
	expect(pl.driving and world._parked == null, "E re-enters the restored vehicle")
	if pl.driving:
		await drive(BACK, &"move_right")
	expect(get_tree().get_nodes_in_group(&"player").size() == 1, "return leaves exactly one player controller")
	# Historically both parking and saving behind the wheel wrote an offset of
	# +2px without moving the player, making these legacy records ambiguous.
	var legacy_at := pl.global_position
	var legacy := GameState.to_dict(pl)
	legacy.erase("driving_direction")
	legacy["flags"]["car.spot"] = [legacy_at.x, legacy_at.y + 2.0, "Right"]
	expect(SaveService.write_envelope(1, SaveService.make_envelope(legacy)) == OK, "legacy-format record written")
	await load_via_menu()
	if await ready_on(&"greyford_block"):
		world = SceneFlow.open_world
		expect(world.player.driving and world._parked == null and world.player._car_dir == "Right" and world.player.global_position == legacy_at, "legacy overlapping car restores without trapping the player")
	else:
		expect(false, "legacy-format load returns to the street")
	print("CAR ROUND TRIP: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))
