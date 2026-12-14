class_name InventoryScreen
extends CanvasLayer
## Inventory (I): items by category with details, equip/use, and the
## Attunements tab where Resonance is spent. Pauses the game while open.

const Desk := preload("res://scripts/ui/field_ui.gd")

const FILTERS: PackedStringArray = ["", "weapon", "trinket", "consumable", "material", "farm", "key"]

const GRID_COLUMNS := 6
const RARITY_COLORS := {"common": Desk.MUTED, "uncommon": Desk.SEA, "rare": Color("a3c9ff"), "epic": Color("dbb9fb"), "legendary": Desk.BRASS}
var _dim: ColorRect
var _panel: PanelContainer
var _hero: LayeredCharacterSprite
var _hero_name: Label
var _hero_gear: Label
var _equip := {}
var _title: Label
var _summary: Label
var _bag_heading: Label
var _tabs: HBoxContainer
var _filters: HBoxContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _item_scroll: ScrollContainer
var _detail_scroll: ScrollContainer
var _detail_actions: VBoxContainer
var _slots := {}
var _attunements := {}
var _tab := "items"
var _filter := ""
var _selected: StringName = &""


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_dim.visible = false
	Inventory.changed.connect(_on_inventory_changed)


func is_open() -> bool:
	return _dim.visible


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed(&"inventory") or event.is_action_pressed(&"pause")):
		get_viewport().set_input_as_handled()
		close()
	elif not is_open() and event.is_action_pressed(&"inventory") and _can_open():
		get_viewport().set_input_as_handled()
		open()


func _can_open() -> bool:
	return GameState.is_playing and not SceneFlow.is_transitioning and not DialogueService.is_active \
		and not get_tree().paused


func open() -> void:
	get_tree().paused = true
	_dim.visible = true
	Sfx.play(&"ui_open")
	_hero.appearance = GameState.player_appearance
	_hero.play(&"idle", LayeredCharacterSprite.Dir.DOWN, true)
	_refresh()
	(_tabs.get_child(0 if _tab == "items" else 1) as Button).grab_focus()


func close() -> void:
	_dim.visible = false
	get_tree().paused = false


func _on_inventory_changed() -> void:
	if is_open():
		var owner := get_viewport().gui_get_focus_owner()
		var old_id := _selected
		var restore := owner != null and (_list.is_ancestor_of(owner) or _detail_actions.is_ancestor_of(owner))
		_refresh()
		if restore:
			var buttons := _slots if _tab == "items" else _attunements
			if buttons.has(old_id) or buttons.has(_selected):
				(buttons.get(old_id, buttons.get(_selected)) as Button).grab_focus()
			else:
				(_tabs.get_child(0 if _tab == "items" else 1) as Button).grab_focus()


func _set_tab(tab: String) -> void:
	_tab = tab
	_selected = &""
	Sfx.play(&"ui_click")
	_item_scroll.scroll_vertical = 0
	_refresh()
	(_tabs.get_child(0 if tab == "items" else 1) as Button).grab_focus()


func _set_filter(f: String) -> void:
	_filter = f
	_selected = &""
	_item_scroll.scroll_vertical = 0
	_refresh()
	(_filters.get_child(FILTERS.find(f)) as Button).grab_focus()


func _select(id: StringName) -> void:
	if _selected == id:
		if _tab == "items" and _slots.has(id):
			(_slots[id] as Button).set_pressed_no_signal(true)
		elif _attunements.has(id):
			(_attunements[id] as Button).set_pressed_no_signal(true)
		return
	_selected = id
	Sfx.play(&"ui_click")
	for buttons in [_slots, _attunements]:
		for key in buttons:
			(buttons[key] as Button).set_pressed_no_signal(key == id)
	_render_detail()


func _refresh() -> void:
	_title.text = tr("INV_TITLE")
	_summary.text = tr("INV_WALLET") % [Inventory.money, Inventory.resonance]
	_hero_name.text = GameState.player_name
	_hero_gear.text = tr("INV_HERO_LEVEL") % Progression.level
	for i in _tabs.get_child_count():
		var b := _tabs.get_child(i) as Button
		b.button_pressed = (i == 0 and _tab == "items") or (i == 1 and _tab == "attunements")
	_tabs.get_child(0).set("text", tr("INV_TAB_ITEMS"))
	_tabs.get_child(1).set("text", tr("INV_TAB_ATTUNEMENTS"))
	_filters.visible = _tab == "items"
	_bag_heading.text = tr("INV_TAB_ITEMS" if _tab == "items" else "INV_TAB_ATTUNEMENTS")
	for i in FILTERS.size():
		var fb := _filters.get_child(i) as Button
		fb.text = tr("INV_FILTER_" + (FILTERS[i].to_upper() if not FILTERS[i].is_empty() else "ALL"))
		fb.button_pressed = FILTERS[i] == _filter
	_slots.clear()
	_attunements.clear()
	_clear(_list)
	if _tab == "items":
		_fill_items()
	else:
		_fill_attunements()
	_render_detail()


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _render_detail() -> void:
	_clear(_detail)
	_clear(_detail_actions)
	_detail_scroll.scroll_vertical = 0
	if _tab == "items" and _selected != &"":
		_show_item(_selected)
	elif _tab == "attunements" and _selected != &"":
		_show_attunement()


