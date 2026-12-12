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
	check(locations.size() >= 58 and ResourceLoader.exists("res://scenes/locations/municipal_archive.tscn") and ResourceLoader.exists("res://assets/title/greyford.webp"), "the world roster and original title artwork are in the package")
	for id: StringName in [&"millwood_caravan", &"millwood_lookout", &"millwood_tackle"]:
		var scene_path: String = locations.get(id, "")
		check(not scene_path.is_empty() and ResourceLoader.exists(scene_path) and FileAccess.file_exists("res://data/regions/%s.json" % id), "%s scene and region data are in the package" % id)
	check(not ResourceLoader.exists("res://tests/archive_routes_test.tscn"), "development tests do not ship")
	if "require-art" in OS.get_cmdline_user_args():
		var art := load("res://systems/content/asset_library.gd")
		check(art.has_limezu(), "the pinned character art is in the package")
		check(not art.list_png_ids(art.CHARACTER_GENERATOR + "/Bodies/16x16").is_empty(), "the packaged character gallery can enumerate raw names")
	var layer := bootstrap.get_node("MenuLayer")
	var menu: Node = layer.get_child(0)
	var case_labels := {}
	for lang in ["ru", "en"]:
		locale.set_locale(lang)
		menu._refresh()
		await frames(3)
		check(String(menu._subtitle.text) == String(TranslationServer.translate("TITLE_GREYFORD")) and String(menu._subtitle.text) != "TITLE_GREYFORD" and TranslationServer.translate("CASE_ELEVENTH_TITLE") != &"CASE_ELEVENTH_TITLE", lang + " title and journal entries resolve")
		case_labels[lang] = TranslationServer.translate("CASE_ELEVENTH_TITLE")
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
	else:
		check(saves.has_save() and not menu._buttons.get_child(1).disabled, "Continue detects disk save after engine restart")
		menu._on_continue()
		await frames(180)
		check(state.player_name == "Export Probe" and state.current_scene_id == &"greyford_block" and journal.has_evidence(&"e_census_page"), "Continue restores name, location and journal clue")
	print("PACKAGE: %d failed" % failed)
	bootstrap.queue_free()
	await frames(6)
	quit(int(failed > 0))
