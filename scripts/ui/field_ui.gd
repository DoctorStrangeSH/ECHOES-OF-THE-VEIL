extends RefCounted
## Greyford field notes. Local styles only: no mutation of the cached theme.
const NIGHT := Color("10202bf6")
const BRASS := Color("eeb96e")
const SEA := Color("95daca")
const IVORY := Color("fff0d6")


static func strip(fill: Color, edge: Color, x: int, y: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.border_width_left = 2
	s.content_margin_left = x
	s.content_margin_right = x
	s.content_margin_top = y
	s.content_margin_bottom = y
	return s


static func button(b: Button, compact := false) -> void:
	var x := 5 if compact else 7
	var y := 2 if compact else 3
	var base := strip(NIGHT, Color("406861"), x, y)
	var over := strip(Color("20474b"), SEA, x, y)
	var selected := strip(Color("245454"), BRASS, x, y)
	var ring := strip(Color.TRANSPARENT, BRASS, x, y)
	ring.set_border_width_all(1)
	var styles := {"normal": base, "hover": over, "pressed": selected, "hover_pressed": selected, "focus": ring}
	for state: String in styles:
		b.add_theme_stylebox_override(state, styles[state])
	b.add_theme_color_override("font_color", IVORY)
	for key in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, BRASS)
	if not compact:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Shared materials for the pause-menu pages, independent of the art pack.
const DESK := Color("172630")
const WELL := Color("101a22")
const MUTED := Color("b4c7c7")
const EDGE := Color("476260")


static func desk_style(fill: Color, edge: Color = EDGE, x := 6, y := 5) -> StyleBoxFlat:
	var s := strip(fill, edge, x, y)
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	return s


static func desk_button(b: Button, compact := false) -> void:
	button(b, compact)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("disabled", desk_style(WELL, Color("2f4046"), 5, 3))
	b.add_theme_color_override("font_disabled_color", Color("9bafb2"))


static func section(parent: Container, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", desk_style(WELL))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", BRASS)
	box.add_child(label)
	return box
