class_name DominoTable
extends CanvasLayer
## Local café table. No money or XP are won, and only the first finished
## result per world day enters the saved table record.

const DAILY := &"domino.day"
const RECORD := &"domino.record"
const RIVAL_DELAY := 0.62
const PANEL_SIZE := Vector2(382, 226)

var game := DominoRound.new()
var day := -1
var _open := false
var _selected := -1
var _wait := -1.0
var _feedback := ""
var _settled := false
var _recorded := false
var _root: ColorRect
var _panel: Panel
var _board: Control
var _status: Label
var _opponent: Label
var _day_label: Label
var _record_label: Label
var _subtitle: Label
var _title_label: Label
var _byline_label: Label
var _hand_label: Label
var _buttons: Array[TileButton] = []
var _left: Button
var _right: Button
var _pass: Button
var _leave: Button
var _replay: Button


class TileButton extends Button:
	var value := Vector2i.ZERO
	var chosen := false

	func _draw() -> void:
		var tint := Color("#ebca83") if chosen else Color("#f0e2c2")
		if disabled:
			tint = Color("#b5aa92")
		var frame := Rect2(Vector2(4, 3), size - Vector2(8, 6))
		if chosen or has_focus():
			draw_rect(frame.grow(2.0), Color("#477c7d"), false, 1)
		DominoTable.paint_tile(self, frame, value, false, tint)


static func paint_tile(on: Control, rect: Rect2, tile: Vector2i, horizontal: bool, ivory: Color) -> void:
	on.draw_rect(Rect2(rect.position + Vector2(0, 2), rect.size), Color("#181913"))
	on.draw_rect(rect, ivory)
	on.draw_rect(rect.grow(-1), Color("#8d7452"), false, 1)
	var half := rect.size * (Vector2(.5, 1) if horizontal else Vector2(1, .5))
	var mid := rect.position + (Vector2(half.x, 0) if horizontal else Vector2(0, half.y))
	on.draw_line(mid + (Vector2(0, 2) if horizontal else Vector2(2, 0)),
		mid + (Vector2(0, rect.size.y - 2) if horizontal else Vector2(rect.size.x - 2, 0)), Color("#9b815b"), 1)
	for i in 2:
		var centre := rect.position + half * .5 + (Vector2(half.x, 0) if horizontal else Vector2(0, half.y)) * i
		var amount := tile[i]
		var step := floorf(minf(half.x, half.y) * .26)
		var points: Array[Vector2] = []
		if amount % 2:
			points.append(Vector2.ZERO)
		if amount >= 2:
			points.append_array([Vector2(-1, -1), Vector2(1, 1)])
		if amount >= 4:
			points.append_array([Vector2(-1, 1), Vector2(1, -1)])
		if amount == 6:
			points.append_array([Vector2(-1, 0), Vector2(1, 0)])
		for point in points:
			on.draw_rect(Rect2((centre + point * step).floor(), Vector2(2, 2)), Color("#302c27"))


func _ready() -> void:
	layer = 29
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	_root.color = Color("#111c23b8")
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	_panel.theme = UiTheme.get_theme()
	_root.add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -PANEL_SIZE.x / 2
	_panel.offset_top = -PANEL_SIZE.y / 2
	_panel.offset_right = PANEL_SIZE.x / 2
	_panel.offset_bottom = PANEL_SIZE.y / 2
	_panel.add_theme_stylebox_override("panel", UiTheme.window_style())
	_title_label = _label(tr("DOMINO_TITLE"), 14, 8, 240, 14)
	_byline_label = _label(tr("DOMINO_BYLINE"), 15, 27, 247, 9)
	_day_label = _label("", 260, 12, 108, 9)
	_day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_opponent = _label("", 15, 43, 351, 9)
	_board = Control.new()
	_board.position = Vector2(14, 59)
	_board.size = Vector2(354, 36)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw_board)
	_panel.add_child(_board)
	_status = _label("", 15, 99, 353, 10)
	_status.add_theme_color_override("font_color", UiTheme.ACCENT)
	_subtitle = _label("", 15, 114, 353, 8)
	_hand_label = _label(tr("DOMINO_HAND"), 15, 130, 195, 8)
	for i in 7:
		var tile := TileButton.new()
		tile.position = Vector2(14 + i * 36, 144)
		tile.size = Vector2(33, 38)
		tile.pressed.connect(_pick.bind(i))
		_panel.add_child(tile)
		_buttons.append(tile)
	_left = _button("", 272, 130, 96, 17)
	_right = _button("", 272, 149, 96, 17)
	_pass = _button(tr("DOMINO_PASS"), 272, 168, 96, 17)
	_left.pressed.connect(place.bind(DominoRound.LEFT))
	_right.pressed.connect(place.bind(DominoRound.RIGHT))
	_pass.pressed.connect(pass_turn)
	_record_label = _label("", 15, 190, 237, 9)
	_leave = _button(tr("DOMINO_CLOSE"), 307, 193, 61, 20)
	_leave.pressed.connect(close)
	_replay = _button(tr("DOMINO_AGAIN"), 218, 193, 84, 20)
	_replay.pressed.connect(_begin)
	visible = false


