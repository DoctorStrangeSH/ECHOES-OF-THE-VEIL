class_name MapScreen
extends CanvasLayer
## Greyford street index and local travel. Locations stay hidden until discovered.
## Chart points are schematic. The inspector uses the street's real aspect ratio.
const Board := preload("res://scripts/ui/route_board.gd")
const Desk := preload("res://scripts/ui/field_ui.gd")
const MAP_DIR := "derived/maps/"
const STATIONS := {
	"lighthouse": Vector2(59, 52), "north_quay": Vector2(151, 46), "airfield": Vector2(246, 60),
	"harbour": Vector2(69, 100), "old_quarter": Vector2(154, 104), "market": Vector2(244, 115),
	"terraces": Vector2(63, 154), "gardens": Vector2(154, 163), "brookside": Vector2(248, 180),
	"ropeworks": Vector2(90, 201),
}

var travel := false
var selected := ""
var _order: Array[String] = []
var _root := Board.new()
var _tex: Dictionary = {}


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_root)
	_root.back.pressed.connect(close)
	_root.depart.pressed.connect(_try_ride)
	_root.picked.connect(_pick)
	visible = false


func is_open() -> bool:
	return visible


func open(as_travel: bool) -> void:
	travel = as_travel
	_order.clear()
	for id: String in CityMap.districts():
		if CityMap.known(id):
			_order.append(id)
	_order.sort_custom(func(a: String, b: String) -> bool: return STATIONS[a].x < STATIONS[b].x)
	var here := CityMap.district_of(GameState.current_scene_id)
	selected = here if _order.has(here) else (_order[0] if not _order.is_empty() else "")
	if travel:
		var dests := CityMap.destinations(GameState.current_scene_id)
		if not dests.is_empty():
			selected = dests[0]
	visible = true
	get_tree().paused = true
	_refresh()


