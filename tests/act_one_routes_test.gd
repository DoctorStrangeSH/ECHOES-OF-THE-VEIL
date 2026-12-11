extends Node
## Real dialogues, deadlines, on-map tram interaction and deduction APIs.
## The two failures are deliberately seeded, not a scripted full campaign.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("ACT I OK: " if ok else "ACT I FAIL: ") + label)
	failed += int(not ok)


func choose_current(key: String) -> bool:
	for i in 12:
		if not DialogueService.is_active:
			return false
		for j in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[j].get("text") == key:
				DialogueService.choose(j)
				return true
		if not DialogueService._visible_choices.is_empty():
			break
		DialogueService.advance()
	return false


func choose_line(dialogue: StringName, key: String) -> bool:
	DialogueService.start(dialogue)
	var ok := choose_current(key)
	DialogueService.end()
	return ok


func exercise() -> void:
	SaveService.save_dir = "user://act-one-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Route fixture"})
	for i in 240:
		await get_tree().process_frame
		if SceneFlow.current_location is Location and not SceneFlow.is_transitioning:
			break
	DialogueService.end()
	var stop := SceneFlow.current_location.find_child("GhostTramStopUse", true, false) as Interactable
	Journal.complete_case(&"case_door", &"reported")
	Journal.start_case(&"case_two_maps")
	WorldClock.minute_of_day = 23 * 60
	WorldClock._set_weather("clear")
	WorldClock._check_period()
	await get_tree().process_frame
	expect(stop != null and not stop.can_interact(null), "a dry night alone does not open the tram")
	GameState.set_flag(&"met.jonah_rook")
	DialogueService.start(&"jonah")
	for i in 7:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
	DialogueService.end()
	await get_tree().process_frame
	expect(Journal.case_status(&"case_rosalind") == Journal.STATUS_ACTIVE and stop != null and stop.can_interact(null), "Jonah opens the actual tram stop on a clear night")
	WorldClock.minute_of_day = 12 * 60
	WorldClock._check_period()
	await get_tree().process_frame
	expect(stop != null and not stop.can_interact(null), "ordinary dry noon does not make the tram appear")
	WorldClock.wait_until_hour(18)
	await get_tree().process_frame
	expect(stop != null and stop.can_interact(null) and QuestGuide.when_ok(QuestGuide.target(&"case_rosalind")), "stop and guide both allow a dry evening")
	WorldClock.wait_until_hour(12)
	await get_tree().process_frame
	WorldClock._set_weather("rain")
	await get_tree().process_frame
	expect(stop != null and stop.can_interact(null), "rain is a real alternative to dusk")

	GameState.set_flag(&"met.dana_pike")
	GameState.set_flag(&"met.theo_marsh")
	Journal.start_case(&"case_storeroom")
	Journal.start_case(&"case_larger_house")
	Journal.set_case_stage(&"case_larger_house", &"room")
	WorldClock.advance_minutes(6 * WorldClock.MINUTES_PER_DAY)
	expect(Journal.case_status(&"case_storeroom") == Journal.STATUS_FAILED and Journal.case_status(&"case_larger_house") == Journal.STATUS_FAILED, "both genuine deadlines fail")
	expect(not Journal.can_form(&"incidents_share_mark"), "the clock never gives cameos or clues for free")
	expect(QuestGuide.target(&"case_two_maps").get("npc", "") == "dana_pike", "guide does not send the player into the bricked storeroom")
	expect(choose_line(&"pike", "PIKE_ASK_SEALED_STORE"), "Pike's real dialogue offers the old permit")
	expect(Journal.has_evidence(&"e_sealed_store_permit") and not Journal.can_form(&"incidents_share_mark"), "one record is not a pattern")
	expect(QuestGuide.target(&"case_two_maps").get("npc", "") == "theo_marsh", "the completed lead is replaced by Theo")
	expect(choose_line(&"theo", "THEO_ASK_RUBBING"), "Theo's dialogue offers the independent rubbing")
	expect(Journal.independent_sources(&"incidents_share_mark") == 2 and Journal.form_hypothesis(&"incidents_share_mark"), "two independent recovery clues make a valid deduction")
	expect(QuestGuide.target(&"case_two_maps").get("npc", "") == "theo_marsh", "the missing room no longer blocks the map")
	expect(choose_line(&"theo", "THEO_ASK_CLOSED_MAP") and Journal.has_evidence(&"e_two_maps"), "Theo hands over the same map, not a free stage switch")
	WorldClock.wait_until_hour(23)
	await get_tree().process_frame
	var late_guide := QuestGuide.target(&"case_two_maps")
	expect(late_guide.get("scene") == "rented_room" and late_guide.get("node") == "DeskNote",
		"when Mara is away, the guide sends the player to the real desk note")
	var rented := (load("res://scenes/locations/rented_room.tscn") as PackedScene).instantiate()
	var desk := rented.find_child("DeskNote", true, false) as InspectInteractable
	if desk != null:
		desk.interact(null)
		for i in 8:
			if not DialogueService.is_active:
				break
			DialogueService.advance()
		DialogueService.end()
	expect(Journal.has_evidence(&"e_landlord_note") and Journal.can_form(&"halloway_drew_map"),
		"reading the desk note is sufficient without talking to Mara")
	rented.free()
	# Reset just the optional evidence to check Mara's independent route.
	Journal.found.erase(&"e_landlord_note")
	WorldClock.wait_until_hour(13)
	await get_tree().process_frame
	expect(QuestGuide.target(&"case_two_maps").get("npc", "") == "mara_venn", "handwriting sends players to a real remaining source")
	GameState.set_flag(&"met.mara_venn")
	expect(choose_line(&"mara", "MARA_ASK_HAND"), "Mara's dialogue supplies a comparison")
	expect(QuestGuide.target(&"case_two_maps").get("note", "") == "GUIDE_NOTE_LINK" and Journal.form_hypothesis(&"halloway_drew_map"),
		"journal invites deduction instead of revealing the author")
	expect(Journal.case_status(&"case_storeroom") == Journal.STATUS_FAILED and Journal.case_status(&"case_larger_house") == Journal.STATUS_FAILED
		and Journal.case_stage(&"case_two_maps") == &"turn", "main story continues without reversing side-case consequences")
	GameState.set_flag(&"met.edda_halloway")
	DialogueService.start(&"halloway")
	expect(choose_current("HALLOWAY_SHOW_MAP") and choose_current("HALLOWAY_MAP_KEEP"), "the original final choice still works in dialogue")
	DialogueService.end()
	expect(StoryRules.evaluate({"quest_outcome": ["case_two_maps", "kept"]}), "Act I closes with the elected consequence")
	print("ACT I ROUTES: %d failed" % failed)
	get_tree().quit(int(failed > 0))
