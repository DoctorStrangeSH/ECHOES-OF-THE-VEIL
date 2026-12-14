extends Node
## Player settings (not part of a save): quest guidance, volume, window mode,
## language. Stored in user://settings.cfg. Autoload after Localization.
##
## Guidance (R0, D-064):
##   detailed: objective + where/when + an on-screen marker (default; new players)
##   standard: the objective line only
##   minimal:  nothing on screen; the journal and what people say are the guide

signal changed

const PATH := "user://settings.cfg"
const GUIDANCE_MODES: Array[String] = ["detailed", "standard", "minimal"]
const VOLUME_STEPS := 10
## Common client sizes. Fit the saved choice inside the desktop work area.
const BASE_WINDOW_SIZE := Vector2i(480, 270)
const DEFAULT_WINDOW_SIZE := Vector2i(1440, 810)
const RESOLUTIONS: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1366, 768),
	Vector2i(1440, 810), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2400, 1350),
	Vector2i(2560, 1440), Vector2i(2880, 1620), Vector2i(3360, 1890), Vector2i(3840, 2160)]
const WINDOW_MODES: Array[String] = ["windowed", "fullscreen", "borderless"]
## Characters per second for dialogue; 0 = the whole line at once.
const TEXT_SPEEDS := {"slow": 30.0, "normal": 50.0, "fast": 90.0, "instant": 0.0}
const TEXT_SPEED_ORDER: Array[String] = ["slow", "normal", "fast", "instant"]

## Override only in isolated test fixtures, as with SaveService.save_dir.
var settings_path := PATH
var guidance := "detailed"
var volume := 8  # 0..VOLUME_STEPS
var music := 7  # 0..VOLUME_STEPS, relative to the master volume
var fullscreen := false
var window_mode := "windowed"
var resolution := DEFAULT_WINDOW_SIZE
var text_speed := "normal"
var _loaded_locale := ""


func _ready() -> void:
	if AudioServer.get_bus_index(&"Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Music")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return
	guidance = String(cfg.get_value("game", "guidance", guidance))
	if not guidance in GUIDANCE_MODES:
		guidance = "detailed"
	volume = clampi(int(cfg.get_value("audio", "volume", volume)), 0, VOLUME_STEPS)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	window_mode = String(cfg.get_value("video", "window_mode", "fullscreen" if fullscreen else window_mode))
	if not window_mode in WINDOW_MODES:
		window_mode = "windowed"
	var r: Variant = cfg.get_value("video", "resolution", resolution)
	if r is Vector2i:
		resolution = r
	text_speed = String(cfg.get_value("game", "text_speed", text_speed))
	if not TEXT_SPEEDS.has(text_speed):
		text_speed = "normal"
	music = clampi(int(cfg.get_value("audio", "music", music)), 0, VOLUME_STEPS)
	_loaded_locale = String(cfg.get_value("game", "locale", ""))
	if _loaded_locale != "":
		Localization.set_locale(_loaded_locale)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "guidance", guidance)
	cfg.set_value("game", "locale", Localization.get_locale())
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music)
	cfg.set_value("video", "fullscreen", window_mode != "windowed")
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("game", "text_speed", text_speed)
	cfg.save(settings_path)


## Preview a mixer change without resetting the window position or resolution.
## The settings screen persists a complete drag only once, at release.
func set_mix(master_level: int, music_level: int) -> void:
	volume = clampi(master_level, 0, VOLUME_STEPS)
	music = clampi(music_level, 0, VOLUME_STEPS)
	_apply_mix()
	changed.emit()


func _apply_mix() -> void:
	var bus := AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_mute(bus, volume == 0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.001, float(volume) / VOLUME_STEPS)))
	var mb := AudioServer.get_bus_index(&"Music")
	if mb >= 0:
		AudioServer.set_bus_mute(mb, music == 0)
		AudioServer.set_bus_volume_db(mb, linear_to_db(maxf(0.001, float(music) / VOLUME_STEPS)))


