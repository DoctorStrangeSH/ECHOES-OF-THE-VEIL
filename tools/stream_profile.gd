extends Node
## Technical CPU timing for the same travel/stream route on two revisions.
## No GPU or FPS claim: these are synchronous portions of the loading path.
## godot --headless --path . res://tools/stream_profile.tscn
func _ready() -> void:
	run.call_deferred()

func run() -> void:
	Music.set_process(false)
	var world := OpenWorld.new()
	add_child(world)
	world.set_process(false)
	var times: Array[float] = []
	var pieces_mounted: Array[int] = []
	var over_16ms := 0
	for id in ["greyford_block", "market_street", "greyford_harbour", "mill_hill", "greyford_airfield", "ashbridge", "cavenmouth", "greyford_block"]:
		var rect: Rect2 = world._pieces[id].rect
		var msec := Time.get_ticks_usec()
		world.place_player(StringName(id), &"entrance", null, Vector2.UP)
		print("ENTRY ", id, " ", (Time.get_ticks_usec() - msec) / 1000.0)
		for step in range(23):
			var p := rect.get_center() + Vector2(30.0 * float(step), 0.0)
			var before := count(world)
			var tick := Time.get_ticks_usec()
			world._stream(p, false)
			if world._staged_location != null:
				world._step_stream_stage()
			var elapsed := (Time.get_ticks_usec() - tick) / 1000.0
			times.append(elapsed)
			over_16ms += int(elapsed > 16.7)
			pieces_mounted.append(count(world) - before)
			await get_tree().process_frame
	times.sort()
	pieces_mounted.sort()
	print("STREAM_PROFILE ticks=", times.size(), " spikes_over_16_7ms=", over_16ms, " p95_ms=", times[int((times.size() - 1) * .95)] if times.size() else -1, " max_ms=", times[-1] if times.size() else -1, " net_mount_count_max=", pieces_mounted[-1] if pieces_mounted.size() else -1)
	get_tree().quit()

func count(world: OpenWorld) -> int:
	var live := 0
	for p: Dictionary in world._pieces.values():
		live += int(p.node != null)
	return live
