extends Node
## Reach the breakwater clue with no archive key and verify the alternative source.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const CASE := &"case_lighthouse"
var failed := 0
var checks := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("LIGHTHOUSE OK: " if ok else "LIGHTHOUSE FAIL: ") + label)
	failed += int(not ok)
	checks += 1


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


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


func finish_dialogue() -> void:
	for i in 12:
		if not DialogueService.is_active:
			return
		DialogueService.advance()
		await get_tree().process_frame


func pick(key: String) -> bool:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == key:
			DialogueService.choose(i)
			await get_tree().process_frame
			return true
	return false


func exercise() -> void:
	SaveService.save_dir = "user://lighthouse-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	var locale := OS.get_environment("ECHOES_LIGHTHOUSE_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	SceneFlow.begin_new_game({"name": "Lighthouse fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	SceneFlow.travel(&"lighthouse_point", &"from_greyford")
	if not await entered(&"lighthouse_point"):
		get_tree().quit(1)
		return
	WorldClock.wait_until_hour(15)
	DialogueService.start(&"hester", {"npc": &"hester_ashby"})
	for i in 6:
		if not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
		await get_tree().process_frame
	expect(await pick("HESTER_ASK_LIGHT"), "Hester introduces the existing case")
	await finish_dialogue()
	DialogueService.end()
	var room := SceneFlow.current_location as Location
	var watch := room.get_node("Entities/WatchTheLight") as InspectInteractable
	var locker := room.get_node("Entities/LifeboatLocker") as InspectInteractable
	var beacon := room.get_node_or_null("LighthouseBeacon") as LighthouseBeacon
	expect(beacon != null and not beacon.visible and not beacon.counting(), "the daytime lighthouse neither sweeps nor reveals the water lights")
	var seven := true
	for i in LighthouseBeacon.COUNT:
		var at_start := LighthouseBeacon.sample(i * LighthouseBeacon.SWEEP + 0.02, true)
		var at_end := LighthouseBeacon.sample((i + 1) * LighthouseBeacon.SWEEP - 0.02, true)
		seven = seven and at_start.x < at_end.x and at_start.z == 0.0 and at_end.z == 0.0
	var held := LighthouseBeacon.sample(LighthouseBeacon.COUNT * LighthouseBeacon.SWEEP + 0.75, true)
	var ordinary := LighthouseBeacon.sample(LighthouseBeacon.COUNT * LighthouseBeacon.SWEEP + 0.75, false)
	expect(seven and is_equal_approx(held.x, -0.46) and held.z > 0.9 and ordinary.z == 0.0 and LighthouseBeacon.WATER_LIGHTS.size() == 7,
		"seven visible sweeps lead to seven reflected lights only in the held pause")

	room.player.place(watch.global_position + Vector2(0, 10), Vector2.UP)
	expect(await focus(room.player, &"watch_the_light"), "the breakwater watch has physical focus")
	await use_key()
	expect(DialogueService._node.get("text") == "LH_WATCH_WAIT" and not locker.enabled,
		"daylight neither grants the clue nor unlocks the locker")
	await finish_dialogue()
	WorldClock.wait_until_hour(23)
	expect(beacon.visible and beacon.counting(), "the real scene is counting when the player starts the night watch")
	await use_key()
	await finish_dialogue()
	expect(Journal.has_evidence(&"e_flash_count") and Journal.case_stage(CASE) == &"registry",
		"the nighttime player interaction starts the registry search")
	expect(not GameState.has_flag(&"archive.key") and QuestGuide.target(CASE).get("node") == "LifeboatLocker",
		"with no key, the lead points to the usable breakwater alternative")
	DialogueService.start(&"hester", {"npc": &"hester_ashby"})
	expect(await pick("HESTER_ASK_REGISTER") and DialogueService._node.get("text") == "HESTER_REGISTER_LOCKER",
		"Hester mentions the local copy if the archive is locked")
	DialogueService.end()
	GameState.set_flag(&"archive.key")
	expect(QuestGuide.target(CASE).get("node") == "ShelvesLook", "with the key, the archive lead remains available")
	GameState.clear_flag(&"archive.key")
	room.player.place(locker.global_position + Vector2(0, 10), Vector2.UP)
	expect(await focus(room.player, &"inspect_lifeboat_locker"), "the physical locker can be reached")
	await use_key()
	expect(DialogueService._node.get("text") == "LOCKER_LOCKED", "the locker explains missing scrap")
	await finish_dialogue()
	var stock := Inventory.count(&"scrap") + 3
	Inventory.add(&"scrap", 3, false)
	await use_key()
	expect(await pick("LOCKER_LEAVE") and Inventory.count(&"scrap") == stock, "leaving costs nothing")
	await finish_dialogue()
	await use_key()
	expect(await pick("LOCKER_FORCE"), "the player chooses to spend scrap")
	await finish_dialogue()
	expect(Inventory.count(&"scrap") == stock - 3 and not locker.enabled, "the cost is exact and cannot be paid twice")
	expect(Journal.has_evidence(&"e_ship_register_lifeboat") and not Journal.has_evidence(&"e_ship_register")
		and Journal.case_stage(CASE) == &"answer", "journal preserves the distinct lifeboat source and advances the same case")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"lighthouse_point"),
		"the standalone side quest survives save and load")
	expect(Journal.has_evidence(&"e_ship_register_lifeboat") and Inventory.count(&"scrap") == stock - 3,
		"clue and expenditure both persist")
	for outcome: String in ["remembered", "rested", "relieved"]:
		var remember := outcome == "remembered"
		var handover := outcome == "relieved"
		if not remember:
			expect(SaveService.load_game() and await entered(&"lighthouse_point"), "reload the fork before choosing")
		var coins := Inventory.money
		var resonance := Inventory.resonance
		var relation := GameState.get_relationship(&"hester_ashby")
		var civic := Society.get_standing(&"civic")
		var unwritten := Society.get_standing(&"unwritten")
		var keepers := Society.get_standing(&"keepers")
		WorldClock.wait_until_hour(15)
		expect(await speak_to_hester(), "Hester is reachable on her afternoon route")
		expect(await pick("HESTER_ANSWER") and await pick("HESTER_SAY_REAL" if remember else ("HESTER_SAY_HANDOVER" if handover else "HESTER_SAY_FAULT")),
			"the local copy supports the %s decision without an archive key" % outcome)
		await finish_dialogue()
		expect(Journal.cases[CASE].get("outcome") == outcome
			and GameState.has_flag(&"world.lamp_counts") == remember and GameState.has_flag(&"world.lamp_quiet") != remember,
			"the choice changes what happens at the lighthouse")
		expect(SaveService.save_game(2) == OK and SaveService.load_game(2) and await entered(&"lighthouse_point"),
			"the completed choice survives a reload")
		WorldClock.wait_until_hour(23)
		room = SceneFlow.current_location as Location
		watch = room.get_node("Entities/WatchTheLight") as InspectInteractable
		beacon = room.get_node("LighthouseBeacon") as LighthouseBeacon
		expect(beacon.visible and beacon.counting() == remember, "the rendered beacon follows the reloaded %s outcome" % outcome)

		room.player.place(watch.global_position + Vector2(0, 10), Vector2.UP)
		expect(await focus(room.player, &"watch_the_light"), "the same breakwater can be revisited at night")
		await use_key()
		expect(DialogueService._node.get("text") == ("LH_WATCH_AFTER" if remember else ("LH_WATCH_HANDOVER" if handover else "LH_WATCH_QUIET")),
			"the nightly observation matches the saved decision")
		expect(is_instance_valid(room._npcs.get(&"hester_ashby")) == remember, "Hester only keeps her night watch if the light still counts")
		await finish_dialogue()
		WorldClock.wait_until_hour(15)
		expect(await speak_to_hester(), "daytime revisit reaches Hester on either branch")
		expect(await pick("HESTER_AFTER") and DialogueService._node.get("text") == ("HESTER_AFTER_REAL" if remember else ("HESTER_AFTER_HANDOVER" if handover else "HESTER_AFTER_FAULT")),
			"Hester’s follow-up reflects the actual ending")
		DialogueService.end()
		expect(await speak_to_hester() and not await pick("HESTER_ANSWER"), "the completed choice cannot be repeated")
		DialogueService.end()
		expect(Inventory.money == coins + (10 if outcome == "rested" else 0)
			and Inventory.resonance == resonance + (2 if remember else 0)
			and GameState.get_relationship(&"hester_ashby") == relation + (1 if outcome == "rested" else 2)
			and Society.get_standing(&"civic") == civic + int(outcome == "rested")
			and Society.get_standing(&"unwritten") == unwritten + int(remember)
			and Society.get_standing(&"keepers") == keepers + int(remember), "revisiting and loading never pays the choice twice")

		var ledger := room.get_node("Entities/WatchLedger") as InspectInteractable
		room.player.place(ledger.global_position + Vector2(0, 10), Vector2.UP)
		expect(await focus(room.player, &"inspect_lighthouse_ledger"), "the physical watch board is reachable in the %s aftermath" % outcome)
		await use_key()
		expect(DialogueService._node.get("text") == ("LH_LEDGER_KEEP" if remember else ("LH_LEDGER_HANDOVER" if handover else "LH_LEDGER_RELAY")),
			"the watch board contains the appropriate record")
		DialogueService.end()

	WorldClock.wait_until_hour(9)
	SceneFlow.travel(&"greyford_harbour", &"office_front")
	if await entered(&"greyford_harbour"):
		await get_tree().process_frame
		expect(await speak_to_hester() and DialogueService._node.get("text") == "HESTER_OFF_DUTY",
			"the handover moves Hester to the actual morning harbour, with a different meeting")
		DialogueService.end()
	else:
		expect(false, "get to the morning harbour")
	SceneFlow.travel(&"harbour_office", &"entrance")
	if await entered(&"harbour_office"):
		var office := SceneFlow.current_location as Location
		var register := office.get_node("Entities/ShipRegister") as InspectInteractable
		office.player.place(register.global_position + Vector2(0, 11), Vector2.UP)
		expect(await focus(office.player, &"inspect_ship_register"), "ordinary input can inspect the received log at the harbour office")
		await use_key()
		expect(DialogueService._node.get("text") == "LH_REGISTER_HANDOVER", "the receiving office also records the new handover")
	else:
		expect(false, "enter the harbour office after the handover")
	expect(Journal.cases[CASE].get("outcome") == "relieved", "the coastal coda does not overwrite the outcome")
	print("LIGHTHOUSE CHECKS: %d" % checks)

	print("LIGHTHOUSE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func speak_to_hester() -> bool:
	var place := SceneFlow.current_location as Location
	var npc := place._npcs.get(&"hester_ashby") as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(place.player)
	await get_tree().process_frame
	return DialogueService.current_id == &"hester"