func _label(words: String, x: int, y: int, width: int, px: int) -> Label:
	var n := Label.new()
	n.position = Vector2(x, y)
	n.size.x = width
	n.add_theme_font_size_override("font_size", px)
	n.text = words
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(n)
	return n


func _button(words: String, x: int, y: int, width: int, height: int) -> Button:
	var n := Button.new()
	n.position = Vector2(x, y)
	n.size = Vector2(width, height)
	n.text = words
	_panel.add_child(n)
	return n


func start() -> void:
	if _open or get_tree().paused:
		return
	_open = true
	visible = true
	get_tree().paused = true
	day = WorldClock.day
	_begin()


func is_open() -> bool:
	return _open


func close() -> void:
	if not _open:
		return
	_open = false
	_wait = -1.0
	visible = false
	get_tree().paused = false


func _input(event: InputEvent) -> void:
	if _open and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


func _process(delta: float) -> void:
	if not _open or _wait < 0:
		return
	_wait -= delta
	if _wait <= 0:
		_wait = -1
		advance_rival()


func _begin() -> void:
	_title_label.text = tr("DOMINO_TITLE")
	_byline_label.text = tr("DOMINO_BYLINE")
	_hand_label.text = tr("DOMINO_HAND")
	_leave.text = tr("DOMINO_CLOSE")
	_pass.text = tr("DOMINO_PASS")
	_replay.text = tr("DOMINO_AGAIN")
	game.deal(day)
	_feedback = ""
	_selected = -1
	_settled = false
	_recorded = false
	_wait = RIVAL_DELAY if game.turn == DominoRound.OPPONENT else -1
	_sync(true)


func _pick(index: int) -> void:
	if not _open or game.turn != DominoRound.YOU or game.outcome != DominoRound.Outcome.PLAYING or index < 0 or index >= game.hands[DominoRound.YOU].size():
		return
	var sides := game.sides_for(game.hands[DominoRound.YOU][index])
	if sides.is_empty():
		return
	_selected = index
	Sfx.play(&"ui_click", .08)
	_sync(false)
	(_left if _left.visible and not _left.disabled else _right).grab_focus()


func place(end: int) -> bool:
	if not _open or not game.play(DominoRound.YOU, _selected, end):
		return false
	Sfx.play(&"ui_click")
	_after_play()
	return true


func pass_turn() -> bool:
	if not _open or not game.skip(DominoRound.YOU):
		return false
	_after_play()
	return true


func _after_play() -> void:
	_selected = -1
	_wait = RIVAL_DELAY if game.turn == DominoRound.OPPONENT and game.outcome == DominoRound.Outcome.PLAYING else -1
	_sync(true)


func advance_rival() -> bool:
	if not _open or not game.rival_move():
		return false
	_wait = -1
	var tile := game.last_play
	_feedback = tr("DOMINO_THEIR_PASS") if tile.x < 0 else tr("DOMINO_THEIR_MOVE") % [tile.x, tile.y]
	if tile.x >= 0:
		Sfx.play(&"ui_click", .08)
	_sync(true)
	return true


