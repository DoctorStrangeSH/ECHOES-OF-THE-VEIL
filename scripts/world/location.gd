class_name Location
extends Node2D
## Root of every playable place. Expected children:
##   Ground (TileMapLayer)        - floor; its used rect defines bounds/camera
##   FloorDecor (Node2D)          - rugs and other things always under actors
##   Entities (Node2D, y-sorted)  - props, NPCs, interactables; the player goes here
##   SpawnPoints (Node2D)         - SpawnPoint markers
##   NpcAnchors (Node2D, optional)- NpcAnchor markers used by NPC schedules
## Spawns the player, closes the map edges, places scheduled NPCs, tints the
## scene for the time of day and optionally starts an entry dialogue.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const NPC_SCENE := preload("res://scenes/npcs/npc.tscn")

## Outdoor light by hour (interpolated). Interiors use a softer version.
const TINT_KEYS := [
	[0, Color(0.42, 0.45, 0.68)], [5, Color(0.48, 0.5, 0.72)], [7, Color(0.95, 0.88, 0.85)],
	[10, Color(1, 1, 1)], [16, Color(1, 0.98, 0.95)], [19, Color(0.98, 0.8, 0.72)],
	[21, Color(0.6, 0.58, 0.8)], [24, Color(0.42, 0.45, 0.68)],
]

@export var location_id: StringName = &""
@export var name_key: String = ""
@export var outdoors: bool = true
## Enables attacking and enemy encounters (Veil locations).
@export var combat_enabled: bool = false
## If set, ignores the clock and uses this tint (e.g. the uncanny Veil).
@export var fixed_tint: Color = Color(0, 0, 0, 0)
## Extra tiles of camera room beyond the ground (useful for small rooms).
@export var camera_margin_tiles: int = 0
## Bump for a redesigned standalone interior whose old coordinates no longer fit.
## Earlier saves keep their progress and arrive at the normal entrance.
@export var layout_version: int = 0
## Music piece for this place (assets/music/<id>.ogg); empty picks by
## time of day and indoors. Region option "music".
@export var music: String = ""
## Dialogue started on entering when `enter_condition` holds (e.g. an intro).
@export var enter_dialogue_id: StringName = &""
@export var enter_condition: Dictionary = {}
## Moving cars along the street (region option "traffic"; see Traffic).
@export var traffic: Dictionary = {}

var player: Player
## Set by OpenWorld before the place is added: this is a piece of the open
## world, not a scene of its own. The world owns the player, the camera, the
## light and the map edges; the place keeps its ground, props, people,
## traffic and crowd. Doors that lead to other pieces of the world switch off:
## you walk there instead.
var chunk_mode := false
## A room shown in place inside its building in the open world (roof lifted,
## the street dimmed around it). Its walls, props and people are on their own
## physics layer, so the street under it does not get in the way.
var room_mode := false
const LAYER_ROOM := 1 << 5
var _npcs: Dictionary = {}  # npc_id -> Npc
var _follower: Npc = null
var _anchors: Dictionary = {}  # anchor_id -> NpcAnchor
var _tint: CanvasModulate
var _npc_refresh_pending := false
const STAGE_TILE_CELLS := 144
const STAGE_PROPS := 6
var _preparing_stream := false
var _stream_ground_started := false
var _stream_ground_finished := false
var _stream_props: Array[Dictionary] = []
var _stream_prop_index := 0


@onready var ground: TileMapLayer = $Ground
@onready var entities: Node2D = $Entities


