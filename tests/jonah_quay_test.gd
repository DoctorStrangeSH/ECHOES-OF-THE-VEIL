extends Node
## Plays the original bond decision and both branches of the harbour visit.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const JONAH := &"jonah_rook"
var failed := 0
var checks := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> bool:
	failed += int(not ok)
	checks += 1
	print(("QUAY OK: " if ok else "QUAY FAIL: ") + label)
	return ok


func finish() -> void:
	print("JONAH QUAY: %d checks, %d failed" % [checks, failed])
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


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var positive := pl.position[axis] < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 480:
		if (pl.position[axis] >= target) if positive else (pl.position[axis] <= target):
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 8:
		await get_tree().physics_frame


func focus(pl: Player, id: StringName) -> bool:
	for i in 8:
		await get_tree().physics_frame
	return is_instance_valid(pl._focused) and pl._focused.interaction_id == id


func exercise() -> void:
	SaveService.save_dir = "user://jonah-quay-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await frames(35)
	var locale := OS.get_environment("ECHOES_QUAY_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	for key in ["JONAH_QUAY_INVITE", "JONAH_QUAY_FRIEND", "JONAH_QUAY_ROMANCE", "JONAH_QUAY_FRIEND_AGAIN", "JONAH_QUAY_ROMANCE_AGAIN"]:
		expect(tr(key) != key, "localized " + key)
	SceneFlow.begin_new_game({"name": "Harbour fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "enter starting street")
		finish()
		return
	GameState.set_flag(&"met.jonah_rook")
	GameState.set_flag(&"bond.jonah_rook.2")
	Journal.add_evidence(&"e_rook_note")
	WorldClock.wait_until_hour(23)
	expect(NpcRegistry.resolve(JONAH).is_empty(), "without the bond decision Jonah does not appear late")
	var stage := Journal.case_stage(&"case_eleventh")
	Party.set_companion(JONAH)
	Party.add_bond(JONAH, 100)
	expect(SaveService.save_game(2) == OK, "save before the existing decision")
	for romance in [false, true]:
		if not SaveService.load_game(2) or not await entered(&"greyford_block"):
			expect(false, "restore pre-choice camp state")
			break
		DialogueService.start(&"camp_jonah", {"npc": JONAH})
		expect(pick("HEART_JONAH_3_ASK"), "existing bond scene opens")
		expect(pick("HEART_JONAH_3_MORE" if romance else "HEART_JONAH_3_FRIEND"), "choose the original relationship response")
		for i in 3:
			if line() == "JONAH_QUAY_INVITE":
				break
			DialogueService.advance()
		expect(line() == "JONAH_QUAY_INVITE", "both paths give the same no-pressure harbour invitation")
		expect(GameState.has_flag(&"romance.jonah_rook") == romance, "only an explicit romance choice sets romance")
		expect(NpcRegistry.resolve(JONAH).is_empty(), "a travelling Jonah does not duplicate at the harbour")
		expect(pick("CAMP_GO_HOME"), "ordinary camp dismissal still works")
		DialogueService.end()
		WorldClock.wait_until_hour(15)
		expect(NpcRegistry.resolve(JONAH).get("scene") == "rook_shop", "afternoon work and story errands stay at the shop")
		WorldClock.wait_until_hour(20)
		expect(NpcRegistry.resolve(JONAH).get("scene") == "greyford_block", "usual evening availability stays intact")
		WorldClock.wait_until_hour(23)
		if not await travel(&"greyford_harbour", &"office_front"):
			expect(false, "enter real harbour")
			break
		var pl := room().player
		var origin: Vector2 = room().global_position - pl.get_parent().global_position
		await walk_axis(pl, 1, origin.y + 296)
		await walk_axis(pl, 0, origin.x + 510)
		expect(await focus(pl, &"talk_jonah_rook"), "ordinary walking reaches the late harbour talk from the office entrance")
		expect(talk(JONAH) and pick("JONAH_QUAY_LISTEN") and pick("JONAH_QUAY_LATER"), "the harbour meeting is walk-away optional")
		expect(not GameState.has_flag(&"jonah.quay_listened"), "leaving does not pretend the conversation happened")
		DialogueService.end()
		expect(talk(JONAH) and pick("JONAH_QUAY_LISTEN") and pick("JONAH_QUAY_ROMANCE_ACCEPT" if romance else "JONAH_QUAY_FRIEND_ACCEPT"), "actual resident honors the chosen relationship")
		expect(line() == ("JONAH_QUAY_ROMANCE" if romance else "JONAH_QUAY_FRIEND"), "the two routes get different dialogue")
		expect(GameState.has_flag(&"jonah.quay_listened"), "the finished conversation is remembered")
		DialogueService.end()
		var day := WorldClock.day
		WorldClock.sleep_until_hour(23)
		expect(WorldClock.day > day and SaveService.save_game() == OK and SaveService.load_game() and await entered(&"greyford_harbour"), "a night and a reload preserve the scene")
		expect(talk(JONAH) and pick("JONAH_QUAY_RETURN"), "Jonah is still available for an ongoing visit")
		expect(line() == ("JONAH_QUAY_ROMANCE_AGAIN" if romance else "JONAH_QUAY_FRIEND_AGAIN"), "repeat visit remembers friendship or romance")
		expect(Journal.case_stage(&"case_eleventh") == stage, "the visit did not gate the main case")
		DialogueService.end()
	finish()
