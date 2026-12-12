extends Control
## A folded route chart and a fixed ticket stub. Only the explicit departure
## button (or the travel shortcut) books a trip. A pin merely inspects it.
const Desk := preload("res://scripts/ui/field_ui.gd")
const CHART := Rect2(14, 28, 282, 207)
const RUST := Color("ffac8f")
const WATER := Color("153847")
const LAND := Color("284b49")
const COAST := Color("71938a")

var heading := Label.new()
var hint := Label.new()
var ticket := Label.new()
var depart := Button.new()
var back := Button.new()
var info := VBoxContainer.new()
var scroll := ScrollContainer.new()
var title := Label.new()
var hover := ""
var markers := {}
var labels := {}
var here := ""
var selected := ""
var quest := ""
var enabled := []
var links := []
var coast := false
signal picked(id: String)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	mouse_exited.connect(func() -> void: _hover(""))
	heading.position = Vector2(14, 4)
	heading.add_theme_color_override("font_color", Desk.BRASS)
	heading.add_theme_font_size_override("font_size", 11)
	add_child(heading)
	var panel := PanelContainer.new()
	panel.position = Vector2(302, 28)
	panel.size = Vector2(164, 207)
	panel.add_theme_stylebox_override("panel", Desk.desk_style(Desk.DESK))
	add_child(panel)
	var block := VBoxContainer.new()
	panel.add_child(block)
	title.add_theme_color_override("font_color", Desk.BRASS)
	title.add_theme_font_size_override("font_size", 11)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	block.add_child(title)
	ticket.add_theme_color_override("font_color", Desk.SEA)
	ticket.add_theme_font_size_override("font_size", 9)
	ticket.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	block.add_child(ticket)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	block.add_child(scroll)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	scroll.add_child(info)
	for button in [depart, back]:
		Desk.desk_button(button, true)
		# Directional input belongs to the chart, including the gamepad.
		button.focus_mode = Control.FOCUS_NONE
		add_child(button)
		button.size = Vector2(80, 21)
	depart.position = Vector2(386, 240)
	back.position = Vector2(302, 240)
	back.text = "MENU_CLOSE"
	hint.position = Vector2(14, 244)
	hint.add_theme_font_size_override("font_size", 8)
	hint.add_theme_color_override("font_color", Desk.MUTED)
	add_child(hint)


func begin(legend: String, chosen: String, current: String, travelling: bool) -> void:
	heading.text = legend
	heading.visible = travelling
	here = current
	selected = chosen
	markers.clear()
	labels.clear()
	enabled.clear()
	links.clear()
	quest = ""
	for c in info.get_children():
		info.remove_child(c)
		c.queue_free()
	scroll.scroll_vertical = 0
	title.text = ""
	ticket.text = ""
	ticket.visible = false
	depart.visible = travelling
	depart.disabled = true
	back.visible = travelling
	hint.text = tr("ATLAS_TRAVEL_KEYS") if travelling else tr("MAP_HINT_VIEW")
	depart.text = tr("ATLAS_LEAVE")
	queue_redraw()


func show_ticket(text: String, color := Desk.SEA) -> void:
	ticket.visible = true
	ticket.text = text
	ticket.add_theme_color_override("font_color", color)


func quote_trip(fare: int, minutes: int) -> void:
	var enough := Inventory.money >= fare
	var summary := tr("ATLAS_FARE") % [fare, minutes]
	if not enough:
		summary += "\n" + tr("ATLAS_SHORT") % (fare - Inventory.money)
	show_ticket(summary, Desk.SEA if enough else RUST)
	depart.disabled = not enough


func line(text: String, color := Desk.IVORY, size := 8) -> void:
	if text.is_empty():
		return
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	info.add_child(l)


