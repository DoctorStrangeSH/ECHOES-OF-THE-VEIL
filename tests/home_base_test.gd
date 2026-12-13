extends Node
## Shop buttons, actual bed and workbench, and save/reload; nearby coordinates are fixtures.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var checks := 0
var failed := 0
var game: Node


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("HOME OK: " if ok else "HOME FAIL: ") + label)
	checks += 1
	failed += int(not ok)


func settle(count := 5) -> void:
	for i in count:
		await get_tree().physics_frame


func entered(id: StringName) -> bool:
	for i in 660:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			await settle()
			return true
		await get_tree().process_frame
	return false


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func current_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func finish() -> void:
	print("HOME BASE: %d checks, %d failed" % [checks, failed])
	get_tree().quit(int(failed > 0))


func click(button: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		get_viewport().push_input(event, true)
	await settle()


func button_containing(root: Control, fragment: String) -> Button:
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).text.contains(fragment):
			return node as Button
	return null


func choice_index(id: String) -> int:
	for i in DialogueService._visible_choices.size():
		if DialogueService._visible_choices[i].get("text") == id:
			return i
	return -1


func open_bed() -> void:
	current_player().place(SceneFlow.current_location.global_position + Vector2(49, 104), Vector2.LEFT)
	await settle()
	await key(KEY_E)


