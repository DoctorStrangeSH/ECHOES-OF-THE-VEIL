extends Node
## Uses the real office, shop, fishing spot and flight board. Nearby positions
## are fixtures; interactions, purchases and saves are driven through the UI.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PORT OK: " if ok else "PORT FAIL: ") + label)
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


func cabin() -> Control:
	for node in SceneFlow.get_children():
		var view := node.get_node_or_null("PassengerWindow") as Control
		if is_instance_valid(view) and not node.is_queued_for_deletion():
			return view
	return null


func current_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func finish() -> void:
	print("PORT PAYDAY: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func click(button: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func open_manifest() -> void:
	current_player().place(Vector2(124, 125), Vector2.UP)
	await settle()
	await key(KEY_E)


func button_containing(root: Control, fragment: String) -> Button:
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).text.contains(fragment):
			return node as Button
	return null


func check_crew_crossing() -> void:
	SceneFlow.travel(&"greyford_harbour", &"ferry_pier")
	if not await entered(&"greyford_harbour"):
		expect(false, "arrive at the quay for a crew crossing")
		return
	expect(WorldMap.route_to("st_carrow", "ferry").is_empty() and Livelihood.has_crew_pass(),
		"crew name does not open a ferry that needs repair")
	# The repair itself has separate route coverage.
	GameState.set_flag(&"ferry.running")
	Inventory.money = 0
	WorldClock.wait_until_hour(12)
	var original_day := WorldClock.day
	var departure := WorldMap.route_to("st_carrow", "ferry")
	expect(departure.get("crew_pass", false) and departure.get("fare", -1) == 0
		and departure.get("wait", -1) == 120,
		"the crew list changes only the outward fare, not the timetable")
	var origin := OpenWorld.region_origin(&"greyford_harbour")
	current_player().place(origin + Vector2(408, 259), Vector2.UP)
	await settle()
	await key(KEY_E)
	var chart := game.world_map as WorldMapScreen
	expect(chart.is_open() and not chart._root.depart.disabled, "the real ticket board accepts a crew crossing with no cash")
	if not chart.is_open():
		return
	for language in ["en", "ru"]:
		Localization.set_locale(language)
		chart._refresh()
		await settle()
		expect(chart._root.ticket.text.contains(tr("PORT_CREW_FARE"))
			and chart._root.ticket.text.contains("14:00")
			and get_viewport().get_visible_rect().encloses(chart._root.ticket.get_global_rect()),
			language + " board shows crew fare and departure in bounds")
	var shot := OS.get_environment("ECHOES_CREW_PASS_SHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	await key(KEY_ESCAPE)
	expect(Livelihood.has_crew_pass() and Inventory.money == 0 and WorldClock.minute_of_day == 720,
		"reading the ticket and leaving never spends the crew pass")
	await key(KEY_E)
	await key(KEY_E)
	if not await entered(&"st_carrow"):
		expect(false, "board the actual ferry for St Carrow")
		return
	expect(Inventory.money == 0 and not Livelihood.has_crew_pass() and WorldClock.day == original_day
		and WorldClock.minute_of_day == 960, "boarding consumes the pass once and has the usual arrival time")
	expect(WorldMap.route_to("greyford", "ferry").get("fare", -1) == 0, "return is still free and is not a crew benefit")
	await key(KEY_F5)
	await key(KEY_F9)
	if not await entered(&"st_carrow"):
		expect(false, "reload after using the crew pass")
		return
	expect(GameState.get_flag(Livelihood.PORT_CREW_PASS, "") == "used" and not Livelihood.has_crew_pass(),
		"loading the island save cannot restore the spent pass")
	expect(WorldMap.travel("greyford", "ferry") and await entered(&"greyford_harbour"), "return works with an empty wallet")
	expect(WorldMap.route_to("st_carrow", "ferry").get("fare", -1) == 8,
		"next outward crossing costs the ordinary £8")
	SceneFlow.travel(&"harbour_office", &"entrance")
	if not await entered(&"harbour_office"):
		expect(false, "office loaded for a subsequent shift")
		return
	WorldClock.sleep_until_hour(8)
	var day := WorldClock.day
	var fault := String(Livelihood.port_docket(day)["fault_mark"])
	expect(Livelihood.finish_port_shift(fault, day).get("correct", false)
		and not Livelihood.has_crew_pass(), "another accurate shift cannot issue another pass")


func exercise() -> void:
	SaveService.save_dir = "user://port-payday-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await settle(60)
	SceneFlow.begin_new_game({"name": "Port shift fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"harbour_office", &"entrance")
	if not await entered(&"harbour_office"):
		expect(false, "harbour office loaded")
		finish()
		return
	var initial_day := WorldClock.day
	var start := WorldClock.absolute_minute()
	var ui := game.work as WorkScreen
	await open_manifest()
	expect(not Livelihood.has_crew_pass(), "no crew pass before proving yourself on a shift")
	expect(ui.is_open() and ui.mode == "port_shift" and Inventory.money == 20, "entry from the actual freight stand with the unmodified starting budget")
	if not ui.is_open():
		finish()
		return
	var first := Livelihood.port_docket(initial_day)
	for language in ["en", "ru"]:
		Localization.set_locale(language)
		ui._refresh()
		await settle()
		var submit := ui._port_submit
		var view := get_viewport().get_visible_rect()
		var scroll := ui._list.get_parent() as ScrollContainer
		expect(submit.visible and submit.disabled and view.encloses(submit.get_global_rect()) \
			and scroll.get_global_rect().encloses(ui._list.get_global_rect()), language + " manifest fits and submit is pinned below it")
		expect(ui._list.find_children("Crate_*", "Button", true, false).size() == 3, language + " shows three selectable crate tags")
	var shot := OS.get_environment("ECHOES_PORT_SHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	# Clicking a tag previews the mark; closing the board before submitting does nothing.
	var fault := String(first["fault_mark"])
	await click(ui._list.find_child("Crate_" + fault, true, false))
	await key(KEY_ESCAPE)
	expect(not ui.is_open() and Livelihood.port_receipt().is_empty() and Inventory.money == 20 and WorldClock.absolute_minute() == start, "cancel after marking was free and did not advance time")
	await open_manifest()
	expect(Livelihood.port_docket(initial_day) == first, "reopening the tab cannot reroll today's manifest")
	await click(ui._list.find_child("Crate_" + fault, true, false))
	await click(ui._port_submit)
	expect(Inventory.money == 36 and WorldClock.absolute_minute() == start + 50, "correct crate pays £16 once for a 50-minute shift")
	expect(bool(Livelihood.port_receipt().get("correct", false)) and not ui._port_submit.visible, "receipt replaces the buttons after payment")
	expect(Livelihood.has_crew_pass() and ui._list.get_child(2).text == tr("PORT_CREW_RECEIPT"),
		"accurate first shift earns the crew pass and says where to use it")
	expect(Livelihood.finish_port_shift(fault, initial_day).is_empty() and Inventory.money == 36, "duplicate settlement cannot pay")
	await key(KEY_ESCAPE)
	await key(KEY_F5)
	var before_player := current_player().get_instance_id()
	await key(KEY_F9)
	if not await entered(&"harbour_office"):
		expect(false, "office save restores")
		finish()
		return
	expect(Livelihood.has_crew_pass(), "unused crew pass survives saving and reloading")
	expect(current_player().get_instance_id() != before_player and Inventory.money == 36 and not Livelihood.port_receipt().is_empty(), "today's wages and completed shift survive reload")
	await key(KEY_E)
	expect(is_instance_valid(ui._list.get_child(0)) and ui._list.get_child(0).text == (tr("PORT_SHIFT_PAID") % 16), "the reopened board only shows the receipt")
	await key(KEY_ESCAPE)
	SceneFlow.travel(&"market_street", &"from_old_quarter")
	if not await entered(&"market_street"):
		expect(false, "market loaded after work")
		finish()
		return
	current_player().place(OpenWorld.region_origin(&"market_street") + Vector2(712, 278), Vector2.UP)
	await settle()
	await key(KEY_E)
	var buy := button_containing(ui._list, tr("ITEM_FISHING_ROD"))
	expect(ui.is_open() and ui.mode == "shop:market_bait" and buy != null and not buy.disabled, "earnings buy a real rod at the market")
	if buy == null:
		finish()
		return
	await click(buy)
	buy = button_containing(ui._list, tr("ITEM_FISHING_ROD"))
	expect(Inventory.has(&"fishing_rod") and Inventory.money == 16 and buy.disabled and buy.text.contains(tr("SHOP_OWNED")), "purchased rod is marked owned and leaves £16 for travel")
	await key(KEY_ESCAPE)
	SceneFlow.travel(&"greyford_harbour", &"office_front")
	if not await entered(&"greyford_harbour"):
		expect(false, "harbour loaded after shopping")
		finish()
		return
	current_player().place(OpenWorld.region_origin(&"greyford_harbour") + Vector2(112, 93), Vector2.UP)
	await settle()
	await key(KEY_E)
	expect(game.fishing.is_open() and game.fishing.water == "harbour", "the rod unlocks the real fishing minigame")
	await key(KEY_ESCAPE)
	SceneFlow.travel(&"greyford_airfield", &"passenger_gate")
	if not await entered(&"greyford_airfield"):
		expect(false, "airfield loaded after fishing")
		finish()
		return
	await key(KEY_E)
	var chart := game.world_map as WorldMapScreen
	expect(chart.is_open() and chart.mode == "plane" and not chart._root.depart.disabled, "one shift funds both the rod and the passenger ticket")
	if not chart.is_open():
		finish()
		return
	await key(KEY_E)
	for i in 150:
		if cabin() != null:
			break
		await settle(1)
	await settle(16)
	await key(KEY_ESCAPE)
	if not await entered(&"ashbridge"):
		expect(false, "paid flight actually reaches Ashbridge")
		finish()
		return
	expect(Inventory.money == 1 and Inventory.has(&"fishing_rod"), "paid trip with rod and £1 remaining")

	# Return to the office fixture to check the closed and next-day outcomes.
	SceneFlow.travel(&"harbour_office", &"entrance")
	if not await entered(&"harbour_office"):
		expect(false, "office loaded for next shift")
		finish()
		return
	WorldClock.sleep_until_hour(17)
	await open_manifest()
	expect(Livelihood.port_receipt().is_empty() and not Livelihood.can_work_port() and ui._list.get_child(0).text.contains("17:00"), "the shift is closed from 17:00 even without a receipt")
	await key(KEY_ESCAPE)
	WorldClock.sleep_until_hour(7)
	await open_manifest()
	expect(not Livelihood.can_work_port() and ui._list.get_child(0).text.contains("08:00"), "the board advertises hours before opening")
	await key(KEY_ESCAPE)
	var shift_day := WorldClock.day
	await key(KEY_T)
	var wait_menu := game.find_children("*", "WaitMenu", true, false).front() as WaitMenu
	expect(wait_menu.is_open() and (wait_menu._box.get_child(1) as Button).text == tr("WAIT_PORT_OPEN"),
		"at 07:00 the work floor offers its actual opening time instead of noon")
	await key(KEY_ENTER)
	expect(WorldClock.get_hour() == 8 and WorldClock.day == shift_day and Inventory.money == 1,
		"waiting to open takes one hour, doesn't cost money, and keeps the morning")
	var second := Livelihood.port_docket(WorldClock.day)
	expect(first != second and Livelihood.can_work_port(), "next day offers a different manifest")
	await open_manifest()
	var wrong := ""
	for tag: Dictionary in second["tags"]:
		if tag["mark"] != second["fault_mark"]:
			wrong = String(tag["mark"])
			break
	await click(ui._list.find_child("Crate_" + wrong, true, false))
	await click(ui._port_submit)
	expect(Inventory.money == 13 and not bool(Livelihood.port_receipt()["correct"]), "wrong crate earns £12 base pay, not the accuracy bonus")
	Inventory.add_money(20)
	expect(not Economy.buy(&"market_bait", 0) and Inventory.money == 33, "an owned single-stack item cannot charge again even when affordable")
	await key(KEY_ESCAPE)
	await check_crew_crossing()
	finish()
