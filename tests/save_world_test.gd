extends Node
## Exercises the real loader with an already instanced open world, and nested backup validation.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("SAVE WORLD OK: " if ok else "SAVE WORLD FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func exercise() -> void:
	SaveService.save_dir = "user://world-save-test-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Save fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "real GameRoot boot and new game")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	if DialogueService.is_active:
		DialogueService.end()
	var world: OpenWorld = SceneFlow.open_world
	var pl: Player = world.player
	var pos := pl.global_position
	expect(SaveService.save_game() == OK, "save on street")
	GameState.set_flag(&"car.away")
	GameState.set_flag(&"car.spot", [pos.x + 32, pos.y, "Down"])
	EventHub.car_parked.emit(pos + Vector2(32, 0), "Down")
	var has_park := world._parked != null and is_instance_valid(world._parked)
	expect(has_park, "live world has a car placed after saving")
	expect(SaveService.load_game(), "load from real open world")
	expect(not SaveService.load_game(), "an overlapping load is rejected before applying another snapshot")
	expect(await entered(&"greyford_block"), "restored street")
	expect(not is_instance_valid(world) and SceneFlow.open_world._parked == null and not GameState.has_flag(&"car.away"),
		"reload discards cars created after the save, without migrating them")
	SceneFlow.travel(&"rented_room", &"from_street")
	if not await entered(&"rented_room"):
		expect(false, "open-world rented room")
		get_tree().quit(1)
		return
	if DialogueService.is_active:
		DialogueService.end()
	var local: Vector2 = SceneFlow.open_world.player.global_position - SceneFlow.current_location.global_position
	SceneFlow.open_world.player.place(SceneFlow.open_world.player.global_position, Vector2.LEFT)
	expect(SaveService.save_game() == OK, "save inside the room")
	expect(SaveService.load_game(), "load inside the real room")
	expect(await entered(&"rented_room"), "restored room")
	var loaded: Player = SceneFlow.open_world.player
	expect(loaded.global_position.is_equal_approx(SceneFlow.current_location.global_position + local) and loaded.facing == Vector2.LEFT,
		"room restore keeps local position and facing")
	var disk := SaveService.read_slot()
	var corrupt: Dictionary = disk["envelope"].duplicate(true)
	corrupt["payload"]["profile"] = ["valid JSON but not a profile"]
	var f := FileAccess.open(SaveService.slot_path(1), FileAccess.WRITE)
	f.store_string(JSON.stringify(corrupt))
	f.close()
	var fallback := SaveService.read_slot()
	expect(fallback.get("ok", false) and fallback.get("from_backup", false), "valid JSON with damaged payload falls back to safe backup")
	expect(SaveService.load_game(), "Continue accepts the safe backup")
	expect(await entered(&"greyford_block"), "backup actually restores the earlier street save")
	expect(FileAccess.get_file_as_string(SaveService.slot_path(1)).contains("not a profile"), "load leaves invalid primary available for inspection")
	print("SAVE WORLD: %d failed" % failed)
	get_tree().quit(int(failed > 0))
