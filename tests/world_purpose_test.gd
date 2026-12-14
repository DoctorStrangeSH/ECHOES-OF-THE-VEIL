extends Node
## Coverage contract for the complete location roster, not a graphics test.
## Each named hook comes from the actual packed scene, never from a generated prop count.
const STORY := {
	"greyford_block": "veil_door_plaza",
	"rented_room": "pickup_room_compass",
	"echo_lantern_row": "inspect_echo_photo",
	"rook_shop": "@counter",
	"rook_storeroom": "inspect_storeroom_ledger",
	"theo_flat": "door_theo_new_room",
	"theo_new_room": "inspect_new_room_desk",
	"phantom_platform": "pickup_census_page",
	"greyford_harbour": "use_ferry_tickets",
	"echo_ward": "door_ward_memory_hospital",
	"depot_platform": "pickup_depot_last_ticket",
	"municipal_archive": "inspect_census_cabinet",
	"keepers_rooms": "inspect_seal_engine",
	"north_quay": "door_quay_underpass",
	"flooded_underpass": "door_underpass_archive",
	"underpass_archive": "inspect_resonator",
	"memory_home": "inspect_recon_memory_home",
	"memory_hospital": "inspect_recon_memory_hospital",
	"memory_station": "inspect_recon_memory_station",
	"the_anchor": "inspect_anchor_heart",
}
const TRANSIT := {
	"ashbridge": "use_ash_air",
	"cavenmouth": "use_cav_coach",
	"greyford_airfield": "use_air_desk",
	"mill_hill": "door_village_millwood",
	"st_carrow": "use_carrow_ferry",
	"ward_depot": "door_depot_platform",
}
const LAKESIDE := {
	"millwood_caravan": ["millwood_cook_stove", "cook"],
	"millwood_lookout": ["millwood_read_log", "millwood_lookout_log"],
	"millwood_tackle": ["millwood_buy_tackle", "shop:millwood_tackle"],
}
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("WORLD PURPOSE OK: " if ok else "WORLD PURPOSE FAIL: ") + label)
	failed += int(not ok)


func roster(markdown: String, from: String, to: String) -> Array:
	var section := markdown.get_slice(from, 1)
	if to != "":
		section = section.get_slice(to, 0)
	var pattern := RegEx.create_from_string("\\(`([a-z0-9_]+)`\\)")
	return pattern.search_all(section).map(func(entry: RegExMatch) -> String: return entry.get_string(1))


func exercise() -> void:
	var doc := FileAccess.get_file_as_string("res://docs/production/location-qa-1.0.ru.md")
	var story := roster(doc, "## Сюжетные (20)", "## Побочные")
	var transit := roster(doc, "## Транзитные хабы (6)", "")
	var optional := roster(doc, "## Побочные и повседневные", "## Транзитные")
	expect(story.size() == STORY.size() and story.all(func(id): return STORY.has(id)), "all twenty story locations match the 1.0 roster")
	expect(transit.size() == TRANSIT.size() and transit.all(func(id): return TRANSIT.has(id)), "all six transit locations match the 1.0 roster")
	var recorded := {}
	for scene_id in story + optional + transit:
		recorded[scene_id] = true
	expect(story.size() + optional.size() + transit.size() == recorded.size()
		and recorded.size() == SceneFlow.LOCATIONS.size()
		and recorded.keys().all(func(id): return SceneFlow.has_location(StringName(id))), "story, optional and transit enumerate all %d registered scenes exactly once" % SceneFlow.LOCATIONS.size())
	DialogueService.load_definitions()
	var registry := DialogueService.dialogues
	for scene_id: String in STORY.keys() + TRANSIT.keys():
		var key := String(STORY.get(scene_id, TRANSIT.get(scene_id, "")))
		var packed := load(SceneFlow.LOCATIONS.get(StringName(scene_id), "")) as PackedScene
		if packed == null:
			expect(false, "%s cannot load" % scene_id)
			continue
		var room := packed.instantiate() as Location
		var ok := false
		if key == "@counter":
			var anchor := room.get_node_or_null("NpcAnchors/A_counter") as NpcAnchor
			var jonah := NpcRegistry.get_def(&"jonah_rook")
			ok = anchor != null and registry.has(jonah.get("dialogue", "")) and (jonah.get("schedule", []) as Array).any(
				func(entry: Dictionary) -> bool: return entry.get("scene") == scene_id and entry.get("anchor") == "counter")
		else:
			for node in room.find_children("*", "Area2D", true, false):
				if node is Interactable and node.interaction_id == key:
					ok = meaningful(node, registry, TRANSIT.has(scene_id))
					break
		expect(ok, "%s: %s is connected to its real destination, scene action, or dialogue" % [scene_id, key])
		room.free()
	for scene_id: String in LAKESIDE:
		var action: Array = LAKESIDE[scene_id]
		var packed := load(SceneFlow.LOCATIONS.get(StringName(scene_id), "")) as PackedScene
		if packed == null:
			expect(false, "%s cannot load" % scene_id)
			continue
		var room := packed.instantiate() as Location
		var connected := false
		var usable := false
		for node in room.find_children("*", "Area2D", true, false):
			if node is DoorInteractable and node.target_scene_id == &"millwood":
				connected = meaningful(node, registry, false)
			elif node is ScreenInteractable and node.interaction_id == action[0]:
				usable = node.screen == action[1]
			elif node is InspectInteractable and node.interaction_id == action[0]:
				usable = node.dialogue_id == action[1] and registry.has(node.dialogue_id)
		expect(scene_id in optional and connected and usable, "%s is optional, usable and returns to Millwood" % scene_id)
		room.free()
	print("WORLD PURPOSE: %d failed" % failed)
	get_tree().quit(int(failed > 0))


func meaningful(node: Interactable, registry: Dictionary, transit: bool) -> bool:
	if node is DoorInteractable:
		var door := node as DoorInteractable
		var target := SceneFlow.LOCATIONS.get(door.target_scene_id, "") as String
		if target.is_empty() or door.target_spawn_id == &"":
			return false
		var destination := (load(target) as PackedScene).instantiate()
		var has_spawn := destination.find_children("*", "Marker2D", true, false).any(
			func(marker: Node) -> bool: return marker is SpawnPoint and marker.spawn_id == door.target_spawn_id)
		destination.free()
		return has_spawn
	if node is ScreenInteractable:
		var screen := (node as ScreenInteractable).screen
		return screen.begins_with("world:") if transit else screen != ""
	if transit:
		return false
	if node is InspectInteractable:
		var inspect := node as InspectInteractable
		return inspect.dialogue_id != &"" and has_story_effect(registry.get(inspect.dialogue_id, {}))
	if node is ItemPickup:
		return (node as ItemPickup).item_id != &"" and (node as ItemPickup).pickup_flag != &""
	return false


func has_story_effect(value: Variant) -> bool:
	if value is Dictionary:
		for key in ["add_evidence", "give_item", "quest_complete", "quest_stage", "quest_start", "set_flag"]:
			if value.has(key):
				return true
		return value.values().any(has_story_effect)
	if value is Array:
		return value.any(has_story_effect)
	return false
