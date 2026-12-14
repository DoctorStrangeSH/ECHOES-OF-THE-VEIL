extends SubViewport
## A view of the actual Greyford harbour, not a separate illustration.
## Read the map and its visible props, but never start a second world,
## register residents, run traffic, or change the campaign clock here.
const HARBOUR := "res://scenes/locations/greyford_harbour.tscn"
const FRAME := Vector2i(480, 270)
const PIER_WATCH := Vector2(335, 164)

func _ready() -> void:
	size = FRAME
	own_world_3d = false
	world_2d = World2D.new()
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	gui_disable_input = true
	canvas_item_default_texture_filter = SubViewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

	var stage := Node2D.new()
	stage.name = "HarbourDiorama"
	stage.position = Vector2(-14, -20)
	add_child(stage)

	# Instantiate off-tree; Location._ready() must never run for this view.
	var source := (load(HARBOUR) as PackedScene).instantiate()
	var ground := source.get_node("Ground") as TilePainter
	ground.owner = null
	source.remove_child(ground)
	ground.name = "SceneryGround"
	ground.collision_enabled = false
	stage.add_child(ground)
	_render_props(source.get_node("FloorDecor"), stage)

	var waterfront := Node2D.new()
	waterfront.name = "WaterfrontProps"
	waterfront.y_sort_enabled = true
	stage.add_child(waterfront)
	_render_props(source.get_node("Entities"), waterfront)
	source.free()

	var watcher := LayeredCharacterSprite.new()
	watcher.position = PIER_WATCH
	var outfit := CharacterAppearance.new()
	outfit.premade = "Premade_Character_07"
	watcher.appearance = outfit
	watcher.direction = LayeredCharacterSprite.Dir.UP
	waterfront.add_child(watcher)

	var dusk := CanvasModulate.new()
	dusk.color = Color("#8794ad")
	stage.add_child(dusk)

func _render_props(container: Node, stage: Node2D) -> void:
	for child in container.get_children():
		var prop := child as WorldProp
		if prop == null or not prop.visible or prop.get_child_count() > 0:
			continue
		var art := prop.prop_texture()
		var crop := art != null and prop.region.has_area()
		if art == null:
			art = AssetLibrary.placeholder(prop.placeholder_size, prop.placeholder_color)
		var spr := Sprite2D.new()
		spr.name = prop.name
		spr.texture = art
		spr.centered = false
		spr.position = prop.position
		spr.flip_h = prop.flip_h
		spr.region_enabled = crop
		spr.region_filter_clip_enabled = crop
		if crop:
			spr.region_rect = prop.region
		var bb := prop.region.size if crop else art.get_size()
		spr.offset = Vector2(-floorf(bb.x / 2.0), -bb.y) + prop.draw_offset
		stage.add_child(spr)
		if prop.light_color.a > 0.0:
			var light := Lighting.make_light(prop.light_color, prop.light_radius)
			light.remove_from_group(&"lamp_lights")
			light.position = prop.light_offset
			spr.add_child(light)