func close() -> void:
	visible = false
	CityMap.driving = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed(&"map") and GameState.is_playing and not SceneFlow.is_transitioning \
				and not get_tree().paused and not DialogueService.is_active:
			get_viewport().set_input_as_handled()
			open(false)
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"map"):
		close()
	elif event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		_step(-1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		_step(1)
	elif event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		_root.scroll.scroll_vertical -= 32
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		_root.scroll.scroll_vertical += 32
	elif travel and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept")):
		_try_ride()


func _pick(id: String) -> void:
	if id == selected or not _order.has(id):
		return
	selected = id
	Sfx.play(&"bell", 0.0, -22.0)
	_refresh()


func _step(d: int) -> void:
	if not _order.is_empty():
		_pick(_order[(_order.find(selected) + d + _order.size()) % _order.size()])


func _try_ride() -> void:
	if not visible or not travel or not CityMap.destinations(GameState.current_scene_id).has(selected):
		return
	if Inventory.money < CityMap.fare_to(selected):
		_refresh()
		return
	var drive := CityMap.driving
	close()
	CityMap.driving = drive
	CityMap.ride(selected)
	CityMap.driving = false


func _refresh() -> void:
	var here := CityMap.district_of(GameState.current_scene_id)
	_root.begin(tr("CAR_TITLE_TOWN") if CityMap.driving else tr("ATLAS_BUS"), selected, here, travel)
	for id in _order:
		_root.markers[id] = STATIONS[id]
		_root.labels[id] = tr(String(CityMap.districts()[id]["name"]))
		if CityMap.districts()[id].get("stop") != null:
			_root.enabled.append(id)
	for pair: Array in CityMap.data().get("roads", []):
		if _order.has(pair[0]) and _order.has(pair[1]):
			_root.links.append(pair)
	if Journal.pinned != &"" and GameSettings.shows_guide():
		_root.quest = CityMap.district_of(QuestGuide.scene_of(QuestGuide.target(Journal.pinned)))
	if selected.is_empty():
		return
	var d: Dictionary = CityMap.districts()[selected]
	_root.title.text = _root.labels[selected]
	if selected == here:
		_root.show_ticket(tr("MAP_YOU_ARE_HERE"))
	elif d.get("stop") == null:
		_root.show_ticket(tr("ATLAS_UNAVAILABLE") if CityMap.driving else tr("MAP_NO_BUS"), Desk.MUTED)
	elif travel:
		if CityMap.driving:
			_root.show_ticket(tr("ATLAS_CAR") % CityMap.DRIVE_MINUTES)
			_root.depart.disabled = false
		else:
			_root.quote_trip(CityMap.fare_to(selected), int(d.get("ride_minutes", CityMap.data().get("ride_minutes", 20))))
	else:
		_root.show_ticket(tr("MAP_BUS"))
	if travel and CityMap.destinations(GameState.current_scene_id).is_empty():
		_root.line(tr("BUS_NOWHERE"), Board.RUST)
	_add_street(d)
	if d.has("desc"):
		_root.line(tr(String(d["desc"])), Desk.MUTED)
	_root.line(tr("MAP_PLACES"), Desk.BRASS, 9)
	for pl: Dictionary in d.get("places", []):
		_root.line("%s · %s" % [tr(String(pl["name"])), tr(String(pl.get("hours", "")))])
	_root.line(tr("MAP_PEOPLE"), Desk.BRASS, 9)
	var people := PackedStringArray()
	for npc: StringName in NpcRegistry.defs():
		var def: Dictionary = NpcRegistry.get_def(npc)
		if def.has("schedule") and _met(npc):
			var where := StringName(NpcRegistry.resolve(npc).get("scene", ""))
			if where != &"" and CityMap.district_of(where) == selected:
				people.append(tr(String(def.get("name", ""))))
	_root.line(", ".join(people) if not people.is_empty() else tr("MAP_NOBODY"))
	if not GameSettings.shows_objective():
		return
	var cases := PackedStringArray()
	for cid: StringName in Journal.case_defs:
		if Journal.case_status(cid) == Journal.STATUS_ACTIVE:
			var sc := QuestGuide.scene_of(QuestGuide.target(cid))
			if sc != &"" and CityMap.district_of(sc) == selected:
				cases.append(tr(String(Journal.case_defs[cid].get("title", ""))))
	if not cases.is_empty():
		_root.line(tr("MAP_CASES"), Desk.BRASS, 9)
		_root.line(", ".join(cases))


func _add_street(d: Dictionary) -> void:
	var scene: String = d["scenes"][0]
	if not _tex.has(scene):
		_tex[scene] = AssetLibrary.load_texture(MAP_DIR + scene + ".png")
	var tex: Texture2D = _tex[scene]
	if tex == null:
		return # Public/headless builds have no licensed street photographs.
	var preview := Control.new()
	preview.custom_minimum_size.y = 68
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_root.info.add_child(preview)
	var scale_px := float(d.get("map_size", 1.0)) / 4.0
	preview.draw.connect(func() -> void:
		var k := minf(preview.size.x / tex.get_width(), preview.size.y / tex.get_height())
		var r := Rect2((preview.size - tex.get_size() * k) * 0.5, tex.get_size() * k)
		preview.draw_texture_rect(tex, r, false)
		if d.has("stop_at"):
			var at: Array = d["stop_at"]
			var p := r.position + Vector2(at[0], at[1]) * scale_px * k
			preview.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Desk.WELL)
			preview.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Desk.SEA)
		var loc := SceneFlow.current_location as Location
		if loc != null and loc.player != null and scene == String(GameState.current_scene_id):
			var pos := _street_pin(loc, r, scale_px * k)
			preview.draw_circle(pos, 4, Desk.WELL)
			preview.draw_circle(pos, 2.5, Desk.BRASS))


static func _street_pin(loc: Location, region: Rect2, scale_px: float) -> Vector2:
	# The player belongs to OpenWorld; the map image starts at this street.
	var local := loc.to_local(loc.player.global_position)
	var inside := region.grow(-4)
	return (region.position + local * scale_px).clamp(inside.position, inside.end)


static func _met(npc: StringName) -> bool:
	return GameState.relationships.has(npc) or GameState.has_flag(StringName("met." + String(npc))) \
		or GameState.has_flag(StringName("met." + String(npc).get_slice("_", 0)))
