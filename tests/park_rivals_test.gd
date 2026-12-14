extends Node
## Exercises the real park chunk, both games, rain and the café follow-up.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0
var root_scene: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PARK OK: " if ok else "PARK FAIL: ") + label)
	failed += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func travel(id: StringName, spawn: StringName) -> bool:
	SceneFlow.travel(id, spawn)
	return await entered(id)


func press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await frames(2)


func walk_axis(park: Location, axis: int, target: float) -> bool:
	var pl := park.player
	var start := park.entities.to_local(pl.global_position)[axis]
	var positive := start < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 300:
		var at := park.entities.to_local(pl.global_position)[axis]
		if (at >= target) if positive else (at <= target):
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 5:
		await get_tree().physics_frame
	return absf(park.entities.to_local(pl.global_position)[axis] - target) < 6.0


func choose(key: String) -> bool:
	for i in 8:
		if not DialogueService.is_active:
			return false
		for option in DialogueService._visible_choices.size():
			if DialogueService._visible_choices[option].get("text") == key:
				DialogueService.choose(option)
				return true
		if not DialogueService._visible_choices.is_empty():
			return false
		DialogueService.advance()
	return false


func talk(id: StringName, key: String, result := "") -> bool:
	var place := SceneFlow.current_location as Location
	var npc := place._npcs.get(id) as Npc
	if not is_instance_valid(npc):
		return false
	npc._talk.interact(place.player)
	var ok := choose(key)
	if not result.is_empty():
		ok = ok and DialogueService._node.get("text") == result
	DialogueService.end()
	return ok


