class_name DominoRound
extends RefCounted
## Double-six block dominoes. A daily deal of seven each; the rest stay out.
## An oriented Vector2i is a tile. The board chain always agrees end-to-end.
const LEFT := -1
const RIGHT := 1
const YOU := 0
const OPPONENT := 1
enum Outcome { PLAYING, WIN, LOSS, DRAW }

var hands: Array = [[], []]
var board: Array[Vector2i] = []
var turn := YOU
var passes := 0
var outcome := Outcome.PLAYING
var last_play := Vector2i(-1, -1)
var style := 0
var blocked := false


func deal(day: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 692419 + day * 6451
	var tiles: Array[Vector2i] = []
	for a in 7:
		for b in range(a, 7):
			tiles.append(Vector2i(a, b))
	for i in range(tiles.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var prev := tiles[i]
		tiles[i] = tiles[j]
		tiles[j] = prev
	hands = [tiles.slice(0, 7), tiles.slice(7, 14)]
	hands[YOU].sort_custom(func(l: Vector2i, r: Vector2i) -> bool: return l.x * 7 + l.y < r.x * 7 + r.y)
	board.clear()
	turn = YOU if day % 2 == 1 else OPPONENT
	style = posmod(day, 3)
	passes = 0
	outcome = Outcome.PLAYING
	last_play = Vector2i(-1, -1)
	blocked = false


func ends() -> Vector2i:
	if board.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(board.front().x, board.back().y)


func sides_for(tile: Vector2i) -> PackedInt32Array:
	var result := PackedInt32Array()
	if board.is_empty():
		return PackedInt32Array([RIGHT])
	var ends_now := ends()
	if (ends_now.x == tile.x or ends_now.x == tile.y) and ends_now.x != ends_now.y:
		result.append(LEFT)
	if ends_now.y == tile.x or ends_now.y == tile.y:
		result.append(RIGHT)
	return result


func has_move(side: int) -> bool:
	for tile: Vector2i in hands[side]:
		if not sides_for(tile).is_empty():
			return true
	return false


func play(side: int, index: int, end: int) -> bool:
	if outcome != Outcome.PLAYING or side != turn or index < 0 or index >= hands[side].size():
		return false
	var tile: Vector2i = hands[side][index]
	if not end in sides_for(tile):
		return false
	last_play = tile
	var ends_now := ends()
	if end == LEFT:
		board.push_front(tile if tile.y == ends_now.x else Vector2i(tile.y, tile.x))
	else:
		board.push_back(tile if board.is_empty() or tile.x == ends_now.y else Vector2i(tile.y, tile.x))
	hands[side].remove_at(index)
	passes = 0
	if hands[side].is_empty():
		outcome = Outcome.WIN if side == YOU else Outcome.LOSS
	else:
		turn = 1 - side
	return true


func skip(side: int) -> bool:
	if outcome != Outcome.PLAYING or side != turn or has_move(side):
		return false
	last_play = Vector2i(-1, -1)
	passes += 1
	if passes == 2:
		blocked = true
		var you := pips(YOU)
		var them := pips(OPPONENT)
		outcome = Outcome.DRAW if you == them else (Outcome.WIN if you < them else Outcome.LOSS)
	else:
		turn = 1 - side
	return true


func pips(side: int) -> int:
	var total := 0
	for tile: Vector2i in hands[side]:
		total += tile.x + tile.y
	return total


func rival_move() -> bool:
	if outcome != Outcome.PLAYING or turn != OPPONENT:
		return false
	var best_index := -1
	var best_end := RIGHT
	var best_score := -999
	var ends_now := ends()
	# Only reads the rival's own hand and the visible board. Three table
	# styles prefer shedding pips, retaining follow-ups, or sealing an end.
	for i in hands[OPPONENT].size():
		var tile: Vector2i = hands[OPPONENT][i]
		for end in sides_for(tile):
			var old := ends_now.x if end == LEFT else ends_now.y
			var new_end := tile.y if tile.x == old else tile.x
			var other_end := ends_now.y if end == LEFT else ends_now.x
			var continuations := 0
			for j in hands[OPPONENT].size():
				if j == i:
					continue
				var next: Vector2i = hands[OPPONENT][j]
				continuations += int(new_end in [next.x, next.y] or other_end in [next.x, next.y])
			var visible_matches := 0
			for past: Vector2i in board:
				visible_matches += int(past.x == new_end) + int(past.y == new_end)
			var score := 2 * (tile.x + tile.y) + continuations
			if style == 1:
				score += 4 * continuations
			elif style == 2:
				score += 3 * visible_matches + 3 * int(tile.x == tile.y)
			if score > best_score:
				best_index = i
				best_end = end
				best_score = score
	return skip(OPPONENT) if best_index < 0 else play(OPPONENT, best_index, best_end)
