extends Node
## Exercises scene interactions and save-backed real thumbnails in graphical mode.
var fails := 0
var checks := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	fails += int(not ok)
	print(("POSTCARD OK: " if ok else "POSTCARD FAIL: ") + label)

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func entered(id: StringName) -> bool:
	for i in 270:
		var loc := SceneFlow.current_location as Location
		if loc != null and loc.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false

func travel(id: StringName, entrance: StringName) -> bool:
	SceneFlow.travel(id, entrance)
	return await entered(id)

func spot(name: String) -> PostcardSpot:
	return (SceneFlow.current_location as Location).get_node("Entities/" + name) as PostcardSpot

func player() -> Player:
	return (SceneFlow.current_location as Location).player

func focus_at(target: PostcardSpot, offset: Vector2, facing: Vector2) -> bool:
	player().place(target.global_position + offset, facing)
	for i in 11:
		await get_tree().physics_frame
	return player()._focused == target

func shutter() -> void:
	# Let world focus resume after a dialogue releases the player.
	for i in 5:
		await get_tree().physics_frame
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await frames(2)
	event = InputEventAction.new()
	event.action = &"interact"
	event.pressed = false
	Input.parse_input_event(event)
	await frames(2)

func capture(name: String, walker: PostcardWalk, id: String, offset := Vector2(0, 11), facing := Vector2.UP) -> void:
	expect(await focus_at(spot(name), offset, facing), id + " stance shows the shutter prompt")
	await shutter()
	expect(walker._subject == id, id + " starts exposure via the player input")
	await frames(85)
	expect(walker._album().has(id), id + " exposure completes")
	expect(not spot(name).can_interact(player()), id + " does not replace the ordinary interaction after capture")

func check_viewfinder_crop() -> void:
	# Two render scales: a bright outer band must never enter the print.
	var logical := Vector2(480, 270)
	for factor: int in [1, 3]:
		var source := Image.create_empty(480 * factor, 270 * factor, false, Image.FORMAT_RGBA8)
		source.fill(Color.RED)
		var pixels := Rect2i(130 * factor, roundi((126.0 - 110.0 * 86.0 / 152.0) * factor),
			220 * factor, 0)
		pixels.size.y = roundi((126.0 + 110.0 * 86.0 / 152.0) * factor) - pixels.position.y
		source.fill_rect(pixels, Color.BLUE)
		source.fill_rect(Rect2i(pixels.position, Vector2i(pixels.size.x / 2, pixels.size.y / 2)), Color.GREEN)
		var print_image := PostcardWalk._framed_thumbnail(source, logical)
		expect(print_image.get_size() == Vector2i(152, 86)
			and print_image.get_pixel(0, 0) == Color.GREEN
			and print_image.get_pixel(151, 0) == Color.BLUE
			and print_image.get_pixel(0, 85) == Color.BLUE
			and print_image.get_pixel(151, 85) == Color.BLUE,
			"the print matches all viewfinder edges at %dx render scale" % factor)


func walk_axis(action: StringName, axis: int, goal: float, sign_value: float) -> void:
	Input.action_press(action)
	for i in 200:
		if sign_value * (player().position[axis] - goal) >= 0.0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 8:
		await get_tree().physics_frame


func walk_to_exhibit() -> bool:
	# Walk from the café entrance around the east side of the counter.
	await walk_axis(&"move_right", 0, 191, 1)
	await walk_axis(&"move_up", 1, 170, -1)
	await walk_axis(&"move_right", 0, 241, 1)
	await walk_axis(&"move_up", 1, 99, -1)
	await walk_axis(&"move_left", 0, 227, -1)
	await walk_axis(&"move_up", 1, 94, -1)
	if not player()._focused == spot("PostcardExhibit"):
		var focus := player()._focused
		print("EXHIBIT PATH: feet=", player().position, " at ", focus.interaction_id if is_instance_valid(focus) else "none")
	return player()._focused == spot("PostcardExhibit")


