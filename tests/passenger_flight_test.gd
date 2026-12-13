extends Node
## Uses the physical ticket boards and both cabin confirmation paths.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PLANE OK: " if ok else "PLANE FAIL: ") + label)
	checks += 1
	failed += int(not ok)


func settle(count := 5) -> void:
	for i in count:
		await get_tree().physics_frame


func entered(id: StringName) -> bool:
	for i in 660:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			await settle()
			return true
		await get_tree().process_frame
	return false


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func walk(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await settle(frames)
	Input.action_release(action)
	await settle(8)


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var positive := pl.global_position[axis] < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 360:
		if (pl.global_position[axis] >= target) if positive else (pl.global_position[axis] <= target):
			break
		await settle(1)
	Input.action_release(action)
	await settle(8)


func cabin() -> Control:
	for node in SceneFlow.get_children():
		var view := node.get_node_or_null("PassengerWindow") as Control
		if is_instance_valid(view) and not node.is_queued_for_deletion():
			return view
	return null


func current_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func finish() -> void:
	print("PLANE PASSENGER: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func exercise() -> void:
	SaveService.save_dir = "user://passenger-flight-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await settle(60)
	SceneFlow.begin_new_game({"name": "Passenger fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"greyford_airfield", &"bus_stop")
	if not await entered(&"greyford_airfield"):
		expect(false, "Greyford airfield loaded")
		finish()
		return
	WorldClock.wait_until_hour(12)
	var original_day := WorldClock.day
	var pl := current_player()
	var origin := OpenWorld.region_origin(&"greyford_airfield")
	await walk_axis(pl, 0, origin.x + 440)
	pl._face(Vector2.UP)
	await settle()
	expect(pl.global_position.distance_to(origin + Vector2(440, 240)) < 8, "walk from the bus to the helicopter desk along the public pavement")
	await key(KEY_E)
	var chart := game.world_map as WorldMapScreen
	expect(chart.is_open() and chart.mode == "air" and WorldMap.route_to("ashbridge", "air").get("fare") == 40, "original helicopter taxi remains separate and on demand")
	await key(KEY_ESCAPE)
	await walk_axis(pl, 0, origin.x + 526)
	pl._face(Vector2.UP)
	await settle()
	expect(pl.global_position.distance_to(origin + Vector2(526, 240)) < 8, "walk from the helicopter desk to the passenger shelter without entering the apron")
	await key(KEY_E)
	expect(chart.is_open() and chart.mode == "plane" and chart.selected == "ashbridge", "the marked passenger board opens its own flight chart")
	if not chart.is_open():
		finish()
		return
	Inventory.money = 15
	for language in ["en", "ru"]:
		Localization.set_locale(language)
		chart._refresh()
		expect(chart._root.ticket.text.contains("15:00") and chart._root.ticket.text.contains("15:45"), language + " board shows takeoff and arrival")
		expect(chart._root.depart.text == tr("TRANSIT_BOARD_WAIT") and not chart._root.depart.disabled, language + " the £15 ticket can be confirmed")
	var reentry: Array[bool] = []
	WorldClock.time_changed.connect(func(_minute: int) -> void:
		reentry.append(WorldMap.travel("ashbridge", "plane")), CONNECT_ONE_SHOT)
	await key(KEY_E)
	for i in 150:
		if cabin() != null:
			break
		await settle(1)
	var window := cabin()
	expect(is_instance_valid(window) and SceneFlow.is_transitioning, "the passenger window plays inside the scene transition")
	if not is_instance_valid(window):
		finish()
		return
	expect(window.destination == tr("CITY_ASHBRIDGE") and window.heading == 1.0, "window displays the destination and outbound heading")
	expect(window._skip.get_rect().end.x <= 454.0 and window._skip.get_rect().end.y <= 260.0, "localized skip button fits with a right margin")
	expect(Inventory.money == 0 and WorldClock.minute_of_day == 945 and reentry == [false], "takeoff charges and advances exactly once even with repeat input")
	await key(KEY_F5)
	expect(not SaveService.has_save(), "quick-save cannot capture a half-completed flight")
	var shot := OS.get_environment("ECHOES_FLIGHT_SHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await settle(32)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	if not await entered(&"ashbridge"):
		expect(false, "the full scene reaches Ashbridge")
		finish()
		return
	expect(cabin() == null and Inventory.money == 0 and WorldClock.day == original_day, "flight ends naturally, without another fare")
	var ash := OpenWorld.region_origin(&"ashbridge")
	expect(current_player().global_position.is_equal_approx(ash + Vector2(570, 416)), "Ashbridge shuttle stop, not the helicopter spawn")
	pl = current_player()
	await walk_axis(pl, 1, ash.y + 432)
	await walk_axis(pl, 0, ash.x + 200)
	await walk_axis(pl, 1, ash.y + 302)
	pl._face(Vector2.UP)
	await settle()
	expect(is_instance_valid(pl._focused) and pl._focused.interaction_id == &"door_ash_museum", "the passenger stop leads on foot over the zebra to the museum door")
	await walk_axis(pl, 1, ash.y + 432)
	await walk_axis(pl, 0, ash.x + 570)
	await walk_axis(pl, 1, ash.y + 416)
	pl._face(Vector2.UP)
	await settle()
	expect(pl.global_position.distance_to(ash + Vector2(570, 416)) < 8, "walk back to the same passenger stop before saving")
	WorldClock.wait_until_hour(21)
	await key(KEY_F5)
	var before_player := current_player().get_instance_id()
	await key(KEY_F9)
	if not await entered(&"ashbridge"):
		expect(false, "night save reloads")
		finish()
		return
	expect(current_player().get_instance_id() != before_player and Inventory.money == 0, "late arrival save reloads with an empty wallet")
	await key(KEY_E)
	expect(chart.is_open() and chart.mode == "plane" and not chart._root.depart.disabled, "the return board is usable from the shuttle stop with £0")
	expect(chart._root.ticket.text.contains(tr("TRAVEL_TIME_TOMORROW") % "10:30"), "missed flight offers tomorrow at 10:30")
	await key(KEY_E)
	for i in 150:
		if cabin() != null:
			break
		await settle(1)
	expect(cabin() != null and cabin().heading == -1.0, "return window plays in the other direction")
	await settle(16)
	await key(KEY_ESCAPE)
	if not await entered(&"greyford_airfield"):
		expect(false, "skipping the window still completes the return")
		finish()
		return
	expect(cabin() == null and current_player().global_position.is_equal_approx(origin + Vector2(526, 238)), "skip lands at the separate Greyford stop")
	expect(WorldClock.day == original_day + 1 and WorldClock.minute_of_day == 675 and Inventory.money == 0, "return arrives at 11:15 without another charge")
	finish()
