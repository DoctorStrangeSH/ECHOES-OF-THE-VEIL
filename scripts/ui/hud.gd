class_name Hud
extends CanvasLayer
## In-game overlay: interaction prompt, dialogue box with choices, clock,
## health, toasts. Presentation only: renders DialogueService/EventHub state.

## Lines that end in a choice print this much faster: the question is the
## point, and the player is waiting to answer it.
const CHOICE_SPEEDUP := 3.0
const Field := preload("res://scripts/ui/field_ui.gd")
const NARRATOR_INK := Color("f5d399")
const TOAST_QUEUE_MAX := 4
const CONTROLS_INTRO_SECONDS := 6.0
const CONTROLS_AFTER_MOVING_SECONDS := 1.2

var _prompt_panel: PanelContainer
var _prompt_label: Label
var _dialogue_panel: PanelContainer
var _speaker_label: Label
var _text_label: Label
var _more_label: Label
var _answers: ScrollContainer
var _choices_box: VBoxContainer
var _clock_label: Label
var _hearts: HeartBar
var _combat: CombatHud
var _wallet: Label
var _objective: Label
var _guide: Label
var _keys_hint: HBoxContainer
var _actions_button: Button
var _controls: PanelContainer
var _controls_intro_t := 0.0
var _controls_reference := false
var _objective_t := 0.0
var _toast_label: Label
var _toast_queue: Array[String] = []
var _toast_busy := false
var _toast_is_location := false
var _toast_tween: Tween
var _choices: PackedStringArray = []
var _portrait_box: Control
var _portrait: LayeredCharacterSprite
var _name_plate: PanelContainer
var _italic: FontVariation
var _npc_by_name: Dictionary = {}

var dialogue_open: bool:
	get:
		return DialogueService.is_active


func _ready() -> void:
	layer = 10
	# Runs while paused only to hide itself: a menu on top should not have the
	# objective, clock and hints showing through it.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	DialogueService.line_shown.connect(_on_line_shown)
	DialogueService.dialogue_ended.connect(_on_dialogue_ended)
	EventHub.interaction_focus_changed.connect(_on_focus_changed)
	EventHub.toast_requested.connect(show_toast)
	EventHub.location_name_requested.connect(show_location_name)
	EventHub.player_health_changed.connect(_on_health_changed)
	SaveService.saved.connect(func(_slot: int) -> void: show_toast(tr("TOAST_SAVED")))
	SceneFlow.new_game_started.connect(func() -> void:
		_controls_intro_t = CONTROLS_INTRO_SECONDS
	)
	SceneFlow.transition_started.connect(func() -> void:
		_controls_intro_t = 0.0
		_controls_reference = false
		_keys_hint.hide()
		_on_focus_changed("")
		_clear_location_name()
	)


## The pinned case's current objective, plus its deadline if it has one.
func _objective_line() -> String:
	var id := Journal.pinned
	if id == &"" or Journal.case_status(id) != Journal.STATUS_ACTIVE:
		return ""
	var line := Journal.current_objective_text(id)
	var left := Journal.days_left(id)
	if left >= 0:
		line += "  " + tr("JOURNAL_DAYS_LEFT") % left
	return line


## Where/when for the pinned case ("detailed" guidance only).
func _guide_line() -> String:
	if Journal.pinned == &"" or not GameSettings.shows_guide():
		return ""
	return QuestGuide.describe(QuestGuide.target(Journal.pinned))


## A short first-start hint; the full reference appears only on request.
func _update_controls_card(delta: float) -> void:
	if _dialogue_panel.visible or SceneFlow.is_transitioning:
		_controls.hide()
		return
	if _controls_intro_t > 0.0:
		var move := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if not move.is_zero_approx() and not GameState.is_player_locked():
			_controls_intro_t = minf(_controls_intro_t, CONTROLS_AFTER_MOVING_SECONDS)
		_controls_intro_t = maxf(0.0, _controls_intro_t - delta)
	_controls.visible = _controls_reference or _controls_intro_t > 0.0
	if _controls.visible:
		var label := _controls.get_node("Text") as Label
		var line := tr("HUD_CONTROLS") + "\n" + tr("HUD_CONTROLS_CLOSE") if _controls_reference else tr("HUD_CONTROLS_INTRO")
		if label.text != line:
			label.text = line
			_controls.reset_size()


