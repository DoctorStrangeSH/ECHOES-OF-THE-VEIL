class_name ParkSports
extends RefCounted
## Rules shared by the court, named opponents and both scoring screens.

static func outdoor_open() -> bool:
	return GameState.current_scene_id == &"greyford_park" and WorldClock.weather != "rain" and WorldClock.get_period() != "night"


static func rival_here(id: StringName) -> bool:
	return outdoor_open() and NpcRegistry.resolve(id).get("scene", "") == "greyford_park"


## The rivalry result survives trips and saves. Trust is for meeting someone
## and finishing a game, not for repeatedly farming the same match.
static func record(rival: StringName, result: String) -> void:
	var day_flag: StringName
	match rival:
		&"park_keeper":
			GameState.set_flag(&"park.dev.result", result)
			day_flag = &"park.dev.recognized_day"
		&"kid_hoops":
			GameState.set_flag(&"park.kit.result", result)
			day_flag = &"park.kit.recognized_day"
		_:
			return
	if int(GameState.get_flag(day_flag, -1)) != WorldClock.day:
		GameState.set_flag(day_flag, WorldClock.day)
		GameState.change_relationship(rival, 1)
