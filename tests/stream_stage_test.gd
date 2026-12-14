extends Node
## Compares an ordinary district with the same district prepared offscreen.
var failures := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	print(("STAGE OK: " if ok else "STAGE FAIL: ") + label)
	failures += int(not ok)

func exercise() -> void:
	Music.set_process(false)
	var packed := load("res://scenes/locations/greyford_block.tscn") as PackedScene
	var eager := packed.instantiate() as Location
	eager.chunk_mode = true
	add_child(eager)
	var staged := packed.instantiate() as Location
	staged.chunk_mode = true
	staged.position.x = 10000
	staged.prepare_stream()
	add_child(staged)
	expect(not staged.visible and staged.get_node_or_null("Entities/Traffic") == null, "partial district is hidden and services have not started")
	expect(staged.ground.get_used_cells().is_empty(), "offscreen ground is not all painted during add_child")
	var done := false
	var slices := 0
	for i in range(250):
		slices += 1
		done = staged.advance_stream(Time.get_ticks_usec() + 3500)
		if done:
			break
		expect(not staged.visible and staged.process_mode == Node.PROCESS_MODE_DISABLED, "partial state stays non-interactive")
		await get_tree().process_frame
	expect(done and slices > 3 and staged.visible, "district is published only after several slices")
	expect(staged.ground.tile_map_data == eager.ground.tile_map_data, "ground and collision tile assignments are identical")
	expect(staged.ground.get_node("BlobLayer").tile_map_data == eager.ground.get_node("BlobLayer").tile_map_data, "terrain edges match")
	expect(staged.ground.get_node("DecorLayer").tile_map_data == eager.ground.get_node("DecorLayer").tile_map_data, "ground detail matches")
	for folder in ["Entities", "FloorDecor"]:
		var direct := eager.get_node(folder).get_children().filter(func(n: Node) -> bool: return n is WorldProp)
		var phased := staged.get_node(folder).get_children().filter(func(n: Node) -> bool: return n is WorldProp)
		expect(direct.map(func(n: Node) -> StringName: return n.name) == phased.map(func(n: Node) -> StringName: return n.name), folder + " prop names and order match")
		for i in direct.size():
			var a := direct[i] as WorldProp
			var b := phased[i] as WorldProp
			expect(a.collision_size == b.collision_size and a.collision_offset == b.collision_offset, str(a.name) + " preserves collision")
	expect(staged.get_node_or_null("Entities/Traffic") != null, "traffic is installed when the district completes")

	var world := OpenWorld.new()
	add_child(world)
	world.set_process(false)
	var p: Dictionary = world._pieces["market_street"]
	world._begin_stream_stage(p)
	var partial := world._staged_location
	var abandoned_node: Node = partial._stream_props[0].node
	expect(p.node == null and abandoned_node.get_parent() == null, "partial district is never discoverable as a complete street")
	world._cancel_stream_stage()
	await get_tree().process_frame
	expect(not is_instance_valid(abandoned_node) and p.node == null, "abandoned staging frees detached props")
	world._begin_stream_stage(p)
	world.place_player(&"market_street", &"from_old_quarter", null, Vector2.RIGHT)
	expect(p.node != null and world.active == p.node and world._staged_location == null, "sudden arrival finishes a pending destination before placing the player")
	expect((p.node as Location).ground.get_used_cells().size() > 0, "arrival has the real ground before completing")
	print("STAGE failures: ", failures)
	get_tree().quit(int(failures != 0))
