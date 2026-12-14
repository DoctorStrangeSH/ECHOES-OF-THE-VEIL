extends Node
## Plays the production menu through the café's real interaction, without
## adjusting the rules or sending the player money or experience.
var fails := 0
var checks := 0

func _ready() -> void:
	exercise.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	fails += int(not ok)
	print(("DOMINO OK: " if ok else "DOMINO FAIL: ") + label)

func opened(id: StringName) -> bool:
	for i in 235:
		var loc := SceneFlow.current_location as Location
		if loc != null and loc.location_id == id and not SceneFlow.is_transitioning:
			return true
		await get_tree().process_frame
	return false

func tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	for i in 4:
		await get_tree().process_frame


func walk_to_table(pl: Player) -> bool:
	Input.action_press(&"move_left")
	for i in 180:
		if pl.position.x <= 66:
			break
		await get_tree().physics_frame
	Input.action_release(&"move_left")
	Input.action_press(&"move_up")
	for i in 40:
		if pl.position.y <= 205:
			break
		await get_tree().physics_frame
	Input.action_release(&"move_up")
	for i in 8:
		await get_tree().physics_frame
	return is_instance_valid(pl._focused) and pl._focused.interaction_id == &"play_cafe_domino"


func play_all(ui: DominoTable) -> void:
	for moves in 40:
		if ui.game.outcome != DominoRound.Outcome.PLAYING:
			return
		if ui.game.turn == DominoRound.OPPONENT:
			if not ui.advance_rival():
				return
		elif ui.game.has_move(DominoRound.YOU):
			for i in ui.game.hands[DominoRound.YOU].size():
				var ends := ui.game.sides_for(ui.game.hands[DominoRound.YOU][i])
				if ends.is_empty():
					continue
				ui._buttons[i].pressed.emit()
				(ui._left if ends[0] == DominoRound.LEFT else ui._right).pressed.emit()
				break
		elif not ui.pass_turn():
			return

func rules() -> void:
	var r := DominoRound.new()
	r.deal(4)
	var other := DominoRound.new()
	other.deal(4)
	expect(r.hands == other.hands and r.turn == other.turn, "fixed daily deal")
	other.deal(5)
	expect(r.hands != other.hands and r.turn != other.turn, "new day changes the hand and starting side")
	expect(r.hands[0].size() == 7 and r.hands[1].size() == 7, "seven each")
	var unique := {}
	for hand: Array in r.hands:
		for tile: Vector2i in hand:
			unique[tile] = true
	expect(unique.size() == 14, "no duplicated stones")
	expect(not r.play(DominoRound.YOU, 0, DominoRound.RIGHT), "not your turn")
	expect(not r.skip(DominoRound.OPPONENT), "may not skip a legal move")
	r.board.assign([Vector2i(1, 2)])
	r.turn = DominoRound.YOU
	r.hands = [[Vector2i(1, 2), Vector2i(4, 5)], [Vector2i(5, 6)]]
	expect(r.sides_for(Vector2i(1, 2)) == PackedInt32Array([-1, 1]), "both selectable ends")
	expect(not r.play(DominoRound.YOU, 1, DominoRound.RIGHT), "rejects a wrong end")
	expect(r.play(DominoRound.YOU, 0, DominoRound.LEFT) and r.board[0] == Vector2i(2, 1), "left placement flips the pips")
	expect(r.skip(DominoRound.OPPONENT) and r.skip(DominoRound.YOU) and r.blocked and r.outcome == DominoRound.Outcome.WIN, "two passes: fewer pips win")
	r.deal(5)
	r.board.assign([Vector2i(6, 6)])
	r.hands = [[Vector2i(1, 3)], [Vector2i(2, 2)]]
	expect(r.skip(DominoRound.YOU) and r.skip(DominoRound.OPPONENT) and r.outcome == DominoRound.Outcome.DRAW, "blocked equal pips draw")
	var all_legal := true
	var outcomes := {}
	for day in range(1, 81):
		r.deal(day)
		for turn_index in 36:
			if r.outcome != DominoRound.Outcome.PLAYING:
				break
			if r.turn == DominoRound.OPPONENT:
				all_legal = r.rival_move() and all_legal
			elif not r.has_move(DominoRound.YOU):
				all_legal = r.skip(DominoRound.YOU) and all_legal
			else:
				for i in r.hands[DominoRound.YOU].size():
					var sides := r.sides_for(r.hands[DominoRound.YOU][i])
					if not sides.is_empty():
						all_legal = r.play(DominoRound.YOU, i, sides[turn_index % sides.size()]) and all_legal
						break
		all_legal = r.outcome != DominoRound.Outcome.PLAYING and all_legal
		outcomes[r.outcome] = true
		for i in range(1, r.board.size()):
			all_legal = r.board[i - 1].y == r.board[i].x and all_legal
	expect(all_legal and outcomes.has(DominoRound.Outcome.WIN) and outcomes.has(DominoRound.Outcome.LOSS), "80 legal finished daily games with real wins and losses")


