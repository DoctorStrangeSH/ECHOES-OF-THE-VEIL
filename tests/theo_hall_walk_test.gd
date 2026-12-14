extends Node
## Walk the actual hallway both ways and exercise the real conditional doorway.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	failed += int(not ok)
	print(("THEO OK: " if ok else "THEO FAIL: ") + label)

func finish() -> void:
	print("THEO HALL: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))

func settle(frames := 5) -> void:
	for i in frames:
		await get_tree().physics_frame


func entered(id: StringName) -> bool:
	for i in 440:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			await settle()
			return true
		await get_tree().process_frame
	return false


func player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func local() -> Vector2:
	return player().global_position - SceneFlow.current_location.global_position


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func walk(to: Vector2) -> bool:
	var start := local()
	var axis := 0 if absf(to.x - start.x) > absf(to.y - start.y) else 1
	var sign_ := signf(to[axis] - start[axis])
	var axes := [[&"move_left", &"move_right"], [&"move_up", &"move_down"]]
	var action: StringName = axes[axis][int(sign_ > 0)]
	Input.action_press(action)
	for i in 620:
		if (to[axis] - local()[axis]) * sign_ <= 1.0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	await settle(4)
	return local().distance_to(to) < 6.0


func route(points: Array[Vector2]) -> bool:
	for point in points:
		if not await walk(point):
			print("Hall obstructed at ", local(), " on way to ", point)
			return false
	return true



func exercise() -> void:
	SaveService.save_dir = "user://theo-hall-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await settle(60)
	SceneFlow.begin_new_game({"name": "Hall route fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	DialogueService.end()
	Journal.start_case(&"case_larger_house")
	Journal.set_case_stage(&"case_larger_house", &"measure")
	SceneFlow.travel(&"theo_flat", &"from_street")
	if not await entered(&"theo_flat"):
		expect(false, "entered Theo's hallway")
		finish()
		return
	var room := SceneFlow.current_location as Location
	var frame := room.find_child("NewRoomFrame", true, false) as CanvasItem
	expect(frame != null and not frame.visible, "the last door is still absent on arrival")
	if not await route([Vector2(64, 124), Vector2(602, 124), Vector2(602, 104)]):
		expect(false, "walk through the hallway without moving furnishings or teleporting")
		finish()
		return
	var clue := player()._focused as Interactable
	expect(clue != null and clue.interaction_id == &"inspect_corridor_end", "the opposite end is physically reachable with normal movement")
	await key(KEY_E)
	for i in 12:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
	await settle()
	expect(Journal.case_stage(&"case_larger_house") == &"room" and frame != null and frame.visible, "checking the impossible distance reveals the actual door")
	var capture := OS.get_environment("ECHOES_THEO_DOOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture)
	var saved := local()
	await key(KEY_F5)
	await key(KEY_F9)
	expect(await entered(&"theo_flat") and local().distance_to(saved) < 3.0, "normal save/load preserves position in the corridor")
	if await route([Vector2(608, 104), Vector2(608, 62)]):
		await key(KEY_E)
		if await entered(&"theo_new_room"):
			expect(true, "the new door leads to the bedroom")
			DialogueService.end()
			await route([Vector2(112, 149)])
			await key(KEY_E)
			expect(await entered(&"theo_flat") and local().distance_to(Vector2(600, 76)) < 12.0, "bedroom exit returns to the far end")
		else:
			expect(false, "the new door leads to the bedroom")
	else:
		expect(false, "can walk to the new door")
	if SceneFlow.current_location.location_id == &"theo_flat":
		expect(await route([Vector2(600, 125), Vector2(64, 125)]), "walk back the same hallway to the street side")
	finish()
