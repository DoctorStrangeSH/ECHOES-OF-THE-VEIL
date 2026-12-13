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
	# Let Godot release the album textures before the renderer shuts down.
	walker._reset()
	await frames(3)
	print("POSTCARD: %d checks, %d failed" % [checks, fails])
	get_tree().quit(fails)