func enter_cafe() -> bool:
	var loc := SceneFlow.current_location as Location
	var door := loc.get_node("Entities/CafeDoor") as DoorInteractable
	player().place(door.global_position + Vector2(0, 12), Vector2.UP)
	for i in 8:
		await get_tree().physics_frame
	if player()._focused != door:
		return false
	await shutter()
	return await entered(&"cafe")


func check_exhibit(walker: PostcardWalk) -> void:
	if not await enter_cafe():
		expect(false, "enter the Mooring from its street door")
		return
	if not await walk_to_exhibit():
		expect(false, "the exhibit is reachable on foot around the café counter")
		return
	expect(true, "the exhibit is reachable on foot around the café counter")
	var money := Inventory.money
	var level := Progression.level
	expect(SaveService.save_game(2) == OK, "save before choosing the display print")
	await shutter()
	expect(DialogueService.current_id == &"mooring_photo_exhibit"
		and DialogueService._visible_choices.size() == 4, "Lou offers exactly three prints and the option to defer")
	DialogueService.choose(3)
	expect(not DialogueService.is_active and PostcardWalk.exhibit_subject().is_empty(), "deferring does not select or schedule anything")
	for idx in PostcardWalk.ORDER.size():
		if idx > 0:
			if not SaveService.load_game(2) or not await entered(&"cafe"):
				expect(false, "restore pre-choice checkpoint")
				break
		var id: String = PostcardWalk.ORDER[idx]
		await shutter()
		DialogueService.choose(idx)
		DialogueService.advance()
		expect(PostcardWalk.exhibit_subject() == id and not spot("PostcardExhibit")._displayed,
			id + " is chosen but is not on the café wall yet")
		await shutter()
		expect(DialogueService._node.get("text") == "PHOTO_EXHIBIT_PENDING", id + " has a same-day reminder")
		DialogueService.advance()
		if not SaveService.save_game(3) == OK or not SaveService.load_game(3) or not await entered(&"cafe"):
			expect(false, "reload pending print")
			break
		expect(PostcardWalk.exhibit_subject() == id and not spot("PostcardExhibit")._displayed,
			id + " stays pending after reloading")
		if not await travel(&"market_street", &"cafe_front"):
			expect(false, "leave the café for the evening")
			break
		WorldClock.sleep_until_hour(14)
		if not await enter_cafe():
			expect(false, "return to the café the next day")
			break
		expect(await walk_to_exhibit() and spot("PostcardExhibit")._displayed, id + " is on the wall on the return visit")
		if DisplayServer.get_name() != "headless":
			var wall := spot("PostcardExhibit")._wall_print
			expect(wall != null and wall.get_image().save_png_to_buffer()
				== Marshalls.base64_to_raw(walker._album()[id].get("thumb", "")), id + " wall frame uses the actual saved photo")
		await shutter()
		expect(DialogueService._node.get("text") == PostcardWalk.key(id, "COMMENT")
			and walker._caption == tr(PostcardWalk.key(id, "NAME")), id + " changes Lou's reaction and the print shown")
		DialogueService.advance()
		if not SaveService.save_game(3) == OK or not SaveService.load_game(3) or not await entered(&"cafe"):
			expect(false, "reload viewed print")
			break
		await shutter()
		expect(PostcardWalk.exhibit_subject() == id and walker._show_for > 0.0
			and not DialogueService.is_active, id + " frame remains viewable without repeating the reaction")
		expect(Inventory.money == money and Progression.level == level, "no currency or level reward")
		var path := OS.get_environment("ECHOES_EXHIBIT_CAPTURE")
		if not path.is_empty() and idx == 2 and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(path)


