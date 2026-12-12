extends Node
## First spawn is a fixture. All spokes of the loop, camp use and saving are walked.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")

var checks := 0
var failed := 0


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
	var locale := OS.get_environment("ECHOES_TRAIL_LOCALE")
	if not locale.is_empty():
		TranslationServer.set_locale(locale)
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
		if not player().swimming and local().distance_to(Vector2(617, 349)) < 6.0:
			await exercise_interiors()
		else:
			expect(false, "arrived at the shore buildings from the swimming pier")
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


func walk_door(points: Array[Vector2], id: StringName, label: String) -> bool:
	if not await route(points):
		expect(false, label + ": approach")
		return false
	await key(KEY_E)
	var arrived := await entered(id)
	expect(arrived, label)
	return arrived


func find_button(tree: Node, title: String) -> Button:
	for node in tree.find_children("*", "Button", true, false):
		if node is Button and not node.is_queued_for_deletion() and node.text.contains(title):
			return node
	return null


func exercise_interiors() -> void:
	var world := SceneFlow.open_world
	if OS.get_environment("ECHOES_REQUIRE_TRAIL_ART") == "1":
		var rack := "modern_interiors/1_Interiors/16x16/Theme_Sorter_Shadowless_Singles/9_Fishing_Singles_Shadowless/Fishing_Singles_Shadowless_66.png"
		expect(AssetLibrary.load_texture(rack) != null, "runtime loads the full rod rack sprite from the private pack")
	if not await walk_door([Vector2(617, 368), Vector2(759, 368), Vector2(759, 354)], &"millwood_tackle", "walk from the pier into the lakeside tackle shop"):
		return
	expect(SceneFlow.open_world == world and world.room_id == &"millwood_tackle", "shop is part of the same streamed world")
	Inventory.money = 25
	var game := get_node("GameRoot")
	var shop := game.work as WorkScreen
	if not await route([Vector2(88, 98)]):
		expect(false, "can reach the counter")
		return
	await key(KEY_E)
	var rod := find_button(shop, tr("ITEM_FISHING_ROD"))
	expect(shop.is_open() and shop.mode == "shop:millwood_tackle" and rod != null and not rod.disabled, "counter offers a real rod instead of a placeholder shop")
	if rod == null:
		return
	rod.pressed.emit()
	expect(Inventory.has(&"fishing_rod") and Inventory.money == 5, "the counter charges £20 and grants the real fishing rod")
	await key(KEY_ESCAPE)
	if not await walk_door([Vector2(88, 131)], &"millwood", "leave the shop onto the same shore road"):
		return
	expect(local().distance_to(Vector2(759, 364)) < 16, "shop exit returns to its own door")
	if not await walk_door([Vector2(759, 368), Vector2(352, 368), Vector2(352, 316)], &"millwood_lookout", "walk the shoreline road and enter the ranger station"):
		return
	if not await route([Vector2(80, 95)]):
		expect(false, "can reach the ranger's desk")
		return
	await key(KEY_E)
	expect(DialogueService.current_id == &"millwood_lookout_log" and choose("MILLWOOD_LOG_ROUTE", false) and choose("MILLWOOD_LOG_FISH", false), "ranger log answers both trail and fishing questions")
	expect(choose("MILLWOOD_LOG_WAIT") and WorldClock.minute_of_day == 18 * 60, "explicit wait moves to the start of the actual carp window")
	DialogueService.end()
	await settle()
	var saved := local()
	await key(KEY_F5)
	await key(KEY_F9)
	expect(await entered(&"millwood_lookout") and local().distance_to(saved) < 2 and Inventory.has(&"fishing_rod"), "reload preserves precise ranger station position and the purchased rod")
	if not await walk_door([Vector2(80, 131)], &"millwood", "leave the ranger station by the same door after reloading"):
		return
	expect(local().distance_to(Vector2(352, 332)) < 16, "ranger exit did not send the player to the farm or the lake")
	if not await walk_door([Vector2(352, 368), Vector2(207, 368), Vector2(207, 182), Vector2(183, 182), Vector2(183, 170)], &"millwood_caravan", "walk through Ada's yard into her caravan"):
		return
	Inventory.add(&"perch", 1, false)
	if not await route([Vector2(72, 93), Vector2(113, 93), Vector2(113, 80)]):
		expect(false, "caravan kitchen is accessible around the table")
		return
	await key(KEY_E)
	var cook := CookMenu.instance
	var dish := find_button(cook, tr("ITEM_GRILLED_FISH"))
	expect(cook.is_open() and dish != null and not dish.disabled, "the caravan stove prepares caught fish using the real cooking menu")
	if dish != null:
		var before := WorldClock.absolute_minute()
		dish.pressed.emit()
		expect(Inventory.has(&"grilled_fish") and not Inventory.has(&"perch") and WorldClock.absolute_minute() == before + 20, "cooking consumes the fish and takes 20 minutes")
	await settle()
	if await walk_door([Vector2(113, 93), Vector2(72, 93), Vector2(72, 131)], &"millwood", "leave the caravan to continue the walk"):
		expect(local().distance_to(Vector2(183, 181)) < 16 and not GameState.has_flag(&"night.first"), "caravan is optional and its door returns to Ada's yard")