func _fill_items() -> void:
	_refresh_equip_slots()
	var ids := Inventory.list(_filter)
	if ids.is_empty():
		_selected = &""
		_list.add_child(_label(tr("INV_EMPTY"), Desk.MUTED))
	elif _selected == &"" or not ids.has(_selected):
		_selected = ids[0]
	# A bag of squares: click to look, double-click to use or wear, drag to
	# rearrange or onto the hero to wear.
	var grid := GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	_list.add_child(grid)
	for id in ids:
		var slot := InvSlot.new().setup(id)
		slot.button_pressed = id == _selected
		if Inventory.equipped.values().has(id):
			slot.mark_equipped(true)
		slot.picked.connect(_select)
		slot.activated.connect(_activate)
		grid.add_child(slot)
		_slots[id] = slot
	# Empty squares to the end of the row and one more row: room to drop.
	var pad := (GRID_COLUMNS - ids.size() % GRID_COLUMNS) % GRID_COLUMNS + GRID_COLUMNS
	for i in pad:
		var empty := InvSlot.new().setup(&"")
		grid.add_child(empty)


func _refresh_equip_slots() -> void:
	for slot_name: String in _equip:
		var sl: InvSlot = _equip[slot_name]
		sl.item = Inventory.equipped.get(slot_name, &"")
		sl.refresh()


## Double-click: wear it, take it off, or use it.
func _activate(id: StringName) -> void:
	var cat := String(Inventory.def(id).get("category", ""))
	if cat in ["weapon", "trinket"]:
		_on_equip(id, Inventory.equipped.get(cat) == id)
	elif cat == "consumable":
		Inventory.use(id)


func _show_item(id: StringName) -> void:
	var d := Inventory.def(id)
	_detail.add_child(_label(tr(d.get("name", "")), Desk.BRASS, 11))
	_detail.add_child(_label(tr("INV_CATEGORY_" + String(d.get("category", "")).to_upper()), Desk.MUTED, 8))
	_detail.add_child(_label(tr(d.get("desc", "")), Desk.IVORY))
	if d.has("weapon"):
		var w: Dictionary = d["weapon"]
		var combo := PackedStringArray()
		for v: Variant in w.get("combo", []):
			combo.append(str(int(v)))
		_detail.add_child(_label(tr("INV_WEAPON_STATS") % ["-".join(combo), int(w.get("reach", 12)), float(w.get("cooldown", 0.35))], Desk.MUTED, 8))
		_detail.add_child(_label(tr("WEAPON_STYLE_" + String(w.get("style", "fists")).to_upper()), Desk.MUTED, 8))
	if d.has("rarity"):
		_detail.add_child(_label(tr("RARITY_" + String(d["rarity"]).to_upper()), RARITY_COLORS.get(String(d["rarity"]), Desk.IVORY), 8))
	var cat: String = d.get("category", "")
	if cat in ["weapon", "trinket"]:
		var b := Button.new()
		var is_on: bool = Inventory.equipped.get(cat) == id
		b.text = tr("INV_EQUIPPED") if is_on and id == Inventory.DEFAULT_WEAPON else tr("INV_UNEQUIP") if is_on else tr("INV_EQUIP")
		b.disabled = is_on and id == Inventory.DEFAULT_WEAPON
		b.pressed.connect(_on_equip.bind(id, is_on))
		Desk.desk_button(b)
		_detail_actions.add_child(b)
	elif cat == "consumable" and (d.get("use", {}) as Dictionary).has("heal"):
		var b := Button.new()
		b.text = tr("INV_USE")
		b.pressed.connect(func() -> void: Inventory.use(id))
		Desk.desk_button(b)
		_detail_actions.add_child(b)



func _on_equip(id: StringName, is_on: bool) -> void:
	if is_on:
		Inventory.unequip(Inventory.def(id).get("category", "trinket"))
	else:
		Inventory.equip(id)


