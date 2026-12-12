extends Node
## Exercise the same location load and physics focus used on arrival by city bus.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("MARKET OK: " if ok else "MARKET FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func exercise() -> void:
	SaveService.save_dir = "user://market-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Market fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	SceneFlow.travel(&"market_street", &"bus_stop")
	if not await entered(&"market_street"):
		get_tree().quit(1)
		return
	var street := SceneFlow.current_location as Location
	var player := street.player
	var entities := street.get_node("Entities")
	var road_top := 19 * 16
	var road_bottom := 23 * 16
	for i in 5:
		await get_tree().physics_frame
	expect(entities.to_local(player.global_position).y < road_top, "bus leaves player on north pavement")
	expect(player._focused == entities.get_node("BusStopUse"), "travel prompt on arrival without stepping into traffic")
	for id in ["BusStopUse", "FarmNoticeRead"]:
		var use := entities.get_node(id) as Interactable
		expect(use.position.y + use.area_size.y / 2 <= road_top, id + " stays on pavement")
		player.global_position = use.global_position - Vector2(0, 14)
		player._face(Vector2.DOWN)
		for i in 5:
			await get_tree().physics_frame
		expect(player._focused == use, id + " reachable from shops")
	var lane_y := int(street.traffic.lanes[0].y)
	for id in ["ParkedCar", "MyCar"]:
		var car := entities.get_node(id) as WorldProp
		var top := car.position.y + car.collision_offset.y - car.collision_size.y / 2
		expect(top > lane_y and car.position.y <= road_bottom, id + " footprint clear of moving lane")
	var use_car := entities.get_node("MyCarUse") as Interactable
	var own_car := entities.get_node("MyCar") as WorldProp
	expect(use_car.position.y >= road_bottom and use_car.position.distance_to(own_car.position) <= 10, "car accessible at south kerb")
	get_tree().quit(int(failed > 0))
