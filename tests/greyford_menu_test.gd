extends Node
## Run with godot --headless --fixed-fps 60 res://tests/greyford_menu_test.tscn.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MENU OK: " if ok else "MENU FAIL: ") + label)
	failed += int(not ok)


func wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await wait_frames(2)


func expect_preview_centred(creator: CharacterCreator, detail: String) -> void:
	var holder := creator._preview_holder
	var preview := creator._preview
	var ink := preview.pose_bounds()
	var seen := Rect2(preview.position + ink.position * preview.scale, ink.size * preview.scale)
	expect(ink.has_area() and Rect2(Vector2.ZERO, holder.size).encloses(seen)
		and seen.get_center().distance_to(holder.size * 0.5) <= 1.0,
		"creator centres the visible pixels: " + detail)


func exercise() -> void:
	SaveService.save_dir = "user://menu-fixture-%s" % Time.get_ticks_usec()
	var root := ROOT.instantiate()
	add_child(root)
	await wait_frames(60)
	var layer := root.get_node("MenuLayer")
	var menu := layer.get_child(0) as MainMenu
	expect(menu._buttons.get_child(0).has_focus(), "fresh game focuses New")
	expect(menu._buttons.get_child(1).disabled, "empty save cannot continue")
	var view := menu.get_node("HarbourBackdrop") as SubViewport
	var stage := view.get_node("HarbourDiorama")
	var ground := stage.get_node("SceneryGround") as TilePainter
	var harbour := (load("res://scenes/locations/greyford_harbour.tscn") as PackedScene).instantiate()
	expect(ground.layout == (harbour.get_node("Ground") as TilePainter).layout, "title uses the playable harbour layout")
	expect(stage.has_node("WaterfrontProps/Lamp2") and stage.has_node("Ferry"), "title uses the playable harbour props")
	expect(view.gui_disable_input and get_tree().get_nodes_in_group(&"player").is_empty(), "view does not start a second world")
	harbour.free()
	for locale in ["ru", "en"]:
		Localization.set_locale(locale)
		menu._refresh()
		await wait_frames(4)
		expect(menu._subtitle.text == tr("TITLE_GREYFORD"), locale + " district")
		expect(menu._footer.text == tr("CREDITS_LIMEZU") + "\nScott Buckley · CC BY 4.0"
			and not menu._footer.text.contains("Music: original")
			and not menu._footer.text.contains("Музыка: оригинальная")
			and menu._art_notice.visible == not AssetLibrary.has_limezu(),
			locale + " maps attribution and fallback notice to separate controls")
		for target: Vector2i in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
			get_window().size = target
			await wait_frames(4)
			var fits := true
			for c: Control in menu.find_children("*", "Control", false, false):
				fits = fits and menu.get_global_rect().encloses(c.get_global_rect())
			expect(fits and menu._buttons.get_rect().end.y < 215, locale + " bounds at " + str(target))
	await press(&"ui_down")
	await press(&"ui_accept")
	if menu._settings == null or not menu._settings.visible:
		push_error("Settings inaccessible from keyboard")
		get_tree().quit(1)
		return
	await press(&"pause")
	expect(menu._buttons.get_child(2).has_focus(), "return from settings")
	await press(&"ui_up")
	await press(&"ui_accept")
	await wait_frames(60)
	expect(layer.get_child(0) is CharacterCreator, "New opens character creation")
	var creator := layer.get_child(0) as CharacterCreator
	for target: Vector2i in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		get_window().size = target
		await wait_frames(4)
		expect_preview_centred(creator, str(target))
		for jig in 3:
			creator._randomize()
			await wait_frames(2)
			expect_preview_centred(creator, "%s random outfit %d" % [str(target), jig + 1])
	SceneFlow.begin_new_game({"name": "Greyford"})
	await wait_frames(100)
	DialogueService.end()
	expect(SaveService.save_game(2) == OK, "save into secondary slot")
	var broken := FileAccess.open(SaveService.slot_path(1), FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	SceneFlow.show_main_menu()
	await wait_frames(60)
	menu = layer.get_child(0) as MainMenu
	expect(menu._buttons.get_child(1).has_focus() and menu._resume_slot == 2, "malformed primary skipped")
	GameState.player_name = "Not saved"
	await press(&"ui_accept")
	await wait_frames(100)
	expect(GameState.player_name == "Greyford" and GameState.is_playing, "Continue restores slot 2")
	print("MENU failures: ", failed)
	get_tree().quit(int(failed > 0))
