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
