class_name SettingsScreen
extends CanvasLayer
## One sheet shared by the waterfront title and the pause screen.

signal closed

const Desk := preload("res://scripts/ui/field_ui.gd")
var _panel: PanelContainer
var _list: VBoxContainer
var _desc: Label
var _rows: Dictionary = {}
var _mix_labels: Dictionary = {}
var _dragging := false
var _mix_dirty := false


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	get_tree().root.size_changed.connect(_refresh_resolution)
	visible = false


func open() -> void:
	visible = true
	_refresh()
	(_rows["guidance"] as Button).grab_focus()
	_show_desc("guidance")


func close() -> void:
	_dragging = false
	_commit_mix()
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color("040e18d5")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.theme = UiTheme.get_theme()
	add_child(dim)
	_panel = PanelContainer.new()
	dim.add_child(_panel)
	GameMenu.place_window(_panel)
	_panel.add_theme_stylebox_override("panel", Desk.desk_style(Desk.DESK, Desk.EDGE, 10, 8))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 5)
	_panel.add_child(_list)
	var title := Label.new()
	title.name = "Title"
	title.text = "SETTINGS_TITLE"
	title.add_theme_color_override("font_color", Desk.BRASS)
	title.add_theme_font_size_override("font_size", 13)
	_list.add_child(title)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 8)
	_list.add_child(columns)
	var play := Desk.section(columns, "SETTINGS_PLAY_HEADING")
	var device := Desk.section(columns, "SETTINGS_DEVICE_HEADING")
	for id: String in ["guidance", "text_speed", "language"]:
		_add_row(play, id)
	for id: String in ["volume", "music"]:
		_add_mix(device, id)
	for id: String in ["window_mode", "resolution"]:
		_add_row(device, id)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size.y = 28
	_desc.add_theme_font_size_override("font_size", 9)
	_desc.add_theme_color_override("font_color", Desk.MUTED)
	_list.add_child(_desc)
	var back := Button.new()
	back.name = "Back"
	back.text = "CC_BACK"
	back.custom_minimum_size.x = 95
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(close)
	Desk.desk_button(back, true)
	_list.add_child(back)


func _add_row(parent: Container, id: String) -> void:
	var b := Button.new()
	b.custom_minimum_size.y = 22
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Desk.desk_button(b)
	b.pressed.connect(_on_row.bind(id))
	b.focus_entered.connect(_show_desc.bind(id))
	b.mouse_entered.connect(_show_desc.bind(id))
	parent.add_child(b)
	_rows[id] = b


func _add_mix(parent: Container, id: String) -> void:
	var pair := HBoxContainer.new()
	parent.add_child(pair)
	var label := Label.new()
	label.add_theme_color_override("font_color", Desk.IVORY)
	label.add_theme_font_size_override("font_size", 8)
	label.custom_minimum_size.x = 85
	pair.add_child(label)
	_mix_labels[id] = label
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 17
	slider.max_value = GameSettings.VOLUME_STEPS
	slider.step = 1
	slider.scrollable = false
	slider.add_theme_stylebox_override("slider", Desk.desk_style(Desk.DESK, Desk.EDGE, 1, 2))
	slider.add_theme_stylebox_override("grabber_area", Desk.desk_style(Desk.SEA, Desk.SEA, 1, 2))
	slider.add_theme_stylebox_override("grabber_area_highlight", Desk.desk_style(Desk.BRASS, Desk.BRASS, 1, 2))
	slider.focus_entered.connect(_show_desc.bind(id))
	slider.mouse_entered.connect(_show_desc.bind(id))
	slider.drag_started.connect(func() -> void: _dragging = true)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		_dragging = false
		_commit_mix())
	slider.value_changed.connect(_change_mix.bind(id))
	pair.add_child(slider)
	_rows[id] = slider


func _change_mix(value: float, id: String) -> void:
	if not visible:
		return
	if id == "volume":
		GameSettings.set_mix(int(value), GameSettings.music)
	else:
		GameSettings.set_mix(GameSettings.volume, int(value))
	_mix_dirty = true
	_refresh_mix(id)
	# A click may emit value_changed before drag_started. Keyboard edits have
	# no corresponding drag_ended, so commit them at the end of this frame.
	if not _dragging:
		_commit_mix.call_deferred()


func _commit_mix() -> void:
	if _mix_dirty and not _dragging:
		GameSettings.save_settings()
		_mix_dirty = false


func _refresh_mix(id: String) -> void:
	var value := int(GameSettings.get(id))
	(_rows[id] as HSlider).set_value_no_signal(value)
	var key := "SETTINGS_VOLUME" if id == "volume" else "SETTINGS_MUSIC"
	(_mix_labels[id] as Label).text = tr(key) % (value * 10)


func _on_row(id: String) -> void:
	match id:
		"guidance":
			GameSettings.cycle_guidance()
		"window_mode":
			GameSettings.cycle_window_mode()
		"resolution":
			GameSettings.cycle_resolution()
		"text_speed":
			GameSettings.cycle_text_speed()
		"language":
			GameSettings.cycle_language()
	_refresh()
	_show_desc(id)


func _show_desc(id: String) -> void:
	match id:
		"guidance":
			_desc.text = tr("SETTINGS_GUIDANCE_" + GameSettings.guidance.to_upper() + "_DESC")
		"resolution":
			_desc.text = tr("SETTINGS_RESOLUTION_DESC")
		"window_mode":
			_desc.text = tr("SETTINGS_WINDOW_DESC")
		"volume", "music":
			_desc.text = tr("SETTINGS_AUDIO_HINT")
		"text_speed":
			_desc.text = tr("SETTINGS_SPEECH_HINT")
		"language":
			_desc.text = tr("SETTINGS_LANGUAGE_HINT")


func _refresh() -> void:
	(_rows["guidance"] as Button).text = tr("SETTINGS_GUIDANCE") % tr("SETTINGS_GUIDANCE_" + GameSettings.guidance.to_upper())
	for id: String in ["volume", "music"]:
		_refresh_mix(id)
	(_rows["window_mode"] as Button).text = tr("SETTINGS_WINDOW_MODE") % tr("SETTINGS_WINDOW_" + GameSettings.window_mode.to_upper())
	_refresh_resolution()
	(_rows["text_speed"] as Button).text = tr("SETTINGS_TEXT_SPEED") % tr("SETTINGS_TEXT_" + GameSettings.text_speed.to_upper())
	(_rows["language"] as Button).text = tr("SETTINGS_LANGUAGE") % ("Русский" if Localization.get_locale().begins_with("ru") else "English")


func _refresh_resolution() -> void:
	var res := GameSettings.effective_resolution()
	var size_button := _rows["resolution"] as Button
	size_button.text = tr("SETTINGS_RESOLUTION") % ("%d × %d" % [res.x, res.y])
	size_button.disabled = GameSettings.window_mode != "windowed"
	size_button.focus_mode = Control.FOCUS_NONE if size_button.disabled else Control.FOCUS_ALL

