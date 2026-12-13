class_name WorldMap
extends RefCounted
## Travel between towns (R12a). Data: data/world/world_map.json: cities (where
## they are on the coast map, which scenes belong to them, where you arrive)
## and routes between them (mode, fare, hours). Greyford is the town every
## scene belongs to unless a city lists it. Coach today; car and plane are
## modes of the same route table later.

const PATH := "res://data/world/world_map.json"
const HOME := "greyford"
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = DataFiles.read_json(PATH)
		_data = d if d is Dictionary else {"cities": {}, "routes": []}
	return _data


static func cities() -> Dictionary:
	return data().get("cities", {})


static func city_of(scene: StringName) -> String:
	for id: String in cities():
		if (cities()[id].get("scenes", []) as Array).has(String(scene)):
			return id
	return HOME


static func known(id: String) -> bool:
	return cities().has(id) and StoryRules.evaluate(cities()[id].get("known_if", {}))


## Routes leaving `city` to towns you know of.
static func routes_from(city: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in data().get("routes", []):
		var other := ""
		if String(r["from"]) == city:
			other = String(r["to"])
		elif String(r["to"]) == city:
			other = String(r["from"])
		var outbound := String(r["from"]) == city
		if other != "" and known(other) and StoryRules.evaluate(r.get("if", {})) \
				and (not outbound or StoryRules.evaluate(r.get("outbound_if", {}))):
			var rr := r.duplicate()
			rr["dest"] = other
			if not outbound and rr.has("return_fare"):
				rr["fare"] = rr["return_fare"]
			if city == HOME and outbound and other == "st_carrow" \
				and rr.get("mode") == "ferry" and Livelihood.has_crew_pass():
				rr["fare"] = 0
				rr["crew_pass"] = true
			var departures: Array = r.get("departures", {}).get(city, [])
			if not departures.is_empty():
				var wait := WorldClock.MINUTES_PER_DAY
				for minute: int in departures:
					wait = mini(wait, posmod(minute - WorldClock.minute_of_day, WorldClock.MINUTES_PER_DAY))
				rr["wait"] = wait
				rr["departs_at"] = WorldClock.absolute_minute() + wait
				rr["arrives_at"] = rr["departs_at"] + int(rr.get("minutes", 60))
			out.append(rr)
	return out


## The route to `to` by one means of travel: "coach", "car" or "ferry".
static func route_to(to: String, mode: String) -> Dictionary:
	for r in routes_from(city_of(GameState.current_scene_id)):
		if String(r["dest"]) == to and String(r.get("mode", "coach")) == mode:
			return r
	return {}


## Go. Quote and execute from the same route; a second activation during
## boarding or the scene fade cannot charge or advance the clock again.
static var _boarding := false


static func travel(to: String, mode := "coach") -> bool:
	if _boarding or SceneFlow.is_transitioning:
		return false
	var route := route_to(to, mode)
	if route.is_empty():
		return false
	var fare := int(route.get("fare", 0))
	if Inventory.money < fare:
		EventHub.toast_requested.emit(TranslationServer.translate("TRAVEL_NO_MONEY"))
		return false
	var arrive: Array = cities()[to].get("arrive_" + mode, cities()[to]["arrive"])
	_boarding = true
	if route.get("crew_pass", false):
		Livelihood.use_crew_pass()
	Inventory.money -= fare
	WorldClock.advance_minutes(int(route.get("wait", 0)) + int(route.get("minutes", 60)))
	GameState.set_flag(StringName("travel.visited.%s" % to))
	var name := String(TranslationServer.translate(String(cities()[to]["name"])))
	if mode != "plane":
		EventHub.toast_requested.emit(String(TranslationServer.translate("TRAVEL_ARRIVED")) % name)
	var caption := name if mode == "plane" else ""
	SceneFlow.travel(StringName(arrive[0]), StringName(arrive[1]), caption, 1.0 if to != HOME else -1.0)
	_boarding = false
	return true
