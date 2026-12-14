extends Node
## Exercise the same location load and physics focus used in the Old Quarter.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("QUARTER OK: " if ok else "QUARTER FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func exercise() -> void:
	SaveService.save_dir = "user://old-quarter-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Old Quarter fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	var street := SceneFlow.current_location as Location
	var player := street.player
	var entities := street.get_node("Entities")
	var stall := entities.get_node("StallUse") as Interactable
	var car := entities.get_node("MyCarUse") as Interactable
	for i in 5:
		await get_tree().physics_frame
	expect(not stall.visible and not car.visible, "no services before unlock")
	GameState.set_flag(&"biz.unlocked")
	GameState.set_flag(&"car.owned")
	for i in 5:
		await get_tree().physics_frame
	expect(stall.visible and car.visible, "both services unlocked")
	expect(stall.position.y + stall.area_size.y / 2 <= 18 * 16, "stall target clear of traffic")
	expect(car.position.y - car.area_size.y / 2 >= 22 * 16, "car target on south pavement")
	for target in [stall, car]:
		var curb_y := 282 if target == stall else 364
		player.global_position = entities.to_global(Vector2(target.position.x, curb_y))
		player._face(Vector2.UP)
		for i in 5:
			await get_tree().physics_frame
		expect(player._focused == target, "%s from pavement" % target.name)
		expect(absf(entities.to_local(player.global_position).y - curb_y) < 1, "%s free standing space" % target.name)
	GameState.set_flag(&"car.away")
	for i in 5:
		await get_tree().physics_frame
	expect(not car.visible and stall.visible, "departure only removes car")
	get_tree().quit(int(failed > 0))
