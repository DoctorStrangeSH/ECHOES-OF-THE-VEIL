class_name CharacterScreen
extends CanvasLayer
## Character sheet (C). Separate attributes and talents, with XP always visible.

const Desk := preload("res://scripts/ui/field_ui.gd")

var _box: VBoxContainer
var _panel: PanelContainer
var _actions := {}


func _ready() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.theme = UiTheme.get_theme()
	add_child(dim)
	_panel = PanelContainer.new()
	dim.add_child(_panel)
	GameMenu.place_window(_panel)
	_panel.add_theme_stylebox_override("panel", Desk.desk_style(Desk.DESK, Desk.EDGE, 9, 8))
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 5)
	_panel.add_child(_box)
	visible = false
	Progression.changed.connect(func() -> void:
		if visible:
			_build())


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_tree().paused = true
	_build()


func close() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"pause") or event.is_action_pressed(&"character")):
		get_viewport().set_input_as_handled()
		close()
	elif not visible and event.is_action_pressed(&"character") and GameState.is_playing \
			and not SceneFlow.is_transitioning and not get_tree().paused and not DialogueService.is_active:
		get_viewport().set_input_as_handled()
		open()


func _label(text: String, color: Color, size := 9) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _column(parent: Container, title: String) -> VBoxContainer:
	var section := Desk.section(parent, title)
	(section.get_parent() as Control).custom_minimum_size.x = 195
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	section.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 4)
	scroll.add_child(content)
	return content


func _build() -> void:
	var focus_key: Variant = _actions.find_key(get_viewport().gui_get_focus_owner())
	_actions.clear()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var header := HBoxContainer.new()
	_box.add_child(header)
	var identity := _label(tr("PROG_TITLE") % [GameState.player_name, Progression.level], Desk.BRASS, 13)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.autowrap_mode = TextServer.AUTOWRAP_OFF
	identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(identity)
	var threshold := Progression.xp_to_next(Progression.level)
	var xp := _label(tr("PROG_XP") % [Progression.xp, threshold], Desk.MUTED)
	xp.autowrap_mode = TextServer.AUTOWRAP_OFF
	header.add_child(xp)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 5
	bar.show_percentage = false
	bar.max_value = threshold
	bar.value = Progression.xp
	bar.add_theme_stylebox_override("background", Desk.desk_style(Desk.WELL, Desk.EDGE, 0, 0))
	bar.add_theme_stylebox_override("fill", Desk.desk_style(Desk.SEA, Desk.SEA, 0, 0))
	_box.add_child(bar)
	var pair := HBoxContainer.new()
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pair.add_theme_constant_override("separation", 7)
	_box.add_child(pair)
	var stats := _column(pair, tr("PROG_STATS") % Progression.points)
	var talents := _column(pair, tr("TALENT_HEADER") % Progression.talent_points)
	for s in Progression.STATS:
		var row := HBoxContainer.new()
		stats.add_child(row)
		var heading := _label(tr("STAT_" + s.to_upper()), Desk.IVORY)
		heading.autowrap_mode = TextServer.AUTOWRAP_OFF
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(heading)
		var value := _label(str(Progression.get_stat(s)), Desk.SEA, 10)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(value)
		var plus := Button.new()
		plus.text = "+"
		plus.custom_minimum_size.x = 18
		plus.disabled = Progression.points <= 0 or Progression.get_stat(s) >= Progression.MAX_STAT
		plus.tooltip_text = tr("STAT_" + s.to_upper() + "_DESC")
		plus.pressed.connect(func() -> void: Progression.raise(s))
		Desk.desk_button(plus, true)
		row.add_child(plus)
		_actions[s] = plus
		stats.add_child(_label(plus.tooltip_text, Desk.MUTED, 8))
	_build_companions(stats)
	if Inventory.meal_active():
		stats.add_child(_label(tr("MEAL_LINE") % [tr(String(Inventory.meal.get("desc", ""))), WorldClock.clock_text(int(Inventory.meal["until"]) % (24 * 60))], Desk.SEA, 8))

	for path: String in Progression.talent_paths():
		var pdef: Dictionary = Progression.talent_paths()[path]
		var card := Desk.section(talents, tr(String(pdef["name"])))
		var have := 0
		var steps: Array = pdef.get("steps", [])
		for st: Dictionary in steps:
			have += int(Progression.has_talent(path + "/" + String(st["id"])))
		card.add_child(_label("●".repeat(have) + "○".repeat(steps.size() - have), Desk.SEA))
		var next := Progression.next_step(path)
		if next.is_empty():
			card.add_child(_label(tr("PROG_TALENT_COMPLETE"), Desk.MUTED, 8))
			continue
		var key := "TALENT_" + next.get_slice("/", 1).to_upper()
		card.add_child(_label(tr(key), Desk.IVORY))
		var effect := tr(key + "_DESC")
		card.add_child(_label(effect, Desk.MUTED, 8))
		var learn := Button.new()
		learn.text = tr("PROG_LEARN_ACTION")
		learn.disabled = Progression.talent_points <= 0
		learn.tooltip_text = effect
		learn.pressed.connect(func() -> void: Progression.learn(next))
		Desk.desk_button(learn, true)
		card.add_child(learn)
		_actions[path] = learn
	var previous := _actions.get(focus_key) as Button
	if previous != null and not previous.disabled:
		previous.grab_focus()
	else:
		for b: Button in _actions.values():
			if not b.disabled:
				b.grab_focus()
				break


## R8: the bond with each companion met so far, three pips, and "together".
func _build_companions(parent: VBoxContainer) -> void:
	var rows: Array[String] = []
	for id: String in Party.defs:
		var sid := StringName(id)
		if Party.bond_points(sid) <= 0 and not Party.is_companion(sid):
			continue
		var t := Party.bond_tier(sid)
		var pips := "●".repeat(t) + "○".repeat(Party.TIERS.size() - t)
		var line := tr("COMP_ROW") % [tr(String(Party.def_of(sid).get("name", ""))), pips]
		if GameState.has_flag(StringName("romance." + id)):
			line += tr("COMP_ROMANCE")
		rows.append(line)
	if rows.is_empty():
		return
	var box := Desk.section(parent, tr("COMP_HEADER"))
	for r in rows:
		box.add_child(_label(r, Desk.IVORY, 8))
