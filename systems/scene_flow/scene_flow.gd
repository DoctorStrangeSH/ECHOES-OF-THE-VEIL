extends Node
## Safe scene changes with fades and spawn routing.
##
## Locations are instanced under GameRoot's World node, so the HUD, pause menu
## and this fade overlay persist across transitions. Callers never reference
## node paths in other scenes: they pass a scene ID and a spawn ID.
## Owner: scene_flow. Tests: tests/run_tests.gd (registry), manual: doors both ways.

signal location_entered(scene_id: StringName)
signal transition_started
signal transition_finished
signal new_game_started

## Scene registry: stable ID -> scene path. Every scene in scenes/locations is
## registered by its file name; nothing to add by hand.
var LOCATIONS: Dictionary = DataFiles.location_scenes()
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_CREATOR := "res://scenes/ui/character_creator.tscn"
const FADE_TIME := 0.25
const PASSENGER_VIEW := preload("res://scripts/ui/passenger_flight.gd")

var is_transitioning := false
var current_location: Node = null
## The open world while the player is in it (current_location is then the
## place they stand in, a piece of it).
var open_world: OpenWorld = null

var _root = null  # GameRoot (untyped: uses its world/show_menu/hide_menu API)
var _fade: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


## Called by GameRoot once it is ready.
func register_root(root: Node) -> void:
	_root = root


func has_location(scene_id: StringName) -> bool:
	return LOCATIONS.has(scene_id)


func show_main_menu() -> void:
	GameState.is_playing = false
	await _transition(_swap_to_menu)


## Opens the character creator; it calls begin_new_game() when confirmed.
func start_new_game() -> void:
	await _transition(_swap_to_creator)


## profile: {name, pronouns, background, appearance: CharacterAppearance}
func begin_new_game(profile: Dictionary) -> void:
	GameState.reset_for_new_game()
	GameState.player_name = String(profile.get("name", "Alex"))
	GameState.pronouns = String(profile.get("pronouns", "they"))
	GameState.background = StringName(profile.get("background", "returning_local"))
	GameState.difficulty = String(profile.get("difficulty", "normal"))
	if profile.get("appearance") is CharacterAppearance:
		GameState.player_appearance = profile["appearance"]
	GameState.set_flag(StringName("background.%s" % GameState.background), true)
	Inventory.money = 20
	await enter_game_from_state()
	new_game_started.emit()


## Enters GameState.current_scene_id (used by New Game and Load).
func enter_game_from_state() -> void:
	await _enter_location(GameState.current_scene_id)


## Reloading is not ordinary travel. Rebuild the world from the disk snapshot
## instead of keeping streamed nodes from the abandoned timeline.
func restore_save(payload: Dictionary) -> bool:
	if is_transitioning or not is_instance_valid(_root):
		return false
	_restore_location(payload)
	return true


func _restore_location(payload: Dictionary) -> void:
	var scene_id := StringName(payload["scene_id"])
	await _transition(func() -> void:
		_clear_world()
		GameState.from_dict(payload)
		_swap_to_location(scene_id)
	)
	GameState.set_flag(StringName("visited." + String(scene_id)))
	location_entered.emit(scene_id)


## Moves the player to another location through a door/exit.
func travel(scene_id: StringName, spawn_id: StringName, passenger_destination := "", heading := 1.0) -> void:
	if is_transitioning:
		return
	if not has_location(scene_id):
		push_error("SceneFlow: unknown location '%s'" % scene_id)
		EventHub.toast_requested.emit(tr("TOAST_PATH_BLOCKED"))
		return
	# In the open world a building's rooms open in place and its door leads
	# back to the street without a cut.
	if open_world != null and is_instance_valid(open_world) and current_location != null:
		var here := GameState.current_scene_id
		if open_world.room != null and scene_id == open_world._room_street:
			GameState.current_spawn_id = spawn_id
			open_world.leave_room(spawn_id)
			_after_enter(scene_id)
			return
		if open_world.room == null and OpenWorld.has_region(here) and open_world.can_open_room(scene_id):
			GameState.current_spawn_id = spawn_id
			open_world.enter_room(scene_id, spawn_id, null, open_world._street_door(scene_id, open_world.player.global_position))
			_after_enter(scene_id)
			return
	GameState.current_scene_id = scene_id
	GameState.current_spawn_id = spawn_id
	GameState.pending_position = null
	await _enter_location(scene_id, passenger_destination, heading)


