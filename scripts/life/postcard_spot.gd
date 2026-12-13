@tool
class_name PostcardSpot
extends ScreenInteractable
## Only the new photo interaction disappears; existing story and shop
## interactions at the landmark stay in place.
var _wall_print: Texture2D
var _displayed := false


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint() or screen != "photo:exhibit":
		return
	EventHub.flag_changed.connect(_refresh_exhibit_flag)
	WorldClock.day_started.connect(func(_day: int) -> void: _refresh_exhibit())
	_refresh_exhibit()


func _refresh_exhibit_flag(flag: StringName, _value: Variant) -> void:
	if flag in [PostcardWalk.ALBUM, PostcardWalk.EXHIBIT, PostcardWalk.EXHIBIT_DAY]:
		_refresh_exhibit()


func _refresh_exhibit() -> void:
	_displayed = PostcardWalk.exhibit_open()
	var album: Dictionary = GameState.get_flag(PostcardWalk.ALBUM, {})
	var print_data: Dictionary = album.get(PostcardWalk.exhibit_subject(), {})
	_wall_print = PostcardWalk._unpack(String(print_data.get("thumb", ""))) if _displayed else null
	queue_redraw()


func _draw() -> void:
	if screen != "photo:exhibit":
		return
	# Oak frame mounted on the wall; its physical use point is below it.
	draw_rect(Rect2(-16, -32, 34, 24), Color("#24191775"))
	draw_rect(Rect2(-17, -34, 34, 24), Color("#67432f"))
	draw_rect(Rect2(-16, -33, 32, 22), Color("#aa774a"), false, 1)
	draw_rect(Rect2(-14, -31, 28, 18), Color("#dbc49b" if _displayed else "#8c7960"))
	if _wall_print != null:
		draw_texture_rect(_wall_print, Rect2(-13, -30, 26, 16), false)


func can_interact(actor: Node) -> bool:
	if not super.can_interact(actor):
		return false
	var id := screen.trim_prefix("photo:")
	if id == "board":
		return true
	if id == "exhibit":
		return PostcardWalk.album_complete()
	if not GameState.has_flag(PostcardWalk.STARTED):
		return false
	var album: Dictionary = GameState.get_flag(PostcardWalk.ALBUM, {})
	return not album.has(id)

func get_prompt() -> String:
	if screen == "photo:exhibit":
		if PostcardWalk.exhibit_open():
			return tr("PHOTO_EXHIBIT_VIEW")
		if not PostcardWalk.exhibit_subject().is_empty():
			return tr("PHOTO_EXHIBIT_STATUS")
	if screen == "photo:board":
		var album: Dictionary = GameState.get_flag(PostcardWalk.ALBUM, {})
		if album.size() == PostcardWalk.ORDER.size():
			return tr("PHOTO_REVIEW")
	return super.get_prompt()
