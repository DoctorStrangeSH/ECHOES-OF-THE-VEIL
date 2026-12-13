extends Node
## No scene swaps or timing dependence: checks the real vehicle body and player
## collision mask, then drives the same longitudinal step used in each street.
var failures := 0


func _ready() -> void:
	Music.set_process(false)
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TRAFFIC OK: " if ok else "TRAFFIC FAIL: ") + label)
	failures += int(not ok)


func exercise() -> void:
	var traffic := Traffic.new()
	var surface := Node2D.new()
	add_child(surface)
	add_child(traffic)
	traffic.setup({"top": 128, "bottom": 176, "crossing": 320}, 640, surface)
	traffic.set_physics_process(false)
	expect(traffic.lanes[0].dir == 1.0 and traffic.lanes[1].dir == -1.0, "physical lanes run in opposite, left-hand directions")
	expect(surface.has_node("RoadMarkings"), "road paint lives on ground below actors")
	traffic._spawn(0, 320.0)
	traffic._spawn(0, 250.0)
	expect(traffic._vehicles.size() == 1, "rejects a second spawn inside the entry headway")
	var blocked_entry: Array[Rect2] = [Rect2(34, 138, 12, 12)]
	traffic._spawn(0, Traffic.EDGE_BUFFER, blocked_entry)
	expect(traffic._vehicles.size() == 1, "no car appears on a pedestrian waiting at a region edge")
	traffic._spawn(0, 180.0)
	traffic._spawn(1, 320.0)
	var front: Dictionary = traffic._vehicles[0]
	var follower: Dictionary = traffic._vehicles[1]
	var opposing: Dictionary = traffic._vehicles[2]
	expect(not traffic._footprint(front).intersects(traffic._footprint(opposing)), "opposite cars never share a road footprint")
	var front_sprite := (front.node as Node2D).get_child(0) as Sprite2D
	var opposing_sprite := (opposing.node as Node2D).get_child(0) as Sprite2D
	var separation := float(opposing.node.position.y) - float(front.node.position.y)
	expect(opposing_sprite.texture.get_height() * opposing_sprite.scale.y < separation
		and front_sprite.texture.get_height() * front_sprite.scale.y < separation, "sprites fit between kerbs and center paint")
	var player := preload("res://scenes/player/player.tscn").instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector2(320, 125)
	for i in 4:
		await get_tree().physics_frame
	var hit := player.move_and_collide(Vector2(0, 32))
	expect(hit != null and hit.get_collider() == front.node, "ordinary player movement cannot walk through the car")
	expect(player.global_position.y < float(traffic.lanes[0].y) - float(front.depth) + 1.0, "hero's feet remain outside the wheel box")

	player.global_position = Vector2(370, float(traffic.lanes[0].y))
	var blocker: Array[Rect2] = traffic._blockers()
	var min_gap := INF
	var min_yield_gap := INF
	for i in 300:
		traffic._step_lane(0, 1.0 / 60.0, blocker)
		min_gap = minf(min_gap, traffic._footprint(front).position.x - traffic._footprint(follower).end.x)
		min_yield_gap = minf(min_yield_gap, blocker[0].position.x - traffic._footprint(front).end.x)
	expect(min_gap >= Traffic.GAP - 0.001, "a faster follower keeps its bumper gap when the leader brakes")
	expect(min_yield_gap >= Traffic.YIELD_GAP - 0.001, "traffic yields without pushing or clipping a person")
	traffic._step_lane(0, 3.0, blocker)
	expect(blocker[0].position.x - traffic._footprint(front).end.x >= Traffic.YIELD_GAP - 0.001, "a long step cannot tunnel through the pedestrian")
	var before := (front.node as Node2D).position.x
	var reverse_before := (opposing.node as Node2D).position.x
	var empty: Array[Rect2] = []
	for i in 120:
		traffic._step_lane(0, 1.0 / 60.0, empty)
		traffic._step_lane(1, 1.0 / 60.0, empty)
	expect((front.node as Node2D).position.x > before and (opposing.node as Node2D).position.x < reverse_before, "both directions resume naturally once clear")

	player.start_driving("Right")
	expect(player.driving and player.collision_mask & Player.LAYER_TRAFFIC != 0,
		"driving and the traffic layer coexist")
	var own_size := traffic._blockers()[0].size
	expect(own_size.x > 10.0, "incoming cars yield to the driven car width, not just player feet")
	player.enter_room_layer(surface)
	expect(traffic._blockers().is_empty() and player.collision_mask & Player.LAYER_TRAFFIC == 0,
		"in-place interiors do not hit or stop traffic below")
	player.leave_room_layer()
	expect(player.collision_mask & Player.LAYER_TRAFFIC != 0, "returning outside restores traffic collision")
	traffic._step_lane(0, 60.0, empty)
	expect(not traffic._vehicles.has(front) and traffic._footprint(front).end.x < traffic.width,
		"car retires on its own road before it can clip a neighbouring district")
	hit = null
	player.queue_free()
	traffic.queue_free()
	surface.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("TRAFFIC failures: %d" % failures)
	get_tree().quit(int(failures > 0))