func exercise() -> void:
	Localization.set_locale("en" if OS.get_environment("ECHOES_HOME_LOCALE") == "en" else "ru")
	SaveService.save_dir = "user://home-base-%s" % Time.get_ticks_usec()
	game = ROOT.instantiate()
	add_child(game)
	await settle(60)
	SceneFlow.begin_new_game({"name": "Home fixture"})
	if not await entered(&"greyford_block"):
		expect(false, "new game loaded")
		finish()
		return
	if DialogueService.is_active:
		DialogueService.end()
	SceneFlow.travel(&"rented_room", &"from_street")
	if not await entered(&"rented_room"):
		expect(false, "rented room loaded")
		finish()
		return
	await open_bed()
	expect(DialogueService.current_id == &"rest" and choice_index("REST_DAY_NAP") < 0, "ordinary bed cannot take a daytime nap")
	DialogueService.end()
	var original_story := Journal.case_status(&"case_door")
	SceneFlow.travel(&"harbour_office", &"entrance")
	if not await entered(&"harbour_office"):
		expect(false, "port office loaded for the city-living route")
		finish()
		return
	current_player().place(Vector2(124, 125), Vector2.UP)
	await settle()
	await key(KEY_E)
	var work := game.work as WorkScreen
	var fault := String(Livelihood.port_docket(WorldClock.day)["fault_mark"])
	if not work.is_open() or work.mode != "port_shift":
		expect(false, "the manifest can start the only shift needed for the bed")
		finish()
		return
	await click(work._list.find_child("Crate_" + fault, true, false))
	await click(work._port_submit)
	expect(Inventory.money == 36 and Livelihood.port_receipt().get("correct", false), "one accurate shift brings the real £20 opening wallet to £36")
	await key(KEY_ESCAPE)
	SceneFlow.travel(&"rented_room", &"from_street")
	if not await entered(&"rented_room"):
		expect(false, "room reopens after the shift")
		finish()
		return
	EventHub.screen_requested.emit("shop:halloway")
	await settle()
	var bed := button_containing(work._list, tr("UPG_GOOD_BED"))
	if bed == null or bed.disabled:
		expect(false, "the first real shift makes the bed affordable")
		finish()
		return
	await click(bed)
	expect(Livelihood.has_home_upgrade(&"good_bed") and Inventory.money == 6 and Journal.case_status(&"case_door") == original_story,
		"one shift buys a £30 bed, leaves £6 and doesn't advance the investigation")
	await key(KEY_ESCAPE)
	# Remaining upgrades are separate fixtures for UI and persistence, not
	# part of the one-shift economy assertion above.
	Inventory.money = 70
	EventHub.screen_requested.emit("shop:halloway")
	await settle()
	var ui := game.work as WorkScreen
	for upgrade in ["UPG_WORKBENCH", "UPG_LANTERN_SHELF"]:
		var button := button_containing(ui._list, tr(upgrade))
		if button == null:
			expect(false, "missing shop entry " + upgrade)
			finish()
			return
		await click(button)
		button = button_containing(ui._list, tr(upgrade))
		expect(button != null and button.disabled and button.text.contains(tr("SHOP_OWNED")), upgrade + " charged once and marked owned")
	expect(Inventory.money == 5, "£40 + £25 exactly from the other-upgrades fixture")
	expect(is_equal_approx(Inventory.stat("flash_cooldown_mult"), 0.85), "lantern shelf preserves its advertised combat bonus")
	await key(KEY_ESCAPE)
	current_player().health.take_damage(1, current_player().position)
	await open_bed()
	expect(DialogueService.current_id == &"rest" and choice_index("REST_DAY_NAP") >= 0, "upgraded actual bed offers a daytime nap")
	var start := WorldClock.absolute_minute()
	DialogueService.choose(choice_index("REST_DAY_NAP"))
	expect(WorldClock.absolute_minute() == start + 30 and current_player().health.health == current_player().health.max_health, "nap restores health and spends exactly half an hour")
	await open_bed()
	expect(DialogueService.current_id == &"rest" and choice_index("REST_DAY_NAP") < 0, "nap is not offered twice on the same day")
	DialogueService.end()
	Inventory.add(&"scrap", 4, false)
	Inventory.add(&"repair_kit", Inventory.stack_limit(&"repair_kit"), false)
	current_player().place(SceneFlow.current_location.global_position + Vector2(96, 166), Vector2.UP)
	await settle()
	await key(KEY_E)
	expect(ui.is_open() and ui.mode == "workbench", "furniture unlocks the real workbench")
	var recipe := button_containing(ui._list, tr("ITEM_REPAIR_KIT"))
	expect(recipe != null and recipe.disabled and Inventory.count(&"scrap") == 4, "full kit stack disables crafting without losing materials")
	Inventory.remove(&"repair_kit", 1)
	await settle()
	recipe = button_containing(ui._list, tr("ITEM_REPAIR_KIT"))
	if recipe != null and not recipe.disabled:
		await click(recipe)
	expect(Inventory.count(&"repair_kit") == Inventory.stack_limit(&"repair_kit") and Inventory.count(&"scrap") == 2, "one slot freed, crafting uses exactly two scrap")
	await key(KEY_ESCAPE)
	await key(KEY_F5)
	var before_player := current_player().get_instance_id()
	await key(KEY_F9)
	if not await entered(&"rented_room"):
		expect(false, "home save restores")
		finish()
		return
	expect(current_player().get_instance_id() != before_player and Inventory.money == 5 and Livelihood.home.size() == 3, "all purchases and the budget survive reload")
	await open_bed()
	expect(choice_index("REST_DAY_NAP") < 0, "same-day nap limit survives reload")
	DialogueService.end()
	WorldClock.sleep_until_hour(8)
	await open_bed()
	expect(choice_index("REST_DAY_NAP") >= 0, "next day renews the nap")
	DialogueService.end()
	WorldClock.from_dict({"day": 7, "minute": 20 * 60, "weather": "clear"})
	WorldClock.sleep_until_hour(8)
	EventHub.screen_requested.emit("shop:halloway")
	await settle()
	var rent := ui._list.find_child("PayRent", true, false) as Button
	expect(rent != null and rent.disabled and Inventory.money == 5 and Livelihood.rent_debt == 15,
		"rent is visibly due and does not drain an unaffordable wallet across midnight")
	Inventory.add_money(15)
	await settle()
	rent = ui._list.find_child("PayRent", true, false) as Button
	if rent != null and not rent.disabled:
		var scroll := ui._list.get_parent() as ScrollContainer
		expect(scroll.get_global_rect().encloses(rent.get_global_rect()), "the due payment is visible before the shop upgrades")
		if OS.has_environment("ECHOES_RENT_SHOT") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("ECHOES_RENT_SHOT"))
		await click(rent)
	expect(Livelihood.rent_debt == 0 and Inventory.money == 5 and ui._list.find_child("PayRent", true, false) == null,
		"the rent button explicitly pays one bill and then disappears")
	await key(KEY_ESCAPE)
	await exercise_builds()
	finish()


