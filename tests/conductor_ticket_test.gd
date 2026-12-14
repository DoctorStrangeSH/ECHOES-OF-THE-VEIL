extends Node
## A defeated Conductor's evidence must survive leaving, saving and returning.
const ROOT := preload("res://scenes/bootstrap/game_root.tscn")
var failed := 0


func _ready() -> void:
	exercise.call_deferred()


func expect(ok: bool, label: String) -> void:
	print(("TICKET OK: " if ok else "TICKET FAIL: ") + label)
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


func ticket_on_platform() -> ItemPickup:
	return SceneFlow.current_location.find_child("LastTicket", true, false) as ItemPickup


func exercise() -> void:
	SaveService.save_dir = "user://ticket-fixture-%s" % Time.get_ticks_usec()
	add_child(ROOT.instantiate())
	for i in 60:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Conductor fixture"})
	if not await entered(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	Journal.start_case(&"case_misplaced")
	Journal.set_case_stage(&"case_misplaced", &"residents")
	Journal.set_case_stage(&"case_misplaced", &"depot")
	GameState.set_flag(&"depot.cleared")
	SceneFlow.travel(&"depot_platform", &"from_hall")
	if not await entered(&"depot_platform"):
		get_tree().quit(1)
		return
	await finish_dialogue()
	var platform := SceneFlow.current_location as Location
	var boss := platform.find_child("Conductor", true, false) as Conductor
	var ticket := ticket_on_platform()
	expect(ticket != null and not ticket.enabled and Inventory.count(&"last_ticket") == 0, "ticket is hidden until the boss falls")
	if boss == null:
		get_tree().quit(1)
		return
	boss.engage()
	expect(boss.health.take_damage(boss.health.max_health, boss.global_position), "the game's health system defeats the Conductor")
	for i in 28:
		await get_tree().process_frame
	expect(GameState.has_flag(&"boss.conductor.defeated") and ticket != null and ticket.enabled, "defeat exposes actual evidence, not just transient loot")
	expect(not Journal.has_evidence(&"e_last_ticket"), "the player still has to collect the evidence")

	var exit := platform.find_child("WayBack", true, false) as DoorInteractable
	exit.interact(platform.player)
	expect(await entered(&"ward_depot"), "can leave before picking the ticket up")
	await finish_dialogue()
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"ward_depot"), "save reloads before returning")
	SceneFlow.travel(&"depot_platform", &"from_hall")
	expect(await entered(&"depot_platform"), "can revisit the platform")
	ticket = ticket_on_platform()
	expect(ticket != null and ticket.enabled and not Journal.has_evidence(&"e_last_ticket"), "unclaimed ticket is still in the world")
	expect(SceneFlow.current_location.find_child("Conductor", true, false) == null, "the fight does not respawn")
	if ticket != null:
		ticket.interact((SceneFlow.current_location as Location).player)
	expect(Journal.has_evidence(&"e_last_ticket") and Inventory.count(&"last_ticket") == 1, "interacting acquires the item and its journal record once")
	GameState.clear_flag(&"pickup.depot_last_ticket") # Legacy collections had no pickup flag, only item and evidence.
	expect(SaveService.save_game() == OK and SaveService.load_game() and await entered(&"depot_platform"), "legacy-style claim survives reload")
	ticket = ticket_on_platform()
	expect((ticket == null or not ticket.enabled) and Inventory.count(&"last_ticket") == 1, "old and new saves cannot duplicate the ticket")
	print("TICKET ROUTE: %d failed" % failed)
	get_tree().quit(int(failed > 0))
