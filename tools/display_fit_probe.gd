extends SceneTree
## Native render/window QA for a Windows PCK, with a disposable user profile.
## godot --main-pack <game.pck> --script <this file> -- <output directory>
var _failures := 0


func _initialize() -> void:
	exercise.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(ok: bool, label: String) -> void:
	print(("DISPLAY OK: " if ok else "DISPLAY FAIL: ") + label)
	_failures += int(not ok)


func exercise() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var out: String = args[0]
	var settings := root.get_node("GameSettings")
	var save := root.get_node("SaveService")
	var inv := root.get_node("Inventory")
	var loc := root.get_node("Localization")
	var flow := root.get_node("SceneFlow")
	var screen_index := root.current_screen
	settings.settings_path = "user://display-fit-qa.cfg"
	save.save_dir = "user://display-fit-qa-save"
	var game := (load("res://scenes/bootstrap/game_root.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(65)
	loc.set_locale("ru")
	flow.begin_new_game({"name": "Greyford QA"})
	for i in 300:
		await process_frame
		if flow.current_location != null and not flow.is_transitioning:
			break
	root.get_node("DialogueService").end()
	await _frames(16)
	_check(flow.current_location != null, "entered the actual playable Greyford map")
	var menu := game.get_node("GameMenu")
	var bag := game.get_node("Inventory")
	inv.reset()
	for item in [&"wrench", &"brass_compass", &"veil_shard", &"lantern_blade", &"copper_wire",
		&"tram_token", &"paper_lantern", &"sea_glass", &"perch", &"mackerel", &"lobster",
		&"fish_pie", &"bread_roll", &"cocoa", &"last_ticket", &"signal_wand", &"coral_trident", &"sea_bass"]:
		inv.add(item, 1, false)
	inv.equip(&"lantern_blade")
	inv.equip(&"brass_compass")
	for mode: Vector3i in [Vector3i(1366, 768, 0), Vector3i(1920, 1080, 0), Vector3i(1920, 1080, 1)]:
		var dims := Vector2i(mode.x, mode.y)
		var borderless_client := mode.z == 1
		for lang in ["ru", "en"]:
			loc.set_locale(lang)
			root.current_screen = screen_index
			settings.resolution = dims
			settings.window_mode = "windowed"
			settings.apply()
			var desktop := DisplayServer.screen_get_usable_rect(screen_index)
			var body := DisplayServer.window_get_size_with_decorations(root.get_window_id())
			if borderless_client:
				# Exercise a real FHD client without changing the user’s desktop mode.
				root.borderless = true
				root.size = dims
			else:
				_check(not desktop.has_area() or (body.x <= desktop.size.x and body.y <= desktop.size.y),
					"%s %s window including its frame fits %s" % [lang, dims, desktop.size])
			# Avoid holding focus or leaving a game window on the user's display.
			root.position = Vector2i(-4000, -1800)
			await _frames(14)
			var stamp := "%s-%dx%d%s" % [lang, dims.x, dims.y, "-exact" if borderless_client else ""]
			print("DISPLAY CLIENT: ", stamp, " actual=", root.size, " logical=", root.get_visible_rect().size)
			if borderless_client:
				_check(root.size == dims, stamp + " has the exact FHD client size")
			_check(root.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL, stamp + " fills the client without forcing an integer step")
			for tab in ["journal", "inventory", "character", "map", "game"]:
				menu.open(tab)
				await _frames(8)
				_check(menu.current_tab() == tab, stamp + " opened " + tab)
				_check(root.get_visible_rect().encloses(menu._strip.get_global_rect()), stamp + " navigation fits " + tab)
				if tab == "inventory":
					bag._select(&"lantern_blade")
					await _frames(6)
					var bounds: Rect2 = bag._panel.get_global_rect()
					_check(root.get_visible_rect().encloses(bounds), stamp + " inventory frame fits")
					_check(bounds.encloses(bag._detail_actions.get_global_rect()), stamp + " equip action is inside the frame")
					if lang == "ru":
						await RenderingServer.frame_post_draw
						var png := root.get_texture().get_image()
						# Keep-aspect may leave a single black pixel outside the rendered frame.
						var delta := (root.size - png.get_size()).abs()
						_check(delta.x <= 1 and delta.y <= 1, stamp + " captured actual client pixels (one-pixel aspect tolerance)")
						_check(png.save_png(out.path_join("Echoes-Inventory-" + stamp + ".png")) == OK, stamp + " saved a frame")
			menu.close()
			await _frames(5)
			_check(not paused, stamp + " resumes gameplay")
	print("DISPLAY: ", _failures, " failed")
	quit(int(_failures > 0))
