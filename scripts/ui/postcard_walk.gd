class_name PostcardWalk
extends CanvasLayer
## Optional photo walk: use a viewpoint and stand still for the exposure.
## Thumbnails are from the live game, not generic art, and belong to the save slot.

const STARTED := &"postcards.started"
const ALBUM := &"postcards.album"
const EXHIBIT := &"postcards.exhibit"
const EXHIBIT_DAY := &"postcards.exhibit_day"
const EXPOSURE := 1.15
const WIDTH := 152
const HEIGHT := 86
const FRAME_WIDTH := 220.0
const ORDER := ["bakery", "fountain", "harbour"]
const SPOTS := {"bakery": &"market_street", "fountain": &"greyford_park", "harbour": &"greyford_harbour"}

var _subject := ""
var _actor: Player
var _feet := Vector2.ZERO
var _clock := 0.0
var _capture_pending := false
var _epoch := 0
var _show_for := 0.0
var _view_index := 0
var _preview: Texture2D
var _caption := ""
var _ui: Control
var hud: CanvasLayer


func _ready() -> void:
	layer = 19
	_ui = Control.new()
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = UiTheme.get_theme()
	_ui.draw.connect(_draw_overlay)
	SceneFlow.location_entered.connect(func(_id: StringName) -> void: _reset())


func board() -> void:
	if not GameState.has_flag(STARTED):
		GameState.set_flag(STARTED)
		DialogueService.show_lines(PackedStringArray(["PHOTO_INTRO", "PHOTO_BAKERY_CLUE", "PHOTO_FOUNTAIN_CLUE", "PHOTO_HARBOUR_CLUE"]))
		return
	var album := _album()
	var lines := PackedStringArray()
	for id in ORDER:
		if not album.has(id):
			lines.append(key(id, "CLUE"))
	if not lines.is_empty():
		DialogueService.show_lines(lines)
		return
	# On a completed walk, the same notice reviews the three saved prints.
	var id: String = ORDER[_view_index]
	_view_index = (_view_index + 1) % ORDER.size()
	var item: Dictionary = album[id]
	_preview = _unpack(String(item.get("thumb", "")))
	_caption = tr(key(id, "NAME")) + "  ·  %d/3" % (_view_index if _view_index else 3)
	_show_for = 4.0
	_ui.queue_redraw()


static func album_complete() -> bool:
	var album: Dictionary = GameState.get_flag(ALBUM, {})
	for id in ORDER:
		if not album.has(id):
			return false
	return true


static func exhibit_subject() -> String:
	var id := String(GameState.get_flag(EXHIBIT, ""))
	return id if ORDER.has(id) and album_complete() else ""


static func exhibit_open() -> bool:
	var promised_day := int(GameState.get_flag(EXHIBIT_DAY, 0))
	return not exhibit_subject().is_empty() and promised_day > 0 and WorldClock.day > promised_day


func exhibit() -> void:
	if not album_complete():
		return
	var id := exhibit_subject()
	if id.is_empty():
		DialogueService.start(&"mooring_photo_exhibit")
	elif not exhibit_open():
		DialogueService.show_lines(PackedStringArray(["PHOTO_EXHIBIT_PENDING"]), "NPC_LOU")
	else:
		var photo: Dictionary = _album().get(id, {})
		_preview = _unpack(String(photo.get("thumb", "")))
		_caption = tr(key(id, "NAME"))
		_show_for = 6.0
		_ui.queue_redraw()
		if not GameState.has_flag(&"postcards.exhibit_seen"):
			GameState.set_flag(&"postcards.exhibit_seen")
			DialogueService.show_lines(PackedStringArray([key(id, "COMMENT")]), "NPC_LOU")


static func key(id: String, suffix: String) -> String:
	return "PHOTO_%s_%s" % [id.to_upper(), suffix]


func _album() -> Dictionary:
	return GameState.get_flag(ALBUM, {})


func take(id: String) -> bool:
	if not SPOTS.has(id) or GameState.current_scene_id != SPOTS[id] or SceneFlow.is_transitioning:
		return false
	if not GameState.has_flag(STARTED):
		EventHub.toast_requested.emit(tr("PHOTO_NEED_BOARD"))
		return false
	if _album().has(id):
		EventHub.toast_requested.emit(tr("PHOTO_ALREADY"))
		return false
	if not _subject.is_empty() or _capture_pending:
		return false
	var loc := SceneFlow.current_location as Location
	if loc == null or not is_instance_valid(loc.player) or loc.player.driving or loc.player.swimming:
		return false
	if WorldClock.get_period() == "night":
		EventHub.toast_requested.emit(tr("PHOTO_DARK"))
		return false
	_actor = loc.player
	_feet = _actor.global_position
	_subject = id
	_show_for = 0.0
	_clock = EXPOSURE
	_ui.queue_redraw()
	return true


func _reset() -> void:
	_epoch += 1
	_subject = ""
	_actor = null
	_capture_pending = false
	_show_for = 0.0
	_preview = null
	_ui.queue_redraw()


