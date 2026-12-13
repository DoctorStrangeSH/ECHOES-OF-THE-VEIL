extends Node
## Plays the licensed full-length recordings installed from data/audio/score.json.
## Autoload "Music". Playback never requires a network connection.
##
## Priority: override (epilogue) > boss fight > combat > a dialogue's own
## (companion themes, data "music") > location's own (region option "music")
## > Veil location > outdoors day/night > interior. Menu plays the title.

const DIR := "res://assets/music/release/"
const CATALOGUE := "res://data/audio/score.json"
const TRACKS: Array[String] = ["title", "day", "night", "interior", "veil", "combat", "boss", "epilogue",
	"farm", "harbour", "village", "abbey", "tunnels", "jonah", "mara", "hester"]
const FADE := 1.45
const ENCOUNTER_FADE := 0.62
const SILENT_DB := -80.0
const COMBAT_HOLD := 5.0
const COMBAT_RADIUS := 240.0
const VOLUME_DB := -7.0
## Places whose own piece gives way to the night theme after dark.
const NIGHT_QUIET := ["farm", "harbour", "village"]
## Locations whose music is fixed regardless of time or indoors.
const LOCATION_MUSIC := {
	&"the_anchor": "veil", &"memory_hospital": "veil", &"memory_home": "veil", &"memory_station": "veil",
	&"keepers_rooms": "veil", &"echo_ward": "veil",
}

var override := ""
var current := ""
var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _streams: Dictionary = {}
var _cues: Dictionary = {}
var _resume: Dictionary = {}
var _fade: Tween
var _check := 0.0
var _combat_until := 0.0


func _ready() -> void:
	var score: Variant = DataFiles.read_json(CATALOGUE)
	if score is Dictionary:
		_cues = score.get("cues", {})
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(&"Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Music")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Music"
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)


func stream_for(id: String) -> AudioStream:
	var recording := String(_cues.get(id, ""))
	if recording.is_empty():
		return null
	if not _streams.has(recording):
		var path := DIR + recording + ".ogg"
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_streams[recording] = s
	return _streams[recording]


func play(id: String) -> void:
	if id == current or _players.size() != 2:
		return
	var s := stream_for(id) if id != "" else null
	if _fade != null:
		_fade.kill()
	current = id
	var slot := _active
	if s != null:
		# A quick return through a doorway reverses the live fade instead of
		# restarting the cue or letting an old tween stop its new player.
		if _players[slot].stream != s or not _players[slot].playing:
			slot = 1 - slot
			if _players[slot].stream != s or not _players[slot].playing:
				var previous := _players[1 - slot]
				var candidate := _players[slot]
				if previous.volume_db < candidate.volume_db:
					slot = 1 - slot
				_park(_players[slot])
				_players[slot].stream = s
				_players[slot].play(float(_resume.get(s, 0.0)))
	_active = slot
	var start := Vector2(db_to_linear(_players[0].volume_db), db_to_linear(_players[1].volume_db))
	var level := db_to_linear(VOLUME_DB)
	var target := Vector2.ZERO if s == null else (Vector2(level, 0.0) if slot == 0 else Vector2(0.0, level))
	_fade = create_tween()
	_fade.tween_method(_apply_crossfade.bind(start, target), 0.0, 1.0,
		ENCOUNTER_FADE if id in ["boss", "combat"] else FADE)
	_fade.tween_callback(func() -> void:
		for i in 2:
			if s == null or i != slot:
				_park(_players[i]))


func _apply_crossfade(weight: float, start: Vector2, target: Vector2) -> void:
	# Interpolate power, not dB: no dead patch in the middle of the fade.
	for i in 2:
		var amp := sqrt(lerpf(start[i] * start[i], target[i] * target[i], weight))
		_players[i].volume_db = linear_to_db(maxf(amp, 0.0001))


func _park(player: AudioStreamPlayer) -> void:
	if player.playing and player.stream != null:
		_resume[player.stream] = player.get_playback_position()
	player.stop()
	player.volume_db = SILENT_DB


func _exit_tree() -> void:
	if _fade != null:
		_fade.kill()
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()
	_resume.clear()


## What should be playing right now.
func pick() -> String:
	if override != "":
		return override
	if not GameState.is_playing:
		return "title"
	var loc := SceneFlow.current_location
	if loc == null:
		return current if current != "" else "title"
	if _boss_fight(loc):
		return "boss"
	var now := Time.get_ticks_msec() / 1000.0
	if _enemies_engaged(loc):
		_combat_until = now + COMBAT_HOLD
	if now < _combat_until:
		return "combat"
	var talk := DialogueService.current_music()
	if talk != "":
		return talk
	if LOCATION_MUSIC.has(loc.location_id):
		return LOCATION_MUSIC[loc.location_id]
	var own := String(loc.get("music")) if loc.get("music") != null else ""
	if own != "" and (own not in NIGHT_QUIET or WorldClock.get_period() not in ["night"]):
		return own
	if loc.combat_enabled:
		return "veil"
	if loc.outdoors:
		return "night" if WorldClock.get_period() in ["evening", "night"] else "day"
	return "interior"


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	play(pick())


static func _boss_fight(loc: Node) -> bool:
	for arena in loc.find_children("*", "BossArena", true, false):
		var a := arena as BossArena
		if not GameState.has_flag(a.engaged_flag):
			continue
		var boss := a.get_node_or_null(a.boss_path)
		var hp: Variant = boss.get("health") if boss != null else null
		if hp is Health and (hp as Health).health > 0:
			return true
	return false


static func _enemies_engaged(loc: Node) -> bool:
	var player := loc.get("player") as Node2D
	if player == null:
		return false
	for e in loc.get_tree().get_nodes_in_group(&"echo_enemy"):
		if not loc.is_ancestor_of(e) or not e is EchoEnemy:
			continue
		var en := e as EchoEnemy
		if en.state in [EchoEnemy.State.DRIFT, EchoEnemy.State.DEAD]:
			continue
		if en.global_position.distance_to(player.global_position) < COMBAT_RADIUS:
			return true
	return false
