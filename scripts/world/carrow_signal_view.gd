extends Node2D
## A small view from the lantern gallery. Eight beats per round: the seventh
## mainland pulse is followed by a quiet beat, unless the player answers it.
const BEAT := 0.96
const CYCLE := BEAT * 8.0
const RAIL := preload("res://assets/original/carrow-gallery-rail.png")
const BEAM := preload("res://assets/original/carrow-gallery-beam.png")
const GLINT := preload("res://assets/original/carrow-gallery-glint.png")
const LENS := Vector2(222, 79)
const DISTANT := Vector2(85, 21)
const GLINT_OFFSET := Vector2(11, 11)

var phase := 0.0
var answering := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	draw_texture(RAIL, Vector2(16, 86))
	var distant := mainland_glow()
	if distant > 0.0:
		draw_texture(GLINT, DISTANT - GLINT_OFFSET, Color(1.0, 1.0, 1.0, distant))
	var near := island_glow()
	if near > 0.0:
		var centre := LENS - Vector2(2, 0)
		# Aim across the channel; the painted light is feathered at its far end.
		draw_set_transform(centre, 0.26)
		draw_texture(BEAM, Vector2(-175, -41), Color(1.0, 1.0, 1.0, near))
		draw_set_transform(Vector2.ZERO)
		draw_texture(GLINT, LENS - GLINT_OFFSET, Color(1.0, 1.0, 1.0, near))
