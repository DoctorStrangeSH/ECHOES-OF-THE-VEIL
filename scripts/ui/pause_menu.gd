class_name PauseMenu
extends CanvasLayer
## The pause page doubles as a postcard from the player's current stop.
## Changing scenes needs a second action; Esc always cancels that change.

const Desk := preload("res://scripts/ui/field_ui.gd")
const QUAY := preload("res://assets/title/greyford.webp")

var _dim: ColorRect
var _panel: PanelContainer
var _settings: SettingsScreen
var _hud: Hud
var _actions := {}
var _place: Label
var _stamp: Label
var _profile: Label
var _save_note: Label
var _buttons: VBoxContainer
var _confirm: VBoxContainer
var _confirm_title: Label
var _proceed: Button
var _cancel: Button
var _pending := ""


func setup(hud: Hud) -> void:
	_hud = hud


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_dim.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause"):
		return
	if is_open():
		get_viewport().set_input_as_handled()
		if confirming():
			cancel_confirmation()
		else:
			close()
	elif _can_open():
		get_viewport().set_input_as_handled()
		open()


func is_open() -> bool:
	return _dim.visible


func _can_open() -> bool:
	return GameState.is_playing and not SceneFlow.is_transitioning \
		and not (_hud != null and _hud.dialogue_open) \
		and not GameState.has_flag(&"ending.epilogue_pending")


func open() -> void:
	if not _can_open():
		return
	get_tree().paused = true
	_pending = ""
	_confirm.hide()
	_buttons.show()
	_refresh_texts()
	_dim.visible = true
	(_actions["MENU_CONTINUE"] as Button).grab_focus()


func close() -> void:
	_pending = ""
	_dim.visible = false
	get_tree().paused = false


func confirming() -> bool:
	return _pending != ""


func _request(key: String) -> void:
	_pending = key
	_confirm_title.text = tr("PAUSE_CONFIRM_" + key)
	_proceed.text = tr(key)
	_buttons.hide()
	_confirm.show()
	_cancel.grab_focus()


func cancel_confirmation() -> void:
	var previous := _pending
	_pending = ""
	_confirm.hide()
	_buttons.show()
	if _actions.has(previous):
		(_actions[previous] as Button).grab_focus()


func _accept() -> void:
	var key := _pending
	close()
	match key:
		"MENU_LOAD":
			SaveService.load_game()
		"MENU_MAIN_MENU":
			SceneFlow.show_main_menu()
		"MENU_QUIT":
			get_tree().quit()


func _on_save() -> void:
	if SaveService.save_game() == OK:
		close()
	else:
		_save_note.text = tr("PAUSE_SAVE_FAILED")
		_save_note.add_theme_color_override("font_color", Desk.BRASS)


func _on_settings() -> void:
	if _settings == null:
		_settings = SettingsScreen.new()
		add_child(_settings)
		_settings.closed.connect(func() -> void:
			_panel.show()
			_refresh_texts()
			(_actions["MENU_SETTINGS"] as Button).grab_focus())
	_panel.hide()
	_settings.open()


func _refresh_texts() -> void:
	for key: String in _actions:
		(_actions[key] as Button).text = tr(key)
	var location := SceneFlow.current_location as Location
	_place.text = tr(location.name_key) if location != null and not location.name_key.is_empty() else "Echoes of the Veil"
	_stamp.text = tr("PAUSE_TIME") % [WorldClock.day, WorldClock.time_text()]
	_profile.text = tr("PROG_TITLE") % [GameState.player_name, Progression.level]
	_save_note.add_theme_color_override("font_color", Desk.MUTED)
	var slot := SaveService.DEFAULT_SLOT
	var summary := SaveService.slot_summary(slot) if SaveService.has_save(slot) else {}
	var load_button := _actions["MENU_LOAD"] as Button
	load_button.disabled = summary.is_empty()
	load_button.focus_mode = Control.FOCUS_NONE if load_button.disabled else Control.FOCUS_ALL
	if summary.is_empty():
		_save_note.text = tr("PAUSE_UNREADABLE" if SaveService.has_save(slot) else "PAUSE_EMPTY") % slot
	else:
		var minutes := int(summary.play_time_seconds / 60.0)
		_save_note.text = tr("PAUSE_SLOT") % [slot, minutes / 60, minutes % 60]


func _label(parent: Container, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _action(parent: Container, callback: Callable) -> Button:
	var b := Button.new()
	Desk.desk_button(b, true)
	b.custom_minimum_size.y = 23
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color("040e18c0")
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.theme = UiTheme.get_theme()
	add_child(_dim)
	_panel = PanelContainer.new()
	_dim.add_child(_panel)
	GameMenu.place_window(_panel)
	_panel.add_theme_stylebox_override("panel", Desk.desk_style(Desk.DESK, Desk.EDGE, 10, 10))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 13)
	_panel.add_child(columns)
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 3)
	columns.add_child(card)
	var photo := TextureRect.new()
	var crop := AtlasTexture.new()
	crop.atlas = QUAY
	crop.region = Rect2(414, 46, 532, 286)
	photo.texture = crop
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	photo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(photo)
	_stamp = _label(card, 9, Desk.SEA)
	_place = _label(card, 13, Desk.IVORY)
	_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place.max_lines_visible = 2
	_profile = _label(card, 9, Desk.MUTED)
	_save_note = _label(card, 8, Desk.MUTED)
	var inset := PanelContainer.new()
	inset.add_theme_stylebox_override("panel", Desk.desk_style(Desk.WELL, Desk.EDGE, 8, 8))
	inset.custom_minimum_size.x = 160
	columns.add_child(inset)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 5)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	inset.add_child(_buttons)
	_actions["MENU_CONTINUE"] = _action(_buttons, close)
	var resume := _actions["MENU_CONTINUE"] as Button
	resume.add_theme_stylebox_override("normal", Desk.strip(Color("234846"), Desk.BRASS, 6, 3))
	resume.custom_minimum_size.y = 28
	_actions["MENU_SAVE"] = _action(_buttons, _on_save)
	_actions["MENU_LOAD"] = _action(_buttons, _request.bind("MENU_LOAD"))
	_actions["MENU_SETTINGS"] = _action(_buttons, _on_settings)
	_buttons.add_spacer(false)
	_actions["MENU_MAIN_MENU"] = _action(_buttons, _request.bind("MENU_MAIN_MENU"))
	_actions["MENU_QUIT"] = _action(_buttons, _request.bind("MENU_QUIT"))
	_confirm = VBoxContainer.new()
	_confirm.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm.add_theme_constant_override("separation", 7)
	inset.add_child(_confirm)
	_confirm_title = _label(_confirm, 10, Desk.BRASS)
	_confirm_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var notice := _label(_confirm, 9, Desk.IVORY)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.text = "PAUSE_UNSAVED"
	_cancel = _action(_confirm, cancel_confirmation)
	_cancel.text = "CC_BACK"
	_proceed = _action(_confirm, _accept)
	_confirm.hide()
