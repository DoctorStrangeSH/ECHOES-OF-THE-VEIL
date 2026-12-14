class_name Traffic
extends Node2D
## Ambient traffic on a marked, left-hand road. The colliders represent where
## the wheels touch the road, not the sprite's roof or transparent padding.
## Traffic yields; touching a car never damages or displaces the player.

const CARS := 26
const CAR_SCALE := 0.84
const DASH_STEP := 32
const DASH_LENGTH := 12
const CROSSING_HALF_WIDTH := 18
const CROSSING_PAD := 6
const SPEED := Vector2(32.0, 46.0)
const SPAWN_DELAY := Vector2(12.0, 22.0)
const GAP := 18.0
const YIELD_GAP := 7.0
const BRAKE := 110.0
const ACCELERATION := 32.0
# Keep the entire footprint on this region's road. Neighbour regions own their
# own lane simulation and can have a different width (or a tight kerb).
const EDGE_BUFFER := 42.0
const EDGE_FADE_LENGTH := 34.0

static var _painted_bounds: Dictionary = {}

var lanes: Array = []
var width := 640.0
var _vehicles: Array[Dictionary] = []
var _timers: Array[float] = []
var _rng := RandomNumberGenerator.new()


func setup(spec: Dictionary, map_width: float, road_surface: Node2D) -> void:
	width = map_width
	var top := float(spec["top"])
	var bottom := float(spec["bottom"])
	var pitch := (bottom - top) / 2.0
	# Both sides are entered from offscreen. Nearer vehicles sort at their
	# wheels, exactly like the player sorts at their feet.
	lanes = [
		{"y": top + pitch - 2.0, "dir": 1.0, "height": pitch - 2.0},
		{"y": bottom - 2.0, "dir": -1.0, "height": pitch - 2.0},
	]
	_rng.seed = hash(String(get_path()))
	_timers = [_rng.randf_range(3.0, 5.0), _rng.randf_range(8.0, 11.0)]
	var lines := Node2D.new()
	lines.name = "RoadMarkings"
	# Leave a short unpainted transition only where the adjoining road widens.
	# Movement, traffic and collision still use the original full road.
	var lead_in := int(spec.get("paint_lead_in", 0))
	var lead_out := int(spec.get("paint_lead_out", 0))
	lines.draw.connect(_draw_markings.bind(lines, top, bottom, int(spec.get("crossing", -1)), lead_in, lead_out))
	road_surface.add_child(lines)


func _road_marks(top: float, bottom: float, crossing: int, lead_in := 0, lead_out := 0) -> Array[Rect2]:
	var marks: Array[Rect2] = []
	var middle := floorf((top + bottom) * 0.5)
	if crossing < 0:
		for x in range(10, int(width) - DASH_LENGTH, DASH_STEP):
			marks.append(Rect2(x, middle - 1, DASH_LENGTH, 2))
		return _clip_center_marks(marks, lead_in, lead_out)
	# Mirror the approach lines on either side. The zebra is laid out from
	# the actual asphalt bounds, not the car collider or a partial lane.
	var clearance := CROSSING_HALF_WIDTH + CROSSING_PAD
	for right in range(crossing + clearance, int(width) - DASH_LENGTH, DASH_STEP):
		marks.append(Rect2(right, middle - 1, DASH_LENGTH, 2))
	for left in range(crossing - clearance - DASH_LENGTH, 0, -DASH_STEP):
		marks.append(Rect2(left, middle - 1, DASH_LENGTH, 2))
	for center in range(crossing - 16, crossing + 17, 8):
		marks.append(Rect2(center - 2, ceilf(top) + 2, 4, floorf(bottom) - ceilf(top) - 4))
	return _clip_center_marks(marks, lead_in, lead_out)


func _clip_center_marks(marks: Array[Rect2], lead_in: int, lead_out: int) -> Array[Rect2]:
	return marks.filter(func(mark: Rect2) -> bool:
		return mark.size.y > 2.0 or (mark.position.x >= lead_in and mark.end.x <= width - lead_out))


func _draw_markings(surface: Node2D, top: float, bottom: float, crossing: int, lead_in: int, lead_out: int) -> void:
	var paint := Color(0.84, 0.82, 0.73, 0.78)
	for mark in _road_marks(top, bottom, crossing, lead_in, lead_out):
		surface.draw_rect(mark, paint)


func _physics_process(delta: float) -> void:
	var blockers := _blockers()
	for i in lanes.size():
		_timers[i] -= delta
		if _timers[i] <= 0.0:
			var d: float = lanes[i].dir
			_spawn(i, width - EDGE_BUFFER if d < 0.0 else EDGE_BUFFER, blockers)
			_timers[i] = _rng.randf_range(SPAWN_DELAY.x, SPAWN_DELAY.y)
		_step_lane(i, delta, blockers)


func _blockers() -> Array[Rect2]:
	var result: Array[Rect2] = []
	var actor := get_tree().get_first_node_in_group(&"player") as Player
	if actor != null and actor.focus_root == null:
		var at := to_local(actor.global_position)
		var size := Vector2(10.0, 6.0)
		if actor.driving:
			size = Player.parked_car_size(actor._car_dir)
		result.append(Rect2(at + Vector2(-size.x * 0.5, -size.y), size))
	for b in get_tree().get_nodes_in_group(&"traffic_blocker"):
		var prop := b as WorldProp
		if is_instance_valid(prop) and prop.is_visible_in_tree() and not prop.is_queued_for_deletion():
			var center := to_local(prop.to_global(prop.collision_offset))
			result.append(Rect2(center - prop.collision_size * 0.5, prop.collision_size))
	return result


