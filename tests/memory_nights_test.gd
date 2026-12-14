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


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var direction := 1 if pl.position[axis] < target else -1
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(direction > 0)]
	Input.action_press(action)
	for i in 420:
		if (pl.position[axis] - target) * direction >= 0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 6:
		await get_tree().physics_frame


func walk_to_evidence(pl: Player, target: InspectInteractable) -> void:
	# Leave room between the evidence stands and the approach corridor.
	await walk_axis(pl, 1, 150)
	await walk_axis(pl, 0, target.position.x)
	await walk_axis(pl, 1, target.position.y + 9)
	expect(pl._focused == target, "ordinary walking finds %s" % target.interaction_id)
	if pl._focused != target:
		return
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func check_reconstruction_pending(room: Location, site: Dictionary, inspect: InspectInteractable, line: String) -> void:
	if site.case in ["home", "hospital", "station"]:
		await walk_to_evidence(room.player, inspect)
	else:
		inspect.interact(room.player)
	expect(DialogueService._node.get("text") == line, "reconstruction explains progress: %s %s" % [site.case, line])
	await finish_dialogue()
	expect(not GameState.has_flag(StringName("site.%s.done" % site.case))
		and not Journal.has_evidence(StringName("e_true_%s" % site.case))
		and not Journal.has_evidence(StringName("e_distorted_%s" % site.case)),
		"an incomplete reading does not complete the memory or write a result")


