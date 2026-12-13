class_name MainMenu
extends Control
## Greyford waterfront. Compose in the same 480 × 270 coordinates as the HUD.
const HARBOUR_BACKDROP := preload("res://scripts/ui/harbour_title_backdrop.gd")
const AMBER := Color("#ffc477")
const MIST := Color("#a7d6c6")
const IVORY := Color("#ffefd2")

var _buttons: VBoxContainer
var _subtitle: Label
var _footer: Label
var _art_notice: Label
var _debug_target := 0
var _settings: SettingsScreen
var _debug_button: Button
var _resume_slot := 0
var _scrim: GradientTexture2D


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	_build()
	_refresh()
	(_buttons.get_child(1 if _resume_slot > 0 else 0) as Button).grab_focus()


func _build_backdrop() -> void:
	var viewport := HARBOUR_BACKDROP.new() as SubViewport
	viewport.name = "HarbourBackdrop"
	add_child(viewport)
	var picture := TextureRect.new()
	picture.name = "HarbourView"
	picture.texture = viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.show_behind_parent = true
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(picture)

	var ink := Gradient.new()
	ink.offsets = PackedFloat32Array([0.0, 0.28, 0.46, 0.64, 1.0])
	ink.colors = PackedColorArray([
		Color("#06141cf7"), Color("#06141cde"), Color("#06141c80"),
		Color("#06141c25"), Color("#06141c08")])
	_scrim = GradientTexture2D.new()
	_scrim.width = 480
	_scrim.height = 4
	_scrim.gradient = ink


func _draw() -> void:
	if _scrim != null:
		draw_texture_rect(_scrim, Rect2(Vector2.ZERO, size), false)
	draw_rect(Rect2(41, 90, 130, 0.5), Color(AMBER, 0.6))
	draw_rect(Rect2(0, 245, size.x, 25), Color("#050d16ef"))


func _on_new_game() -> void:
	SceneFlow.start_new_game()


func _on_continue() -> void:
	if _resume_slot > 0 and not SaveService.load_game(_resume_slot):
		_refresh()
		if _resume_slot == 0:
			(_buttons.get_child(0) as Button).grab_focus()


func _on_debug_start() -> void:
	DebugStart.start(DebugStart.TARGETS[_debug_target])


func _on_debug_cycle() -> void:
	_debug_target = (_debug_target + 1) % DebugStart.TARGETS.size()
	_refresh()


func _on_language() -> void:
	if _settings == null:
		_settings = SettingsScreen.new()
		add_child(_settings)
		_settings.closed.connect(func() -> void:
			_refresh()
			(_buttons.get_child(2) as Button).grab_focus())
	_settings.open()


func _latest_valid_slot() -> int:
	var chosen := 0
	var latest := -1
	for slot in range(1, SaveService.MAX_SLOTS + 1):
		if not SaveService.has_save(slot):
			continue
		var summary := SaveService.slot_summary(slot)
		if not summary.is_empty() and int(summary.timestamp) > latest:
			latest = int(summary.timestamp)
			chosen = slot
	return chosen


func _refresh() -> void:
	_subtitle.text = tr("TITLE_GREYFORD")
	var keys := ["MENU_NEW_GAME", "MENU_CONTINUE_GAME", "MENU_SETTINGS", "MENU_QUIT"]
	for i in keys.size():
		(_buttons.get_child(i) as Button).text = tr(keys[i])
	_resume_slot = _latest_valid_slot()
	var resume := _buttons.get_child(1) as Button
	resume.disabled = _resume_slot == 0
	resume.focus_mode = Control.FOCUS_NONE if resume.disabled else Control.FOCUS_ALL
	_footer.text = tr("CREDITS_LIMEZU") + "\nHiraeth · Scott Buckley · CC BY 4.0"
	_art_notice.text = tr("MENU_NO_ASSETS")
	_art_notice.visible = not AssetLibrary.has_limezu()
	if _debug_button != null:
		_debug_button.text = tr("MENU_DEBUG_START") % DebugStart.TARGETS[_debug_target]


func _inscription(words: String, y: int, height: int, tracking: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.position = Vector2(6, y)
	label.size.x = 200
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var face := FontVariation.new()
	face.base_font = ThemeDB.fallback_font
	face.spacing_glyph = tracking
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", height)
	label.add_theme_color_override("font_color", ink)
	add_child(label)
	return label


func _action(callback: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(130, 23)
	button.add_theme_font_size_override("font_size", 10)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#132631c7")
		var ink := IVORY
		match state:
			"hover":
				style.bg_color = Color("#244847")
			"focus":
				style.bg_color = Color("#21403f")
				style.border_color = AMBER
				style.border_width_left = 2
				ink = AMBER
			"pressed", "hover_pressed":
				style.bg_color = AMBER
				ink = Color("#0c202a")
			"disabled":
				style.bg_color = Color.TRANSPARENT
				ink = Color("#859299")
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", ink)
	button.pressed.connect(callback)
	return button


func _build() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_subtitle = _inscription("", 20, 8, 2, MIST)
	_inscription("ECHOES", 31, 26, 3, IVORY)
	_inscription("OF THE VEIL", 65, 12, 4, AMBER)
	_buttons = VBoxContainer.new()
	_buttons.position = Vector2(41, 103)
	_buttons.add_theme_constant_override("separation", 3)
	add_child(_buttons)
	var actions: Array[Callable] = [_on_new_game, _on_continue, _on_language, func() -> void: get_tree().quit()]
	for action in actions:
		_buttons.add_child(_action(action))
	if DebugStart.available():
		_debug_button = _action(_on_debug_start)
		_debug_button.add_theme_font_size_override("font_size", 8)
		var cycle := _action(_on_debug_cycle)
		cycle.custom_minimum_size.x = 23
		cycle.text = ">"
		var row := HBoxContainer.new()
		row.position = Vector2(28, 215)
		row.add_child(_debug_button)
		row.add_child(cycle)
		add_child(row)
	_footer = Label.new()
	_footer.position = Vector2(0, 245)
	_footer.size = Vector2(480, 25)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer.add_theme_font_size_override("font_size", 7)
	_footer.add_theme_constant_override("line_spacing", 1)
	_footer.add_theme_color_override("font_color", Color("#b2c2bf"))
	add_child(_footer)

	# Missing artwork is a build warning, not a third credit line.
	_art_notice = Label.new()
	_art_notice.name = "PlaceholderArtNotice"
	_art_notice.position = Vector2(220, 14)
	_art_notice.size = Vector2(246, 30)
	_art_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_art_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_art_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_notice.add_theme_font_size_override("font_size", 7)
	_art_notice.add_theme_color_override("font_color", IVORY)
	_art_notice.add_theme_constant_override("outline_size", 3)
	_art_notice.add_theme_color_override("font_outline_color", Color("#08141f"))
	add_child(_art_notice)