func _ready() -> void:
	entities.y_sort_enabled = true
	if chunk_mode:
		if not _preparing_stream:
			_ready_as_chunk()
		return
	var bounds := _bounds_px()
	_add_edge_walls(bounds)
	_tint = CanvasModulate.new()
	add_child(_tint)
	_update_tint()
	for node in get_tree().get_nodes_in_group(&"npc_anchor"):
		if is_ancestor_of(node):
			_anchors[(node as NpcAnchor).anchor_id] = node
	player = PLAYER_SCENE.instantiate()
	player.combat_enabled = combat_enabled
	entities.add_child(player)
	var margin := camera_margin_tiles * AssetLibrary.TILE_SIZE
	player.set_camera_limits(bounds.grow(margin))
	_place_player()
	_refresh_npcs(false)
	_refresh_follower()
	_place_satchel()
	if not traffic.is_empty():
		var t := Traffic.new()
		t.name = "Traffic"
		t.y_sort_enabled = true
		entities.add_child(t)
		t.setup(traffic, float(bounds.end.x), $FloorDecor)
	Incidents.populate(self)
	if Crowd.defs().has(location_id):
		var crowd := Crowd.new()
		crowd.name = "Crowd"
		add_child(crowd)
		crowd.setup(location_id, entities)
	Party.companion_changed.connect(_on_companion_changed)
	WorldClock.time_changed.connect(_on_time_changed)
	WorldClock.period_changed.connect(_on_story_changed)
	WorldClock.weather_changed.connect(_on_story_changed, CONNECT_DEFERRED)
	EventHub.flag_changed.connect(_on_flag_changed)
	Journal.case_changed.connect(_on_story_changed)
	DialogueService.dialogue_ended.connect(_on_dialogue_ended)
	EventHub.location_name_requested.emit(tr(name_key) if not name_key.is_empty() else "")
	if enter_dialogue_id != &"" and StoryRules.evaluate(enter_condition):
		_start_enter_dialogue.call_deferred()


## Before entering the tree: keep expensive props detached so their _ready
## handlers run in batches. Markers and interactions stay in original order.
func prepare_stream() -> void:
	_preparing_stream = true
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
	var painter := get_node("Ground") as TilePainter
	if painter != null:
		painter.defer_initial_paint = true
	for folder_name: String in ["FloorDecor", "Entities"]:
		var folder := get_node(folder_name)
		var children := folder.get_children()
		for index in children.size():
			var prop := children[index]
			if prop is WorldProp:
				_stream_props.append({"node": prop, "folder": folder, "index": index})
				prop.owner = null  # runtime reattachment is not scene serialization
				folder.remove_child(prop)


## The scene stays hidden and is not published to OpenWorld until this returns true.
func advance_stream(deadline_us: int = -1) -> bool:
	var immediate := deadline_us < 0
	var painter := ground as TilePainter
	if not _stream_ground_started:
		_stream_ground_started = true
		if painter != null:
			painter.begin_paint()
		if not immediate:
			return false  # do not paint cells on the same frame the atlases are set up
	if not _stream_ground_finished:
		if painter != null and not painter.advance_paint(-1 if immediate else STAGE_TILE_CELLS, deadline_us):
			return false
		_stream_ground_finished = true
		if not immediate:
			return false
	var count := 0
	while _stream_prop_index < _stream_props.size():
		if not immediate and (count >= STAGE_PROPS or (count > 0 and Time.get_ticks_usec() >= deadline_us)):
			return false
		var record := _stream_props[_stream_prop_index]
		var folder: Node = record.folder
		var prop: Node = record.node
		folder.add_child(prop)
		folder.move_child(prop, mini(int(record.index), folder.get_child_count() - 1))
		_stream_prop_index += 1
		count += 1
	if count > 0 and not immediate:
		return false  # start services on their own frame
	_stream_props.clear()
	_preparing_stream = false
	_ready_as_chunk()
	process_mode = Node.PROCESS_MODE_INHERIT
	show()
	return true


func _exit_tree() -> void:
	# Interrupted approaches can leave unparented props which queue_free on
	# the Location would not otherwise own.
	for idx in range(_stream_prop_index, _stream_props.size()):
		(_stream_props[idx].node as Node).free()
	_stream_props.clear()