func apply() -> void:
	_apply_mix()
	fullscreen = window_mode != "windowed"
	if DisplayServer.get_name() != "headless":
		_apply_window()
	changed.emit()


func _apply_window() -> void:
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var root := get_tree().root
			var work := DisplayServer.screen_get_usable_rect(root.current_screen)
			if not work.has_area():
				root.size = fitted_window_size(resolution, DisplayServer.screen_get_size(root.current_screen))
				return
			# Window size is the client area: its frame and title bar also have
			# to fit alongside the taskbar, including on a secondary display.
			var frame := DisplayServer.window_get_size_with_decorations(root.get_window_id()) - root.size
			frame = frame.max(Vector2i.ZERO)
			var client_inset := root.position - DisplayServer.window_get_position_with_decorations(root.get_window_id())
			client_inset = client_inset.clamp(Vector2i.ZERO, frame)
			var size := fitted_window_size(resolution, (work.size - frame).max(Vector2i.ONE))
			root.size = size
			root.position = work.position + (work.size - size - frame) / 2 + client_inset


## Prefer a near-full 16:9 client rather than dropping a small screen down
## a full integer step (e.g. 1366x768 -> 960x540). Exact presets are retained.
static func fitted_window_size(preferred: Vector2i, available: Vector2i) -> Vector2i:
	if preferred.x <= 0 or preferred.y <= 0:
		preferred = DEFAULT_WINDOW_SIZE
	if available.x <= 0 or available.y <= 0:
		return preferred
	if preferred.x <= available.x and preferred.y <= available.y:
		return preferred
	var multiple := mini(floori(available.x / 16.0), floori(available.y / 9.0))
	return Vector2i(16, 9) * multiple if multiple > 0 else available


func effective_resolution() -> Vector2i:
	return resolution if DisplayServer.get_name() == "headless" else get_tree().root.size


## Offer the nominal monitor resolutions. The windowed version can be a
## little smaller to leave room for the system frame and taskbar.
func resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_size(get_tree().root.current_screen) if DisplayServer.get_name() != "headless" else Vector2i.ZERO
	var out: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if screen.x <= 0 or (r.x <= screen.x and r.y <= screen.y):
			out.append(r)
	return out if not out.is_empty() else [fitted_window_size(RESOLUTIONS[0], screen)]


func cycle_resolution(step: int = 1) -> void:
	var list := resolutions()
	var i := list.find(resolution)
	resolution = list[posmod(i + step, list.size())] if i >= 0 else list[0]
	window_mode = "windowed"
	save_settings()
	apply()


func cycle_window_mode() -> void:
	window_mode = WINDOW_MODES[(WINDOW_MODES.find(window_mode) + 1) % WINDOW_MODES.size()]
	save_settings()
	apply()


func cycle_text_speed() -> void:
	text_speed = TEXT_SPEED_ORDER[(TEXT_SPEED_ORDER.find(text_speed) + 1) % TEXT_SPEED_ORDER.size()]
	save_settings()
	changed.emit()


func chars_per_second() -> float:
	return float(TEXT_SPEEDS.get(text_speed, 50.0))


func set_guidance(mode: String) -> void:
	if mode in GUIDANCE_MODES:
		guidance = mode
		save_settings()
		changed.emit()


func cycle_guidance() -> void:
	set_guidance(GUIDANCE_MODES[(GUIDANCE_MODES.find(guidance) + 1) % GUIDANCE_MODES.size()])


func cycle_volume() -> void:
	volume = (volume + 1) % (VOLUME_STEPS + 1)
	save_settings()
	apply()


func cycle_music() -> void:
	music = (music + 1) % (VOLUME_STEPS + 1)
	save_settings()
	apply()


func toggle_fullscreen() -> void:
	window_mode = "windowed" if window_mode != "windowed" else "fullscreen"
	save_settings()
	apply()


func cycle_language() -> void:
	Localization.set_locale("en" if Localization.get_locale().begins_with("ru") else "ru")
	save_settings()
	changed.emit()


func shows_objective() -> bool:
	return guidance != "minimal"


func shows_guide() -> bool:
	return guidance == "detailed"
