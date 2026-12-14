class_name EpilogueScreen
extends CanvasLayer
## After the ending choice: a run of cards from data/story/epilogues.json -
## the ending itself, then one card per group (a character, a faction) whose
## condition holds first. Interact for the next card. Afterwards the game
## goes on in the new world state (morning, in your room).

signal finished

const PATH := "res://data/story/epilogues.json"

var _cards: Array[Dictionary] = []
var _index := 0
var _panel: ColorRect
var _title: Label
var _body: Label
var _count: Label
var _continue: Button


func _ready() -> void:
	layer = 29
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = ColorRect.new()
	_panel.color = Color("#101721")
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 322
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.theme = UiTheme.get_theme()
	center.add_child(box)

	_count = Label.new()
	_count.name = "CardCounter"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_color_override("font_color", Color("#c2a277"))
	_count.add_theme_font_size_override("font_size", 9)
	box.add_child(_count)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_color_override("font_color", Color("#f0debd"))
	_title.add_theme_font_size_override("font_size", 17)
	box.add_child(_title)

	var rule := ColorRect.new()
	rule.color = Color("#7d6a53")
	rule.custom_minimum_size = Vector2(32, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)

	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_color_override("font_color", Color("#e0e5e9"))
	_body.add_theme_font_size_override("font_size", 12)
	_body.add_theme_constant_override("line_spacing", 4)
	box.add_child(_body)

	_continue = Button.new()
	_continue.name = "EpilogueContinue"
	_continue.custom_minimum_size = Vector2(116, 22)
	_continue.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue.add_theme_font_size_override("font_size", 10)
	_continue.pressed.connect(next)
	box.add_child(_continue)
	visible = false


## Cards for the current world state: the ending, then the first matching card of every group.
static func build_cards() -> Array[Dictionary]:
	var data: Variant = DataFiles.read_json(PATH)
	var out: Array[Dictionary] = []
	if not data is Dictionary:
		return out
	for e: Dictionary in data.get("endings", []):
		if GameState.has_flag(StringName("ending.%s" % e["id"])):
			out.append({"title": e["title"], "text": e["text"]})
	var used := {}
	for c: Dictionary in data.get("cards", []):
		var group := String(c.get("group", c.get("title", "")))
		if used.has(group) or not StoryRules.evaluate(c.get("if")):
			continue
		used[group] = true
		out.append({"title": c.get("title", ""), "text": c["text"]})
	out.append({"title": "EPI_END_TITLE", "text": "EPI_END"})
	return out


func open() -> void:
	_cards = build_cards()
	_index = 0
	visible = true
	Music.override = "epilogue"
	GameState.lock_player(&"epilogue")
	_show()
	_continue.grab_focus()


func is_open() -> bool:
	return visible


func next() -> void:
	if not visible:
		return
	_index += 1
	if _index >= _cards.size():
		visible = false
		GameState.unlock_player(&"epilogue")
		Music.override = ""
		finished.emit()
		return
	_show()


func _show() -> void:
	var c := _cards[_index]
	_title.text = tr(String(c["title"]))
	_body.text = tr(String(c["text"]))
	_count.text = "%d / %d" % [_index + 1, _cards.size()]
	_continue.text = tr("EPI_RETURN" if _index == _cards.size() - 1 else "EPI_NEXT")


func _input(event: InputEvent) -> void:
	# Pointer presses are handled only by the actual button, not by the
	# gameplay attack binding underneath the overlay.
	if not visible or event is InputEventMouse:
		return
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"attack"):
		get_viewport().set_input_as_handled()
		next()