func _fill_attunements() -> void:
	if not Inventory.attunement_defs.has(_selected):
		_selected = Inventory.attunement_defs.keys()[0] if not Inventory.attunement_defs.is_empty() else &""
	for id: StringName in Inventory.attunement_defs:
		var d: Dictionary = Inventory.attunement_defs[id]
		var b := Button.new()
		var owned := Inventory.has_attunement(id)
		b.text = ("✓  " if owned else "") + tr(d.get("name", ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_pressed = id == _selected
		b.pressed.connect(_select.bind(id))
		Desk.desk_button(b)
		_list.add_child(b)
		_attunements[id] = b


func _show_attunement() -> void:
	var d: Dictionary = Inventory.attunement_defs[_selected]
	_detail.add_child(_label(tr(d.get("name", "")), Desk.BRASS, 11))
	_detail.add_child(_label(tr(d.get("desc", "")), Desk.IVORY))
	_detail.add_child(_label(tr("INV_COST") % int(d.get("cost", 0)), Desk.MUTED, 8))
	var req := StringName(d.get("requires", ""))
	if req != &"" and not Inventory.has_attunement(req):
		_detail.add_child(_label(tr("INV_REQUIRES") % tr(Inventory.attunement_defs[req].get("name", "")), Desk.MUTED, 8))
	if Inventory.has_attunement(_selected):
		_detail.add_child(_label(tr("INV_ATTUNED"), Desk.SEA))
	else:
		var b := Button.new()
		b.text = tr("INV_ATTUNE")
		b.disabled = not Inventory.can_attune(_selected)
		b.pressed.connect(func() -> void: Inventory.attune(_selected))
		Desk.desk_button(b)
		_detail_actions.add_child(b)


func _label(text: String, color: Color, size: int = 9) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	l.custom_minimum_size = Vector2(10, 0)
	return l


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.theme = UiTheme.get_theme()
	add_child(_dim)
	_panel = PanelContainer.new()
	_dim.add_child(_panel)
	GameMenu.place_window(_panel)
	_panel.add_theme_stylebox_override("panel", Desk.desk_style(Desk.DESK, Desk.EDGE, 9, 8))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	_panel.add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	_title.add_theme_color_override("font_color", Desk.BRASS)
	head.add_child(_title)
	_tabs = HBoxContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.alignment = BoxContainer.ALIGNMENT_END
	head.add_child(_tabs)
	for tab in ["items", "attunements"]:
		var b := Button.new()
		b.toggle_mode = true
		b.pressed.connect(_set_tab.bind(tab))
		Desk.desk_button(b, true)
		_tabs.add_child(b)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 8)
	_summary.add_theme_color_override("font_color", Desk.MUTED)
	root.add_child(_summary)
	_filters = HBoxContainer.new()
	_filters.add_theme_constant_override("separation", 2)
	root.add_child(_filters)
	for f in FILTERS:
		var b := Button.new()
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(_set_filter.bind(f))
		Desk.desk_button(b, true)
		_filters.add_child(b)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 8)
	root.add_child(cols)
	# The hero, as you look now: what you wear and carry shows on them.
	var doll_box := Desk.section(cols, "INV_LOADOUT")
	var doll := doll_box.get_parent() as Control
	doll.size_flags_horizontal = Control.SIZE_FILL
	doll.custom_minimum_size.x = 104
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(84, 67)
	doll_box.add_child(stage)
	_hero = LayeredCharacterSprite.new()
	_hero.scale = Vector2(2, 2)
	_hero.position = Vector2(42, 66)
	stage.add_child(_hero)
	_hero_name = Label.new()
	_hero_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hero_name.add_theme_color_override("font_color", Desk.IVORY)
	doll_box.add_child(_hero_name)
	_hero_gear = Label.new()
	_hero_gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_gear.add_theme_font_size_override("font_size", 7)
	_hero_gear.add_theme_color_override("font_color", Desk.MUTED)
	_hero_gear.custom_minimum_size = Vector2(68, 0)
	doll_box.add_child(_hero_gear)
	var worn := HBoxContainer.new()
	worn.alignment = BoxContainer.ALIGNMENT_CENTER
	worn.add_theme_constant_override("separation", 4)
	doll_box.add_child(worn)
	for slot_name: String in ["weapon", "trinket"]:
		var sl := InvSlot.new().setup(Inventory.equipped.get(slot_name, &""), slot_name)
		sl.picked.connect(func(id: StringName) -> void:
			if id != &"":
				if _tab != "items" or not _slots.has(id):
					_tab = "items"
					_filter = ""
					_selected = id
					_refresh()
				else:
					_select(id))
		sl.activated.connect(_activate)
		var equipped_box := VBoxContainer.new()
		worn.add_child(equipped_box)
		equipped_box.add_child(sl)
		var caption := _label("INV_LABEL_" + slot_name.to_upper(), Desk.MUTED, 7)
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		equipped_box.add_child(caption)
		_equip[slot_name] = sl
	var bag := Desk.section(cols, "")
	_bag_heading = bag.get_child(0) as Label
	(bag.get_parent() as Control).size_flags_horizontal = Control.SIZE_FILL
	(bag.get_parent() as Control).custom_minimum_size.x = 180
	_item_scroll = ScrollContainer.new()
	_item_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_item_scroll.follow_focus = true
	bag.add_child(_item_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_scroll.add_child(_list)
	var inspector := Desk.section(cols, "INV_DETAILS")
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.follow_focus = true
	inspector.add_child(_detail_scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 4)
	_detail_scroll.add_child(_detail)
	_detail_actions = VBoxContainer.new()
	_detail_actions.add_theme_constant_override("separation", 2)
	inspector.add_child(_detail_actions)
