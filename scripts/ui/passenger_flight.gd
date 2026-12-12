extends Control
## A short illustrated passage from the passenger seat, not a simulator.
## SceneFlow keeps the trip locked until the window closes and the player arrives.
signal finished

const DURATION := 4.8
const DESK := preload("res://scripts/ui/field_ui.gd")
const CABIN := Color("141f29")
const FRAME := Color("414653")
const RIM := Color("ad8054")
var destination := ""
var heading := 1.0
var elapsed := 0.0
var _done := false
var _skip: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	var title := Label.new()
	title.text = tr("PLANE_CABIN_TITLE") % destination
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", DESK.BRASS)
	title.position = Vector2(26, 22)
	title.size = Vector2(428, 24)
	add_child(title)
	_skip = Button.new()
	_skip.text = tr("PLANE_SKIP")
	DESK.desk_button(_skip, true)
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.pressed.connect(_finish)
	add_child(_skip)
	var button_size := _skip.get_combined_minimum_size()
	_skip.size = Vector2(maxf(112.0, button_size.x), maxf(23.0, button_size.y))
	_skip.position = Vector2(454.0 - _skip.size.x, 226)
	modulate.a = 0.0


func _process(delta: float) -> void:
	elapsed = minf(elapsed + delta, DURATION)
	modulate.a = clampf(minf(elapsed, DURATION - elapsed) / 0.26, 0.0, 1.0)
	queue_redraw()
	if elapsed >= DURATION:
		_finish()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		if elapsed > 0.2:
			_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	set_process_input(false)
	finished.emit()


func _poly(points: Array[Vector2], color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)


func _draw() -> void:
	var p := elapsed / DURATION
	draw_rect(Rect2(Vector2.ZERO, size), CABIN)
	for y in [58, 60, 211, 213]:
		draw_rect(Rect2(24, y, 432, 1), FRAME.darkened(0.25))
	# Pixel-stepped oval corners; the animated scenery stays inside the frame.
	var half_steps := [92, 102, 110, 116, 121, 125, 128, 130, 132, 133]
	var pitch := roundf(11.0 * sin(TAU * p) + 10.0 * p)
	for row in 146:
		var y := 62 + row
		var edge := mini(row, 145 - row)
		var half := float(half_steps[mini(edge / 3, 9)])
		draw_rect(Rect2(240 - half - 7, y, half * 2 + 14, 1), RIM.darkened(0.3))
		draw_rect(Rect2(240 - half - 4, y, half * 2 + 8, 1), FRAME)
		var level := 112.0 + pitch
		var sky := Color("547b92").lerp(Color("edba90"), clampf(float(row) / 95.0, 0.0, 1.0))
		var water := Color("264f66").lerp(Color("467583"), clampf((y - level) / 100.0, 0.0, 1.0))
		draw_rect(Rect2(240 - half, y, half * 2, 1), sky if y < level else water)
		if y > level:
			var land_edge := int(173 + 22 * sin(row * 0.088 + heading * p * 4.0) + 20 * p)
			land_edge = clampi(land_edge, int(240 - half), int(240 + half))
			var shore := 240 - half
			draw_rect(Rect2(shore, y, land_edge - shore, 1), Color("314c4e"))
			var ridge := maxf(shore, land_edge - 20 - 6 * sin(float(row) * 0.14))
			draw_rect(Rect2(ridge, y, land_edge - ridge, 1), Color("49605a"))
			if row % 7 in [1, 2] and ridge - shore > 5.0:
				draw_rect(Rect2(shore + 4, y, ridge - shore - 4, 1), Color("3c5652"))
			if row % 11 == 0:
				draw_rect(Rect2(land_edge - 1, y, 2, 1), Color("c2ba9d"))
			if row % 5 == 0:
				draw_rect(Rect2(land_edge + 2, y, 7, 1), Color("88aba4"))
	for i in 6:
		var x := 123 + posmod(i * 42 - int(heading * elapsed * (13 + i)), 210)
		var y := 83 + i % 3 * 9 + int(pitch)
		var width := 24 + i % 3 * 7
		draw_rect(Rect2(x + 2, y + 3, width - 2, 1), Color("b0bcb5"))
		draw_rect(Rect2(x, y, width, 3), Color("ccd0be"))
		draw_rect(Rect2(x + 4, y - 2, minf(width - 8, 24), 2), Color("ded9c8"))
		draw_rect(Rect2(x + 9, y - 4, 7 + i % 4, 2), Color("ded9c8"))
	# The wing root meets the near edge of the glass.
	_poly([Vector2(371, 186), Vector2(214, 174), Vector2(164, 146), Vector2(173, 142), Vector2(373, 161)], Color("747e82"))
	_poly([Vector2(373, 173), Vector2(164, 146), Vector2(173, 142), Vector2(373, 161)], Color("d4cbb2"))
	_poly([Vector2(371, 184), Vector2(229, 172), Vector2(211, 165), Vector2(372, 179)], Color("63717a"))
	draw_line(Vector2(190, 149), Vector2(370, 168), Color("e8dac0"), 1)
	draw_line(Vector2(209, 157), Vector2(225, 169), Color("8c9794"), 1)
	draw_line(Vector2(269, 166), Vector2(284, 175), Color("8c9794"), 1)
	_poly([Vector2(164, 146), Vector2(150, 136), Vector2(154, 132), Vector2(173, 142)], Color("ac6053"))
	if int(elapsed * 2.0) % 2 == 0:
		draw_rect(Rect2(151, 132, 2, 1), Color("ffd2a3"))
	for at in [Vector2(107, 151), Vector2(371, 151), Vector2(219, 204), Vector2(261, 204)]:
		draw_rect(Rect2(at, Vector2(3, 2)), RIM.lightened(0.17))
	var progress := floorf(152.0 * p)
	draw_rect(Rect2(26, 239, 152, 1), FRAME)
	draw_rect(Rect2(26, 239, progress, 1), Color("d9a871"))
