class_name LighthouseBeacon
extends Node2D
## The actual light tells the story too: seven slow sweeps and the lights on
## the sea, or a continuous warning beam when the relay has been repaired.

const SWEEP := 0.88
const HOLD := 2.15
const COUNT := 7
const WATER_LIGHTS := [Vector2(76, -71), Vector2(94, -75), Vector2(114, -68),
	Vector2(132, -78), Vector2(151, -73), Vector2(170, -66), Vector2(190, -72)]
var elapsed := 0.0


func _ready() -> void:
	var glow := Lighting.make_light(Color("#f4cd94"), 52.0)
	add_child(glow)
	Lighting.place_light(glow)
	WorldClock.period_changed.connect(_period_changed)
	EventHub.flag_changed.connect(_flag_changed)
	Journal.case_changed.connect(_case_changed)
	_period_changed(WorldClock.get_period())


func _period_changed(period: String) -> void:
	visible = period in ["evening", "night"]
	set_process(visible)
	queue_redraw()


func _flag_changed(id: StringName, _value: Variant) -> void:
	if id in [&"world.lamp_counts", &"world.lamp_quiet"]:
		elapsed = 0.0
		queue_redraw()


func _case_changed(id: StringName) -> void:
	if id == &"case_lighthouse":
		queue_redraw()


func counting() -> bool:
	if WorldClock.get_period() != "night" or GameState.has_flag(&"world.lamp_quiet"):
		return false
	return GameState.has_flag(&"world.lamp_counts") or (Journal.case_status(&"case_lighthouse") == Journal.STATUS_ACTIVE and Journal.case_stage(&"case_lighthouse") in [&"watch", &"registry", &"answer"])


## Read-only sample so QA can verify a whole cycle without waiting on the GPU.
static func sample(seconds: float, counts: bool) -> Vector3:
	if not counts:
		return Vector3(lerpf(-0.74, -0.28, 0.5 + 0.5 * sin(seconds * TAU / 4.2)), 0.85, 0)
	var cycle := fposmod(seconds, COUNT * SWEEP + HOLD)
	if cycle >= COUNT * SWEEP:
		var reveal := smoothstep(0.0, 0.27, cycle - COUNT * SWEEP) * (1.0 - smoothstep(HOLD - 0.58, HOLD, cycle - COUNT * SWEEP))
		return Vector3(lerpf(-0.29, -0.46, smoothstep(0.0, 0.27, cycle - COUNT * SWEEP)), 0.74, reveal)
	var sweep := fposmod(cycle, SWEEP) / SWEEP
	return Vector3(lerpf(-0.76, -0.29, sweep), 0.24 + 0.76 * sin(sweep * PI), 0)


func _process(delta: float) -> void:
	elapsed = fposmod(elapsed + delta, 420.0)
	queue_redraw()


func _beam(angle: float, brightness: float, width: float, alpha: float) -> void:
	var axis := Vector2.from_angle(angle)
	var side := axis.orthogonal()
	var near := Color(1.0, 0.79, 0.47, alpha * brightness)
	var mid := Color(0.95, 0.69, 0.39, alpha * brightness * 0.50)
	var far := Color(0.86, 0.69, 0.47, 0.0)
	draw_polygon(PackedVector2Array([side * 2.0, axis * 105.0 + side * width, axis * 218.0 + side * width * 2.0,
		axis * 218.0 - side * width * 2.0, axis * 105.0 - side * width, -side * 2.0]),
		PackedColorArray([near, mid, far, far, mid, near]))


func _draw() -> void:
	var reading := sample(elapsed, counting())
	_beam(reading.x, reading.y, 13.0, 0.22)
	_beam(reading.x, reading.y, 6.0, 0.31)
	draw_circle(Vector2.ZERO, 3.0, Color(1.0, 0.78, 0.46, 0.87))
	if reading.z <= 0.0:
		return
	for i in WATER_LIGHTS.size():
		var p: Vector2 = WATER_LIGHTS[i]
		var flutter := reading.z * (0.82 + 0.18 * sin(elapsed * 11.0 + i * 1.52))
		draw_circle(p, 4.0, Color(0.68, 0.88, 1.0, flutter * 0.22))
		draw_rect(Rect2(p - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), Color(0.87, 0.99, 1.0, flutter))
		draw_line(p + Vector2(-2, 4), p + Vector2(2, 4), Color(0.55, 0.90, 0.98, flutter * 0.55))