func exercise() -> void:
	check_viewfinder_crop()
	var locale := OS.get_environment("ECHOES_POSTCARD_LOCALE")
	if locale in ["ru", "en"]:
		Localization.set_locale(locale)
	SaveService.save_dir = "user://postcards-test-%s" % Time.get_ticks_usec()
	var stage := preload("res://scenes/bootstrap/game_root.tscn").instantiate()
	add_child(stage)
	await frames(20)
	SceneFlow.begin_new_game({"name": "Postcard fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	if not await travel(&"market_street", &"cafe_front"):
		get_tree().quit(1)
		return
	var walker: PostcardWalk = stage.postcards
	WorldClock.wait_until_hour(14)
	if not await enter_cafe():
		get_tree().quit(1)
		return
	expect(not spot("PostcardExhibit").can_interact(player()), "exhibit stays out of the way before completing the walk")
	if not await travel(&"market_street", &"cafe_front"):
		get_tree().quit(1)
		return
	expect(not spot("PostcardBakery").can_interact(player()), "no photo prompts before starting")
	expect(await focus_at(spot("PostcardNotice"), Vector2(0, 12), Vector2.UP), "notice is focusable from the pavement")
	await shutter()
	expect(GameState.has_flag(PostcardWalk.STARTED) and DialogueService.is_active, "interacting with the notice starts the route")
	DialogueService.end()
	expect(await focus_at(spot("PostcardBakery"), Vector2(-11, 0), Vector2.RIGHT), "bakery view is accessible")
	await shutter()
	expect(walker._subject == "bakery", "bakery exposure begins")
	player().global_position += Vector2(6, 0)
	await frames(5)
	expect(walker._subject.is_empty() and walker._album().is_empty(), "walking blurs the exposure, records nothing")
	await capture("PostcardBakery", walker, "bakery", Vector2(-11, 0), Vector2.RIGHT)
	if not await travel(&"greyford_park", &"from_town"):
		get_tree().quit(1)
		return
	await capture("PostcardFountain", walker, "fountain")
	expect(SaveService.save_game() == OK, "mid-walk save")
	GameState.clear_flag(PostcardWalk.ALBUM)
	expect(SaveService.load_game() and await entered(&"greyford_park"), "mid-walk load")
	expect(walker._album().size() == 2, "two photographs restore without starting over")
	if not await travel(&"greyford_harbour", &"ferry_pier"):
		get_tree().quit(1)
		return
	WorldClock.wait_until_hour(23)
	expect(not walker.take("harbour") and walker._album().size() == 2, "night exposure denied without losing progress")
	WorldClock.wait_until_hour(18)
	await capture("PostcardHarbour", walker, "harbour")
	expect(stage.hud.visible, "the HUD returns after taking the photo")
	expect(walker._album().size() == 3 and not get_tree().paused, "whole walk stays in the world")
	if DisplayServer.get_name() != "headless":
		expect(PostcardWalk._unpack(walker._album()["bakery"].get("thumb", "")) != null, "bakery print pixels survived the mid-walk save")
	if DisplayServer.get_name() != "headless":
		var valid := true
		for id in PostcardWalk.ORDER:
			var item: Dictionary = walker._album().get(id, {})
			valid = valid and PostcardWalk._unpack(item.get("thumb", "")) != null
		expect(valid, "each exposure produced a real viewport thumbnail")
	if not await travel(&"market_street", &"cafe_front"):
		get_tree().quit(1)
		return
	spot("PostcardNotice").interact(player())
	expect(walker._show_for > 0 and walker._view_index == 1, "completed notice shows the first photo")
	spot("PostcardNotice").interact(player())
	expect(walker._view_index == 2, "notice cycles through the completed collection")
	var capture_path := OS.get_environment("ECHOES_POSTCARD_CAPTURE")
	if not capture_path.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture_path)
	await check_exhibit(walker)
	# Let Godot release the album textures before the renderer shuts down.
	walker._reset()
	await frames(3)
	print("POSTCARD: %d checks, %d failed" % [checks, fails])
	get_tree().quit(fails)
