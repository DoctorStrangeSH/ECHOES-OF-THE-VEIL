extends Node
## Application root and scene-flow boundary. Owns the World container
## (locations are swapped in and out here), the persistent HUD and pause
## menu, and the menu layer. Registers itself with SceneFlow.

@onready var world: Node2D = $World
@onready var menu_layer: CanvasLayer = $MenuLayer
@onready var hud: Hud = $Hud
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var journal: JournalScreen = $Journal
@onready var inventory: InventoryScreen = $Inventory
@onready var work: WorkScreen = $Work
@onready var repair: RepairMinigame = $Repair
@onready var epilogue: EpilogueScreen = $Epilogue
var sport: SportMinigame
var postcards: PostcardWalk
var domino: DominoTable
var cards: CardTable
var city_map: MapScreen
var world_map: WorldMapScreen
var fishing: FishingMinigame


func _ready() -> void:
	add_child(WaitMenu.new())
	sport = SportMinigame.new()
	add_child(sport)
	cards = CardTable.new()
	add_child(cards)
	domino = DominoTable.new()
	domino.name = "DominoTable"
	add_child(domino)
	postcards = PostcardWalk.new()
	postcards.name = "Postcards"
	postcards.hud = hud
	add_child(postcards)
	city_map = MapScreen.new()
	add_child(city_map)
	world_map = WorldMapScreen.new()
	add_child(world_map)
	fishing = FishingMinigame.new()
	add_child(fishing)
	var character := CharacterScreen.new()
	character.name = "CharacterScreen"
	add_child(character)
	var menu := GameMenu.new()
	menu.name = "GameMenu"
	menu.setup(self)
	add_child(menu)
	add_child(SeedMenu.new())
	add_child(CookMenu.new())
	UiTheme.apply_cursors(get_window())
	get_window().size_changed.connect(func() -> void: UiTheme.apply_cursors(get_window()))
	pause_menu.setup(hud)
	journal.setup(hud)
	SceneFlow.register_root(self)
	SceneFlow.location_entered.connect(_resume_pending_epilogue)
	EventHub.screen_requested.connect(_on_screen_requested)
	Journal.case_changed.connect(func(_c: StringName) -> void: _queue_chronicle())
	EventHub.flag_changed.connect(func(f: StringName, _v: Variant) -> void:
		if f != Chronicle.SEEN_FLAG:
			_queue_chronicle())
	SceneFlow.show_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not GameState.is_playing or SceneFlow.is_transitioning or get_tree().paused or epilogue.is_open():
		return
	if event.is_action_pressed(&"quick_save") and not hud.dialogue_open:
		get_viewport().set_input_as_handled()
		SaveService.save_game()
	elif event.is_action_pressed(&"quick_load"):
		get_viewport().set_input_as_handled()
		if SaveService.has_save():
			SaveService.load_game()
		else:
			EventHub.toast_requested.emit(tr("TOAST_NO_SAVE"))