func exercise() -> void:
	var locale := OS.get_environment("ECHOES_DOMINO_LOCALE")
	if locale in ["ru", "en"]:
		Localization.set_locale(locale)
	rules()
	SaveService.save_dir = "user://cafe-domino-%s" % Time.get_ticks_usec()
	var stage := preload("res://scenes/bootstrap/game_root.tscn").instantiate()
	add_child(stage)
	for i in 12:
		await get_tree().process_frame
	SceneFlow.begin_new_game({"name": "Domino fixture"})
	if not await opened(&"greyford_block"):
		get_tree().quit(1)
		return
	DialogueService.end()
	WorldClock.from_dict({"day": 7, "minute": 14 * 60, "weather": "rain"})
	SceneFlow.travel(&"cafe", &"entrance")
	if not await opened(&"cafe"):
		get_tree().quit(1)
		return
	DialogueService.end()
	var loc := SceneFlow.current_location as Location
	var spot := loc.get_node("Entities/DominoTableUse") as ScreenInteractable
	var ui: DominoTable = stage.domino
	var money := Inventory.money
	expect(await walk_to_table(loc.player), "table reachable by walking from the café entrance")
	await tap(&"interact")
	expect(ui.is_open() and get_tree().paused and ui.day == 7, "real café table opens in the rain")
	ui.close()
	expect(not get_tree().paused and not GameState.has_flag(DominoTable.DAILY), "leaving early records nothing and unpauses")
	spot.interact(loc.player)
	var elapsed := WorldClock.minute_of_day
	play_all(ui)
	expect(ui.game.outcome != DominoRound.Outcome.PLAYING and ui._replay.visible, "operable buttons complete a game")
	expect(GameState.get_flag(DominoTable.DAILY) == 7 and GameState.get_flag(DominoTable.RECORD)["played"] == 1, "first finished result enters the record")
	expect(Inventory.money == money and WorldClock.minute_of_day == elapsed, "no stakes or time penalty")
	ui._replay.pressed.emit()
	play_all(ui)
	expect(GameState.get_flag(DominoTable.RECORD)["played"] == 1, "replay is practice, not a second result")
	ui.close()
	expect(SaveService.save_game() == OK, "saved with ordinary save mechanism")
	GameState.clear_flag(DominoTable.RECORD)
	expect(SaveService.load_game(), "ordinary reload")
	if not await opened(&"cafe"):
		get_tree().quit(1)
		return
	expect(GameState.get_flag(DominoTable.RECORD, {}).get("played", 0) == 1, "record survives saving and loading")
	WorldClock.from_dict({"day": 8, "minute": 15 * 60, "weather": "clear"})
	loc = SceneFlow.current_location as Location
	(loc.get_node("Entities/DominoTableUse") as ScreenInteractable).interact(loc.player)
	var capture := OS.get_environment("ECHOES_DOMINO_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		ui.advance_rival()
		for i in ui.game.hands[DominoRound.YOU].size():
			if not ui.game.sides_for(ui.game.hands[DominoRound.YOU][i]).is_empty():
				ui._buttons[i].pressed.emit()
				break
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture)
	play_all(ui)
	expect(GameState.get_flag(DominoTable.DAILY) == 8 and GameState.get_flag(DominoTable.RECORD)["played"] == 2, "next day records a fresh game")
	ui.close()
	expect(Localization.find_missing_keys().is_empty(), "RU and EN strings both registered")
	print("DOMINO: %d checks, %d failed" % [checks, fails])
	get_tree().quit(fails)
