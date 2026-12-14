extends Node
## Fresh-budget cross-system route: reopen the ferry job and take both return trips.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TRAVEL OK: " if ok else "TRAVEL FAIL: ") + label)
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


func current_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func finish() -> void:
	print("TRAVELER ROUTE: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func go(id: StringName, spawn: StringName) -> bool:
	SceneFlow.travel(id, spawn)
	return await entered(id)


func place_here(local: Vector2) -> void:
	var location := SceneFlow.current_location as Location
	current_player().place(location.to_global(local), Vector2.UP)
	await settle()


func agatha_offer(want_option: bool) -> bool:
	var location := SceneFlow.current_location as Location
	var npc := location._npcs.get(&"agatha_moss") as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(current_player())
	for i in 10:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == "AGATHA_OFFER_FIX":
				if want_option:
					DialogueService.choose(j)
				DialogueService.end()
				return want_option
		if not DialogueService._visible_choices.is_empty():
			DialogueService.end()
			return not want_option
		DialogueService.advance()
	return false


func exercise() -> void:
	SaveService.save_dir = "user://traveler-route-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await settle(60)
	var locale := OS.get_environment("ECHOES_TRAVELER_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	SceneFlow.begin_new_game({"name": "Traveler fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	DialogueService.end()
	var story := Journal.case_status(&"case_door")
	if not await go(&"greyford_harbour", &"office_front"):
		expect(false, "arrived at Greyford harbour")
		finish()
		return
	expect(Inventory.money == 20 and WorldMap.route_to("st_carrow", "ferry").is_empty(), "fresh traveler starts on £20 and the ferry is genuinely out of service")
	expect(agatha_offer(true) and Livelihood.active.count(&"ferry_engine") == 1, "Agatha gives the real repair without asking for main-story progress")
	expect(agatha_offer(false), "the job isn't offered again while active")
	# Exact action used by the jobs board's Abandon button; no synthetic flag writes.
	Livelihood.abandon(&"ferry_engine")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"greyford_harbour"), "the abandoned state survives a real save/load")
	expect(not Livelihood.active.has(&"ferry_engine") and agatha_offer(true), "after abandoning and reloading, Agatha can give the same task again")
	await place_here(Vector2(360, 141))
	expect(is_instance_valid(current_player()._focused) and current_player()._focused.interaction_id == &"repair_ferry_engine", "approach the ferry's existing engine spot")
	await key(KEY_E)
	var repair := game.repair as RepairMinigame
	expect(repair._active and repair.job_id == &"ferry_engine", "the repair gauge is launched through E")
	if not repair._active:
		finish()
		return
	await key(KEY_ESCAPE)
	expect(not repair._active and Livelihood.active.has(&"ferry_engine") and not GameState.has_flag(&"ferry.running") and Inventory.money == 20,
		"cancelling pays nothing, but the engine can be retried")
	await key(KEY_E)
	expect(repair._active, "repair reopens without taking the job again")
	for i in repair._needed:
		repair._needle = repair._zone_center
		await key(KEY_E)
	expect(not repair._active and Inventory.money == 35 and GameState.has_flag(&"ferry.running"), "four timed inputs fix the ferry and earn one £15 payment")
	expect(agatha_offer(false) and not Livelihood.can_take(&"ferry_engine"), "a finished repair is never reissued or repaid")
	await place_here(Vector2(408, 259))
	await key(KEY_E)
	var chart := game.world_map as WorldMapScreen
	expect(chart.is_open() and chart.mode == "ferry" and not chart._root.depart.disabled, "real ferry ticket board became available")
	await key(KEY_E)
	if not await entered(&"st_carrow"):
		expect(false, "board → St Carrow")
		finish()
		return
	expect(Inventory.money == 27 and WorldMap.city_of(SceneFlow.current_location.location_id) == "st_carrow", "the island trip costs £8")
	await walk(&"move_down", 11)
	await walk(&"move_right", 15)
	expect(is_instance_valid(current_player()._focused) and current_player()._focused.interaction_id == &"use_carrow_ferry", "walk from the arrival pier to the return board")
	await key(KEY_E)
	expect(chart.is_open() and chart.mode == "ferry" and chart._root.ticket.text.contains(tr("TRAVEL_FREE_RETURN")), "return ticket clearly says free")
	await key(KEY_E)
	if not await entered(&"greyford_harbour") or not await go(&"greyford_airfield", &"passenger_gate"):
		expect(false, "return to mainland and enter the airfield fixture")
		finish()
		return
	expect(Inventory.money == 27, "the ferry did not charge for returning")
	await key(KEY_E)
	expect(chart.is_open() and chart.mode == "plane" and not chart._root.depart.disabled, "the same player's remaining budget covers the separate £15 flight")
	await key(KEY_E)
	if not await entered(&"ashbridge"):
		expect(false, "passenger flight reaches Ashbridge")
		finish()
		return
	expect(Inventory.money == 12, "one optional repair paid for both trips; £12 remains")
	expect(await entered(&"ashbridge") and SaveService.save_game() == OK and SaveService.load_game() and await entered(&"ashbridge"), "the shared travel progress persists after landing")
	# A last boat/plane missed on the eve of rent always leaves a way home.
	# Set the fixture clock; all booking and charges still go through the UI.
	WorldClock.from_dict({"day": 7, "minute": 21 * 60, "weather": "clear"})
	await key(KEY_E)
	expect(chart.is_open() and chart.mode == "plane" and chart._root.ticket.text.contains(tr("TRAVEL_FREE_RETURN")), "Ashbridge passenger gate offers a free way home")
	await key(KEY_E)
	if not await entered(&"greyford_airfield"):
		expect(false, "return to Greyford airfield")
		finish()
		return
	expect(Inventory.money == 12 and Journal.case_status(&"case_door") == story, "both trips return home without new charges or plot advancement")
	expect(WorldClock.day == 8 and Livelihood.rent_debt == 15 and Inventory.money == 12,
		"waiting for the free flight over rent day creates a bill without spending gear money")
	finish()
