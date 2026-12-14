extends Node
## Tests the real pause menu, slot input, and stat/talent spending with a fresh save.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("KIT OK: " if ok else "KIT FAIL: ") + label)
	failed += int(not ok)


func settle() -> void:
	for i in 6:
		await get_tree().process_frame


func action(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	get_viewport().push_input(event, true)


func click(target: Control, twice := false) -> void:
	for i in 1 + int(twice):
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = target.get_global_rect().get_center()
			event.pressed = down
			event.double_click = twice and i == 1 and down
			get_viewport().push_input(event, true)


func exercise() -> void:
	SaveService.save_dir = "user://field-kit-%s" % Time.get_ticks_usec()
	var game := ROOT.instantiate()
	add_child(game)
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Greyford field kit / Имя героя с длинной подписью"})
	for i in 240:
		await get_tree().process_frame
		if SceneFlow.current_location is Location and not SceneFlow.is_transitioning:
			break
	DialogueService.end()

	var bag := game.get_node("Inventory") as InventoryScreen
	var hero := game.find_child("CharacterScreen", false, false) as CharacterScreen
	for mode in [["ru", Vector2i(960, 540)], ["ru", Vector2i(1366, 768)], ["en", Vector2i(1366, 768)], ["ru", Vector2i(1920, 1080)], ["en", Vector2i(1920, 1080)]]:
		var locale: String = mode[0]
		var size: Vector2i = mode[1]
		get_window().size = size
		Localization.set_locale(locale)
		Inventory.reset()
		Inventory.add(&"wrench", 1, false)
		Inventory.add(&"tram_token", 1, false)
		Inventory.add_resonance(8)
		Progression.reset()
		Progression.points = 2
		Progression.talent_points = 2
		await settle()

		action(KEY_I)
		await settle()
		expect(bag.is_open() and get_tree().paused, "%s I opens inventory" % locale)
		var view := get_viewport().get_visible_rect()
		expect(view.encloses(bag._panel.get_global_rect())
			and bag._panel.get_global_rect().encloses(bag._filters.get_global_rect())
			and bag._panel.get_global_rect().encloses(bag._detail_scroll.get_global_rect()),
			"%s %s bag, filters and inspector fit the viewport" % [locale, size])
		expect(bag._panel.get_global_rect().encloses(bag._detail_actions.get_global_rect())
			and bag._panel.get_global_rect().encloses((bag._equip["weapon"] as Control).get_global_rect()),
			"%s %s equip buttons stay within the panel" % [locale, size])
		var wrench: InvSlot = bag._slots[&"wrench"]
		click(wrench)
		await settle()
		expect(bag._selected == &"wrench" and wrench == bag._slots[&"wrench"], "%s single click keeps the slot alive" % locale)
		click(wrench, true)
		await settle()
		expect(Inventory.equipped["weapon"] == &"wrench" and (bag._equip["weapon"] as InvSlot).item == &"wrench", "%s double-click equips and updates loadout" % locale)
		var inspect_action: Button
		for c in bag._detail_actions.get_children():
			if c is Button:
				inspect_action = c
		expect(inspect_action != null and not inspect_action.disabled, "%s unequip in inspector" % locale)
		if inspect_action != null:
			click(inspect_action)
		await settle()
		expect(Inventory.equipped["weapon"] == Inventory.DEFAULT_WEAPON, "%s unequip returns to default" % locale)
		var payload := {"item": &"tram_token", "from_slot": ""}
		var weapon_slot := bag._equip["weapon"] as InvSlot
		var trinket_slot := bag._equip["trinket"] as InvSlot
		expect(not weapon_slot._can_drop_data(Vector2.ZERO, payload) and trinket_slot._can_drop_data(Vector2.ZERO, payload), "%s incompatible drops rejected" % locale)
		trinket_slot._drop_data(Vector2.ZERO, payload)
		await settle()
		expect(Inventory.equipped["trinket"] == &"tram_token", "%s dropping onto a valid slot equips" % locale)
		var grid := (bag._slots[&"tram_token"] as InvSlot).get_parent()
		var empty := grid.get_child(grid.get_child_count() - 1) as InvSlot
		empty._drop_data(Vector2.ZERO, {"item": &"tram_token", "from_slot": "trinket"})
		await settle()
		expect(Inventory.equipped["trinket"] == &"", "%s dropping into empty bag slot unequips" % locale)
		click(bag._tabs.get_child(1))
		await settle()
		expect(not bag._filters.visible and bag._attunements.has(bag._selected), "%s attunements own the selection" % locale)
		click(bag._attunements[&"quick_step"])
		await settle()
		click(bag._detail_actions.get_child(0))
		await settle()
		expect(Inventory.has_attunement(&"quick_step") and Inventory.resonance == 4, "%s attunement paid once" % locale)
		click(bag._equip["weapon"])
		await settle()
		expect(bag._tab == "items" and bag._selected == Inventory.DEFAULT_WEAPON, "%s worn gear opens its item from the other tab" % locale)

		action(KEY_C)
		await settle()
		expect(hero.is_open() and not bag.is_open() and get_tree().paused, "%s C switches tab without resuming" % locale)
		expect(view.encloses(hero._panel.get_global_rect()), "%s character content fits the viewport" % locale)
		var stat := Progression.STATS[0]
		var before := Progression.get_stat(stat)
		var plus: Button = hero._actions[stat]
		click(plus)
		await settle()
		expect(Progression.get_stat(stat) == before + 1 and Progression.points == 1 and get_viewport().gui_get_focus_owner() == hero._actions[stat], "%s attribute costs one point and keeps focus" % locale)
		var path: String = Progression.talent_paths().keys()[0]
		var step := Progression.next_step(path)
		var learn: Button = hero._actions[path]
		learn.grab_focus()
		await settle()
		click(learn)
		await settle()
		expect(Progression.has_talent(step) and Progression.talent_points == 1, "%s talent costs one point" % locale)
		action(KEY_ESCAPE)
		await settle()
		expect(not hero.is_open() and not get_tree().paused, "%s Esc returns to play" % locale)
	print("KIT failures: %d" % failed)
	get_tree().quit(int(failed > 0))
