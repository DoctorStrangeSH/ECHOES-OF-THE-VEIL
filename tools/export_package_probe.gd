extends SceneTree
## Runs outside the checkout against the actual Windows PCK, using the editor
## binary as a headless runner. Never pack this script into the application.

var failed := 0

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PACKAGE OK: " if ok else "PACKAGE FAIL: ") + label)
	failed += int(not ok)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func exercise() -> void:
	var flow := root.get_node("SceneFlow")
	var state := root.get_node("GameState")
	var saves := root.get_node("SaveService")
	var journal := root.get_node("Journal")
	var locale := root.get_node("Localization")
	var data_files := load("res://systems/content/data_files.gd")
	var bootstrap: Node = load("res://scenes/bootstrap/game_root.tscn").instantiate()
	root.add_child(bootstrap)
	await frames(120)
	var has_data: bool = FileAccess.file_exists("res://data/localization/m4_society.json") and journal.case_defs.has(&"case_eleventh") and root.get_node("DialogueService").has_dialogue(&"mara")
	check(has_data, "raw JSON loads into localization, journal and dialogue")
	if not has_data:
		quit(1)
		return
	var locations: Dictionary = data_files.location_scenes()
	check(locations.size() >= 58 and ResourceLoader.exists("res://scenes/locations/municipal_archive.tscn") and ResourceLoader.exists("res://assets/title/greyford.webp"), "the world roster and pause illustration are in the package")
	var title_view := bootstrap.get_node_or_null("MenuLayer/MainMenu/HarbourBackdrop/HarbourDiorama/SceneryGround")
	check(title_view != null, "the playable harbour can be rendered in the exported title menu")
	for id: StringName in [&"millwood_caravan", &"millwood_lookout", &"millwood_tackle"]:
		var scene_path: String = locations.get(id, "")
		check(not scene_path.is_empty() and ResourceLoader.exists(scene_path) and FileAccess.file_exists("res://data/regions/%s.json" % id), "%s scene and region data are in the package" % id)
	for id: StringName in [&"greyford_harbour", &"greyford_airfield", &"rowan_terrace", &"cafe", &"greyford_park", &"st_carrow", &"ashbridge"]:
		check(ResourceLoader.exists(locations.get(id, "")), "%s is exported" % id)
	for data_path in ["dialogue/harbour.json", "localization/jonah_quay.json", "localization/mara_green.json", "localization/last_round.json", "world/world_map.json", "economy/home_upgrades.json"]:
		check(FileAccess.file_exists("res://data/" + data_path), "%s is included as runtime data" % data_path)
	check(not ResourceLoader.exists("res://tests/archive_routes_test.tscn"), "development tests do not ship")
	var inventory := root.get_node("Inventory")
	for id in [&"brass_compass", &"sea_glass", &"lantern_blade", &"wrench", &"bell_carp"]:
		var icon := inventory.call("icon_of", id) as AtlasTexture
		check(icon != null and icon.region.size == Vector2(16, 16), "%s uses the shipped Greyford atlas" % id)
	for folder in ["raven_icons", "rpg_arsenal", "shields_24"]:
		check(ResourceLoader.list_directory("res://assets/limezu/" + folder).is_empty(),
			"retired icon group is absent from the package: " + folder)
	if "require-art" in OS.get_cmdline_user_args():
		var art := load("res://systems/content/asset_library.gd")
		check(art.has_limezu(), "the pinned character art is in the package")
		check(not art.list_png_ids(art.CHARACTER_GENERATOR + "/Bodies/16x16").is_empty(), "the packaged character gallery can enumerate raw names")
	var layer := bootstrap.get_node("MenuLayer")
	var menu: Node = layer.get_child(0)
	var case_labels := {}
	var relationship_labels := {}
	for lang in ["ru", "en"]:
		locale.set_locale(lang)
		menu._refresh()
		await frames(3)
		check(String(menu._subtitle.text) == String(TranslationServer.translate("TITLE_GREYFORD")) and String(menu._subtitle.text) != "TITLE_GREYFORD" and TranslationServer.translate("CASE_ELEVENTH_TITLE") != &"CASE_ELEVENTH_TITLE", lang + " title and journal entries resolve")
		case_labels[lang] = TranslationServer.translate("CASE_ELEVENTH_TITLE")
		var keys := [&"JONAH_QUAY_LISTEN", &"MARA_GREEN_MAP", &"WAIT_TOMORROW", &"WAIT_PORT_OPEN", &"TRAVEL_FREE_RETURN"]
		var translated: Array[String] = []
		for key: StringName in keys:
			var label := String(TranslationServer.translate(key))
			check(not label.is_empty() and label != String(key), "%s resolves %s" % [lang, key])
			translated.append(label)
		relationship_labels[lang] = translated
	for i in relationship_labels["ru"].size():
		check(relationship_labels["ru"][i] != relationship_labels["en"][i], "new locale entry %d actually differs in RU/EN" % i)
	check(case_labels["ru"] != case_labels["en"], "the two locale labels are genuinely different")
	if "seed" in OS.get_cmdline_user_args():
		check(not saves.has_save() and menu._buttons.get_child(1).disabled, "empty profile has no Continue")
		menu._on_new_game()
		await frames(120)
		check(layer.get_child(0).get_script().resource_path == "res://scripts/ui/character_creator.gd", "New opens actual character creator")
		flow.begin_new_game({"name": "Export Probe"})
		await frames(180)
		root.get_node("DialogueService").end()
		check(state.current_scene_id == &"greyford_block" and state.is_playing, "new game enters Greyford from the exported scenes")
		journal.add_evidence(&"e_census_page")
		check(journal.has_evidence(&"e_census_page") and saves.save_game() == OK, "journal clue is present and the profile saves")
		# Save a disposable v8 fixture on disk, without calling the migration.
		var old: Dictionary = saves.read_slot(1)["envelope"].duplicate(true)
		old["schema_version"] = 8
		old["game_version"] = "0.1.0-m1"
		old["payload"].erase("progression")
		old["payload"]["profile"]["name"] = "Legacy Probe"
		old["payload"]["flags"]["bond.jonah_rook.3"] = true
		old["payload"]["flags"]["romance.mara_venn"] = true
		var file := FileAccess.open(saves.slot_path(2), FileAccess.WRITE)
		check(file != null, "previous schema fixture written to a separate disposable slot")
		if file != null:
			file.store_string(JSON.stringify(old))
			file.close()
	elif "legacy" in OS.get_cmdline_user_args():
		check(saves.has_save(2) and saves.load_game(2), "packaged loader accepts the previous schema from disk")
		await frames(180)
		var prog := root.get_node("Progression")
		check(state.player_name == "Legacy Probe" and state.current_scene_id == &"greyford_block" and journal.has_evidence(&"e_census_page"),
			"previous-schema load preserves scene, name and evidence")
		check(state.has_flag(&"bond.jonah_rook.3") and not state.has_flag(&"romance.jonah_rook") and state.has_flag(&"romance.mara_venn"),
			"old friendship and romance flags are kept distinct")
		check(int(prog.level) >= 1 and prog.talents.is_empty(), "old profile gains safe progression defaults without invented talents")
		check(saves.save_game(2) == OK, "migrated profile can be saved again")
		var primary: Variant = JSON.parse_string(FileAccess.get_file_as_string(saves.slot_path(2)))
		var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(saves.slot_path(2, ".bak")))
		check(primary is Dictionary and int(primary.get("schema_version", 0)) == int(saves.SCHEMA_VERSION)
			and backup is Dictionary and int(backup.get("schema_version", 0)) == 8,
			"rewritten slot has the current schema and preserves the previous backup")
	else:
		check(saves.has_save() and not menu._buttons.get_child(1).disabled, "Continue detects disk save after engine restart")
		menu._on_continue()
		await frames(180)
		check(state.player_name == "Export Probe" and state.current_scene_id == &"greyford_block" and journal.has_evidence(&"e_census_page"), "Continue restores name, location and journal clue")
	print("PACKAGE: %d failed" % failed)
	bootstrap.queue_free()
	await frames(6)
	quit(int(failed > 0))
