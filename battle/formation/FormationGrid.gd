## Static geometry of one side's 3x5 formation grid, and the area shapes that
## spells cover on it. A tile is Vector2i(depth, lane): depth 0 is the front row
## (nearest the enemy), 2 the back; lane 0 to 4.
extends RefCounted

const DEPTH := 3
const LANES := 5
const SHAPES := ["lane", "row", "cross", "square2", "square3", "big_cross", "row_pair", "all"]
const SHARES := {"lane": 0.85, "row": 0.85, "cross": 0.85, "square2": 0.85, "square3": 0.7, "big_cross": 0.7, "row_pair": 0.7, "all": 0.6}


static func contains(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.x < DEPTH and tile.y >= 0 and tile.y < LANES


static func all_tiles() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for depth in DEPTH:
		for lane in LANES:
			result.append(Vector2i(depth, lane))
	return result


static func neighbours(tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for step in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var next: Vector2i = tile + step
		if contains(next):
			result.append(next)
	return result


## The shape's tiles on the grid, depth first, then lane.
static func tiles(shape: String, aim: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not SHAPES.has(shape):
		push_error("FormationGrid: unknown shape '%s'" % shape)
		return result
	var d_lo := aim.x
	var d_hi := aim.x
	var l_lo := aim.y
	var l_hi := aim.y
	match shape:
		"square2":
			d_lo = clampi(aim.x, 0, DEPTH - 2)
			d_hi = d_lo + 1
			l_lo = clampi(aim.y, 0, LANES - 2)
			l_hi = l_lo + 1
		"row_pair":
			d_lo = clampi(aim.x, 0, DEPTH - 2)
			d_hi = d_lo + 1
	for tile in all_tiles():
		var inside := false
		match shape:
			"lane":
				inside = tile.y == aim.y
			"row":
				inside = tile.x == aim.x
			"cross":
				inside = absi(tile.x - aim.x) + absi(tile.y - aim.y) <= 1
			"square3":
				inside = absi(tile.x - aim.x) <= 1 and absi(tile.y - aim.y) <= 1
			"big_cross":
				inside = tile.x == aim.x or tile.y == aim.y
			"square2":
				inside = tile.x >= d_lo and tile.x <= d_hi and tile.y >= l_lo and tile.y <= l_hi
			"row_pair":
				inside = tile.x >= d_lo and tile.x <= d_hi
			"all":
				inside = true
		if inside:
			result.append(tile)
	return result


static func load_spells(path := "res://data/formation_spells.json") -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("FormationGrid: cannot open %s" % path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not (parsed as Dictionary).get("SPELLS") is Dictionary:
		push_error("FormationGrid: %s has no SPELLS object" % path)
		return {}
	return parsed["SPELLS"]