func _after_enter(scene_id: StringName) -> void:
	GameState.set_flag(StringName("visited." + String(scene_id)))


func _enter_location(scene_id: StringName, passenger_destination := "", heading := 1.0) -> void:
	if not has_location(scene_id):
		push_error("SceneFlow: unknown location '%s', falling back to new-game start" % scene_id)
		scene_id = GameState.NEW_GAME_SCENE
		GameState.current_scene_id = scene_id
		GameState.current_spawn_id = GameState.NEW_GAME_SPAWN
		GameState.pending_position = null
	await _transition(_swap_to_location.bind(scene_id), passenger_destination, heading)
	if not passenger_destination.is_empty():
		EventHub.toast_requested.emit(tr("TRAVEL_ARRIVED") % passenger_destination)
	GameState.set_flag(StringName("visited." + String(scene_id)))
	location_entered.emit(scene_id)


func _swap_to_creator() -> void:
	_clear_world()
	_root.show_menu(load(CHARACTER_CREATOR).instantiate())


func _swap_to_menu() -> void:
	_clear_world()
	_root.show_menu(load(MAIN_MENU).instantiate())


func _swap_to_location(scene_id: StringName) -> void:
	var as_room := not OpenWorld.has_region(scene_id) and OpenWorld.is_room(scene_id) and _street_known(scene_id)
	if OpenWorld.has_region(scene_id) or as_room:
		if open_world == null or not is_instance_valid(open_world):
			_clear_world()
			_root.hide_menu()
			open_world = OpenWorld.new()
			open_world.name = "OpenWorld"
			_root.world.add_child(open_world)
		if as_room:
			open_world.enter_room(scene_id, GameState.current_spawn_id, GameState.pending_position, null, false, GameState.pending_facing)
		else:
			if open_world.room != null:
				open_world._close_room(false)
			open_world.place_player(scene_id, GameState.current_spawn_id, GameState.pending_position, GameState.pending_facing)
			if GameState.pending_position != null:
				open_world.restore_driving(GameState.pending_driving_direction)
		GameState.pending_driving_direction = ""
		GameState.pending_position = null
		GameState.is_playing = true
		return
	_clear_world()
	_root.hide_menu()
	var scene: PackedScene = load(LOCATIONS[scene_id])
	current_location = scene.instantiate()
	_root.world.add_child(current_location)
	GameState.is_playing = true


func _street_known(scene_id: StringName) -> bool:
	if open_world != null and is_instance_valid(open_world):
		return open_world.can_open_room(scene_id)
	var probe := OpenWorld.new()
	var ok := probe.can_open_room(scene_id)
	probe.free()
	return ok


func _clear_world() -> void:
	if open_world != null and is_instance_valid(open_world):
		open_world.get_parent().remove_child(open_world)
		open_world.queue_free()
	elif current_location != null and is_instance_valid(current_location):
		current_location.get_parent().remove_child(current_location)
		current_location.queue_free()
	open_world = null
	current_location = null


func _transition(swap: Callable, passenger_destination := "", heading := 1.0) -> void:
	if _root == null:
		push_error("SceneFlow: GameRoot not registered")
		return
	is_transitioning = true
	transition_started.emit()
	get_tree().paused = false
	await _tween_fade(1.0)
	if not passenger_destination.is_empty():
		var cabin_layer := CanvasLayer.new()
		cabin_layer.layer = 101
		add_child(cabin_layer)
		var view := PASSENGER_VIEW.new()
		view.name = "PassengerWindow"
		view.destination = passenger_destination
		view.heading = heading
		cabin_layer.add_child(view)
		await view.finished
		cabin_layer.hide()
		cabin_layer.queue_free()
	swap.call()
	await get_tree().process_frame
	await _tween_fade(0.0)
	is_transitioning = false
	transition_finished.emit()


func _tween_fade(alpha: float) -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP if alpha > 0.0 else Control.MOUSE_FILTER_IGNORE
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, FADE_TIME)
	await tween.finished
