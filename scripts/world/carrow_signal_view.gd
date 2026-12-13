extends Node2D
## A small view from the lantern gallery. Eight beats per round: the seventh
## mainland pulse is followed by a quiet beat, unless the player answers it.
const BEAT := 0.96
const CYCLE := BEAT * 8.0
const WIDTH := 288.0
const LAMP := Vector2(206, 75)
const DISTANT := Vector2(67, 38)

var phase := 0.0
var answering := false


func _ready() -> void:
	EventHub.flag_changed.connect(_flag_changed)
	WorldClock.period_changed.connect(_period_changed)
	_period_changed(WorldClock.get_period())


func _period_changed(period: String) -> void:
	phase = 0.0
	answering = false
	set_process(period == "night")
	queue_redraw()


func _flag_changed(id: StringName, value: Variant) -> void:
	# A fresh scene reads the story flag but does not replay the one-shot.
	if id == &"carrow.answered" and bool(value) and WorldClock.get_period() == "night":
		phase = BEAT * 7.0
		answering = true
		queue_redraw()


func _process(delta: float) -> void:
	phase += delta
	if phase >= CYCLE:
		phase = fposmod(phase, CYCLE)
		answering = false
	queue_redraw()


static func pulse(seconds: float) -> float:
	var beat := fposmod(seconds, BEAT) / BEAT
	return smoothstep(0.06, 0.25, beat) * (1.0 - smoothstep(0.40, 0.76, beat))


func mainland_glow() -> float:
	return pulse(phase) if WorldClock.get_period() == "night" and phase < 7.0 * BEAT else 0.0


func island_glow() -> float:
	return pulse(phase) if answering else 0.0


func _draw() -> void:
	var night := WorldClock.get_period() == "night"
	var sky := Color("#343c5d") if night else Color("#abbac0")
	var clouds := Color("#4b516a") if night else Color("#c7cace")
	var sea := Color("#34485e") if night else Color("#657f8d")
	var shore := Color("#242e44") if night else Color("#53606c")
	draw_rect(Rect2(0, 0, WIDTH, 48), sky)
	draw_rect(Rect2(0, 43, WIDTH, 32), sea)
	for i in 4:
		draw_rect(Rect2(8 + i * 74, 10 + (i % 3) * 7, 46 - i * 5, 2), clouds)
		draw_rect(Rect2(17 + i * 74, 12 + (i % 3) * 7, 28 - i * 2, 1), clouds)
	draw_colored_polygon(PackedVector2Array([Vector2(0, 39), Vector2(33, 39), Vector2(48, 36),
		Vector2(57, 36), Vector2(64, 40), Vector2(82, 40), Vector2(106, 46), Vector2(132, 47),
		Vector2(156, 49), Vector2(0, 49)]), shore)
	draw_rect(Rect2(65, 38, 4, 6), Color("#aaa39e") if not night else Color("#76798a"))
	draw_rect(Rect2(65, 36, 4, 2), shore)
	for j in 18:
		var y := 51 + (j % 7) * 3
		var x := 7 + (j * 47) % 252
		var length := 9 + (j * 11) % 15
		draw_line(Vector2(x, y), Vector2(x + length, y), sea.lightened(0.11 if (j % 3) == 0 else 0.04))
	var distant := mainland_glow()
	if distant > 0.0:
		_draw_glint(DISTANT, distant, Color("#f6d5a4"))
		for i in 4:
			draw_line(Vector2(62 - i * 3, 49 + i * 4), Vector2(73 + i * 3, 49 + i * 4),
				Color(0.93, 0.77, 0.49, distant * (0.25 - 0.042 * i)))
	# Glass and brass housing seen from the gallery, above a dark guard rail.
	draw_rect(Rect2(0, 74, WIDTH, 3), Color("#453f48"))
	draw_rect(Rect2(0, 73, WIDTH, 1), Color("#998475"))
	for i in 8:
		draw_rect(Rect2(5 + i * 39, 77, 2, 7), Color("#514854"))
	draw_rect(Rect2(LAMP.x - 8, LAMP.y, 16, 23), Color("#4e3e3a"))
	draw_rect(Rect2(LAMP.x - 5, LAMP.y + 2, 10, 21), Color("#7d6451"))
	draw_rect(Rect2(LAMP.x - 14, LAMP.y - 17, 28, 17), Color("#594637"))
	draw_rect(Rect2(LAMP.x - 11, LAMP.y - 14, 22, 12), Color("#7e938c"))
	draw_rect(Rect2(LAMP.x - 2, LAMP.y - 14, 3, 12), Color("#c6ae82"))
	draw_rect(Rect2(LAMP.x - 15, LAMP.y - 19, 30, 2), Color("#aa8c68"))
	draw_rect(Rect2(LAMP.x - 15, LAMP.y - 2, 30, 3), Color("#aa8c68"))
	var near := island_glow()
	if near > 0.0:
		draw_colored_polygon(PackedVector2Array([LAMP + Vector2(-9, -10), Vector2(89, 45),
			Vector2(89, 58), LAMP + Vector2(-9, -5)]), Color(1.0, 0.82, 0.56, near * 0.36))
		_draw_glint(LAMP + Vector2(0, -8), near, Color("#fbe2aa"))


func _draw_glint(p: Vector2, strength: float, hue: Color) -> void:
	draw_circle(p, 8.0, Color(hue, strength * 0.18))
	draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color(hue, strength))
	draw_line(p - Vector2(4, 0), p + Vector2(4, 0), Color(hue, strength * 0.74))
