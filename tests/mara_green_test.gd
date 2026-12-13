extends Node
## Verifies both relationship paths and priority of the archive over an optional visit.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const MARA := &"mara_venn"
var failed := 0
var checks := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> bool:
	failed += int(not ok)
	checks += 1
	print(("GREEN OK: " if ok else "GREEN FAIL: ") + label)
	return ok


func finish() -> void:
	print("MARA GREEN: %d checks, %d failed" % [checks, failed])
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
	SaveService.save_dir = "user://mara-green-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await frames(35)
	var locale := OS.get_environment("ECHOES_GREEN_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	for key in ["MARA_GREEN_INVITE", "MARA_GREEN_FRIEND", "MARA_GREEN_ROMANCE", "MARA_GREEN_FRIEND_AGAIN", "MARA_GREEN_ROMANCE_AGAIN"]:
		expect(tr(key) != key, "localized " + key)
	SceneFlow.begin_new_game({"name": "Rowan fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "enter starting street")
		finish()
		return
	GameState.set_flag(&"met.mara_venn")
	GameState.set_flag(&"bond.mara_venn.2")
	WorldClock.wait_until_hour(23)
	expect(NpcRegistry.resolve(MARA).is_empty(), "before the bond decision Mara does not go to Rowan")
	Party.set_companion(MARA)
	Party.add_bond(MARA, 100)
	expect(SaveService.save_game(2) == OK, "save before the original decision")
	for romance in [false, true]:
		if not SaveService.load_game(2) or not await entered(&"greyford_block"):
			expect(false, "restore pre-choice camp state")
			break
		DialogueService.start(&"camp_mara", {"npc": MARA})
		expect(pick("HEART_MARA_3_ASK"), "existing bond scene opens")
		expect(pick("HEART_MARA_3_MORE" if romance else "HEART_MARA_3_FRIEND"), "choose the original relationship response")
		for i in 3:
			if line() == "MARA_GREEN_INVITE":
				break
			DialogueService.advance()
		expect(line() == "MARA_GREEN_INVITE", "either path invites to the quiet Rowan meeting")
		expect(GameState.has_flag(&"romance.mara_venn") == romance, "only an explicit romance choice sets romance")
		expect(NpcRegistry.resolve(MARA).is_empty(), "Mara in the party does not duplicate at Rowan")
		expect(pick("CAMP_GO_HOME"), "ordinary camp dismissal still works")
		DialogueService.end()
		Journal.start_case(&"case_eleventh")
		expect(NpcRegistry.resolve(MARA).get("scene") == "municipal_archive", "the archive always takes priority at night")
		Journal.complete_case(&"case_eleventh")
		GameState.set_flag(&"act3.confessor_mara")
		Journal.start_case(&"case_kindness")
		Journal.set_case_stage(&"case_kindness", &"truth")
		expect(NpcRegistry.resolve(MARA).get("scene") == "keepers_rooms", "the council has priority too")
		Journal.complete_case(&"case_kindness")
		WorldClock.wait_until_hour(15)
		expect(NpcRegistry.resolve(MARA).get("scene") == "greyford_block" and NpcRegistry.resolve(MARA).get("anchor") == "plaza_east", "usual daytime plaza schedule stays intact")
		WorldClock.wait_until_hour(20)
		expect(NpcRegistry.resolve(MARA).get("anchor") == "harbor_rail_west", "usual evening rail schedule stays intact")
		WorldClock.wait_until_hour(23)
		if not await travel(&"rowan_terrace", &"bus_stop"):
			expect(false, "enter real Rowan Terrace")
			break
		var pl := room().player
		var origin: Vector2 = room().global_position - pl.get_parent().global_position
		await walk_axis(pl, 1, origin.y + 435)
		await walk_axis(pl, 0, origin.x + 480)
		expect(await focus(pl, &"talk_mara_venn"), "walk from the real bus stop to the green without a warp")
		expect(talk(MARA) and pick("MARA_GREEN_MAP") and pick("MARA_GREEN_LATER"), "the encounter can be deferred")
		expect(not GameState.has_flag(&"mara.green_seen"), "leaving does not complete the encounter")
		DialogueService.end()
		expect(talk(MARA) and pick("MARA_GREEN_MAP") and pick("MARA_GREEN_ROMANCE_PICK" if romance else "MARA_GREEN_FRIEND_PICK"), "the present NPC respects the earlier choice")
		expect(line() == ("MARA_GREEN_ROMANCE" if romance else "MARA_GREEN_FRIEND"), "the two routes read differently")
		expect(GameState.has_flag(&"mara.green_seen"), "the dialogue leaves a remembered state")
		DialogueService.end()
		var day := WorldClock.day
		WorldClock.sleep_until_hour(23)
		expect(WorldClock.day > day and SaveService.save_game() == OK and SaveService.load_game() and await entered(&"rowan_terrace"), "a night and a reload preserve the scene")
		expect(talk(MARA) and pick("MARA_GREEN_REVISIT"), "Mara still meets the player later")
		expect(line() == ("MARA_GREEN_ROMANCE_AGAIN" if romance else "MARA_GREEN_FRIEND_AGAIN"), "return visit remembers friendship or romance")
		expect(Journal.case_status(&"case_eleventh") == &"done" and Journal.case_status(&"case_kindness") == &"done", "the visit did not edit main quests")
		DialogueService.end()
	finish()
