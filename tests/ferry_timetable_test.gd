extends Node
## Exercises the real ticket boards and key bindings. Repair completion is
## set by the fixture; the repair quest itself has separate coverage.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node
var transcript: Array[String] = []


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
	if DialogueService.line_shown.is_connected(record_line):
		DialogueService.line_shown.disconnect(record_line)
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
	await chapel_loop()
	if failed > 0:
		finish()
		return
	var island := OpenWorld.region_origin(&"st_carrow")
	await walk_down_to(island.y + 342)
	await walk_to_x(island.x + 352)
	await walk_down_to(island.y + 392)
	expect(current_player().global_position.distance_to(island + Vector2(352, 392)) < 5.0, "walk back from the chapel to the pier approach")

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

func chapel_loop() -> void:
	var island := OpenWorld.region_origin(&"st_carrow")
	Localization.set_locale(OS.get_environment("CARROW_LOCALE") if OS.has_environment("CARROW_LOCALE") else "ru")
	DialogueService.line_shown.connect(record_line)
	var ground := (SceneFlow.current_location as Location).ground as TilePainter
	var rows := ground.layout.split("\n")
	expect(rows[21].substr(10, 25) == "o".repeat(25) and rows[22][21] == "o" and rows[16][34] == "o", "native paving connects the pier spine and the chapel fork")
	await walk_up_to(island.y + 344)
	await walk_to_x(island.x + 376)
	expect(focused(&"read_carrow_fingerpost"), "the physical sign is reachable from the ferry landing")
	var clock := WorldClock.minute_of_day
	await key(KEY_E)
	expect(DialogueService.is_active and not transcript.is_empty() and transcript[-1] == tr("CARROW_FINGERPOST_LINES"), "the sign names the lighthouse, chapel, cottages and return pier")
	expect(WorldClock.minute_of_day == clock and Inventory.money == 0 and not GameState.has_flag(&"carrow.answered"), "reading the sign neither advances the clock nor changes the story")
	if OS.has_environment("CARROW_PATH_CAPTURE") and DisplayServer.get_name() != "headless":
		await key(KEY_E)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("CARROW_PATH_CAPTURE"))
	DialogueService.end()
	await settle(12)
	await walk_up_to(island.y + 342)
	await walk_to_x(island.x + 552)
	await walk_up_to(island.y + 264)
	expect(focused(&"door_carrow_chapel"), "walk from the ferry pier to the chapel door: %v" % (current_player().global_position - island))
	if not focused(&"door_carrow_chapel"):
		return
	await key(KEY_E)
	if not await entered(&"st_carrow_chapel"):
		expect(false, "enter the chapel through its exterior door")
		return
	expect(WorldMap.city_of(GameState.current_scene_id) == "st_carrow", "the chapel belongs to St Carrow on the coast map")
	var room_origin := (SceneFlow.current_location as Node2D).global_position
	var flame := SceneFlow.current_location.get_node("Entities/MemorialFlame") as Node2D
	expect(not flame.visible, "fourth candle is initially unlit")
	await walk_up_to(room_origin.y + 69)
	expect(focused(&"read_carrow_chapel_roll"), "the centre aisle reaches the roll of names at the wall")
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_chapel_roll" and not transcript.is_empty() and transcript[-1] == tr("CARROW_CHAPEL_ROLL_BEFORE"), "the original erased name predates the beacon story")
	DialogueService.end()
	current_player().place(room_origin + Vector2(144, 100), Vector2.RIGHT)
	await settle()
	await walk_to_x(room_origin.x + 204)
	expect(focused(&"use_carrow_chapel_candle"), "the votive tray can be reached around the pews")
	await key(KEY_E)
	if DialogueService.current_id != &"carrow_chapel_candle":
		expect(false, "interacting starts the candle choice")
		return
	DialogueService.choose(1)
	await settle(12)
	expect(not GameState.has_flag(&"carrow.chapel_candle") and not flame.visible, "leaving the candle unlit changes nothing")
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_chapel_candle", "the candle choice can be reopened after declining")
	DialogueService.choose(0)
	await settle()
	expect(GameState.has_flag(&"carrow.chapel_candle") and flame.visible, "lighting the candle updates the world immediately")
	expect(not GameState.has_flag(&"carrow.answered") and Inventory.money == 0, "the optional candle neither changes the beacon story nor charges money")
	DialogueService.end()
	await key(KEY_F5)
	var prior := SceneFlow.current_location.get_instance_id()
	await key(KEY_F9)
	if not await entered(&"st_carrow_chapel"):
		expect(false, "the interior reloads from a normal save")
		return
	expect(SceneFlow.current_location.get_instance_id() != prior and SceneFlow.current_location.get_node("Entities/MemorialFlame").visible, "a rebuilt scene still shows the lit candle")
	if OS.get_environment("CARROW_CHAPEL_CAPTURE") != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("CARROW_CHAPEL_CAPTURE"))
	# Return between pews through the normal exit.
	room_origin = (SceneFlow.current_location as Node2D).global_position
	await walk_to_x(room_origin.x + 144)
	await walk_down_to(room_origin.y + 198)
	expect(focused(&"door_carrow_chapel_out"), "the centre aisle leads back to the exit")
	if not focused(&"door_carrow_chapel_out"):
		return
	await key(KEY_E)
	if not await entered(&"st_carrow"):
		expect(false, "the chapel door leads back to the island")
		return
	expect(current_player().global_position.distance_to(island + Vector2(552, 268)) < 4.0, "exit returns right outside the chapel")
	var afternoon := WorldClock.to_dict()
	await gallery_loop(island)
	if failed > 0:
		return
	WorldClock.from_dict(afternoon) # Restore the original late-ferry fixture clock.
	await walk_down_to(island.y + 342)
	await walk_to_x(island.x + 552)
	await walk_up_to(island.y + 263)
	await key(KEY_E)
	if not await entered(&"st_carrow_chapel"):
		expect(false, "reenter chapel after the beacon choice")
		return
	room_origin = (SceneFlow.current_location as Node2D).global_position
	await walk_up_to(room_origin.y + 69)
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_chapel_roll" and not transcript.is_empty() and transcript[-1] == tr("CARROW_CHAPEL_ROLL_AFTER"), "after the eighth flash, Oona's note replaces the default reading")
	DialogueService.end()
	await walk_down_to(room_origin.y + 200)
	await key(KEY_E)
	expect(await entered(&"st_carrow"), "return to St Carrow for the late ferry")


