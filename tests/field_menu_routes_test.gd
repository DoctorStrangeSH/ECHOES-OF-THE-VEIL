extends Node
## Cross-tab verification; use the actual bindings on a fresh game.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TAB ROUTE OK: " if ok else "TAB ROUTE FAIL: ") + label)
	failed += int(not ok)


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func press_key(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event, true)
		await frames(2)


func press_pad(key: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = key
		event.pressed = down
		get_viewport().push_input(event, true)
		await frames(2)


func check_tab(tab: String, locale: String) -> void:
	var menu := GameMenu.instance
	expect(menu.current_tab() == tab and get_tree().paused == (tab != ""), "%s: %s + pause state" % [locale, tab if tab != "" else "play"])
	if tab != "":
		expect(get_viewport().get_visible_rect().encloses(menu._strip.get_global_rect()), "%s: %s tab strip fits" % [locale, tab])


func exercise() -> void:
	SaveService.save_dir = "user://field-path-%s" % Time.get_ticks_usec()
	var game := ROOT.instantiate()
	add_child(game)
	await frames(60)
	SceneFlow.begin_new_game({"name": "Проверка Грейфорда / Greyford"})
	for i in 240:
		await get_tree().process_frame
		if SceneFlow.current_location is Location and not SceneFlow.is_transitioning:
			break
	DialogueService.end()
	await frames(5)
	for layout in [["ru", Vector2i(1366, 768)], ["en", Vector2i(1920, 1080)]]:
		var locale: String = layout[0]
		Localization.set_locale(locale)
		get_window().size = layout[1]
		await frames(5)
		await press_key(KEY_TAB)
		check_tab("journal", locale)
		await press_key(KEY_I)
		check_tab("inventory", locale)
		await press_key(KEY_C)
		check_tab("character", locale)
		await press_pad(JOY_BUTTON_LEFT_STICK)
		check_tab("map", locale)
		expect(not (game.city_map as MapScreen).travel, "%s: map shortcut cannot trigger travel" % locale)
		await press_key(KEY_ESCAPE)
		check_tab("", locale)
		await press_pad(JOY_BUTTON_START)
		check_tab("game", locale)
		expect(not SaveService.has_any_save(), "%s: navigation does not save" % locale)
		await press_pad(JOY_BUTTON_START)
		check_tab("", locale)
	print("TAB ROUTE failures: %d" % failed)
	get_tree().quit(int(failed > 0))