func _process(delta: float) -> void:
	visible = GameState.is_playing and not get_tree().paused
	if not visible:
		_controls_reference = false
		_keys_hint.hide()
		return
	var clock := tr("HUD_CLOCK") % [WorldClock.day, WorldClock.time_text(), tr("PERIOD_" + WorldClock.get_period().to_upper())]
	if WorldClock.weather == "rain":
		clock += "  " + tr("WEATHER_RAIN")
	_clock_label.text = clock
	var wallet := "£%d" % Inventory.money
	if Inventory.resonance > 0 or _hearts.visible:
		wallet += "  ·  " + tr("HUD_RESONANCE") % Inventory.resonance
	_wallet.text = wallet
	_objective_t -= delta
	if _objective_t <= 0.0:
		_objective_t = 0.4
		_objective.text = _objective_line()
		_guide.text = _guide_line()
		_label_bar()
	_objective.visible = GameSettings.shows_objective() and not _dialogue_panel.visible and _objective.text != ""
	_guide.visible = _objective.visible and GameSettings.shows_guide() and _guide.text != ""
	_actions_button.visible = not _dialogue_panel.visible and not SceneFlow.is_transitioning
	if not _actions_button.visible:
		_keys_hint.hide()
	_update_controls_card(delta)
	if _dialogue_panel.visible and _text_label.visible_ratio < 1.0:
		var cps := GameSettings.chars_per_second()
		if not _choices.is_empty():
			cps *= CHOICE_SPEEDUP
		var total := maxf(1.0, float(_text_label.get_total_character_count()))
		_text_label.visible_ratio = 1.0 if cps <= 0.0 else minf(1.0, _text_label.visible_ratio + delta * cps / total)
		if _text_label.visible_ratio >= 1.0:
			_reveal_choices()


func _toggle_control_reference() -> void:
	_controls_intro_t = 0.0
	_controls_reference = not _controls_reference
	_update_controls_card(0.0)


func _input(event: InputEvent) -> void:
	if GameState.is_playing and not get_tree().paused and not SceneFlow.is_transitioning and not DialogueService.is_active:
		if event.is_action_pressed(&"controls_help"):
			_toggle_control_reference()
			get_viewport().set_input_as_handled()
			return
	if not DialogueService.is_active or not _dialogue_panel.visible:
		return
	# A left click anywhere but on a choice moves the conversation on, like E.
	var click: bool = event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if click and _answers.visible and _answers.get_global_rect().has_point(event.position):
		return  # Includes the scroll rail.
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept") or click:
		get_viewport().set_input_as_handled()
		if _text_label.visible_ratio < 1.0:
			_text_label.visible_ratio = 1.0  # first press completes the line
			_reveal_choices()
		elif _choices.is_empty():
			DialogueService.advance()
		elif not click:
			var focused := get_viewport().gui_get_focus_owner()
			var idx := _choices_box.get_children().find(focused)
			DialogueService.choose(maxi(idx, 0))
	elif event is InputEventKey and event.pressed and not event.echo and _choices_box.visible:
		var n := int((event as InputEventKey).physical_keycode) - int(KEY_1)
		if n >= 0 and n < _choices.size():
			get_viewport().set_input_as_handled()
			DialogueService.choose(n)


func show_toast(text: String) -> void:
	if text.is_empty():
		return
	if _toast_queue.size() < TOAST_QUEUE_MAX:
		_toast_queue.append(text)
	if not _toast_busy:
		_next_toast()


