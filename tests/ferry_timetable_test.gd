extends Node
## Exercises the real ticket boards and key bindings. Repair completion is
## set by the fixture; the repair quest itself has separate coverage.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("FERRY OK: " if ok else "FERRY FAIL: ") + label)
	checks += 1
	failed += int(not ok)


func settle(count := 5) -> void:
	for i in count:
		await get_tree().physics_frame


func entered(id: StringName) -> bool:
	for i in 300:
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


func current_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func finish() -> void:
	print("FERRY TIMETABLE: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func exercise() -> void:
	SaveService.save_dir = "user://ferry-timetable-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await settle(60)
	SceneFlow.begin_new_game({"name": "Ferry fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"greyford_harbour", &"ferry_pier")
	if not await entered(&"greyford_harbour"):
		expect(false, "Greyford harbour loaded")
		finish()
		return
	WorldClock.wait_until_hour(12)
	var original_day := WorldClock.day
	expect(WorldMap.route_to("st_carrow", "ferry").is_empty(), "repair still gates the outward ferry")
	GameState.set_flag(&"ferry.running")
	var quote := WorldMap.route_to("st_carrow", "ferry")
	expect(quote.get("wait", -1) == 120 and quote.get("fare", -1) == 8, "at noon the 14:00 boat is two hours away and costs £8")
	var pl := current_player()
	var origin := OpenWorld.region_origin(&"greyford_harbour")
	pl.place(origin + Vector2(408, 259), Vector2.UP)
	await settle()
	await key(KEY_E)
	var chart := game.world_map as WorldMapScreen
	expect(chart.is_open() and chart.selected == "st_carrow", "E at the ticket board opens the correct chart")
	if not chart.is_open():
		finish()
		return
	for language in ["ru", "en"]:
		Localization.set_locale(language)
		chart._refresh()
		expect(chart._root.ticket.text.contains("14:00") and chart._root.ticket.text.contains("16:00"), language + " ticket states departure and arrival")
		await settle()
		expect(chart._root.depart.text == tr("TRANSIT_BOARD_WAIT") and chart._root.depart.get_rect().end.x <= 480, language + " explicit wait button fits the chart")
	await key(KEY_ESCAPE)
	expect(not chart.is_open() and WorldClock.minute_of_day == 720 and Inventory.money == 20, "closing the ticket chart neither waits nor pays")
	Inventory.money = 7
	await key(KEY_E)
	expect(chart._root.depart.disabled, "unaffordable outbound ticket can't be booked")
	await key(KEY_E)
	expect(chart.is_open() and Inventory.money == 7 and WorldClock.minute_of_day == 720, "confirming unavailable fare leaves money and clock untouched")
	await key(KEY_ESCAPE)
	Inventory.money = 8
	await key(KEY_E)
	var second_activation: Array[bool] = []
	WorldClock.time_changed.connect(func(_minute: int) -> void:
		second_activation.append(WorldMap.travel("st_carrow", "ferry")), CONNECT_ONE_SHOT)
	await key(KEY_E)
	expect(not WorldMap.travel("st_carrow", "ferry") and second_activation == [false], "repeat activation during booking and fade is rejected")
	if not await entered(&"st_carrow"):
		expect(false, "confirmed outward booking reaches the island")
		finish()
		return
	expect(Inventory.money == 0 and WorldClock.day == original_day and WorldClock.minute_of_day == 960, "exact fare and travel time charged once")
	pl = current_player()
	expect(pl.global_position.distance_to(OpenWorld.region_origin(&"st_carrow") + Vector2(352, 392)) < 4.0, "arrive at the island pier: %v" % pl.global_position)
	WorldClock.wait_until_hour(21)
	GameState.clear_flag(&"ferry.running") # Legacy island save without the repaired flag must not strand the player.
	await key(KEY_F5)
	expect(SaveService.has_save(), "late island state saved through the game control")
	var island_instance := SceneFlow.current_location.get_instance_id()
	await key(KEY_F9)
	if not await entered(&"st_carrow"):
		expect(false, "late island save restores")
		finish()
		return
	expect(SceneFlow.current_location.get_instance_id() != island_instance, "quick load rebuilt the saved island scene")
	expect(not GameState.has_flag(&"ferry.running") and Inventory.money == 0 and WorldClock.minute_of_day == 1260, "legacy departure flag missing, no cash, final boat missed")
	var back := WorldMap.route_to("greyford", "ferry")
	expect(back.get("fare", -1) == 0 and back.get("wait", -1) == 840, "next island departure is tomorrow at 11:00 with no fare")
	await walk(&"move_down", 11)
	await walk(&"move_right", 15)
	expect(is_instance_valid(current_player()._focused) and current_player()._focused.interaction_id == &"use_carrow_ferry", "walk from arrival pier to the actual return board")
	await key(KEY_E)
	expect(chart.is_open() and not chart._root.depart.disabled and chart._root.ticket.text.contains(tr("TRAVEL_TIME_TOMORROW") % "11:00") and chart._root.ticket.text.contains("13:00"), "the late-night return shows tomorrow, free, and bookable")
	await key(KEY_E)
	if not await entered(&"greyford_harbour"):
		expect(false, "return booking reaches Greyford")
		finish()
		return
	expect(Inventory.money == 0 and WorldClock.day == original_day + 1 and WorldClock.minute_of_day == 780, "return crosses midnight once and arrives with a £0 balance")
	expect(current_player().global_position.is_equal_approx(origin + Vector2(336, 180)), "return arrives at the mainland ferry pier")
	GameState.set_flag(&"ferry.running")
	WorldClock.wait_until_hour(14)
	expect(WorldMap.route_to("st_carrow", "ferry").get("wait", -1) == 0, "boarding at the exact departure minute is possible")
	WorldClock.advance_minutes(1)
	expect(WorldMap.route_to("st_carrow", "ferry").get("wait", -1) == 1079, "one minute after the last boat selects the next morning")
	finish()
