extends Node
## Exercise the 480×270 logical canvas with the real bootstrap, not a mock UI.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("FIELD OK: " if ok else "FIELD FAIL: ") + label)
	failed += int(not ok)


func settle() -> void:
	for i in 8:
		await get_tree().process_frame


func press_f1() -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F1
		key.pressed = down
		Input.parse_input_event(key)
		await settle()


func exercise() -> void:
	SaveService.save_dir = "user://field-ui-test-%s" % Time.get_ticks_usec()
	var game := ROOT.instantiate()
	add_child(game)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Field fixture"})
	for i in 240:
		await get_tree().process_frame
		if SceneFlow.current_location is Location and not SceneFlow.is_transitioning:
			break
	DialogueService.end()
	var hud: Hud = game.hud
	await settle()
	var help := hud._controls.get_node("Text") as Label
	expect(hud._controls.visible and help.text == tr("HUD_CONTROLS_INTRO"), "new game shows only a short controls hint")
	# Walking shortens the reminder without altering the player's action.
	Input.action_press(&"move_right")
	await settle()
	Input.action_release(&"move_right")
	expect(hud._controls_intro_t <= Hud.CONTROLS_AFTER_MOVING_SECONDS, "walking shortens the hint")
	hud._update_controls_card(Hud.CONTROLS_AFTER_MOVING_SECONDS)
	expect(not hud._controls.visible, "short hint expires without obstructing the town")
	for locale in ["ru", "en"]:
		Localization.set_locale(locale)
		await press_f1()
		expect(hud._controls.visible and help.text.begins_with(tr("HUD_CONTROLS")), locale + " F1 opens a full reference on demand")
		await press_f1()
		expect(not hud._controls.visible, "F1 closes the reference without reopening the intro")
	expect(hud._actions_button.visible and not hud._keys_hint.visible, "shortcuts are collapsed by default")
	hud._actions_button.pressed.emit()
	expect(hud._keys_hint.visible, "mouse opens shortcuts on demand")
	(hud._keys_hint.get_child(-1) as Button).pressed.emit()
	expect(not hud._keys_hint.visible, "choosing a shortcut closes the tray")
	expect(hud._controls.visible, "the mouse help button also retrieves controls")
	SceneFlow.transition_started.emit()
	await settle()
	expect(not hud._controls.visible, "travel clears the reference without replaying the intro")
	EventHub.location_name_requested.emit("First location")
	EventHub.location_name_requested.emit("Second location")
	expect(hud._toast_label.text == "Second location" and not hud._toast_queue.has("First location"),
		"a fast move replaces the stale place name instead of queueing it")
	EventHub.toast_requested.emit("Clue added")
	SceneFlow.transition_started.emit()
	expect(hud._toast_label.text == "Clue added", "leaving clears the place name but keeps the clue toast")
	EventHub.location_name_requested.emit("Third location")
	expect(hud._toast_label.text == "Third location" and hud._toast_queue.count("Clue added") == 1,
		"arriving shows the new place without losing the interrupted clue")
	EventHub.location_name_requested.emit("")
	expect(hud._toast_label.text == "Clue added" and not hud._toast_is_location, "unnamed areas also clear the old place name")
	var book: JournalScreen = game.journal
	var screen := get_viewport().get_visible_rect()
	for locale in ["ru", "en"]:
		Localization.set_locale(locale)
		hud._objective_t = 0
		hud._on_focus_changed(tr("JOURNAL_TITLE"))
		await settle()
		hud._actions_button.pressed.emit()
		await settle()
		print(locale, " ", screen, " ", hud._keys_hint.get_global_rect(), " ", hud._prompt_panel.get_global_rect())
		expect(screen.encloses(hud._keys_hint.get_global_rect()), "actions fit")
		expect(not hud._keys_hint.get_global_rect().intersects(hud._prompt_panel.get_global_rect()), "prompt clear of actions")
		(hud._keys_hint.get_child(0) as Button).pressed.emit()
		await settle()
		expect(book.is_open() and get_tree().paused, "journal from field action")
		expect(screen.encloses(book._tabs.get_global_rect()), "journal tabs fit")
		for i in [1, 2, 0]:
			(book._tabs.get_child(i) as Button).pressed.emit()
			await settle()
			expect(get_viewport().gui_get_focus_owner() != null, "focus on tab %d" % i)
		GameMenu.instance.close()
		await settle()
		expect(not get_tree().paused and not hud._keys_hint.visible, "journal returns to a clear playfield")
		var answers := []
		for i in 9:
			answers.append({"text": tr("JOURNAL_TITLE").repeat(15), "next": null})
		DialogueService._begin(&"field", {"start": "a", "nodes": {"a": {"speaker": "player", "text": "JOURNAL_TITLE", "choices": answers}}}, {})
		await settle()
		if hud._text_label.visible_ratio < 1:
			var action := InputEventAction.new()
			action.action = &"ui_accept"
			action.pressed = true
			hud._input(action)
		await settle()
		var last := hud._choices_box.get_child(8) as Button
		last.grab_focus()
		await settle()
		print(locale, " ", hud._dialogue_panel.get_global_rect(), " ", hud._answers.get_global_rect(), " ", last.get_global_rect())
		expect(screen.encloses(hud._dialogue_panel.get_global_rect()), "dialogue fits")
		expect(hud._answers.get_global_rect().grow(1).encloses(last.get_global_rect()), "scroll follows final answer")
		var confirm := InputEventAction.new()
		confirm.action = &"ui_accept"
		confirm.pressed = true
		hud._input(confirm)
		await settle()
		expect(not DialogueService.is_active, "accept closes dialogue")
	get_tree().quit(int(failed > 0))