func open_radiator() -> void:
	current_player().place(SceneFlow.current_location.global_position + Vector2(56, 67), Vector2.UP)
	await settle()
	await key(KEY_E)


func exercise_builds() -> void:
	# Two characters with the same tools and parts, but with different talents.
	Inventory.remove(&"repair_kit", Inventory.count(&"repair_kit"))
	Livelihood.take(&"radiator")
	var repair := game.get_node("Repair") as RepairMinigame
	var old_money := Inventory.money
	var old_scrap := Inventory.count(&"scrap")
	await open_radiator()
	expect(repair.visible and not repair._second_chance, "ordinary character has no extra repair mistake")
	if not repair.visible:
		return
	for i in 3:
		repair._needle = 0.0
		await key(KEY_E)
	expect(not repair.visible and Inventory.money == old_money and Inventory.count(&"scrap") == old_scrap, "three misses fail without consuming parts or paying")
	if repair.visible:
		await key(KEY_ESCAPE)
	Progression.reset()
	Progression.talent_points = 1
	expect(Progression.learn("mechanic/steady_hands"), "invest the same starting talent point in repair")
	await open_radiator()
	expect(repair._active and repair._second_chance, "repair talent shows one protected mistake at the real radiator")
	if not repair._active:
		return
	for i in 3:
		repair._needle = 0.0
		await key(KEY_E)
	expect(repair._active and repair._misses == 2 and not repair._second_chance, "same three misses leave exactly one chance with the talent")
	if repair._active:
		for i in 2:
			repair._needle = repair._zone_center
			await key(KEY_E)
	expect(not repair._active and Inventory.money == old_money + 6 and Inventory.count(&"scrap") == old_scrap - 1 and Livelihood.done_today.has(&"radiator"), "the last chance completes a paid repair exactly once")
	if repair._active:
		await key(KEY_ESCAPE)
	Progression.reset()
	SceneFlow.travel(&"salt_gallery", &"from_hub")
	if not await entered(&"salt_gallery"):
		expect(false, "Salt Gallery loaded for exploration comparison")
		return
	if DialogueService.is_active:
		DialogueService.end()
	var scene := SceneFlow.current_location as Location
	# Keep the fixture focused on its route gates, not enemy movement.
	for enemy in scene.find_children("*", "EchoEnemy", true, false):
		enemy.queue_free()
	await settle()
	var near_crack := scene.global_position + Vector2(304, 70)
	current_player().place(near_crack, Vector2.UP)
	await settle()
	await key(KEY_E)
	expect(DialogueService.current_id == &"salt_crack", "both travellers can inspect the real crack")
	DialogueService.advance()
	DialogueService.advance()
	expect(not GameState.has_flag(&"salt.cache_open"), "no cache without the perception investment")
	DialogueService.end()
	Progression.talent_points = 1
	expect(Progression.learn("tracker/keen_eye"), "choose investigation instead of the repair talent")
	await settle()
	await key(KEY_E)
	DialogueService.advance()
	DialogueService.advance()
	expect(GameState.has_flag(&"salt.cache_open"), "investigator spots the false wall and opens the optional route")
	DialogueService.end()
	await settle()
	await key(KEY_E)
	if not await entered(&"salt_cache"):
		expect(false, "investigator can physically enter the unlocked cache")
		return
	expect(true, "investigator can physically enter the unlocked cache")
	if DialogueService.is_active:
		DialogueService.end()
	# The combat branch trades that secret route for a counterattack heal.
	Progression.reset()
	Progression.talent_points = 2
	expect(Progression.learn("lantern/bright_hands") and Progression.learn("lantern/mending_light"), "combat build earns, rather than equips, healing Flash")
	var player := current_player()
	var enemy := preload("res://scenes/combat/echo_enemy.tscn").instantiate() as EchoEnemy
	enemy.position = player.position + Vector2(27, 0)
	player.get_parent().add_child(enemy)
	enemy.set_physics_process(false)
	player.combat_enabled = true
	player.health.take_damage(1, player.global_position)
	var hurt := player.health.health
	await key(KEY_Q)
	expect(hurt < player.health.max_health and player.health.health == hurt + 1 and enemy.state == EchoEnemy.State.STUNNED, "Mending Light converts a combat Flash hit into one recovered heart")
