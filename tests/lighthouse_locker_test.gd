extends Node
## Reach the breakwater clue with no archive key and verify the alternative source.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const CASE := &"case_lighthouse"
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("LIGHTHOUSE OK: " if ok else "LIGHTHOUSE FAIL: ") + label)
	failed += int(not ok)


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
	room.player.place(watch.global_position + Vector2(0, 10), Vector2.UP)
	expect(await focus(room.player, &"watch_the_light"), "the breakwater watch has physical focus")
	await use_key()
	expect(DialogueService._node.get("text") == "LH_WATCH_WAIT" and not locker.enabled,
		"daylight neither grants the clue nor unlocks the locker")
	await finish_dialogue()
	WorldClock.wait_until_hour(23)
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
	DialogueService.start(&"hester", {"npc": &"hester_ashby"})
	expect(await pick("HESTER_ANSWER") and await pick("HESTER_SAY_REAL"), "local evidence opens the existing ending without an archive key")
	await finish_dialogue()
	expect(Journal.cases[CASE].get("outcome") == "remembered" and GameState.has_flag(&"world.lamp_counts"),
		"Hester’s decision still has the same world consequence")
	print("LIGHTHOUSE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