func show_location_name(text: String) -> void:
	if text.is_empty():
		_clear_location_name()
		return
	if _toast_busy and not _toast_is_location:
		_toast_queue.push_front(_toast_label.text)
	_start_toast(text, true)


func _clear_location_name() -> void:
	if not _toast_is_location:
		return
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_label.modulate.a = 0.0
	_next_toast()


func _next_toast() -> void:
	if _toast_queue.is_empty():
		_toast_busy = false
		_toast_is_location = false
		return
	_start_toast(_toast_queue.pop_front(), false)


func _start_toast(text: String, is_location: bool) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_busy = true
	_toast_is_location = is_location
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	# Below the controls card while it is up, so the two never overlap.
	_toast_label.position.y = (_controls.position.y + _controls.size.y + 4.0) if _controls.visible else 22.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.4)
	_toast_tween.finished.connect(_next_toast)


func _on_line_shown(speaker: String, text: String, choices: PackedStringArray) -> void:
	_prompt_panel.visible = false
	_dialogue_panel.visible = true
	_speaker_label.text = speaker
	# The narrator has no name plate and speaks in warm italics; people have a
	# name plate, a portrait and plain white text. One glance tells them apart.
	var narrator := speaker.is_empty()
	_name_plate.visible = not narrator
	_text_label.add_theme_color_override("font_color", NARRATOR_INK if narrator else Field.IVORY)
	if narrator:
		_text_label.add_theme_font_override("font", _italic)
	else:
		_text_label.remove_theme_font_override("font")
	_show_portrait(String(DialogueService._node.get("speaker", "")))
	_text_label.text = text
	_text_label.visible = not text.is_empty()
	_text_label.visible_ratio = 0.0 if not text.is_empty() else 1.0
	_choices = choices
	for c in _choices_box.get_children():
		_choices_box.remove_child(c)
		c.queue_free()
	_answers.visible = false
	_choices_box.visible = false
	_more_label.visible = false
	for i in choices.size():
		var b := Button.new()
		Field.button(b)
		b.text = "%d. %s" % [i + 1, choices[i]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(DialogueService.choose.bind(i))
		_choices_box.add_child(b)
	if text.is_empty():
		_reveal_choices()


func _show_portrait(speaker_key: String) -> void:
	if _npc_by_name.is_empty():
		for id: StringName in NpcRegistry.defs():
			_npc_by_name[String(NpcRegistry.get_def(id).get("name", ""))] = id
	var appearance: CharacterAppearance = null
	if speaker_key == "player":
		appearance = GameState.player_appearance
	elif _npc_by_name.has(speaker_key):
		appearance = NpcRegistry.appearance_of(NpcRegistry.get_def(_npc_by_name[speaker_key]))
	_portrait_box.visible = appearance != null
	if appearance != null:
		_portrait.appearance = appearance
		_portrait.play(&"idle", LayeredCharacterSprite.Dir.DOWN, true)


func _reveal_choices() -> void:
	if _choices.is_empty():
		_more_label.visible = true
		return
	if not _choices_box.visible:
		_answers.visible = true
		_answers.scroll_vertical = 0
		_choices_box.visible = true
		_fit_answers()
		var first := _choices_box.get_child(0) as Button
		if first != null:
			first.grab_focus.call_deferred()


func _fit_answers() -> void:
	# Leave room for the speaker and the question on a 480×270 canvas.
	if _answers.visible:
		var limit := maxf(32.0, 174.0 - _text_label.get_combined_minimum_size().y)
		_answers.custom_minimum_size.y = minf(limit, _choices_box.get_combined_minimum_size().y)


func _on_dialogue_ended(_id: StringName) -> void:
	_dialogue_panel.visible = false
	for c in _choices_box.get_children():
		_choices_box.remove_child(c)
		c.queue_free()
	_choices = PackedStringArray()


func _on_focus_changed(prompt: String) -> void:
	_prompt_panel.visible = not prompt.is_empty() and not DialogueService.is_active
	_prompt_label.text = "[%s] %s" % [UiTheme.action_hint(&"interact"), prompt]


const BAR := [["journal", &"journal"], ["inventory", &"inventory"], ["character", &"character"], ["map", &"map"], ["wait", &"wait"], ["game", &"pause"], ["controls", &"controls_help"]]


func _label_bar() -> void:
	_actions_button.tooltip_text = tr("HUD_BAR_ACTIONS")
	for i in BAR.size():
		var b := _keys_hint.get_child(i) as Button
		var title := tr("HUD_BAR_" + String(BAR[i][0]).to_upper())
		if BAR[i][0] == "controls":
			b.text = "?"
			b.tooltip_text = title
		else:
			b.text = "%s %s" % [UiTheme.action_hint(BAR[i][1]), title]


func _on_bar(what: String) -> void:
	if DialogueService.is_active:
		return
	_keys_hint.hide()
	if what == "controls":
		_toggle_control_reference()
		return
	if what == "wait":
		var e := InputEventAction.new()
		e.action = &"wait"
		e.pressed = true
		Input.parse_input_event(e)
		return
	if GameMenu.instance != null:
		GameMenu.instance.open(what)


func _on_health_changed(health: int, max_health: int) -> void:
	_hearts.set_health(health, max_health)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.add_theme_stylebox_override("panel", Field.strip(Field.NIGHT, Field.BRASS, 8, 3))
	_prompt_label = Label.new()
	_prompt_label.add_theme_color_override("font_color", Field.IVORY)
	_prompt_panel.add_child(_prompt_label)
	root.add_child(_prompt_panel)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 28)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.visible = false

	_dialogue_panel = PanelContainer.new()
	var dialogue_frame := Field.strip(Field.NIGHT, Field.BRASS, 9, 6)
	dialogue_frame.border_width_top = 1
	_dialogue_panel.add_theme_stylebox_override("panel", dialogue_frame)
	_dialogue_panel.anchor_left = 0.0
	_dialogue_panel.anchor_right = 1.0
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.offset_left = 16
	_dialogue_panel.offset_right = -16
	_dialogue_panel.offset_top = -72
	_dialogue_panel.offset_bottom = -8
	_dialogue_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_portrait_box = PanelContainer.new()
	_portrait_box.add_theme_stylebox_override("panel", Field.strip(Color("204044"), Field.SEA, 2, 2))
	_portrait_box.custom_minimum_size = Vector2(44, 44)
	_portrait_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait_box.clip_contents = true
	var holder := Control.new()
	_portrait_box.add_child(holder)
	_portrait = LayeredCharacterSprite.new()
	_portrait.scale = Vector2(2.5, 2.5)
	_portrait.position = Vector2(20, 50)  # head and shoulders in the frame
	_portrait.set_process(false)
	holder.add_child(_portrait)
	row.add_child(_portrait_box)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	_name_plate = PanelContainer.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Field.BRASS
	plate.set_corner_radius_all(2)
	plate.content_margin_left = 6
	plate.content_margin_right = 6
	plate.content_margin_top = 0
	plate.content_margin_bottom = 1
	_name_plate.add_theme_stylebox_override("panel", plate)
	_name_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_speaker_label = Label.new()
	_speaker_label.add_theme_color_override("font_color", Field.NIGHT)
	_name_plate.add_child(_speaker_label)
	_italic = FontVariation.new()
	_italic.base_font = ThemeDB.fallback_font
	_italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	_text_label = Label.new()
	_text_label.add_theme_constant_override("line_spacing", 2)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 24)
	_answers = ScrollContainer.new()
	_answers.follow_focus = true
	_answers.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_answers.visible = false
	_choices_box = VBoxContainer.new()
	_choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers.add_child(_choices_box)
	_choices_box.minimum_size_changed.connect(_fit_answers)
	_text_label.minimum_size_changed.connect(_fit_answers)
	_choices_box.add_theme_constant_override("separation", 2)
	_more_label = Label.new()
	_more_label.text = UiTheme.action_hint(&"interact") + "   ▸"
	_more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more_label.add_theme_color_override("font_color", Field.SEA)
	box.add_child(_name_plate)
	box.add_child(_text_label)
	box.add_child(_answers)
	box.add_child(_more_label)
	row.add_child(box)
	_dialogue_panel.add_child(row)
	root.add_child(_dialogue_panel)
	_dialogue_panel.visible = false

	var ledger := PanelContainer.new()
	ledger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ledger.add_theme_stylebox_override("panel", Field.strip(Field.NIGHT, Field.BRASS, 6, 2))
	root.add_child(ledger)
	ledger.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 5)
	ledger.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	ledger.add_child(stack)
	_clock_label = Label.new()
	_wallet = Label.new()
	for line: Label in [_clock_label, _wallet]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_theme_font_size_override("font_size", 8)
		line.add_theme_color_override("font_color", Field.IVORY if line == _clock_label else Field.SEA)
		stack.add_child(line)

	_hearts = HeartBar.new()
	_hearts.position = Vector2(8, 8)
	root.add_child(_hearts)

	_combat = CombatHud.new()
	root.add_child(_combat)
	_combat.visible = false

	_objective = Label.new()
	UiTheme.hud_label(_objective, Field.BRASS)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var quest_box := VBoxContainer.new()
	quest_box.add_theme_constant_override("separation", 0)
	quest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(quest_box)
	quest_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quest_box.offset_left = -196
	quest_box.offset_right = -6
	quest_box.offset_top = 36
	quest_box.offset_bottom = 110
	_objective.add_theme_constant_override("line_spacing", -2)
	quest_box.add_child(_objective)

	_guide = Label.new()
	UiTheme.hud_label(_guide)
	_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_guide.add_theme_constant_override("line_spacing", -2)
	quest_box.add_child(_guide)

	# Mouse access stays available, but shortcuts no longer cover the street.
	_keys_hint = HBoxContainer.new()
	_keys_hint.add_theme_constant_override("separation", 1)
	for spec: Array in BAR:
		var b := Button.new()
		Field.button(b, true)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(_on_bar.bind(spec[0]))
		_keys_hint.add_child(b)
	root.add_child(_keys_hint)
	_keys_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 3)
	_keys_hint.offset_left -= 22.0
	_keys_hint.offset_right -= 22.0
	_keys_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_keys_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys_hint.hide()
	_actions_button = Button.new()
	_actions_button.text = "⋯"
	_actions_button.focus_mode = Control.FOCUS_NONE
	_actions_button.custom_minimum_size = Vector2(18, 14)
	_actions_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Field.button(_actions_button, true)
	_actions_button.pressed.connect(func() -> void: _keys_hint.visible = not _keys_hint.visible)
	root.add_child(_actions_button)
	_actions_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 3)
	_actions_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_actions_button.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_controls = PanelContainer.new()
	_controls.add_theme_stylebox_override("panel", Field.strip(Field.NIGHT, Field.SEA, 6, 4))
	var cl := Label.new()
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_theme_color_override("font_color", Field.IVORY)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.custom_minimum_size.x = 215
	cl.name = "Text"
	cl.add_theme_font_size_override("font_size", 8)
	_controls.add_child(cl)
	root.add_child(_controls)
	_controls.position = Vector2(6, 20)
	_controls.visible = false

	var marker := QuestMarker.new()
	root.add_child(marker)

	_toast_label = Label.new()
	_toast_label.position = Vector2(10, 22)
	UiTheme.hud_label(_toast_label, UiTheme.HUD_INK, 9)
	_toast_label.modulate.a = 0.0
	root.add_child(_toast_label)
