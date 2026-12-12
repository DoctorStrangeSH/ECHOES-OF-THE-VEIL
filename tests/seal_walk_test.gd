extends Node
## Walk from the municipal archive stairs to the Seal without moving the player by script.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("SEAL OK: " if ok else "SEAL FAIL: ") + label)
	failed += int(not ok)


func entered(id: StringName) -> bool:
	for i in 300:
		if SceneFlow.current_location is Location and SceneFlow.current_location.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false


func finish_dialogue() -> void:
	for i in 8:
		await get_tree().process_frame
	for i in 10:
		if not DialogueService.is_active:
			break
		DialogueService.advance()
		await get_tree().process_frame
	DialogueService.end()


func walk(player: Player, action: StringName, axis: int, target: float, sign_dir: int) -> void:
	Input.action_press(action)
	for i in 300:
		if (player.position[axis] - target) * sign_dir >= 0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 6:
		await get_tree().physics_frame


func interact() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame



func focused(player: Player, id: StringName) -> bool:
	return is_instance_valid(player._focused) and player._focused.interaction_id == id


func seal_light(machine: WorldProp) -> PointLight2D:
	for child in machine.get_children(true):
		if child is PointLight2D:
			return child as PointLight2D
	return null


func exercise() -> void:
	SaveService.save_dir = "user://seal-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Seal fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	GameState.set_flag(&"act.act3")
	GameState.set_flag(&"keepers.entered")
	Journal.start_case(&"case_kindness")
	Journal.set_case_stage(&"case_kindness", &"quay")
	Journal.set_case_stage(&"case_kindness", &"underpass")
	Journal.set_case_stage(&"case_kindness", &"truth")
	Inventory.add(&"resonator")
	SceneFlow.travel(&"municipal_archive", &"entrance")
	if not await entered(&"municipal_archive"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var loc := SceneFlow.current_location as Location
	var player := loc.player as Player
	await walk(player, &"move_left", 0, 51, -1)
	expect(focused(player, &"door_archive_keepers"), "the archive stairs are reachable from its entrance")
	await interact()
	if not await entered(&"keepers_rooms"):
		expect(false, "the real stair opens the Keepers' rooms")
		get_tree().quit(1)
		return
	loc = SceneFlow.current_location
	player = loc.player
	await finish_dialogue()
	# Simulate a legacy save at the future table position, not a shortcut to the clue.
	GameState.set_flag(&"layout_version.keepers_rooms", 0)
	player.place(Vector2(256, 121), Vector2.UP)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"keepers_rooms"), "a legacy room save opens safely")
	await finish_dialogue()
	loc = SceneFlow.current_location
	player = loc.player
	expect(player.position.is_equal_approx(Vector2(192, 168)) and Inventory.count(&"resonator") == 1, "migration places the player by the stairs without losing the item")
	# A version-one save could stand on the new clock's contact point.
	GameState.set_flag(&"layout_version.keepers_rooms", 1)
	player.place(Vector2(274, 55), Vector2.DOWN)
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"keepers_rooms"), "a version-one save opens")
	await finish_dialogue()
	loc = SceneFlow.current_location
	player = loc.player
	expect(player.position.is_equal_approx(Vector2(192, 168)) and Inventory.count(&"resonator") == 1, "the newer legacy save also lands safely")
	var machine := loc.get_node("Entities/SealEngine") as WorldProp
	var art := machine.prop_texture()
	var gauge := seal_light(machine)
	expect(art != null and art.get_size() == Vector2(36, 32), "the authored Seal machine loads at native size")
	expect(machine.is_visible_in_tree() and gauge != null and not gauge.is_visible_in_tree(), "the dormant gauge does not hide the machine or signal a premature choice")
	var seal := loc.get_node("Entities/SealEngineUse") as InspectInteractable
	expect(seal.prompt_key == "PROMPT_KEEPERS_SEAL", "the prompt identifies the Seal")
	await walk(player, &"move_up", 1, 96, -1)
	expect(player.position.y <= 96 and focused(player, &"inspect_seal_engine"), "a straight approach from the stairs reaches the Seal")
	await interact()
	expect(DialogueService.current_id == &"seal_engine" and DialogueService._visible_choices.is_empty(), "before hearing the truth the Seal offers no choice")
	await finish_dialogue()
	Journal.set_case_stage(&"case_kindness", &"decide")
	expect(gauge != null and gauge.is_visible_in_tree(), "the gauge lights only when a choice is available")
	await interact()
	var choices := DialogueService._visible_choices.map(func(choice: Dictionary) -> Variant: return choice.get("text"))
	expect(choices == ["SEAL_KEEP", "SEAL_OPEN", "SEAL_SELL", "SEAL_BREAK"], "the four original decisions are offered only now")
	var pick := choices.find("SEAL_BREAK")
	if pick >= 0:
		DialogueService.choose(pick)
	await finish_dialogue()
	expect(Journal.cases[&"case_kindness"]["outcome"] == &"broken" and Inventory.count(&"resonator") == 0, "the actual choice resolves the quest and consumes one resonator")
	expect(gauge != null and not gauge.is_visible_in_tree(), "the gauge settles after the decision")
	# Reach the real clock from the main aisle rather than invoking its dialogue.
	await walk(player, &"move_right", 0, 271, 1)
	await walk(player, &"move_up", 1, 87, -1)
	var clock_look := loc.get_node("Entities/KeepersClockLook") as InspectInteractable
	var clock_prop := loc.get_node_or_null("Entities/GrandfatherClock_274_66") as WorldProp
	var lamp := loc.get_node("Entities/Lamp2") as WorldProp
	expect(clock_prop != null and clock_prop.position.x - lamp.position.x >= 16 and clock_look.position.x == clock_prop.position.x, "clock clears the lamp and its hotspot follows the sprite")
	expect(focused(player, &"inspect_keepers_clock") and clock_look.prompt_key == "PROMPT_KEEPERS_CLOCK", "normal approach focuses the named clock action")
	await interact()
	expect(DialogueService.is_active, "inspecting the clock opens its flavor text")
	await finish_dialogue()
	var saved_pose := player.position
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"keepers_rooms"), "a current layout save can be reopened from the new clock")
	await finish_dialogue()
	loc = SceneFlow.current_location
	player = loc.player
	expect(player.position.is_equal_approx(saved_pose) and focused(player, &"inspect_keepers_clock"), "a current save restores the same clock-side pose")
	await walk(player, &"move_down", 1, 97, 1)
	await walk(player, &"move_left", 0, 195, -1)
	await walk(player, &"move_down", 1, 169, 1)
	expect(focused(player, &"door_keepers_up"), "the same aisle leads back to the stairs")
	await interact()
	expect(await entered(&"municipal_archive") and GameState.current_spawn_id == &"keepers_return", "the return door leads to the right side of the archive")
	print("SEAL ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
