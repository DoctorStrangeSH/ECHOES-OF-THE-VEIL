extends Node
## A day outside the investigation: actual rooms, scheduled people, both outcomes
## of an optional errand, a night in between, and loading before/after the reward.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0
var checks := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	failed += int(not ok)
	print(("DAY OK: " if ok else "DAY FAIL: ") + label)

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			await frames(10)
			return true
		await get_tree().process_frame
	expect(false, "arrived at " + String(id))
	return false

func room() -> Location:
	return SceneFlow.current_location as Location

func door(node_id: String, destination: StringName) -> bool:
	var use := room().get_node("Entities/" + node_id) as DoorInteractable
	if not use.enabled:
		expect(false, node_id + " should be open")
		return false
	use.interact(room().player)
	return await entered(destination)

func walk_right(x: float) -> void:
	var pl := room().player
	var origin := room().entities.global_position.x
	var target := origin + x
	Input.action_press(&"move_right")
	for i in 650:
		if pl.global_position.x >= target:
			break
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	expect(absf(pl.global_position.x - target) < 6.0 and room().location_id == &"market_street",
		"walked along the shop pavement in the continuous exterior")

func talk(id: StringName) -> bool:
	var npc := room()._npcs.get(id) as Npc
	if not is_instance_valid(npc):
		expect(false, String(id) + " is present")
		return false
	npc._talk.interact(room().player)
	return DialogueService.is_active

func pick(key: String) -> bool:
	for step in 8:
		if not DialogueService.is_active:
			return false
		for i in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[i].get("text") == key:
				DialogueService.choose(i)
				return true
		if not DialogueService._visible_choices.is_empty():
			return false
		DialogueService.advance()
	return false

func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await frames(2)
	event = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	Input.parse_input_event(event)
	await frames(3)


func wait_screen() -> WaitMenu:
	for child in get_tree().root.find_children("*", "WaitMenu", true, false):
		if child is WaitMenu:
			return child as WaitMenu
	return null


