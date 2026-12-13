class_name ClubDrill
extends Node2D
## Optional exercises opened by the Last Round outcome. The markers follow the
## actual player's feet, never a menu counter. A saved best is not an active run.

const ROUTE := [Vector2(272, 64), Vector2(272, 108), Vector2(456, 108), Vector2(456, 80), Vector2(272, 80), Vector2(272, 64)]
const FOOTWORK := [Vector2(338, 146), Vector2(302, 146), Vector2(338, 146), Vector2(374, 146), Vector2(338, 146), Vector2(338, 163), Vector2(338, 146)]
const OUTCOME := &"case_last_round"
const RADIUS := 7.0

var runner := false
var checkpoint := 0
var seconds := 0.0
var location: Location
var last_position := Vector2.ZERO
var started := false
var on_day := 0


static func available(which: String) -> bool:
	match which:
		"runner":
			return GameState.current_scene_id == &"greyford_park" and WorldClock.get_period() == "morning" and WorldClock.weather != "rain" and StoryRules.evaluate({"quest_outcome":[OUTCOME, "runner"]})
		"boxer":
			return GameState.current_scene_id == &"gym" and WorldClock.get_period() == "evening" and StoryRules.evaluate({"quest_outcome":[OUTCOME, "boxer"]})
	return false


func start(scene: Location, which: String) -> void:
	location = scene
	runner = which == "runner"
	on_day = WorldClock.day
	last_position = location.player.global_position
	EventHub.toast_requested.emit(tr("CLUB_RUN_INSTRUCTIONS" if runner else "CLUB_STEP_INSTRUCTIONS"))


func _route() -> Array:
	return ROUTE if runner else FOOTWORK


func _physics_process(delta: float) -> void:
	if not is_instance_valid(location) or not is_instance_valid(location.player):
		queue_free()
		return
	var player := location.player
	var here := player.global_position
	if SceneFlow.is_transitioning or SceneFlow.current_location != location or WorldClock.day != on_day or player.driving or here.distance_to(last_position) > 24.0:
		queue_free()
		return
	last_position = here
	if DialogueService.is_active:
		return
	if started:
		seconds += delta
	var points := _route()
	if here.distance_squared_to(to_global(points[checkpoint])) > RADIUS * RADIUS:
		queue_redraw()
		return
	started = true
	checkpoint += 1
	if checkpoint == points.size():
		_finish()
	else:
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not DialogueService.is_active and event.is_action_pressed(&"pause"):
		# The normal pause menu still handles Escape. This exercise ends cleanly.
		queue_free()


func _finish() -> void:
	var flag := &"last_round.park_best_cs" if runner else &"last_round.footwork_done"
	if not GameState.has_flag(flag):
		Progression.add_xp(12)
	if runner:
		var elapsed := maxi(1, roundi(seconds * 100.0))
		var best := mini(elapsed, int(GameState.get_flag(flag, elapsed)))
		GameState.set_flag(flag, best)
		EventHub.toast_requested.emit(tr("CLUB_RUN_RESULT") % [format_time(elapsed), format_time(best)])
	else:
		GameState.set_flag(flag)
		EventHub.toast_requested.emit(tr("CLUB_STEP_RESULT"))
	queue_free()


static func format_time(centiseconds: int) -> String:
	return "%d.%02d" % [centiseconds / 100, centiseconds % 100]


func _draw() -> void:
	var points := _route()
	if not is_instance_valid(location) or checkpoint >= points.size():
		return
	var p: Vector2 = points[checkpoint]
	var color := Color("#ffe1a1") if runner else Color("#b7e5df")
	draw_circle(p, 8.0, Color("#222639"))
	draw_arc(p, 7.0, 0.0, TAU, 20, color, 1.0, true)
	draw_circle(p, 2.0, color)
	var font := UiTheme.get_theme().default_font
	if font == null:
		font = ThemeDB.fallback_font
	var text := "%d/%d" % [checkpoint + 1, points.size()]
	if runner and started:
		text += "  " + format_time(roundi(seconds * 100.0))
	var label := p + Vector2(-9, -11)
	draw_string_outline(font, label, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, 2, Color("#222639"))
	draw_string(font, label, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, color)