func exercise() -> void:
	SaveService.save_dir = "user://park-rivals-%s" % Time.get_ticks_usec()
	root_scene = ROOT.instantiate()
	add_child(root_scene)
	await frames(25)
	SceneFlow.begin_new_game({"name": "Park fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	WorldClock.wait_until_hour(14)
	if not await travel(&"greyford_park", &"from_town"):
		get_tree().quit(1)
		return
	await frames(12)
	var park := SceneFlow.current_location as Location
	var origin := park.entities.global_position
	expect(SceneFlow.open_world != null and not origin.is_zero_approx(), "sport runs on the streamed park, not a local test map")
	(park.get_node("Entities/MatchBoardLook") as InspectInteractable).interact(park.player)
	expect(DialogueService._node.get("text") == "PARK_BOARD_CLEAR", "the board gives the dry-weather timetable")
	DialogueService.end()

	var came_down := await walk_axis(park, 1, 232)
	var reached_coffee := await walk_axis(park, 0, 376)
	reached_coffee = await walk_axis(park, 1, 221) and reached_coffee
	var focus := park.player._focused
	expect(came_down and reached_coffee and is_instance_valid(focus)
		and focus.interaction_id == &"inspect_park_coffee", "the paved entrance leads to a reachable coffee counter")
	var returned_to_lane := await walk_axis(park, 1, 236)
	var reached_cart := await walk_axis(park, 0, 469)
	reached_cart = await walk_axis(park, 1, 221) and reached_cart
	focus = park.player._focused
	expect(returned_to_lane and reached_cart and is_instance_valid(focus)
		and focus.interaction_id == &"inspect_park_icecream", "the ice-cream cart has its own reachable queue")
	# Stay on the central promenade; the curb, seats and planted edge must
	# not block a visitor walking from the carts to the sports court.
	var court_route := await walk_axis(park, 1, 237)
	court_route = await walk_axis(park, 0, 136) and court_route
	court_route = await walk_axis(park, 1, 419) and court_route
	expect(court_route, "walked from the kiosk row to the basketball entrance without teleporting")

	var sport := root_scene.get("sport") as SportMinigame
	expect(talk(&"kid_hoops", "PARK_KIT_CHALLENGE"), "Kit invites the player to a head-to-head round")
	await frames(10)
	expect(sport.is_open() and sport._challenge and sport._kit_shots.size() == 5, "Kit gets five replies, not the practice timer alone")
	for i in SportMinigame.ATTEMPTS:
		sport._needle = sport._band_c
		await press(&"interact")
		sport._result_t = 0.0
		await frames(3)
	expect(not sport.is_open() and sport.score == 5 and sport.rival_score in [2,3,4], "five normal input actions finish the round against a visible rival score")
	expect(GameState.get_flag(&"park.kit.result") == "win" and GameState.get_relationship(&"kid_hoops") == 1, "Kit remembers the win and grants trust once")
	var cash := Inventory.money
	var xp := Progression.xp
	expect(talk(&"kid_hoops", "PARK_KIT_CHALLENGE"), "the same opponent offers a rematch")
	await frames(10)
	sport._needle = sport._band_c
	await press(&"interact")
	await press(&"pause")
	expect(not sport.is_open() and not get_tree().paused and Inventory.money == cash and Progression.xp == xp
		and GameState.get_flag(&"park.kit.result") == "win", "leaving early neither pretends to win nor pays")
	expect(talk(&"park_keeper", "MATCH_CHOICE"), "Dev offers the real pitch match")
	await frames(10)
	var matches := park.find_children("*", "FootballMatch", true, false)
	expect(matches.size() == 1 and GameState.current_scene_id == &"greyford_park", "the kickoff stays in the park instead of teleporting to origin")
	if matches.is_empty():
		get_tree().quit(1)
		return
	var match_node := matches[0] as FootballMatch
	var active_player := park.player
	expect(park.entities.to_local(active_player.global_position).is_equal_approx(FootballMatch.CENTER + Vector2(0, 30)), "the player and ball share pitch-local coordinates")
	match_node._pause = 0.0
	active_player.global_position = park.entities.to_global(match_node.ball_pos + Vector2(0, 5))
	active_player.velocity = Vector2(0, -60)
	match_node._update_player_touch(0.0)
	expect(match_node.ball_vel.y < 0 and match_node._last_touch == "us", "moving into the ball dribbles on a translated pitch")
	active_player.velocity = Vector2.ZERO
	match_node.our = 2
	match_node.their = 1
	match_node.time_left = 0
	await frames(12)
	expect(GameState.get_flag(&"park.dev.result") == "win" and GameState.get_relationship(&"park_keeper") == 1, "final whistle records Dev's result and one trust")
	expect(talk(&"park_keeper", "MATCH_CHOICE"), "Dev accepts another match")
	await frames(8)
	var before := Inventory.money
	active_player.global_position = park.entities.to_global(Vector2(449, 385))
	await frames(12)
	expect(park.find_children("*", "FootballMatch", true, false).is_empty() and Inventory.money == before
		and GameState.get_relationship(&"park_keeper") == 1, "walking off cancels the match and restores Dev without a payout")
	WorldClock.from_dict({"day": 4, "minute": 14 * 60, "weather": "rain"})
	await frames(40)
	expect(not park._npcs.has(&"kid_hoops") and not park._npcs.has(&"park_keeper"), "rain moves both opponents off the field")
	(park.get_node("Entities/MatchBoardLook") as InspectInteractable).interact(park.player)
	expect(DialogueService._node.get("text") == "PARK_BOARD_RAIN", "the park board sends players to the café")
	DialogueService.end()
	EventHub.screen_requested.emit("match:football")
	EventHub.screen_requested.emit("sport:hoops_challenge")
	await frames(10)
	expect(not sport.is_open() and park.find_children("*", "FootballMatch", true, false).is_empty(), "a stale interaction cannot start either game in rain")
	if not await travel(&"market_street", &"cafe_front"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location as Location
	(street.get_node("Entities/CafeDoor") as DoorInteractable).interact(SceneFlow.open_world.player)
	if not await entered(&"cafe"):
		get_tree().quit(1)
		return
	await frames(12)
	var cafe := SceneFlow.current_location as Location
	expect(cafe._npcs.has(&"kid_hoops") and cafe._npcs.has(&"park_keeper"), "both actual NPCs spend the rainy afternoon in the café")
	expect(talk(&"kid_hoops", "PARK_TALK_LAST_GAME", "PARK_KIT_AFTER_WIN"), "Kit recalls the result in the café")
	expect(talk(&"park_keeper", "PARK_TALK_LAST_GAME", "PARK_DEV_AFTER_WIN"), "Dev recalls the result in the café")
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"cafe"), "rainy café and result saved and loaded")
	expect(WorldClock.weather == "rain" and talk(&"park_keeper", "PARK_TALK_LAST_GAME", "PARK_DEV_AFTER_WIN"), "Dev's reaction survives a reload")
	WorldClock.from_dict({"day": 5, "minute": 14 * 60, "weather": "clear"})
	await frames(35)
	cafe = SceneFlow.current_location as Location
	expect(not cafe._npcs.has(&"park_keeper") and not cafe._npcs.has(&"kid_hoops"), "next dry afternoon frees their café seats")
	if not await travel(&"greyford_park", &"from_town"):
		get_tree().quit(1)
		return
	var p := SceneFlow.current_location as Location
	expect(p._npcs.has(&"park_keeper") and p._npcs.has(&"kid_hoops"), "play resumes at the park on the next dry day")
	print("PARK: %d failed" % failed)
	get_tree().quit(int(failed > 0))