func exercise() -> void:
	SaveService.save_dir = "user://greyford-day-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await frames(35)
	SceneFlow.begin_new_game({"name": "Neighbourhood fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	SceneFlow.travel(&"market_street", &"bakery_front")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	expect(SceneFlow.open_world != null and not (room().get_node("Entities/CafeDoor") as DoorInteractable).enabled,
		"one connected shopping street, café closed before noon")
	var hours := room().get_node("Entities/CafeHours") as InspectInteractable
	expect(hours.enabled and hours.lines == PackedStringArray(["DAY_CAFE_HOURS"]),
		"the locked door has readable opening hours rather than an absent prompt")
	expect(talk(&"lou_ferrante") and DialogueService._node.get("text") == "DAY_LOU_OPENING",
		"Lou prepares to open in the street")
	expect(not pick("MARKET_BUY") and not pick("DAY_DELIVER_PARCEL"), "no café checkout or handoff outdoors")
	DialogueService.end()
	if not await door("BakeryDoor", &"bakery"):
		get_tree().quit(1)
		return
	expect(talk(&"martha_pell") and pick("DAY_ASK_PARCEL") and pick("DAY_DECLINE_PARCEL"), "Martha's morning request is optional")
	expect(not GameState.has_flag(&"neighbour.parcel_taken"), "declining does not create an errand")
	expect(pick("DAY_ASK_PARCEL") and pick("DAY_ACCEPT_PARCEL"), "the player can volunteer without investigating")
	DialogueService.end()
	expect(Inventory.has(&"mooring_bread_basket"), "the basket is a visible item, not just a dialogue flag")
	if not await door("ExitDoor", &"market_street"):
		get_tree().quit(1)
		return
	await walk_right(618.0)
	if not await door("GymDoor", &"gym"):
		get_tree().quit(1)
		return
	expect(NpcRegistry.resolve(&"sol_okafor").get("anchor") == "coach" and room()._npcs.has(&"gym_runner"),
		"morning training has a coach and runner")
	var morning_day := WorldClock.day
	await press_key(KEY_T)
	var wait_menu := wait_screen()
	expect(wait_menu != null and wait_menu.is_open(), "T opens the real wait menu")
	if wait_menu == null or not wait_menu.is_open():
		get_tree().quit(1)
		return
	expect((wait_menu._box.get_child(1) as Button).text == tr("WAIT_NOON"), "noon is the closest listed destination")
	await press_key(KEY_ENTER)
	await frames(12)
	expect(WorldClock.get_hour() == 12 and WorldClock.day == morning_day and not wait_menu.is_open(),
		"choosing noon through the UI stays on the same day")
	await press_key(KEY_T)
	expect(wait_menu.is_open() and (wait_menu._box.get_child(1) as Button).text == tr("WAIT_EVENING"),
		"at noon, evening returns as the closest destination")
	await press_key(KEY_ESCAPE)
	expect(room()._npcs.has(&"gym_boxer") and NpcRegistry.resolve(&"sol_okafor").get("anchor") == "coach_strength",
		"the gym changes as the afternoon starts")
	if not await door("ExitDoor", &"market_street"):
		get_tree().quit(1)
		return
	expect(not room()._npcs.has(&"lou_ferrante"), "Lou has left his street post")
	expect(not (room().get_node("Entities/CafeHours") as InspectInteractable).enabled
		and (room().get_node("Entities/CafeDoor") as DoorInteractable).enabled, "at noon the sign yields to the real door")
	SceneFlow.travel(&"greyford_park", &"from_town")
	if not await entered(&"greyford_park"):
		get_tree().quit(1)
		return
	expect(room()._npcs.has(&"kid_hoops") and room()._npcs.has(&"park_keeper"),
		"both evening café regulars are at their park activities before supper")
	SceneFlow.travel(&"market_street", &"cafe_front")
	if not await entered(&"market_street") or not await door("CafeDoor", &"cafe"):
		get_tree().quit(1)
		return
	var before := Inventory.money
	var trust := GameState.get_relationship(&"lou_ferrante")
	var tea := Inventory.count(&"tea_flask")
	expect(SaveService.save_game() == OK, "saved with the basket still undelivered")
	expect(talk(&"lou_ferrante") and pick("DAY_DELIVER_PARCEL") and pick("DAY_TAKE_WAGE"), "the player can take the wage instead")
	DialogueService.end()
	expect(Inventory.money == before + 3 and not Inventory.has(&"mooring_bread_basket") and not GameState.has_flag(&"neighbour.parcel_shared"), "paid ending pays full wage and does not promise tea")
	expect(talk(&"lou_ferrante") and not pick("DAY_DELIVER_PARCEL"), "duplicate wage is unavailable")
	DialogueService.end()
	if not SaveService.load_game() or not await entered(&"cafe"):
		get_tree().quit(1)
		return
	expect(talk(&"lou_ferrante") and pick("DAY_DELIVER_PARCEL") and pick("DAY_SHARE_WAGE"), "the alternate choice puts the wage towards the night crew's tea")
	DialogueService.end()
	expect(Inventory.money == before and GameState.get_relationship(&"lou_ferrante") == trust + 1,
		"shared wages trade money for trust")
	expect(talk(&"lou_ferrante") and not pick("DAY_ASK_NIGHT_SHIFT") and Inventory.count(&"tea_flask") == tea,
		"the result cannot be claimed in advance")
	DialogueService.end()
	WorldClock.wait_until_hour(19)
	await frames(12)
	expect(room()._npcs.has(&"kid_hoops") and room()._npcs.has(&"park_keeper") and room()._npcs.has(&"gym_runner"),
		"three residents wind down in the café after daytime activities")
	expect(talk(&"gym_runner") and DialogueService._node.get("text") == "DAY_RUNNER_CAFE",
		"the runner has a different evening conversation")
	DialogueService.end()
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"),
		"saved and reloaded before the crew comes off shift")
	WorldClock.sleep_until_hour(14)
	await frames(12)
	expect(talk(&"lou_ferrante") and pick("DAY_ASK_NIGHT_SHIFT") and DialogueService._node.get("text") == "DAY_LOU_THANKS",
		"next afternoon Lou remembers and reports what happened")
	DialogueService.end()
	expect(Inventory.count(&"tea_flask") == tea + 1 and Inventory.money == before, "the thanks includes one actual flask")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"),
		"the reward and completion survive loading")
	expect(talk(&"lou_ferrante") and not pick("DAY_ASK_NIGHT_SHIFT") and Inventory.count(&"tea_flask") == tea + 1,
		"the reward cannot be duplicated after loading")
	DialogueService.end()
	# A town route with no story progress should not lose tomorrow's activities
	# because the default time in the evening is already behind the player.
	var story_status := Journal.case_status(&"case_door")
	var day_before := WorldClock.day
	WorldClock.wait_until_hour(19)
	await press_key(KEY_T)
	expect(wait_menu.is_open() and (wait_menu._box.get_child(1) as Button).text == tr("WAIT_NIGHT"),
		"at 19:00 the nearest choice is tonight, not tomorrow evening")
	expect((wait_menu._box.get_child(2) as Button).text == (tr("WAIT_TOMORROW") % tr("WAIT_MORNING")),
		"the morning after midnight is labelled tomorrow")
	await press_key(KEY_ENTER)
	expect(WorldClock.get_hour() == 22 and WorldClock.day == day_before, "Enter reaches tonight without skipping a day")
	await press_key(KEY_T)
	expect(wait_menu.is_open() and (wait_menu._box.get_child(1) as Button).text == (tr("WAIT_TOMORROW") % tr("WAIT_MORNING")),
		"at 22:00 tomorrow morning is first, not another full day of waiting")
	await press_key(KEY_ENTER)
	expect(WorldClock.get_hour() == 7 and WorldClock.day == day_before + 1 and not wait_menu.is_open(),
		"Enter reaches tomorrow morning and only advances the date once")
	expect(Journal.case_status(&"case_door") == story_status, "a complete optional day did not advance the main case")
	print("GREYFORD DAY: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))
