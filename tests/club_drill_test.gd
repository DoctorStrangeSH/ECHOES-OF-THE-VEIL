extends Node
## Completions use physics movement. The previous gym route separately earns
## each branch reward; this test seeds its outcome to verify the lasting club.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
const CASE := &"case_last_round"
var failed := 0
var checks := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> bool:
	failed += int(not ok)
	checks += 1
	print(("CLUB OK: " if ok else "CLUB FAIL: ") + label)
	return ok

func finish() -> void:
	print("CLUB DRILLS: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))

func frames(n := 6) -> void:
	for i in n:
		await get_tree().physics_frame

func room() -> Location:
	return SceneFlow.current_location as Location

func entered(id: StringName) -> bool:
	for i in 420:
		if room() != null and room().location_id == id and not SceneFlow.is_transitioning:
			await frames()
			return true
		await get_tree().process_frame
	return false

func travel(id: StringName, spawn: StringName) -> bool:
	DialogueService.end()
	SceneFlow.travel(id, spawn)
	return await entered(id)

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

func pos() -> Vector2:
	return room().player.global_position - room().global_position

func drive_axis(axis: int, b: float, sprint := false) -> bool:
	var delta := b - pos()[axis]
	if absf(delta) < 1:
		return true
	var direction := signf(delta)
	var keys := [[&"move_left", &"move_right"], [&"move_up", &"move_down"]]
	var action: StringName = keys[axis][int(direction > 0)]
	Input.action_press(action)
	if sprint:
		Input.action_press(&"sprint")
	for i in 640:
		var remaining := (b - pos()[axis]) * direction
		if remaining <= 1:
			break
		if sprint and remaining < 14:
			Input.action_release(&"sprint")
		await get_tree().physics_frame
	Input.action_release(action)
	Input.action_release(&"sprint")
	await frames(4)
	return absf(pos()[axis] - b) < 5

func route(points: Array, sprint := false) -> bool:
	for p: Vector2 in points:
		var axis := 0 if absf(p.x - pos().x) > absf(p.y - pos().y) else 1
		if not await drive_axis(axis, p[axis], sprint) or pos().distance_to(p) >= 7:
			print("CLUB path blocked at ", pos(), " approaching ", p)
			return false
	return true

func press_escape() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"pause"
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	await frames(4)


func activity() -> ClubDrill:
	return room().get_node_or_null("ClubDrill") as ClubDrill

func start() -> bool:
	SceneFlow.begin_new_game({"name":"Club fixture"})
	return await entered(&"greyford_block")

func exercise() -> void:
	SaveService.save_dir = "user://club-drill-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await frames(35)
	var locale := OS.get_environment("ECHOES_CLUB_LOCALE")
	if not locale.is_empty():
		Localization.set_locale(locale)
	if not await start():
		expect(false, "new game")
		finish()
		return
	await runner_route()
	if await start():
		await boxer_route()
	else:
		expect(false, "second fresh game")
	finish()

func runner_route() -> void:
	DialogueService.end()
	WorldClock.from_dict({"day":1, "minute":8*60, "weather":"clear"})
	Journal.start_case(CASE)
	Journal.complete_case(CASE, &"runner")
	if not expect(await travel(&"greyford_park", &"from_town"), "enter the park on a dry morning"):
		return
	expect(ClubDrill.available("runner") and not ClubDrill.available("boxer"), "only the restored morning club is active")
	expect(talk(&"gym_runner") and pick("CLUB_START_RUN"), "the actual runner offers Barlow’s route by the gate")
	await frames(8)
	var drill := activity()
	if not expect(drill != null and not drill.started, "time starts on the first mark, not in conversation"):
		return
	await frames(18)
	expect(is_instance_valid(drill) and drill.seconds == 0.0, "standing outside the start does not run the clock")
	await press_escape()
	if get_tree().paused:
		var game := get_node("GameRoot")
		game.pause_menu.close()
	await frames()
	expect(activity() == null and not GameState.has_flag(&"last_round.park_best_cs"), "a cancelled run does not award a result")
	if not expect(talk(&"gym_runner") and pick("CLUB_START_RUN"), "can restart after cancelling"):
		return
	await frames(8)
	var old_xp := Progression.xp
	expect(await route(ClubDrill.ROUTE), "walk all six actual marks around the north park path")
	var best := int(GameState.get_flag(&"last_round.park_best_cs", 0))
	expect(best > 0 and activity() == null and Progression.xp == old_xp + 12, "first lap records a time and the one-time XP")
	expect(talk(&"gym_runner") and pick("CLUB_START_RUN"), "can run again for a better time")
	await frames(8)
	expect(await route(ClubDrill.ROUTE, true) and int(GameState.get_flag(&"last_round.park_best_cs")) < best, "running faster updates the saved best")
	expect(Progression.xp == old_xp + 12, "no XP can be farmed by repeating the lap")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"greyford_park") and activity() == null and int(GameState.get_flag(&"last_round.park_best_cs")) > 0, "save keeps the best but never restarts a drill")
	WorldClock.from_dict({"day":2, "minute":8*60, "weather":"rain"})
	await frames(30)
	expect(not ClubDrill.available("runner") and not room()._npcs.has(&"gym_runner"), "rain cancels the outdoor gathering, not the whole club")
	if await travel(&"gym", &"entrance"):
		expect(talk(&"gym_runner") and DialogueService._node.get("text") == "CLUB_RUN_RAIN", "the runner is still available indoors and names the dry-morning return")
	else:
		expect(false, "arrive at gym on the rainy morning")

func boxer_route() -> void:
	DialogueService.end()
	WorldClock.from_dict({"day":1, "minute":18*60, "weather":"clear"})
	Journal.start_case(CASE)
	Journal.complete_case(CASE, &"boxer")
	if not expect(await travel(&"gym", &"entrance"), "reach the evening gym"):
		return
	expect(talk(&"sol_okafor") and pick("CLUB_ASK_STEP") and pick("CLUB_START_STEP"), "Sol opens the marked footwork drill after Inez’s outcome")
	await frames(10)
	var drill := activity()
	if not expect(drill != null and not drill.runner, "evening drill does not reuse the run or a timing minigame"):
		return
	var old_xp := Progression.xp
	expect(await route([Vector2(216, 152), Vector2(338, 152), Vector2(338, 146)] + ClubDrill.FOOTWORK.slice(1)), "step sideways, return, then retreat around the bag with ordinary movement")
	expect(GameState.has_flag(&"last_round.footwork_done") and activity() == null and Progression.xp == old_xp + 12, "footwork completes once without starting combat")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"gym") and GameState.has_flag(&"last_round.footwork_done"), "successful footwork survives loading")
	expect(not ClubDrill.available("runner"), "Inez’s gym route does not unlock the opposite club")