## Opens a work/trade screen once any running conversation has finished.
func _on_screen_requested(screen: String) -> void:
	if DialogueService.is_active:
		await DialogueService.dialogue_ended
		await get_tree().process_frame
	if screen == "train:gym":
		_train(60, 25, "GYM_TRAINED")
	elif screen == "train:gym_cardio":
		_train(30, 10, "GYM_CARDIO_DONE", &"gym.ran")
	elif screen == "train:gym_bag":
		_train(45, 18, "GYM_BAG_DONE", &"gym.boxed")
	elif screen.begins_with("club:"):
		var loc := SceneFlow.current_location as Location
		var which := screen.trim_prefix("club:")
		if loc != null and is_instance_valid(loc.player) and not loc.player.driving and not SceneFlow.is_transitioning and ClubDrill.available(which) and not loc.has_node("ClubDrill"):
			var drill := ClubDrill.new()
			drill.name = "ClubDrill"
			loc.add_child(drill)
			drill.start(loc, which)
	elif screen == "cook":
		CookMenu.instance.open()
	elif screen == "map:travel":
		city_map.open(true)
	elif screen == "world:travel":
		world_map.open()
	elif screen == "world:drive":
		world_map.open("car")
	elif screen == "world:ferry":
		world_map.open("ferry")
	elif screen == "world:air":
		world_map.open("air")
	elif screen == "world:plane":
		world_map.open("plane")
	elif screen == "drive":
		var pl := get_tree().get_first_node_in_group(&"player") as Player
		if pl != null and SceneFlow.open_world != null:
			GameState.set_flag(&"car.away")
			pl.start_driving()
		else:
			CityMap.driving = true
			city_map.open(true)
	elif screen == "map:drive":
		if WorldMap.city_of(GameState.current_scene_id) != WorldMap.HOME:
			world_map.open("car")  # out of town the car only knows the coast road
		else:
			CityMap.driving = true
			city_map.open(true)
	elif screen.begins_with("fish:"):
		fishing.start(screen.trim_prefix("fish:"))
	elif screen == "match:football":
		var loc := SceneFlow.current_location
		if not ParkSports.rival_here(&"park_keeper"):
			EventHub.toast_requested.emit(tr("PARK_GAME_LATER"))
		elif loc != null and is_instance_valid(loc.player) and not loc.player.driving and loc.find_children("*", "FootballMatch", true, false).is_empty():
			var m := FootballMatch.new()
			loc.add_child(m)
			m.start(loc)
	elif screen.begins_with("photo:"):
		if not SceneFlow.is_transitioning and not get_tree().paused:
			if screen == "photo:board" and GameState.current_scene_id == &"market_street":
				postcards.board()
			elif screen == "photo:exhibit" and GameState.current_scene_id == &"cafe":
				postcards.exhibit()
			else:
				postcards.take(screen.trim_prefix("photo:"))
	elif screen == "greyford_notice":
		if GameState.current_scene_id == &"market_street" and not SceneFlow.is_transitioning:
			GreyfordNotice.read()
	elif screen == "table:domino":
		if GameState.current_scene_id == &"cafe" and not SceneFlow.is_transitioning:
			domino.start()
	elif screen.begins_with("cards:"):
		cards.start(screen.trim_prefix("cards:"))
	elif screen.begins_with("sport:"):
		var loc := SceneFlow.current_location
		var named := screen == "sport:hoops_challenge"
		if loc != null and not loc.find_children("*", "FootballMatch", true, false).is_empty():
			return
		if not ParkSports.outdoor_open() or (named and not ParkSports.rival_here(&"kid_hoops")) or (screen == "sport:football" and not ParkSports.rival_here(&"park_keeper")):
			EventHub.toast_requested.emit(tr("PARK_GAME_LATER"))
		else:
			sport.start("basketball" if named else screen.trim_prefix("sport:"), named)
	elif screen.begins_with("repair:"):
		repair.start(StringName(screen.trim_prefix("repair:")))
	elif screen == "epilogue":
		_play_epilogue()
	else:
		work.open(screen)


func _resume_pending_epilogue(scene_id: StringName) -> void:
	if scene_id == &"the_anchor" and GameState.has_flag(&"ending.epilogue_pending"):
		_play_epilogue()


func _play_epilogue() -> void:
	if epilogue.is_open() or SceneFlow.is_transitioning:
		return
	epilogue.open()
	await epilogue.finished
	# Persist the actual morning checkpoint, not an exhausted ending in the Anchor.
	# Until the return finishes, a restart can still replay the committed epilogue.
	WorldClock.sleep_until_hour(8)
	SceneFlow.travel(&"rented_room", &"bed")
	await SceneFlow.transition_finished
	GameState.clear_flag(&"ending.epilogue_pending")
	SaveService.save_game()


var _chronicle_queued := false


## A new page of the Chronicle gets a quiet toast, once things settle.
func _queue_chronicle() -> void:
	if _chronicle_queued:
		return
	_chronicle_queued = true
	await get_tree().create_timer(0.5, true).timeout
	while DialogueService.is_active:
		await DialogueService.dialogue_ended
	_chronicle_queued = false
	# The opening page needs no toast: the controls card is up and the
	# player has not opened the journal yet. Later pages do.
	if Chronicle.check_new() and GameState.has_flag(&"ui.controls_seen"):
		EventHub.toast_requested.emit(tr("CHRON_TOAST_NEW"))


func show_menu(menu: Node) -> void:
	hide_menu()
	menu_layer.add_child(menu)


func hide_menu() -> void:
	for child in menu_layer.get_children():
		child.queue_free()


## All three stations share one training slot per day.
func _train(minutes: int, xp: int, result_key: String, discipline: StringName = &"") -> void:
	if GameState.current_scene_id != &"gym" or SceneFlow.is_transitioning:
		return
	if WorldClock.minute_of_day < 6 * 60 or WorldClock.minute_of_day + minutes > 22 * 60:
		EventHub.toast_requested.emit(tr("GYM_CLOSING"))
		return
	var flag := &"gym.trained_day"
	if int(GameState.get_flag(flag, -1)) == WorldClock.day:
		EventHub.toast_requested.emit(tr("GYM_ALREADY"))
		return
	GameState.set_flag(flag, WorldClock.day)
	WorldClock.advance_minutes(minutes)
	Progression.add_xp(xp)
	EventHub.toast_requested.emit(tr(result_key))
	if discipline == &"gym.ran":
		GameState.set_flag(&"gym.ran")
	elif discipline == &"gym.boxed":
		GameState.set_flag(&"gym.boxed")
	if GameState.has_flag(&"gym.ran") and GameState.has_flag(&"gym.boxed") and Journal.case_stage(&"case_last_round") == &"practice":
		Journal.set_case_stage(&"case_last_round", &"return")
