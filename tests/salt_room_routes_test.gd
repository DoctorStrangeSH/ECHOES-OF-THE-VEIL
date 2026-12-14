extends Node
## Check the new art layout with ordinary player movement and real door/key nodes.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	print(("SALT ROOM OK: " if ok else "SALT ROOM FAIL: ") + label)
	failed += int(not ok)

func entered(id: StringName) -> bool:
	for i in 420:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	expect(false, "arrived in " + String(id))
	return false

func walk(player: Player, action: StringName, axis: int, limit: float, sign_dir: int) -> bool:
	Input.action_press(action)
	for i in 520:
		if (player.position[axis] - limit) * sign_dir >= 0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 5:
		await get_tree().physics_frame
	return (player.position[axis] - limit) * sign_dir >= 0

func quiet_fixture(loc: Location) -> void:
	# Navigation and story conditions only: do not make results depend on a
	# roaming enemy choosing to interrupt the walking route at this frame.
	for child in loc.entities.get_children():
		if child is EchoEnemy:
			child.process_mode = Node.PROCESS_MODE_DISABLED


func finish_lines() -> void:
	for i in 12:
		await get_tree().process_frame
		if not DialogueService.is_active:
			return
		DialogueService.advance()


func exercise() -> void:
	SaveService.save_dir = "user://salt-room-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Salt room fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	GameState.set_flag(&"salt.entered")
	GameState.set_flag(&"salt.known")
	GameState.set_flag(&"salt.hub_cleared")
	GameState.set_flag(&"salt.tally_cleared")
	SceneFlow.travel(&"salt_stair", &"from_harbour")
	if not await entered(&"salt_stair"):
		get_tree().quit(1)
		return
	var hub := SceneFlow.current_location as Location
	quiet_fixture(hub)
	var hero := hub.player
	var gate := hub.get_node("Entities/ToStore") as DoorInteractable
	expect(not gate.visible and hub.get_node("Entities/Gate").visible, "new composition still shows the closed gate, not a bypass")
	expect(await walk(hero, &"move_right", 0, 192, 1), "step from the staircase onto the main aisle")
	expect(await walk(hero, &"move_down", 1, 188, 1), "walk south to the gate without snagging")
	expect(hero.position.distance_to(Vector2(192, 200)) < 22.0, "locked gate remains reachable to inspect")
	expect(await walk(hero, &"move_up", 1, 128, -1), "return from the gate onto the cross aisle")
	expect(await walk(hero, &"move_right", 0, 368, 1), "walk east to the tally entry")
	var tally_door := hub.get_node("Entities/ToTally") as DoorInteractable
	expect(hero.position.distance_to(tally_door.position) < 24.0, "east door is within interaction distance")
	tally_door.interact(hero)
	if not await entered(&"salt_tally"):
		get_tree().quit(1)
		return
	var tally := SceneFlow.current_location as Location
	quiet_fixture(tally)
	hero = tally.player
	var shrine := tally.get_node("Entities/ToShrine") as DoorInteractable
	expect(not shrine.visible and tally.get_node("Entities/ShelfLook3").visible, "third shelf retains the original hidden shrine")
	expect(await walk(hero, &"move_right", 0, 136, 1), "main archive aisle")
	expect(await walk(hero, &"move_up", 1, 86, -1), "approach the shelves before the combat floor")
	expect(hero.position.distance_to(Vector2(136, 72)) < 24.0, "third shelf can still be inspected")
	expect(await walk(hero, &"move_down", 1, 134, 1), "return to the main archive aisle")
	expect(await walk(hero, &"move_right", 0, 440, 1), "walk from entrance to tally desk on the changed floor")
	var key := tally.get_node("Entities/Key") as Interactable
	expect(hero.position.distance_to(key.position) < 18.0, "reach the actual key beside the desk")
	key.interact(hero)
	expect(Inventory.has(&"tally_key"), "original key can be picked up")
	var returned := await walk(hero, &"move_left", 0, 18, -1)
	expect(returned, "return through the same clear aisle")
	(tally.get_node("Entities/ToHub") as DoorInteractable).interact(hero)
	expect(await entered(&"salt_stair"), "return through the same tally door")
	expect(GameState.has_flag(&"salt.key_taken") and not GameState.has_flag(&"salt.gate_open"), "key alone does not bypass the two-lock gate")
	# Walk from the landing to the real Gallery door, then verify the visible
	# change at the crack follows the original perception dialogue.
	hub = SceneFlow.current_location
	hero = hub.player
	quiet_fixture(hub)
	await walk(hero, &"move_up", 1, 128, -1)
	if hero.position.y < 118.0:
		await walk(hero, &"move_down", 1, 128, 1)
	expect(await walk(hero, &"move_left", 0, 20, -1), "on foot to the west gallery door")
	(hub.get_node("Entities/ToGallery") as DoorInteractable).interact(hero)
	if not await entered(&"salt_gallery"):
		get_tree().quit(1)
		return
	var gallery := SceneFlow.current_location as Location
	quiet_fixture(gallery)
	hero = gallery.player
	var closed := gallery.get_node("Entities/CacheCrackFace") as WorldProp
	var opened := gallery.get_node("Entities/CacheClearFace") as WorldProp
	var inspect := gallery.get_node("Entities/Crack") as InspectInteractable
	var cache_door := gallery.get_node("Entities/ToCache") as DoorInteractable
	expect(closed.visible and not opened.visible and not cache_door.visible, "wall crack is visible, the entrance is not exposed early")
	expect(closed.prop_texture() != null and opened.prop_texture() != null, "both stone threshold textures load")
	expect(await walk(hero, &"move_left", 0, 306, -1), "walk along the gallery's east-west stone aisle")
	expect(await walk(hero, &"move_up", 1, 66, -1), "approach the marked wall without a new collision")
	Progression.stats["perception"] = 1
	inspect.interact(hero)
	await finish_lines()
	expect(not GameState.has_flag(&"salt.cache_open") and closed.visible, "low perception still leaves the cache locked")
	Progression.stats["perception"] = 3
	inspect.interact(hero)
	await finish_lines()
	expect(GameState.has_flag(&"salt.cache_open") and not closed.visible and opened.visible and cache_door.visible, "existing discovery opens the same door and its matching art")
	cache_door.interact(hero)
	if not await entered(&"salt_cache"):
		get_tree().quit(1)
		return
	var cache := SceneFlow.current_location as Location
	hero = cache.player
	var charm := cache.get_node("Entities/Charm") as Interactable
	expect(await walk(hero, &"move_up", 1, 94, -1), "reach the original charm from the entrance")
	charm.interact(hero)
	expect(GameState.has_flag(&"salt.charm_taken") and Inventory.has(&"salt_charm"), "charm reward preserved")
	expect(await walk(hero, &"move_down", 1, 130, 1), "return from the stash to the same exit")
	(cache.get_node("Entities/Exit") as DoorInteractable).interact(hero)
	expect(await entered(&"salt_gallery"), "secret exit returns to the gallery")
	if SceneFlow.current_location.location_id == &"salt_gallery":
		gallery = SceneFlow.current_location
		expect(gallery.player.position.distance_to(Vector2(304, 80)) < 12.0, "return lands at the original wall")
		expect(gallery.get_node("Entities/CacheClearFace").visible, "revealed masonry persists on reentry")

	print("SALT ROOM failures: ", failed)
	get_tree().quit(int(failed > 0))