func _ready_as_chunk() -> void:
	y_sort_enabled = true
	ground.z_index = -10
	$FloorDecor.z_index = -5
	for node in get_tree().get_nodes_in_group(&"npc_anchor"):
		if is_ancestor_of(node):
			_anchors[(node as NpcAnchor).anchor_id] = node
	if room_mode:
		z_index = 2
		ground.z_index = 0
		$FloorDecor.z_index = 0
		var ts := ground.tile_set
		if not ground is TilePainter and ts != null and ts.get_physics_layers_count() > 0:
			# Authored non-generated maps may still share an editor resource.
			var room_tiles := ts.duplicate() as TileSet
			room_tiles.set_physics_layer_collision_layer(0, LAYER_ROOM)
			ground.tile_set = room_tiles
		for body in find_children("*", "CollisionObject2D", true, false):
			if body is StaticBody2D or body is CharacterBody2D:
				(body as CollisionObject2D).collision_layer = LAYER_ROOM
	else:
		for node in find_children("*", "DoorInteractable", true, false):
			var door := node as DoorInteractable
			if OpenWorld.has_region(door.target_scene_id):
				door.enabled = false
				door.visible = false
	_refresh_npcs(false)
	_place_satchel()
	if not traffic.is_empty():
		var t := Traffic.new()
		t.name = "Traffic"
		t.y_sort_enabled = true
		entities.add_child(t)
		t.setup(traffic, float(_bounds_px().end.x), $FloorDecor)
	Incidents.populate(self)
	if Crowd.defs().has(location_id):
		var crowd := Crowd.new()
		crowd.name = "Crowd"
		add_child(crowd)
		crowd.setup(location_id, entities)
	WorldClock.period_changed.connect(_on_story_changed)
	WorldClock.weather_changed.connect(_on_story_changed, CONNECT_DEFERRED)
	EventHub.flag_changed.connect(_on_flag_changed)
	Journal.case_changed.connect(_on_story_changed)
	DialogueService.dialogue_ended.connect(_on_dialogue_ended)


## The world calls this when the player walks into this place.
func became_active(world_player: Player) -> void:
	player = world_player
	Party.companion_changed.connect(_on_companion_changed)
	_refresh_follower()
	EventHub.location_name_requested.emit(tr(name_key) if not name_key.is_empty() else "")
	if enter_dialogue_id != &"" and StoryRules.evaluate(enter_condition):
		_start_enter_dialogue.call_deferred()


## ...and this when the player walks out of it.
func became_inactive() -> void:
	if Party.companion_changed.is_connected(_on_companion_changed):
		Party.companion_changed.disconnect(_on_companion_changed)
	if _follower != null and is_instance_valid(_follower):
		_follower.queue_free()
	_follower = null


func _start_enter_dialogue() -> void:
	if SceneFlow.is_transitioning:
		await SceneFlow.transition_finished
	DialogueService.start(enter_dialogue_id)


func find_spawn(spawn_id: StringName) -> SpawnPoint:
	var first: SpawnPoint = null
	for node in get_tree().get_nodes_in_group(&"spawn_point"):
		var sp := node as SpawnPoint
		if sp == null or not is_ancestor_of(sp):
			continue
		if first == null:
			first = sp
		if sp.spawn_id == spawn_id:
			return sp
	if first != null:
		push_warning("Location %s: spawn '%s' not found, using '%s'" % [location_id, spawn_id, first.spawn_id])
	return first


# --- NPC schedules -------------------------------------------------------------

func _place_satchel() -> void:
	var s := GameState.satchel
	if s.is_empty() or StringName(s.get("scene", "")) != location_id:
		return
	var bag := Satchel.new()
	bag.position = Vector2(float(s["x"]), float(s["y"]))
	entities.add_child(bag)


func _refresh_follower() -> void:
	if not is_inside_tree():
		return
	var id := Party.companion
	if _follower != null and is_instance_valid(_follower) and _follower.npc_id != id:
		_follower.fade_out_and_free()
		_follower = null
	if id == &"" or (_follower != null and is_instance_valid(_follower)):
		return
	if Party.def_of(id).get("stays_in", []).has(String(location_id)):
		return
	_follower = NPC_SCENE.instantiate()
	entities.add_child(_follower)
	_follower.npc_id = id
	(Follower.new()).setup(_follower, Party.def_of(id))
	_follower.fade_in()