func _settle() -> void:
	if _settled:
		return
	_settled = true
	if int(GameState.get_flag(DAILY, -1)) == day:
		return
	var record: Dictionary = GameState.get_flag(RECORD, {}).duplicate()
	record["played"] = int(record.get("played", 0)) + 1
	record["wins"] = int(record.get("wins", 0)) + int(game.outcome == DominoRound.Outcome.WIN)
	GameState.set_flag(RECORD, record)
	GameState.set_flag(DAILY, day)
	_recorded = true


func _sync(focus: bool) -> void:
	var finished := game.outcome != DominoRound.Outcome.PLAYING
	if finished:
		_settle()
	var acting := not finished and game.turn == DominoRound.YOU
	var has_move := acting and game.has_move(DominoRound.YOU)
	var hand: Array = game.hands[DominoRound.YOU]
	_day_label.text = tr("DOMINO_DAY") % day
	_opponent.text = tr("DOMINO_HIDDEN") % game.hands[DominoRound.OPPONENT].size()
	if not _feedback.is_empty():
		_opponent.text += "  ·  " + _feedback
	_board.queue_redraw()
	for i in _buttons.size():
		var tile := _buttons[i]
		tile.visible = i < hand.size()
		if tile.visible:
			tile.value = hand[i]
			tile.chosen = i == _selected
			tile.disabled = not has_move or game.sides_for(tile.value).is_empty()
			tile.tooltip_text = "%d—%d" % [tile.value.x, tile.value.y]
			tile.queue_redraw()
	var sides := PackedInt32Array()
	if has_move and _selected >= 0:
		sides = game.sides_for(hand[_selected])
	var tips := game.ends()
	_left.text = tr("DOMINO_LEFT") % tips.x
	_right.text = tr("DOMINO_OPEN") if game.board.is_empty() else tr("DOMINO_RIGHT") % tips.y
	_left.visible = DominoRound.LEFT in sides
	_right.visible = DominoRound.RIGHT in sides
	_pass.visible = acting and not has_move
	_replay.visible = finished
	var record: Dictionary = GameState.get_flag(RECORD, {})
	_record_label.text = tr("DOMINO_RECORD") % [int(record.get("wins", 0)), int(record.get("played", 0))]
	if finished:
		var result: String = [ "", "DOMINO_WIN", "DOMINO_LOSS", "DOMINO_DRAW" ][game.outcome]
		_status.text = tr(result) + "  ·  " + tr("DOMINO_RECORDED" if _recorded else "DOMINO_REPLAY")
		_subtitle.text = tr("DOMINO_PIPS") % [game.pips(DominoRound.YOU), game.pips(DominoRound.OPPONENT)]
		if focus:
			_replay.grab_focus()
	elif not acting:
		_status.text = tr("DOMINO_THEIR_TURN")
		_subtitle.text = tr("DOMINO_BLOCK_RULE")
		if focus:
			_leave.grab_focus()
	else:
		_status.text = tr("DOMINO_NO_MOVE" if not has_move else ("DOMINO_END" if not sides.is_empty() else ("DOMINO_FIRST" if game.board.is_empty() else "DOMINO_TURN")))
		_subtitle.text = tr("DOMINO_RULE" if has_move else "DOMINO_BLOCK_RULE")
		if focus:
			if _pass.visible:
				_pass.grab_focus()
			else:
				for tile in _buttons:
					if tile.visible and not tile.disabled:
						tile.grab_focus()
						break


func _draw_board() -> void:
	var region := Rect2(Vector2.ZERO, _board.size)
	_board.draw_rect(region, Color("#304e43"))
	_board.draw_rect(region.grow(-1), Color("#c4a873"), false, 1)
	var chain := game.board
	var shown: Array[Vector2i] = chain.duplicate()
	if chain.size() > 9:
		shown = chain.slice(0, 4)
		shown.append(Vector2i(-1, -1))
		shown.append_array(chain.slice(chain.size() - 4))
	var font := _panel.get_theme_default_font()
	var x := floorf((_board.size.x - shown.size() * 33.0) / 2.0)
	for tile: Vector2i in shown:
		if tile.x < 0:
			_board.draw_string(font, Vector2(x + 7, 22), "···", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#e0c88f"))
		else:
			paint_tile(_board, Rect2(x, 8, 32, 18), tile, true, Color("#ecdcbb"))
		x += 33