func _step_lane(i: int, delta: float, blockers: Array[Rect2]) -> void:
	var d: float = lanes[i].dir
	var queued := _vehicles.filter(func(v: Dictionary) -> bool: return v.lane == i)
	# Advance front to back so a follower uses the updated rear bumper.
	queued.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.node.position.x) * d > float(b.node.position.x) * d)
	var rear := INF
	for v: Dictionary in queued:
		var node: AnimatableBody2D = v.node
		var footprint := _footprint(v)
		var front := node.position.x * d + float(v.length) * 0.5
		var clear := rear - front - GAP
		for obstacle: Rect2 in blockers:
			if obstacle.position.y >= footprint.end.y or obstacle.end.y <= footprint.position.y:
				continue
			var near_side := obstacle.position.x if d > 0 else -obstacle.end.x
			var far_side := obstacle.end.x if d > 0 else -obstacle.position.x
			if far_side >= front - float(v.length):
				clear = minf(clear, near_side - front - YIELD_GAP)
		clear = maxf(clear, 0.0)
		var target := minf(v.cruise, sqrt(2.0 * BRAKE * clear))
		v.speed = move_toward(v.speed, target, delta * (BRAKE if v.speed > target else ACCELERATION))
		# The hard cap also holds when a player enters the stopping distance
		# in one frame, e.g. while sprinting or exiting a parked vehicle.
		var remaining := width - EDGE_BUFFER - node.position.x if d > 0 else node.position.x - EDGE_BUFFER
		var step := maxf(0.0, minf(minf(float(v.speed) * delta, clear), remaining))
		if step < float(v.speed) * delta and delta > 0.0:
			v.speed = step / delta
		node.position.x += d * step
		rear = node.position.x * d - float(v.length) * 0.5
		_set_edge_fade(node)
		if step >= remaining:
			node.queue_free()
			_vehicles.erase(v)


func _footprint(v: Dictionary) -> Rect2:
	var p: Vector2 = v.node.position
	var size := Vector2(v.length, v.depth)
	return Rect2(p - Vector2(size.x * 0.5, size.y), size)


func _set_edge_fade(node: Node2D) -> void:
	var from_boundary := minf(node.position.x, width - node.position.x) - EDGE_BUFFER
	# A car retains its collision at the seam, so never make it fully invisible.
	node.modulate.a = lerpf(0.42, 1.0, smoothstep(0.0, EDGE_FADE_LENGTH, from_boundary))


func _spawn(lane_idx: int, x: float, blockers: Array[Rect2] = []) -> void:
	var lane: Dictionary = lanes[lane_idx]
	for o: Dictionary in _vehicles:
		if o.lane == lane_idx and absf(float(o.node.position.x) - x) < 124.0:
			return
	var entry := Rect2(x - EDGE_BUFFER, float(lane.y) - float(lane.height), EDGE_BUFFER * 2.0, float(lane.height))
	for obstacle: Rect2 in blockers:
		if obstacle.intersects(entry):
			return
	var side := "Left" if lane.dir < 0.0 else "Right"
	var bus := float(lane.height) >= 26.0 and _rng.randf() < 0.12
	var id := "Bus_%s_%d" % [side, _rng.randi_range(1, 6)] if bus else "Car_%s_%d" % [side, _rng.randi_range(1, CARS)]
	var sprite := Sprite2D.new()
	sprite.texture = AssetLibrary.load_texture("modern_exteriors/Modern_Exteriors_16x16/ME_Theme_Sorter_16x16/10_Vehicles_Singles_16x16/ME_Singles_Vehicles_16x16_%s.png" % id)
	if sprite.texture == null:
		# Without the art pack, keep the same long, low vehicle proportions.
		sprite.texture = AssetLibrary.placeholder(Vector2i(112, 44) if bus else Vector2i(72, 36), Color(0.4, 0.5, 0.7))
	var raw := sprite.texture.get_size()
	var key := sprite.texture.resource_path
	var bounds: Rect2i = _painted_bounds.get(key, Rect2i())
	if not bounds.has_area():
		bounds = Rect2i(Vector2i.ZERO, Vector2i(raw))
		var image := sprite.texture.get_image()
		if image != null and not image.is_empty() and (not image.is_compressed() or image.decompress() == OK):
			var painted := image.get_used_rect()
			if painted.has_area():
				bounds = painted
		if not key.is_empty():
			_painted_bounds[key] = bounds
	var factor := minf(CAR_SCALE, (float(lane.height) - 1.0) / float(bounds.size.y))
	var size := Vector2(bounds.size) * factor
	sprite.centered = false
	sprite.offset = -Vector2(float(bounds.position.x) + float(bounds.size.x) / 2.0, bounds.end.y)
	sprite.scale = Vector2.ONE * factor
	var body := AnimatableBody2D.new()
	body.collision_layer = Player.LAYER_TRAFFIC
	body.collision_mask = 0
	body.sync_to_physics = false
	body.position = Vector2(x, float(lane.y))
	var hit := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	var depth := floorf(size.y * 0.53)
	shape.size = Vector2(floorf(size.x), depth)
	hit.shape = shape
	hit.position.y = -depth * 0.5
	body.add_child(sprite)
	body.add_child(hit)
	add_child(body)
	_set_edge_fade(body)
	var cruise := _rng.randf_range(SPEED.x, SPEED.y) * (0.82 if bus else 1.0)
	_vehicles.append({"node": body, "lane": lane_idx, "speed": cruise, "cruise": cruise, "length": shape.size.x, "depth": depth})
