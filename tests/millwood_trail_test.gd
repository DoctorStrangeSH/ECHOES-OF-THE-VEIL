extends Node
## First spawn is a fixture. All spokes of the loop, camp use and saving are walked.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")

var checks := 0
var failed := 0
var origin := Vector2.ZERO


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TRAIL OK: " if ok else "TRAIL FAIL: ") + label)
	checks += 1
	failed += int(not ok)


func finish() -> void:
	print("MILLWOOD TRAIL: %d checks, %d failed" % [checks, failed])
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
	return player().global_position - origin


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
			print("Trail obstructed at ", local(), " on way to ", point)
			return false
	return true


func choose(id: String, run := true) -> bool:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == id:
			if run:
				DialogueService.choose(i)
			return true
	return false


func exercise() -> void:
	SaveService.save_dir = "user://millwood-trail-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	await settle(60)
	SceneFlow.begin_new_game({"name": "Millwood trail fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	DialogueService.end()
	SceneFlow.travel(&"millwood", &"from_farm")
	if not await entered(&"millwood"):
		expect(false, "Millwood loaded")
		finish()
		return
	DialogueService.end()
	origin = SceneFlow.current_location.global_position
	if OS.get_environment("ECHOES_REQUIRE_TRAIL_ART") == "1":
		var palette := TilePainter.load_palette("millwood")
		expect(AssetLibrary.load_texture(palette["w"]["texture"]) != null and AssetLibrary.load_texture(palette["G"]["texture"]) != null, "runtime loads the actual water and terrain atlases")
	var world := SceneFlow.open_world
	var who := player()
	var went_north := await route([Vector2(424, 368), Vector2(424, 72), Vector2(440, 72), Vector2(440, 24), Vector2(652, 24)])
	expect(went_north, "walk from the farm entrance up the west bank to the lookout")
	expect(SceneFlow.open_world == world and player() == who, "the route stays in the same streamed world with no loading transitions")
	if not went_north:
		finish()
		return
	var before := local()
	await key(KEY_F5)
	await key(KEY_F9)
	expect(await entered(&"millwood") and player() != who and local().distance_to(before) < 2.0, "reload at the lookout keeps the exact spot on the hiking path")
	var went_south := await route([Vector2(808, 24), Vector2(808, 72), Vector2(840, 72), Vector2(840, 392), Vector2(632, 392), Vector2(632, 408), Vector2(584, 408), Vector2(584, 466), Vector2(596, 466)])
	expect(went_south, "walk down the east bank and turn into the campground")
	if not went_south:
		finish()
		return
	await walk(Vector2(596, 460))
	await key(KEY_E)
	expect(DialogueService.current_id == &"millwood_camp" and choose("MILLWOOD_CAMP_SIT", false), "real camp offers a daytime warm-up without the bedroom story")
	if DialogueService.current_id != &"millwood_camp":
		finish()
		return
	var start := WorldClock.absolute_minute()
	player().health.take_damage(2, player().global_position)
	var hurt := player().health.health
	choose("MILLWOOD_CAMP_SIT")
	expect(WorldClock.absolute_minute() == start + 20 and player().health.health == hurt + 1, "warming up costs 20 minutes and heals one heart")
	DialogueService.end()
	await settle()
	await key(KEY_E)
	expect(DialogueService.current_id == &"millwood_camp" and not choose("MILLWOOD_CAMP_SIT", false), "wood cannot be spent twice in the same day")
	choose("REST_CANCEL")
	await settle(12)
	var returned := await route([Vector2(552, 456), Vector2(552, 368), Vector2(40, 368)])
	expect(returned, "the short return uses the southern cart track, not the north bank")
	expect(SceneFlow.current_location.location_id == &"millwood" and not GameState.has_flag(&"night.first"), "hike leaves campaign sleep events untouched")
	if returned:
		await exercise_swim()
	finish()


func exercise_swim() -> void:
	var dry := await route([Vector2(552, 368), Vector2(552, 335)])
	expect(dry and not player().swimming, "marked shore is reachable from the road and stays dry")
	if not dry:
		return
	player().start_driving("Up")
	Input.action_press(&"move_up")
	await settle(32)
	Input.action_release(&"move_up")
	await settle()
	expect(player().driving and not player().swimming and local().y >= 320.0, "cars cannot enter even the safe bathing area")
	player().stop_driving()
	var shore := local()
	if not await route([Vector2(584, shore.y), Vector2(584, 298), Vector2(552, 298)]):
		expect(false, "walk into the finite bathing lane")
		return
	expect(player().swimming and player().sprite.position.y in [4.0, 5.0, 6.0], "the player swims and sits into the water rather than walking over it")
	Input.action_press(&"move_up")
	Input.action_press(&"sprint")
	await settle(64)
	Input.action_release(&"move_up")
	Input.action_release(&"sprint")
	await settle()
	expect(player().swimming and local().y > 270.0 and local().y < 288.0, "deep water stops upward movement even while sprint is held")
	var before := local()
	var old := player()
	await key(KEY_F5)
	await key(KEY_F9)
	expect(await entered(&"millwood") and player() != old and player().swimming and local().distance_to(before) < 2.0, "save and resume in the water without a teleport")
	expect(await route([Vector2(552, 298), Vector2(617, 298)]) and not player().swimming, "swim across to the pier and step out without a prompt or teleport")
	expect(await route([Vector2(617, 349)]) and not player().swimming, "walk off the pier onto dry land")
