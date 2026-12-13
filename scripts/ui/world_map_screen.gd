class_name WorldMapScreen
extends CanvasLayer
## Coast timetable. Only draw departures for the chosen mode and unlocked routes.
const Board := preload("res://scripts/ui/route_board.gd")
const Desk := preload("res://scripts/ui/field_ui.gd")
const TOWNS := {
	"cavenmouth": Vector2(56, 161), "greyford": Vector2(152, 126),
	"ashbridge": Vector2(245, 103), "st_carrow": Vector2(117, 51),
}

var selected := ""
var mode := "coach"
var _order: Array[String] = []
var _root := Board.new()


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.coast = true
	add_child(_root)
	_root.back.pressed.connect(close)
	_root.depart.pressed.connect(_go)
	_root.picked.connect(_pick)
	visible = false


func is_open() -> bool:
	return visible


func open(travel_mode := "coach") -> void:
	mode = travel_mode
	_order.clear()
	for id: String in WorldMap.cities():
		if WorldMap.known(id):
			_order.append(id)
	_order.sort_custom(func(a: String, b: String) -> bool: return TOWNS[a].x < TOWNS[b].x)
	var here := WorldMap.city_of(GameState.current_scene_id)
	selected = here if _order.has(here) else ""
	for id in _order:
		if not WorldMap.route_to(id, mode).is_empty():
			selected = id
			break
	visible = true
	get_tree().paused = true
	_refresh()


func close() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"pause"):
		close()
	elif event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_up"):
		_step(-1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_down"):
		_step(1)
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		_go()


func _pick(id: String) -> void:
	if not _order.has(id) or id == selected:
		return
	selected = id
	_refresh()


func _step(d: int) -> void:
	if not _order.is_empty():
		_pick(_order[(_order.find(selected) + d + _order.size()) % _order.size()])


func _go() -> void:
	if not visible:
		return
	var route := WorldMap.route_to(selected, mode)
	if route.is_empty() or Inventory.money < int(route.get("fare", 0)):
		_refresh()
		return
	close()
	WorldMap.travel(selected, mode)


func _refresh() -> void:
	var here := WorldMap.city_of(GameState.current_scene_id)
	var titles := {"car": tr("CAR_TITLE"), "ferry": tr("FERRY_TITLE"), "air": tr("AIR_TITLE"), "plane": tr("PLANE_TITLE")}
	_root.begin(titles.get(mode, tr("TRAVEL_TITLE")), selected, here, true)
	for id in _order:
		_root.markers[id] = TOWNS[id]
		_root.labels[id] = tr(String(WorldMap.cities()[id]["name"]))
		if not WorldMap.route_to(id, mode).is_empty() and _order.has(here):
			_root.links.append([here, id])
			_root.enabled.append(id)
	if selected.is_empty():
		return
	_root.title.text = _root.labels[selected]
	var r := WorldMap.route_to(selected, mode)
	if selected == here:
		_root.show_ticket(tr("MAP_YOU_ARE_HERE"))
	elif r.is_empty():
		_root.show_ticket(tr("ATLAS_UNAVAILABLE"), Desk.MUTED)
	else:
		_root.quote_trip(int(r.get("fare", 0)), int(r.get("minutes", 60)))
		if r.has("departs_at"):
			var timing := tr("TRAVEL_TIMETABLE") % [_trip_time(int(r["departs_at"])), _trip_time(int(r["arrives_at"]))]
			var caption := _root.ticket.text if int(r.get("fare", 0)) > 0 else tr("TRAVEL_FREE_RETURN")
			if r.get("crew_pass", false):
				caption = tr("PORT_CREW_FARE")
			_root.show_ticket(caption + "\n" + timing, Desk.SEA if not _root.depart.disabled else Board.RUST)
			if not _root.depart.disabled:
				_root.depart.text = tr("TRANSIT_BOARD_WAIT") if int(r["wait"]) > 0 else tr("TRANSIT_BOARD")
			if (int(r.get("fare", 0)) > 0 or r.get("crew_pass", false)) and int(r.get("return_fare", -1)) == 0:
				_root.line(tr("TRAVEL_FREE_RETURN"), Desk.SEA, 9)
		_root.line(tr("TRAVEL_MODE_" + mode.to_upper()), Desk.IVORY, 9)
	_root.line(tr(String(WorldMap.cities()[selected]["desc"])), Desk.MUTED)


func _trip_time(absolute: int) -> String:
	var time := WorldClock.clock_text(absolute % WorldClock.MINUTES_PER_DAY)
	if absolute / WorldClock.MINUTES_PER_DAY > WorldClock.day:
		return tr("TRAVEL_TIME_TOMORROW") % time
	return time