func banner(id: String) -> Rect2:
	var font := get_theme_default_font()
	var w := ceilf(font.get_string_size(labels[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x) + 8
	return Rect2(Vector2(clampf(markers[id].x - w / 2.0, CHART.position.x + 2, CHART.end.x - w - 2),
			markers[id].y + 10).round(), Vector2(w, 14))


func pin(id: String) -> Rect2:
	return Rect2(markers[id] - Vector2(10, 10), Vector2(20, 20))


func hit(p: Vector2) -> String:
	for id: String in markers:
		if pin(id).has_point(p) or banner(id).has_point(p):
			return id
	return ""


func _hover(id: String) -> void:
	if id != hover:
		hover = id
		mouse_default_cursor_shape = CURSOR_ARROW if id.is_empty() else CURSOR_POINTING_HAND
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover(hit(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := hit(event.position)
		if not id.is_empty():
			accept_event()
			picked.emit(id)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("091419f5"))
	_draw_chart()
	for pair: Array in links:
		var a: Vector2 = markers[pair[0]]
		var b: Vector2 = markers[pair[1]]
		var active := selected in pair and (not coast or here in pair)
		draw_dashed_line(a, b, Desk.BRASS if active else Color("8ba69a"), 1.0, 3.0)
	for id: String in markers:
		_draw_pin(id)


func _draw_chart() -> void:
	draw_rect(CHART, WATER)
	var shore := PackedVector2Array([Vector2(14, 107), Vector2(38, 99), Vector2(59, 104),
		Vector2(76, 96), Vector2(97, 112), Vector2(124, 101), Vector2(156, 106),
		Vector2(192, 88), Vector2(211, 76), Vector2(221, 80), Vector2(235, 63),
		Vector2(254, 67), Vector2(274, 50), Vector2(296, 50)])
	if coast:
		shore = PackedVector2Array([Vector2(14, 132), Vector2(56, 125), Vector2(64, 130),
			Vector2(86, 122), Vector2(96, 123), Vector2(124, 109), Vector2(136, 115),
			Vector2(150, 100), Vector2(176, 113), Vector2(205, 97), Vector2(226, 103),
			Vector2(264, 75), Vector2(282, 80), Vector2(296, 68)])
		draw_colored_polygon(PackedVector2Array([Vector2(91, 48), Vector2(109, 39),
			Vector2(136, 48), Vector2(144, 58), Vector2(120, 71), Vector2(95, 65)]), LAND)
	var land := shore.duplicate()
	land.append(CHART.end)
	land.append(Vector2(CHART.position.x, CHART.end.y))
	draw_colored_polygon(land, LAND)
	for depth in [0, 3, 7]:
		var trace := PackedVector2Array()
		for p in shore:
			trace.append(p - Vector2(0, depth))
		draw_polyline(trace, Color(COAST, 0.9 if depth == 0 else 0.24), 1.0)
	for i in 12:
		var x := 24 + i * 23
		draw_line(Vector2(x, 28), Vector2(x, 235), Color(Desk.SEA, 0.07))
	for i in 9:
		var y := 36 + i * 23
		draw_line(Vector2(14, y), Vector2(296, y), Color(Desk.SEA, 0.07))
	draw_rect(CHART, Desk.EDGE, false, 1)
	for p in [CHART.position, Vector2(CHART.end.x, CHART.position.y), CHART.end, Vector2(CHART.position.x, CHART.end.y)]:
		var sign_x := 1 if p.x < 100 else -1
		var sign_y := 1 if p.y < 100 else -1
		draw_line(p, p + Vector2(7 * sign_x, 0), Desk.BRASS, 1)
		draw_line(p, p + Vector2(0, 7 * sign_y), Desk.BRASS, 1)


func _draw_pin(id: String) -> void:
	var pos: Vector2 = markers[id]
	var sel := id == selected
	var ink := Desk.BRASS if sel else (Desk.SEA if id == hover or id == here else Desk.IVORY)
	if not enabled.has(id) and not sel and id != here:
		ink = Desk.MUTED
	if sel or id == hover:
		draw_circle(pos, 10, Color(ink, 0.22))
		draw_arc(pos, 9.0, 0, TAU, 24, ink, 1.0)
	draw_circle(pos, 7, Desk.WELL)
	if id == here:
		draw_circle(pos, 4, Desk.SEA)
		draw_circle(pos, 1.5, Desk.WELL)
	elif enabled.has(id):
		draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -4), pos + Vector2(4, 0),
			pos + Vector2(0, 4), pos + Vector2(-4, 0)]), ink)
	else:
		draw_arc(pos, 3, 0, TAU, 16, ink, 1.0)
	if id == quest:
		draw_line(pos + Vector2(9, -6), pos + Vector2(9, 4), Desk.IVORY)
		draw_colored_polygon(PackedVector2Array([pos + Vector2(9, -7), pos + Vector2(16, -5),
			pos + Vector2(9, -2)]), Desk.BRASS)
	var r := banner(id)
	draw_rect(r, Desk.BRASS if sel else Desk.WELL)
	if not sel and (id == here or id == hover):
		draw_rect(r, ink, false, 1.0)
	draw_string(get_theme_default_font(), r.position + Vector2(4, 10), labels[id],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Desk.WELL if sel else ink)
