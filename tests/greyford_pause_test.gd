extends Node
## Exercise the same pause & settings pages the player reaches via Esc.
## Both preferences and save data use isolated paths.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("PAUSE OK: " if ok else "PAUSE FAIL: ") + label)
	failed += int(not ok)


func settle(count := 6) -> void:
	for i in count:
		await get_tree().process_frame


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func mouse(target: Control, down: bool, fraction := 0.5) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	var bounds := target.get_global_rect()
	event.position = bounds.position + bounds.size * Vector2(fraction, 0.5)
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_viewport().push_input(event, true)


func click(target: Control) -> void:
	mouse(target, true)
	mouse(target, false)
	await settle()


func stored_volume() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(GameSettings.settings_path) != OK:
		return -1
	return int(cfg.get_value("audio", "volume", -1))


func exercise() -> void:
	SaveService.save_dir = "user://pause-fixture-%s" % Time.get_ticks_usec()
	GameSettings.settings_path = "user://pause-preferences-%s.cfg" % Time.get_ticks_usec()
	GameSettings.window_mode = "windowed"
	var game := ROOT.instantiate()
	add_child(game)
	await settle(60)
	SceneFlow.begin_new_game({"name": "Greyford — обитатель с длинным именем на берегу моря"})
	for i in 240:
		await get_tree().process_frame
		if SceneFlow.current_location is Location and not SceneFlow.is_transitioning:
			break
	DialogueService.end()
	var page := game.get_node("PauseMenu") as PauseMenu
	for locale in ["ru", "en"]:
		for target: Vector2i in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
			var mode := "%s %s" % [locale, target]
			Localization.set_locale(locale)
			get_window().size = target
			await settle()
			await key(KEY_ESCAPE)
			var view := get_viewport().get_visible_rect()
			var resume := page._actions["MENU_CONTINUE"] as Button
			var options := page._actions["MENU_SETTINGS"] as Button
			expect(page.is_open() and get_tree().paused and resume.has_focus(), mode + " Esc pauses and focuses resume")
			expect(view.encloses(page._panel.get_global_rect()) and view.encloses(GameMenu.instance._strip.get_global_rect()), mode + " panel and tab strip fit")
			expect((page._actions["MENU_LOAD"] as Button).disabled, mode + " no invalid load")
			await click(page._actions["MENU_MAIN_MENU"])
			expect(page.confirming() and page._cancel.has_focus() and not GameMenu.instance._strip.visible, mode + " leave requires opt-in")
			await key(KEY_ESCAPE)
			expect(not page.confirming() and page.is_open() and (page._actions["MENU_MAIN_MENU"] as Button).has_focus(), mode + " Esc cancels leaving")
			await click(options)
			var settings := page._settings
			expect(settings != null and settings.is_open() and not GameMenu.instance._strip.visible, mode + " modal hides game tabs")
			if settings == null:
				get_tree().quit(1)
				return
			var panel := settings._panel.get_global_rect()
			var fits := view.encloses(panel) and panel.encloses(settings._desc.get_global_rect())
			for row: Control in settings._rows.values():
				fits = fits and panel.encloses(row.get_global_rect())
			expect(fits, mode + " all controls fit")
			var speed := GameSettings.text_speed
			await click(settings._rows["text_speed"])
			expect(speed != GameSettings.text_speed, mode + " text speed changes")
			var language := settings._rows["language"] as Button
			await click(language)
			expect(not Localization.get_locale().begins_with(locale) and language.has_focus(), mode + " language changes in place")
			await key(KEY_ESCAPE)
			expect(page.is_open() and not settings.is_open() and options.has_focus() and get_tree().paused, mode + " Esc returns to settings button")
			expect((GameMenu.instance._buttons["game"] as Button).text == tr("TAB_GAME"), mode + " tab language refreshed")
			await click(resume)
			expect(not page.is_open() and not get_tree().paused, mode + " Resume returns to play")
	# A malformed primary must not enable Load. A recoverable backup must.
	await settle()
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var file := FileAccess.open(SaveService.slot_path(1), FileAccess.WRITE)
	file.store_string("{")
	file.close()
	await key(KEY_ESCAPE)
	expect((page._actions["MENU_LOAD"] as Button).disabled, "unreadable slot disabled")
	await click(page._actions["MENU_SAVE"])
	expect(not get_tree().paused and not SaveService.slot_summary().is_empty(), "Save writes a readable slot")
	var backup := SaveService.slot_path(1, ".bak")
	expect(DirAccess.rename_absolute(SaveService.slot_path(1), backup) == OK, "move fixture to backup")
	await key(KEY_ESCAPE)
	expect(not (page._actions["MENU_LOAD"] as Button).disabled, "valid backup remains available")
	await click(page._actions["MENU_LOAD"])
	expect(page.confirming(), "load requires confirmation")
	await click(page._cancel)
	await click(page._actions["MENU_SETTINGS"])
	var settings := page._settings
	var mixer := settings._rows["volume"] as HSlider
	GameSettings.set_mix(8, 7)
	GameSettings.save_settings()
	settings._refresh()
	await settle()
	mouse(mixer, true, 0.2)
	await settle()
	expect(GameSettings.volume != 8 and stored_volume() == 8, "drag previews without writing preferences")
	mouse(mixer, false, 0.2)
	await settle()
	expect(stored_volume() == GameSettings.volume, "release persists volume")
	var level := GameSettings.volume
	await key(KEY_RIGHT)
	expect(GameSettings.volume == level + 1 and stored_volume() == GameSettings.volume, "keyboard step persisted")
	var old_music := GameSettings.music
	var old_speed := GameSettings.text_speed
	await click(settings._rows["window_mode"])
	expect((settings._rows["resolution"] as Button).disabled, "full-screen disables window size")
	await click(settings._list.get_node("Back"))
	expect(page.is_open() and get_tree().paused and not settings.is_open(), "Back leaves game paused")
	GameSettings.music = 0
	GameSettings.text_speed = "invalid"
	GameSettings.load_settings()
	expect(GameSettings.music == old_music and GameSettings.text_speed == old_speed, "settings reload from disk")
	await click(page._actions["MENU_SETTINGS"])
	mouse(mixer, true, 0.8)
	await settle()
	await key(KEY_ESCAPE)
	var committed := GameSettings.volume
	mouse(mixer, false, 0.8)
	await settle()
	expect(stored_volume() == committed and page.is_open() and not settings.is_open(), "escape commits current amount before hiding mixer")
	await key(KEY_ESCAPE)
	expect(not get_tree().paused and not page.is_open(), "final Escape resumes")
	print("PAUSE failures: ", failed)
	get_tree().quit(int(failed > 0))
