class_name FloodWater
extends Node2D
## Water that rises over an arena (the Archivist of Floods). Position is the
## arena's top-left corner. `level` is the share of the arena under water,
## measured from the bottom. Islands (local rects: stacks of files, pallets)
## stay dry. In the water the player wades at half speed; deep water hurts.

const DEEP := 0.5
const TICK := 1.4
const SURFACE := preload("res://assets/original/flood-surface.png")

var size := Vector2(360, 170)
var islands: Array[Rect2] = []
var level := 0.0
var target := 0.0
var rise_speed := 0.6  # share of the arena per second
var _tick := 0.0
var _player_in := false


func set_target(t: float, speed: float = 0.6) -> void:
	target = clampf(t, 0.0, 1.0)
	rise_speed = speed


func water_top() -> float:
	return size.y * (1.0 - level)


func is_wet(local: Vector2) -> bool:
	if local.x < 0.0 or local.x > size.x or local.y > size.y or local.y < water_top():
		return false
	for r in islands:
		if r.has_point(local):
			return false
	return true


func _process(delta: float) -> void:
	level = move_toward(level, target, rise_speed * delta)
	queue_redraw()
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null:
		return
	var wet := level > 0.02 and is_wet(player.global_position - global_position)
	if wet != _player_in:
		_player_in = wet
		player.wading = 0.5 if wet else 1.0
		if wet:
			Sfx.play(&"step_in", 0.1, -6.0)
	if wet and level >= DEEP:
		_tick -= delta
		if _tick <= 0.0:
			_tick = TICK
			player.hurtbox.receive(1, player.global_position + Vector2(0, -6), 0.0)
	else:
		_tick = TICK * 0.5


func _exit_tree() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player if is_inside_tree() else null
	if player != null:
		player.wading = 1.0


## Geometry shared by the visual and the rules: each dry island punches a
## hole in the water, rather than getting a pale rectangle painted on it.
func surface_rects() -> Array[Rect2]:
	var regions: Array[Rect2] = []
	if level <= 0.02:
		return regions
	var top := water_top()
	regions.append(Rect2(0, top, size.x, size.y - top))
	for island in islands:
		var remain: Array[Rect2] = []
		for piece in regions:
			var cut := piece.intersection(island)
			if not cut.has_area():
				remain.append(piece)
				continue
			for r: Rect2 in [
				Rect2(piece.position, Vector2(piece.size.x, cut.position.y - piece.position.y)),
				Rect2(Vector2(piece.position.x, cut.end.y), Vector2(piece.size.x, piece.end.y - cut.end.y)),
				Rect2(Vector2(piece.position.x, cut.position.y), Vector2(cut.position.x - piece.position.x, cut.size.y)),
				Rect2(Vector2(cut.end.x, cut.position.y), Vector2(piece.end.x - cut.end.x, cut.size.y)),
			]:
				if r.has_area():
					remain.append(r)
		regions = remain
	return regions


## The incoming high-water mark, shown only while the water is rising.
func incoming_water_top() -> float:
	return size.y * (1.0 - target) if target > level + 0.02 else -1.0


func _draw() -> void:
	var incoming_top := incoming_water_top()
	if incoming_top >= 0.0:
		# Cyan dashed waterline, distinct in both shape and hue from the
		# circular seal. Make the two lines distinguishable near high tide.
		var tint := Color(0.55, 0.94, 1.0, 0.82)
		for x in range(0, ceili(size.x), 12):
			var start := Vector2(float(x), incoming_top)
			var keep_dry := false
			for island in islands:
				if Rect2(start, Vector2(8, 2)).intersects(island):
					keep_dry = true
					break
			if not keep_dry:
				draw_line(start, Vector2(minf(x + 8.0, size.x), incoming_top), tint, 1.5)
	var tile := SURFACE.get_size()
	var alpha := 1.0 if level >= DEEP else 0.76
	for piece in surface_rects():
		# Clip whole raster tiles to the wet parts; world-relative phase prevents
		# the pattern from jumping as the front moves past a dry island.
		for y in range(floori(piece.position.y / tile.y), ceili(piece.end.y / tile.y)):
			for x in range(floori(piece.position.x / tile.x), ceili(piece.end.x / tile.x)):
				var tile_pos := Vector2(x, y) * tile
				var crop := piece.intersection(Rect2(tile_pos, tile))
				if crop.has_area():
					draw_texture_rect_region(SURFACE, crop, Rect2(crop.position - tile_pos, crop.size),
						Color(1.0, 1.0, 1.0, alpha))
		if is_equal_approx(piece.position.y, water_top()):
			var wave := Rect2(piece.position, Vector2(piece.size.x, minf(1, piece.size.y)))
			draw_rect(wave, Color(0.52, 0.67, 0.74, 0.55))
