extends Node
## Exercise Pell's Bakery through its live door, shop dialogue and saves.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("BAKERY OK: " if ok else "BAKERY FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func walk_axis(pl: Player, axis: int, target: float) -> void:
	var positive := pl.position[axis] < target
	var actions := [&"move_left", &"move_right"] if axis == 0 else [&"move_up", &"move_down"]
	var action: StringName = actions[int(positive)]
	Input.action_press(action)
	for i in 260:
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


func exercise() -> void:
	SaveService.save_dir = "user://bakery-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Bakery fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"market_street", &"bakery_front")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location
	var street_player := SceneFlow.open_world.player
	var door := street.get_node("Entities/BakeryDoor") as DoorInteractable
	WorldClock.wait_until_hour(23)
	expect(not door.enabled, "bakery still closes at night")
	WorldClock.wait_until_hour(13)
	GameState.set_flag(&"farm.owned")
	expect(door.enabled, "bakery opens during the day")
	door.interact(street_player)
	if not await entered(&"bakery"):
		get_tree().quit(1)
		return
	var room := SceneFlow.current_location as Location
	var pl := room.player
	expect(SceneFlow.open_world == null and room.ground.get_used_rect().size == Vector2i(16, 14), "the bakery has a dedicated interior")
	expect(room._npcs.has(&"martha_pell") and room._npcs.has(&"hugh_penny"), "Martha and Hugh keep their original schedules")
	await walk_axis(pl, 1, 185)
	await walk_axis(pl, 0, 39)
	await walk_axis(pl, 1, 158)
	expect(await focus(pl, &"talk_hugh_penny"), "Hugh is reachable by his table")
	await walk_axis(pl, 0, 133)
	await walk_axis(pl, 1, 115)
	await walk_axis(pl, 0, 126)
	expect(await focus(pl, &"talk_martha_pell"), "Martha is reachable on the customer side")
	GameState.set_flag(&"met.martha")
	var screens: Array[String] = []
	var record := func(screen: String) -> void: screens.append(screen)
	EventHub.screen_requested.connect(record)
	await use_key()
	expect(DialogueService.current_id == &"martha", "normal interaction opens Martha's dialogue")
	DialogueService.choose(0)
	for i in 8:
		await get_tree().process_frame
	expect(screens.has("shop:bakery"), "Martha still opens the real bakery shop menu")
	EventHub.screen_requested.disconnect(record)
	(get_child(0).get_node("Work") as WorkScreen).close()
	DialogueService.end()
	pl.place(Vector2(170, 142), Vector2.LEFT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"bakery"), "the new room reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(170, 142)) and pl.facing == Vector2.LEFT, "the new save preserves pose")
	await walk_axis(pl, 1, 88)
	expect(await focus(pl, &"inspect_bakery_oven"), "ovens have a reachable inspect spot")
	await use_key()
	expect(DialogueService.current_id == &"_lines", "the ovens open their existing flavour text")
	await finish_dialogue()
	await walk_axis(pl, 1, 127)
	await walk_axis(pl, 0, 42)
	await walk_axis(pl, 1, 98)
	expect(await focus(pl, &"inspect_bakery_bread"), "the fresh bread tray is reachable from the aisle")
	await use_key()
	expect(DialogueService.current_id == &"_lines", "the bread tray opens its existing flavour text")
	await finish_dialogue()
	GameState.set_flag(&"layout_version.bakery", 0)
	pl.place(Vector2(96, 164), Vector2.RIGHT)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"bakery"), "the old layout save reloads")
	room = SceneFlow.current_location as Location
	pl = room.player
	expect(pl.position.is_equal_approx(Vector2(136, 198)) and Farm.owned(), "migration preserves farm state and returns to the doorway")
	await walk_axis(pl, 1, 203)
	expect(await focus(pl, &"door_bakery_exit"), "the new entrance has a reachable exit")
	await use_key()
	expect(await entered(&"market_street") and GameState.current_spawn_id == &"bakery_front", "the exit returns to the original facade")
	print("BAKERY: %d failed" % failed)
	get_tree().quit(int(failed > 0))
