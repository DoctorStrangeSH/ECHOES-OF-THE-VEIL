extends Node
## Plays the existing side case through the scene radio, real residents and
## the working harbour register. Deliberately saves before a public decision.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const CASE := &"case_last_broadcast"
var failed := 0
var checks := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> bool:
	failed += int(not ok)
	checks += 1
	print(("BOAT OK: " if ok else "BOAT FAIL: ") + label)
	return ok


func finish() -> void:
	print("BREAD BOAT: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func room() -> Location:
	return SceneFlow.current_location as Location


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func entered(id: StringName) -> bool:
	for i in 420:
		if room() != null and room().location_id == id and not SceneFlow.is_transitioning:
			await frames(10)
			return true
		await get_tree().process_frame
	return false


func travel(id: StringName, spawn := &"entrance") -> bool:
	DialogueService.end()
	SceneFlow.travel(id, spawn)
	return await entered(id)


func visit(name_: String) -> bool:
	var use := room().get_node_or_null("Entities/" + name_) as Interactable
	if use == null or not use.enabled:
		return false
	use.interact(room().player)
	return DialogueService.is_active


func talk(id: StringName) -> bool:
	var npc := room()._npcs.get(id) as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(room().player)
	return DialogueService.is_active


func pick(key: String) -> bool:
	for step in 12:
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


func line() -> String:
	return String(DialogueService._node.get("text", ""))


func prop_is_visible(name_: String) -> bool:
	var node := room().get_node_or_null("Entities/" + name_) as CanvasItem
	return node != null and node.visible


func exercise() -> void:
	SaveService.save_dir = "user://bread-boat-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await frames(35)
	var locale := OS.get_environment("ECHOES_BOAT_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	SceneFlow.begin_new_game({"name": "Recording fixture"})
	if not expect(await entered(&"greyford_block"), "fresh profile starts with the main case independent of the radio"):
		finish()
		return
	var before := Journal.case_stage(&"case_eleventh")
	WorldClock.wait_until_hour(13)
	if not expect(await travel(&"cafe"), "the open Mooring can be entered in daytime"):
		finish()
		return
	expect(not prop_is_visible("SongSheet") and not prop_is_visible("ListeningEnvelope"), "neither ending decoration is present before the case")
	expect(visit("CafeRadioLook") and pick("BOAT_ACCEPT"), "actual radio starts the optional investigation")
	if not await travel(&"bakery"):
		expect(false, "enter bakery")
		finish()
		return
	expect(talk(&"martha_pell") and pick("BOAT_ASK_MARTHA") and GameState.has_flag(&"air.martha"), "Martha gives the first half of the radio call")
	if not await travel(&"greyford_harbour", &"office_front"):
		expect(false, "arrive at the harbour")
		finish()
		return
	expect(talk(&"nell_goodwin") and pick("BOAT_ASK_NELL") and GameState.has_flag(&"air.nell") and Journal.case_stage(CASE) == &"dial", "Nell gives the other half and asks for a private first listen")
	if not await travel(&"harbour_office"):
		expect(false, "enter harbour office")
		finish()
		return
	expect(visit("PilotLog") and line() == "OFFICE_OPEN", "the dispatch book gives context without locking the case behind office work")
	if not await travel(&"cafe"):
		expect(false, "return to cafe")
		finish()
		return
	expect(visit("CafeRadioLook") and line() == "BOAT_EARLY", "daytime radio does not play the dusk transmission early")
	DialogueService.end()
	WorldClock.wait_until_hour(18)
	expect(visit("CafeRadioLook") and pick("BOAT_SHORT") and line() == "BOAT_WRONG", "a wrong signal can be retried without losing progress")
	expect(pick("BOAT_LONG") and Journal.case_stage(CASE) == &"decision", "correct signal saves the recording before the decision")
	expect(pick("BOAT_STOP"), "the player can leave the decision open")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "the undecided recording survives save and load inside the cafe")
	WorldClock.wait_until_hour(13)
	expect(visit("CafeRadioLook") and line() == "BOAT_DECIDE" and pick("BOAT_STOP"), "the saved tape can be reconsidered in daylight without solving the dial again")
	expect(SaveService.save_game(1) == OK, "store a common checkpoint before the three endings")

	await direct_ending(false)
	await direct_ending(true)
	if not expect(SaveService.load_game(1) and await entered(&"cafe"), "restore the same pre-choice checkpoint"):
		finish()
		return
	expect(visit("CafeRadioLook") and pick("BOAT_NELL_FIRST") and Journal.case_stage(CASE) == &"permission", "Nell-first keeps the case open and the recording off the speaker")
	if not await travel(&"greyford_harbour", &"office_front"):
		expect(false, "take the recording to Nell")
		finish()
		return
	expect(talk(&"nell_goodwin") and pick("BOAT_ASK_PERMISSION") and line() == "BOAT_NELL_HEARS", "Nell actually listens before being asked about singing")
	expect(pick("BOAT_WAIT_ON_IT") and Journal.case_stage(CASE) == &"permission", "postponing her answer does not publish or lock anything")
	expect(pick("BOAT_ASK_PERMISSION") and pick("BOAT_ASK_SONG") and Journal.case_stage(CASE) == &"reprise", "Nell agrees to share only the song")
	DialogueService.end()
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"greyford_harbour"), "the agreement survives a harbour save")
	if not await travel(&"cafe"):
		expect(false, "walk the recording route back to the cafe")
		finish()
		return
	expect(visit("CafeRadioLook") and line() == "BOAT_REPRISE_TONIGHT", "the reprise waits for the actual evening gathering")
	DialogueService.end()
	WorldClock.wait_until_hour(18)
	await frames(25)
	expect(room()._npcs.has(&"nell_goodwin") and room()._npcs.has(&"martha_pell"), "two residents actually gather in the cafe for the reprise")
	expect(visit("CafeRadioLook") and pick("BOAT_REPRISE_PLAY") and StoryRules.evaluate({"quest_outcome":[CASE,"reprise"]}), "third ending plays the song, not the private tape")
	DialogueService.end()
	WorldClock.sleep_until_hour(18)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "the song-only ending survives the next evening and reload")
	expect(prop_is_visible("SongSheet") and not prop_is_visible("ListeningEnvelope") and visit("BroadcastMemento") and line() == "BOAT_MEMENTO_REPRISE", "the cafe displays a lyric sheet with no names or transcription")
	DialogueService.end()
	expect(talk(&"nell_goodwin") and pick("BOAT_AFTER") and line() == "BOAT_NELL_REPRISE", "Nell remembers the song-only choice outside the fish stall")
	expect(Journal.case_stage(&"case_eleventh") == before and not GameState.has_flag(&"air.correction"), "the campaign and optional formal correction are not changed by the recording")
	finish()


func direct_ending(public: bool) -> void:
	if not expect(SaveService.load_game(1) and await entered(&"cafe"), "restore undecided tape for direct ending"):
		return
	var outcome := "public" if public else "private"
	var answer := "BOAT_SHARE" if public else "BOAT_KEEP"
	expect(visit("CafeRadioLook") and pick(answer) and StoryRules.evaluate({"quest_outcome":[CASE,outcome]}), "original %s ending is still reachable" % outcome)
	DialogueService.end()
	WorldClock.sleep_until_hour(18)
	await frames(20)
	expect(prop_is_visible("SongSheet") == public and prop_is_visible("ListeningEnvelope") != public and visit("BroadcastMemento") and line() == ("BOAT_MEMENTO_PUBLIC" if public else "BOAT_MEMENTO_PRIVATE"), "only the right object and text appear for " + outcome)
	expect(room()._npcs.has(&"nell_goodwin") != public and room()._npcs.has(&"martha_pell") == public, "the next evening has the right visitor for " + outcome)
	DialogueService.end()