func _refresh_npcs(animate: bool = true) -> void:
	# Save restoration can emit schedule signals after the old scene has been
	# detached but before its queued deletion. Only populate the incoming scene.
	if not is_inside_tree():
		return
	for id: StringName in NpcRegistry.defs():
		var entry := NpcRegistry.resolve(id)
		var anchor_id := StringName(entry.get("anchor", ""))
		var here := not entry.is_empty() and StringName(entry.get("scene", "")) == location_id
		if here and not _anchors.has(anchor_id):
			push_warning("Location %s: NPC %s wants missing anchor '%s'" % [location_id, id, anchor_id])
			here = false
		var found: Variant = _npcs.get(id)
		var existing: Npc = found as Npc if is_instance_valid(found) else null
		if existing != null and (not here or existing.anchor_id != anchor_id):
			_npcs.erase(id)
			if animate:
				existing.fade_out_and_free()
			else:
				existing.queue_free()
			existing = null
		if here and existing == null:
			var npc: Npc = NPC_SCENE.instantiate()
			npc.anchor_id = anchor_id
			npc.position = (_anchors[anchor_id] as Node2D).global_position - entities.global_position
			entities.add_child(npc)
			npc.npc_id = id
			npc.facing = NpcRegistry.facing_of(entry) as LayeredCharacterSprite.Dir
			npc._target = npc.position
			var equipment_name := String(entry.get("equipment", ""))
			var equipment := entities.get_node_or_null(NodePath(equipment_name)) as WorldProp if not equipment_name.is_empty() else null
			npc.set_activity(String(entry.get("activity", "")), equipment)
			_npcs[id] = npc
			if room_mode:
				npc.collision_layer = LAYER_ROOM
			if animate:
				npc.fade_in()


## Story changes during a conversation are applied when it ends, so NPCs do
## not vanish mid-sentence.
func _on_companion_changed(_id: StringName) -> void:
	_refresh_npcs(true)
	_refresh_follower()


func _on_story_changed(_arg: Variant = null) -> void:
	if DialogueService.is_active:
		_npc_refresh_pending = true
	else:
		_refresh_npcs(true)


func _on_dialogue_ended(_id: StringName) -> void:
	if _npc_refresh_pending:
		_npc_refresh_pending = false
		_refresh_npcs(true)


func _on_flag_changed(_id: StringName, _value: Variant) -> void:
	_on_story_changed()


func _on_time_changed(_minute: int) -> void:
	if _tint != null:
		_update_tint()


# --- Presentation --------------------------------------------------------------

func _update_tint() -> void:
	var hour := WorldClock.minute_of_day / 60.0
	if is_inside_tree():
		Lighting.update(get_tree(), hour, outdoors and fixed_tint.a <= 0.0)
	if fixed_tint.a > 0.0:
		_tint.color = fixed_tint
		return
	var c: Color = TINT_KEYS[0][1]
	for i in range(TINT_KEYS.size() - 1):
		var a: Array = TINT_KEYS[i]
		var b: Array = TINT_KEYS[i + 1]
		if hour >= float(a[0]) and hour <= float(b[0]):
			c = (a[1] as Color).lerp(b[1], (hour - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])))
			break
	if not outdoors:
		c = c.lerp(Color(1, 0.96, 0.9), 0.65)  # lamps are on indoors
	elif WorldClock.weather == "rain":
		c = c * Color(0.82, 0.86, 0.95)
	_tint.color = c


func _place_player() -> void:
	if layout_version > 0:
		var key := StringName("layout_version." + String(location_id))
		if int(GameState.get_flag(key, 0)) < layout_version:
			GameState.pending_position = null
			GameState.set_flag(key, layout_version)
	if GameState.pending_position is Vector2:
		player.place(GameState.pending_position, GameState.pending_facing)
		GameState.pending_position = null
		return
	var sp := find_spawn(GameState.current_spawn_id)
	if sp != null:
		player.place(sp.global_position, sp.facing)
	else:
		push_error("Location %s has no spawn points" % location_id)
		player.place(Vector2(_bounds_px().get_center()), Vector2.DOWN)


func _bounds_px() -> Rect2i:
	var used := ground.get_used_rect()
	var t := AssetLibrary.TILE_SIZE
	return Rect2i(used.position * t, used.size * t)


func _add_edge_walls(bounds: Rect2i) -> void:
	var body := StaticBody2D.new()
	body.name = "EdgeWalls"
	body.collision_layer = 1
	add_child(body)
	var thickness := 32.0
	var r := Rect2(bounds)
	var walls := [
		Rect2(r.position.x - thickness, r.position.y - thickness, r.size.x + thickness * 2, thickness),
		Rect2(r.position.x - thickness, r.end.y, r.size.x + thickness * 2, thickness),
		Rect2(r.position.x - thickness, r.position.y, thickness, r.size.y),
		Rect2(r.end.x, r.position.y, thickness, r.size.y),
	]
	for w: Rect2 in walls:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = w.size
		shape.shape = rect
		shape.position = w.get_center()
		body.add_child(shape)
