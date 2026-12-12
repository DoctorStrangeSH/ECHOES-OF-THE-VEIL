extends Node
## Follow physical memory doors and check the last reconstruction pays a single bonus.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MEMORIES OK: " if ok else "MEMORIES FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func finish_dialogue() -> void:
	for i in 8:
		await get_tree().process_frame
	for i in 10:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
		await get_tree().process_frame
	DialogueService.end()


const SITES := [
	{"scene": &"memory_home", "door": "HomeDoor", "boss": &"boss.lodger.defeated", "case": "home",
		"evidence": [&"e_t_child_diary", &"e_t_eviction", &"e_t_neighbour"]},
	{"scene": &"memory_hospital", "door": "HospitalDoor", "boss": &"boss.matron.defeated", "case": "hospital",
		"evidence": [&"e_t_nurse_log", &"e_t_admissions", &"e_t_doctor"]},
	{"scene": &"memory_station", "door": "StationDoor", "boss": &"boss.stationmaster.defeated", "case": "station",
		"evidence": [&"e_t_station_log", &"e_t_letter", &"e_t_porter"]},
]


func from_ward(site: Dictionary) -> bool:
	var ward := SceneFlow.current_location as Location
	var door := ward.find_child(site.door, true, false) as DoorInteractable
	if door == null or not door.enabled:
		return false
	door.interact(ward.player)
	return await entered(site.scene)


func reconstruct_memory(site: Dictionary, accurate: bool) -> void:
	var room := SceneFlow.current_location as Location
	var inspect := room.find_child("Reconstruct", true, false) as InspectInteractable
	inspect.interact(room.player)
	await finish_dialogue()
	expect(not GameState.has_flag(StringName("site.%s.done" % site.case)), "reconstruction won't proceed without verdicts: %s" % site.case)
	for i in 3:
		var paper := room.find_child("Testimony%d" % (i + 1), true, false) as InspectInteractable
		if paper == null:
			expect(false, "physical testimony exists")
			return
		var evidence_id: StringName = site.evidence[i]
		var truth := String(Journal.evidence_defs[evidence_id]["truth"])
		var verdict := truth if accurate else ("edited" if truth != "edited" else "authentic")
		paper.interact(room.player)
		for j in 8:
			if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
				break
			DialogueService.advance()
			await get_tree().process_frame
		var picked := false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == "VERDICT_SAY_" + verdict.to_upper():
				DialogueService.choose(j)
				picked = true
				break
		await finish_dialogue()
		expect(picked and Journal.verdict_of(evidence_id) == verdict, "verdict comes from inspecting the evidence: %s" % evidence_id)
	inspect.interact(room.player)
	await finish_dialogue()
	var result := "true" if accurate else "distorted"
	expect(GameState.has_flag(StringName("site.%s.%s" % [site.case, result])), "reconstruction follows the chosen verdicts: %s" % site.case)


func memory_marker() -> String:
	var guide := QuestGuide.target(&"case_index")
	var marker := QuestGuide.world_target(SceneFlow.current_location, guide)
	return String(marker.name) if marker != null else ""


func exercise() -> void:
	SaveService.save_dir = "user://memories-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Memories fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"act.act4")
	GameState.set_flag(&"ward.open")
	Journal.start_case(&"case_index")
	Journal.set_case_stage(&"case_index", &"sites")
	SceneFlow.travel(&"echo_ward", &"gate")
	if not await entered(&"echo_ward"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	expect(memory_marker() == "HospitalDoor", "detailed guidance initially marks an available memory")
	for i in SITES.size():
		var site: Dictionary = SITES[i]
		if not await from_ward(site):
			expect(false, "usable door to %s" % site.case)
			get_tree().quit(1)
			return
		await finish_dialogue()
		expect(memory_marker() == "", "no exit marker interrupts the current investigation: %s" % site.case)
		GameState.set_flag(site.boss)
		await get_tree().process_frame
		if i == 2:
			break
		await reconstruct_memory(site, true)
		var room := SceneFlow.current_location as Location
		var back := room.find_child("WayBack", true, false) as DoorInteractable
		back.interact(room.player)
		expect(await entered(&"echo_ward"), "normal return door: %s" % site.case)
		await finish_dialogue()
		var expected_door := "HospitalDoor" if i == 0 else "StationDoor"
		expect(memory_marker() == expected_door, "guidance skips completed rooms without forcing an order")
		expect(Journal.case_stage(&"case_index") == &"sites" and not GameState.has_flag(&"obj.case_index.true"),
			"no early bonus after %d memory rooms" % (i + 1))

	var checkpoint := SaveService.save_dir
	expect(SaveService.save_game() == OK, "saved before last reconstruction")
	var resonance := Inventory.resonance
	var standing := Society.get_standing(&"unwritten")
	await reconstruct_memory(SITES[2], true)
	expect(Journal.case_stage(&"case_index") == &"index", "any order works, including the station last")
	expect(GameState.has_flag(&"obj.case_index.true") and Inventory.resonance == resonance + 7 and Society.get_standing(&"unwritten") == standing + 1,
		"the final true memory earns its 2 resonance plus the 5-resonance and reputation bonus")
	SaveService.save_dir = checkpoint + "-completed"
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"memory_station"), "saved all three accurate memories")
	await finish_dialogue()
	var room := SceneFlow.current_location as Location
	(room.find_child("Reconstruct", true, false) as InspectInteractable).interact(room.player)
	await finish_dialogue()
	expect(Inventory.resonance == resonance + 7 and Society.get_standing(&"unwritten") == standing + 1, "reloading and re-examining grants nothing extra")

	SaveService.save_dir = checkpoint
	expect(SaveService.load_game() and await entered(&"memory_station"), "reloaded the earlier checkpoint")
	await finish_dialogue()
	await reconstruct_memory(SITES[2], false)
	expect(Journal.case_stage(&"case_index") == &"index", "a distorted memory does not block the case")
	expect(not GameState.has_flag(&"obj.case_index.true") and Inventory.resonance == resonance and Society.get_standing(&"unwritten") == standing,
		"wrong verdicts do not auto-correct or qualify for the bonus")
	print("MEMORY NIGHTS: %d failed" % failed)
	get_tree().quit(int(failed > 0))