func reconstruct_memory(site: Dictionary, accurate: bool) -> void:
	var room := SceneFlow.current_location as Location
	var inspect := room.find_child("Reconstruct", true, false) as InspectInteractable
	await check_reconstruction_pending(room, site, inspect, "RECON_WAIT")
	for i in 3:
		var paper := room.find_child("Testimony%d" % (i + 1), true, false) as InspectInteractable
		if paper == null:
			expect(false, "physical testimony exists")
			return
		var evidence_id: StringName = site.evidence[i]
		var truth := String(Journal.evidence_defs[evidence_id]["truth"])
		var verdict := truth if accurate else ("edited" if truth != "edited" else "authentic")
		if site.case in ["home", "hospital", "station"]:
			await walk_to_evidence(room.player, paper)
		else:
			paper.interact(room.player)
		for j in 8:
			if not DialogueService.is_active or not DialogueService._visible_choices.is_empty():
				break
			DialogueService.advance()
			await get_tree().process_frame
		if site.case == "hospital" and i == 0:
			var later := false
			for j in DialogueService._visible_choices.size():
				if DialogueService._visible_choices[j].get("text") == "VERDICT_SAY_LATER":
					DialogueService.choose(j)
					later = true
					break
			await finish_dialogue()
			expect(later and Journal.has_evidence(evidence_id) and Journal.verdict_of(evidence_id) == "",
				"reading and deciding later does not count as a verdict")
			await check_reconstruction_pending(room, site, inspect, "RECON_WAIT")
			await walk_to_evidence(room.player, paper)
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
		if i < 2:
			await check_reconstruction_pending(room, site, inspect, "RECON_WAIT_ONE" if i == 0 else "RECON_WAIT_TWO")
	if site.case in ["home", "hospital", "station"]:
		await walk_to_evidence(room.player, inspect)
	else:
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
		if site.case == "home":
			var kitchen := SceneFlow.current_location as Location
			var props := ["DiaryDesk", "NoticeTable", "NeighbourChair"]
			var prompts := ["PROMPT_HOME_DIARY", "PROMPT_HOME_NOTICE", "PROMPT_HOME_NEIGHBOUR"]
			expect((kitchen.ground as TilePainter).palette_id == "memory_kitchen", "the home memory looks like a kitchen")
			for j in 3:
				var prop := kitchen.get_node_or_null("FloorDecor/" + props[j]) as WorldProp
				var evidence := kitchen.get_node("Entities/Testimony%d" % (j + 1)) as InspectInteractable
				expect(prop != null and not prop.visible and prop.position.x == evidence.position.x
					and prop.collision_size == Vector2.ZERO and evidence.prompt_key == prompts[j],
					"each named kitchen clue is aligned and clear of combat")
				expect(not evidence.enabled, "kitchen evidence stays hidden before the fight")
			var lodger := kitchen.get_node("Entities/Reviser") as Reviser
			lodger.set_physics_process(false)
			await walk_axis(kitchen.player, 1, 180)
			expect(GameState.has_flag(&"boss.lodger.engaged"), "ordinary movement wakes the Lodger")
			lodger.health.take_damage(lodger.health.max_health, kitchen.player.global_position)
			for j in 100:
				await get_tree().physics_frame
			expect(GameState.has_flag(site.boss) and not GameState.has_flag(&"boss.lodger.engaged"), "the actual defeat clears the kitchen arena")
			for name in props:
				var prop := kitchen.get_node_or_null("FloorDecor/" + name) as WorldProp
				expect(prop != null and prop.visible, "the memory reveals its kitchen prop: %s" % name)
		elif site.case == "hospital":
			var room := SceneFlow.current_location as Location
			var stations := ["NurseLogDesk", "AdmissionsDesk", "DoctorStatementDesk"]
			var prompts := ["PROMPT_HOSPITAL_NURSE_LOG", "PROMPT_HOSPITAL_ADMISSIONS", "PROMPT_HOSPITAL_DOCTOR"]
			expect((room.ground as TilePainter).palette_id == "memory_hospital", "hospital has its own floor finish")
			for j in 3:
				var stand := room.get_node_or_null("Entities/" + stations[j]) as WorldProp
				var evidence := room.get_node("Entities/Testimony%d" % (j + 1)) as InspectInteractable
				expect(stand != null and stand.position.x == evidence.position.x and evidence.prompt_key == prompts[j],
					"named testimony is aligned to a visible hospital stand")
				expect(not evidence.enabled, "testimony is unavailable before the fight")
			var boss := room.get_node("Entities/Reviser") as Reviser
			boss.set_physics_process(false)
			await walk_axis(room.player, 1, 180)
			expect(GameState.has_flag(&"boss.matron.engaged"), "walking into the unchanged arena wakes the Matron")
			# Fixture damage runs the real defeat event without testing balance.
			boss.health.take_damage(boss.health.max_health, room.player.global_position)
			for j in 100:
				await get_tree().physics_frame
			expect(GameState.has_flag(site.boss) and not GameState.has_flag(&"boss.matron.engaged"), "the actual defeat clears the arena")
		elif site.case == "station":
			var station := SceneFlow.current_location as Location
			var props := ["StationLog", "BenchLetter", "PorterCase"]
			var prompts := ["PROMPT_STATION_LOG", "PROMPT_STATION_LETTER", "PROMPT_STATION_PORTER"]
			expect((station.ground as TilePainter).palette_id == "memory_station", "station has a distinct track palette")
			for j in 3:
				var prop := station.get_node_or_null("FloorDecor/" + props[j]) as WorldProp
				var evidence := station.get_node("Entities/Testimony%d" % (j + 1)) as InspectInteractable
				expect(prop != null and not prop.visible and prop.position.x == evidence.position.x
					and prop.collision_size == Vector2.ZERO and evidence.prompt_key == prompts[j],
					"each named platform testimony has scenery that stays out of the battle")
				expect(not evidence.enabled, "platform testimony stays gated during the fight")
			var stationmaster := station.get_node("Entities/Reviser") as Reviser
			stationmaster.set_physics_process(false)
			await walk_axis(station.player, 1, 180)
			expect(GameState.has_flag(&"boss.stationmaster.engaged"), "ordinary movement engages the Stationmaster")
			var before_motes := Inventory.resonance
			stationmaster.health.take_damage(stationmaster.health.max_health, station.player.global_position)
			for j in 100:
				await get_tree().physics_frame
			expect(GameState.has_flag(site.boss) and not GameState.has_flag(&"boss.stationmaster.engaged"),
				"actual defeat clears the platform arena")
			# Separate the combat payout from the reconstruction payout under test.
			await walk_axis(station.player, 1, 128)
			for j in 140:
				await get_tree().physics_frame
			expect(Inventory.resonance == before_motes + 10, "collected the separate Stationmaster combat payout")
			for name in props:
				var prop := station.get_node_or_null("FloorDecor/" + name) as WorldProp
				expect(prop != null and prop.visible, "defeat reveals the proper prop: %s" % name)
		else:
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