func gallery_loop(island: Vector2) -> void:
	await walk_down_to(island.y + 342)
	await walk_to_x(island.x + 352)
	await walk_up_to(island.y + 271)
	expect(focused(&"door_st_carrow_lighthouse"), "walk from the chapel to the lighthouse: %v" % (current_player().global_position - island))
	if not focused(&"door_st_carrow_lighthouse"):
		return
	await key(KEY_E)
	if not await entered(&"st_carrow_lighthouse"):
		expect(false, "exterior door leads to the lighthouse")
		return
	await walk_to_x(128)
	await walk_up_to(80)
	expect(focused(&"door_carrow_to_gallery"), "the ladder can be approached normally")
	await key(KEY_E)
	if not await entered(&"st_carrow_gallery"):
		expect(false, "climbing the ladder actually reaches the gallery")
		return
	expect(WorldMap.city_of(GameState.current_scene_id) == "st_carrow", "gallery belongs to the island")
	var gallery := SceneFlow.current_location as Location
	var lantern := gallery.get_node("FloorDecor/Lantern") as WorldProp
	var tower := gallery.get_node("FloorDecor/GreyfordDistantLight") as WorldProp
	expect(lantern.prop_texture() is CompressedTexture2D and tower.prop_texture() is CompressedTexture2D, "lantern and distant lighthouse use PNG sprites without the private art pack")
	var terrain := TilePainter.load_palette("st_carrow_gallery")
	expect(terrain["w"] == TilePainter.load_palette("cavenmouth")["w"], "the lookout uses the same water tile brush as the coast")
	var signal_view = SceneFlow.current_location.get_node("FloorDecor/SignalView")
	await walk_to_x(222)
	await walk_up_to(124)
	expect(focused(&"inspect_carrow_ladder"), "walk to the lantern shutter")
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_lamp" and transcript.back() == tr("CARROW_LAMP_DAY"), "daytime view has no night decision")
	expect(signal_view.mainland_glow() == 0.0 and signal_view.island_glow() == 0.0, "daylight does not animate the beacon")
	DialogueService.end()
	await settle(12)
	WorldClock.wait_until_hour(23)
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_lamp" and transcript.back() == tr("CARROW_LAMP_1"), "the same shutter shows the choice at night")
	var beat := 0.96
	var distinct_pulses := 0
	signal_view.set_process(false)
	for i in 8:
		signal_view.phase = (float(i) + 0.35) * beat
		distinct_pulses += int(signal_view.mainland_glow() > 0.95)
	expect(distinct_pulses == 7 and signal_view.island_glow() == 0.0, "seven mainland flashes leave the eighth beat dark")
	signal_view.set_process(true)
	DialogueService.advance()
	DialogueService.choose(1)
	expect(not GameState.has_flag(&"carrow.answered"), "just watching leaves the lantern shutter closed")
	await settle(12)
	await key(KEY_E)
	DialogueService.advance()
	DialogueService.choose(0)
	expect(GameState.has_flag(&"carrow.answered") and signal_view.answering, "answering starts the single island flash")
	await settle(18)
	expect(signal_view.island_glow() > 0.5 and signal_view.mainland_glow() == 0.0, "the island fills the eighth beat, not the mainland")
	if OS.has_environment("CARROW_GALLERY_CAPTURE") and DisplayServer.get_name() != "headless":
		await key(KEY_E) # Reveal the full line before photographing the one-shot.
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("CARROW_GALLERY_CAPTURE"))
	DialogueService.end()
	await settle(70)
	expect(not signal_view.answering and signal_view.island_glow() == 0.0, "the answer expires and does not repeat")
	await key(KEY_F5)
	await key(KEY_F9)
	if not await entered(&"st_carrow_gallery"):
		expect(false, "quickload reopens the gallery")
		return
	signal_view = SceneFlow.current_location.get_node("FloorDecor/SignalView")
	expect(GameState.has_flag(&"carrow.answered") and not signal_view.answering, "a save remembers the choice, not the one-shot animation")
	await key(KEY_E)
	expect(DialogueService.current_id == &"carrow_lamp" and transcript.back() == tr("CARROW_LAMP_AGAIN"), "returning to the shutter does not award a second answer")
	DialogueService.end()
	await settle(12)
	await walk_to_x(160)
	await walk_down_to(179)
	expect(focused(&"door_carrow_gallery_down"), "the path back to the stairs is clear")
	await key(KEY_E)
	if not await entered(&"st_carrow_lighthouse"):
		expect(false, "stairs return to the keeper's room")
		return
	expect(current_player().position.distance_to(Vector2(128, 89)) < 4.0, "arrive at the ladder landing, not the island")
	await walk_to_x(120)
	await walk_down_to(148)
	await key(KEY_E)
	expect(await entered(&"st_carrow"), "lighthouse exit leads back to the island")


func record_line(_speaker: String, line: String, _choices: PackedStringArray) -> void:
	transcript.append(line)


func focused(id: StringName) -> bool:
	var focus = current_player()._focused
	return is_instance_valid(focus) and focus.interaction_id == id


func walk_to_x(target: float) -> void:
	await walk_to_axis(target, false, &"move_left", &"move_right")


func walk_up_to(target: float) -> void:
	await walk_to_axis(target, true, &"move_up", &"move_down")


func walk_down_to(target: float) -> void:
	await walk_to_axis(target, true, &"move_up", &"move_down")


func walk_to_axis(target: float, vertical: bool, negative: StringName, positive: StringName) -> void:
	var axis := 1 if vertical else 0
	var direction := negative if current_player().global_position[axis] > target else positive
	Input.action_press(direction)
	for i in 420:
		var delta := target - current_player().global_position[axis]
		if (direction == negative and delta >= -1.0) or (direction == positive and delta <= 1.0):
			break
		await get_tree().physics_frame
	Input.action_release(direction)
	await settle(8)