func _process(delta: float) -> void:
	if _show_for > 0.0:
		_show_for = maxf(0.0, _show_for - delta)
		_ui.queue_redraw()
	if _subject.is_empty():
		return
	var moved := not is_instance_valid(_actor) or _actor.global_position.distance_squared_to(_feet) > 9.0
	if moved or SceneFlow.is_transitioning or DialogueService.is_active:
		_reset()
		if moved:
			EventHub.toast_requested.emit(tr("PHOTO_SHAKEN"))
		return
	_clock -= delta
	_ui.queue_redraw()
	if _clock <= 0.0:
		var id := _subject
		_subject = ""
		_capture_pending = true
		_finish(id, _epoch)


func _finish(id: String, token: int) -> void:
	var photo := Image.new()
	if DisplayServer.get_name() != "headless":
		# Hide the interface for the exposure frame, not for the whole walk.
		var show_hud := is_instance_valid(hud) and hud.visible
		if show_hud:
			hud.hide()
		var marker := _actor._focus_mark if is_instance_valid(_actor) else null
		if is_instance_valid(marker):
			marker.hide()
		var viewport_size := _ui.size
		await RenderingServer.frame_post_draw
		if show_hud and is_instance_valid(hud):
			hud.show()
		# The player's regular focus update restores its marker next tick.
		var frame := get_viewport().get_texture().get_image()
		photo = _framed_thumbnail(frame, viewport_size)
	if token != _epoch or GameState.current_scene_id != SPOTS[id] or SceneFlow.is_transitioning:
		return
	_capture_pending = false
	var album := _album().duplicate()
	if not album.has(id):
		var encoded := "" if photo.is_empty() else Marshalls.raw_to_base64(photo.save_png_to_buffer())
		album[id] = {"day": WorldClock.day, "thumb": encoded}
		GameState.set_flag(ALBUM, album)
		_preview = null if photo.is_empty() else ImageTexture.create_from_image(photo)
		_caption = tr(key(id, "NAME")) + "  ·  %d/3" % album.size()
		_show_for = 2.4
		Sfx.play(&"ui_click", .14)
		EventHub.toast_requested.emit(tr("PHOTO_DONE") if album_complete() else tr("PHOTO_SAVED"))
	_ui.queue_redraw()


static func _viewfinder(viewport_size: Vector2) -> Rect2:
	var frame_size := Vector2(FRAME_WIDTH, FRAME_WIDTH * HEIGHT / WIDTH)
	return Rect2((viewport_size - frame_size) * .5 + Vector2(0, -9), frame_size)


static func _framed_thumbnail(frame: Image, viewport_size: Vector2) -> Image:
	if frame == null or frame.is_empty() or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Image.new()
	# The capture is in render pixels; the viewfinder is in logical UI units.
	var scale := Vector2(frame.get_size()) / viewport_size
	var box := _viewfinder(viewport_size)
	var top := Vector2i((box.position * scale).round())
	var bottom := Vector2i((box.end * scale).round())
	var bounds := Rect2i(top, bottom - top).intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
	if not bounds.has_area():
		return Image.new()
	var photo := frame.get_region(bounds)
	photo.resize(WIDTH, HEIGHT, Image.INTERPOLATE_NEAREST)
	return photo


static func _unpack(encoded: String) -> Texture2D:
	if encoded.is_empty() or encoded.length() > 90000:
		return null
	var pic := Image.new()
	if pic.load_png_from_buffer(Marshalls.base64_to_raw(encoded)) != OK or pic.get_size() != Vector2i(WIDTH, HEIGHT):
		return null
	return ImageTexture.create_from_image(pic)


func _draw_overlay() -> void:
	var vp := _ui.size
	var font := _ui.get_theme_default_font()
	if not _subject.is_empty():
		var box := _viewfinder(vp)
		var ink := Color("#fff1cc")
		for dx in [-1, 1]:
			for dy in [-1, 1]:
				var c := box.get_center() + box.size * .5 * Vector2(dx, dy)
				_ui.draw_line(c, c + Vector2(-dx * 14, 0), ink, 2)
				_ui.draw_line(c, c + Vector2(0, -dy * 10), ink, 2)
		var bar := Rect2(box.get_center().x - 34, box.end.y + 8, 68, 3)
		_ui.draw_rect(bar, Color("#243942"))
		bar.size.x *= clampf(1.0 - _clock / EXPOSURE, 0, 1)
		_ui.draw_rect(bar, ink)
		_ui.draw_string(font, Vector2(box.position.x, box.end.y + 24), tr("PHOTO_HOLD"),
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 9, ink)
	elif _show_for > 0.0:
		var card := Rect2(vp.x - 173, 21, 166, 108 if _preview != null else 20)
		_ui.draw_rect(Rect2(card.position + Vector2(2, 3), card.size), Color("#302823b9"))
		_ui.draw_rect(card, Color("#e8d8ae"))
		_ui.draw_rect(card.grow(-1), Color("#89734e"), false, 1)
		if _preview != null:
			_ui.draw_texture_rect(_preview, Rect2(card.position + Vector2(7, 5), Vector2(WIDTH, HEIGHT)), false)
		_ui.draw_string(font, card.position + Vector2(4, card.size.y - 6), _caption,
			HORIZONTAL_ALIGNMENT_CENTER, card.size.x - 8, 9, Color("#33291d"))
