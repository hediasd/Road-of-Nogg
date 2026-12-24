## The small picture of a spell's area: the 3 x 5 grid of one side as three
## lines of five, as a team sees the side across from it: the front row is the
## bottom line, lane 0 the left column. The look is the user's autotile set in
## `assets/ui/arc_spell_icons.png`; this file only picks a tile for each square
## by which of its neighbours the spell also hits.
extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const SHEET := preload("res://assets/ui/arc_spell_icons.png")
## The set's top left in the sheet, and the side of one tile, in pixels.
const ORIGIN := Vector2i(80, 0)
const CELL := 8
const SIZE := Vector2i(Grid.LANES * CELL, Grid.DEPTH * CELL)

const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const EMPTY := Vector2i(2, 0)
## The big diamond: the tile the spell is aimed at, and no other.
const AIMED := Vector2i(3, 0)
## Where every action is pictured as aimed, the middle of the grid.
const CENTRE := Vector2i(Grid.DEPTH / 2, Grid.LANES / 2)
## The set's tile for each combination of joined sides, but for a square joined
## on all four: `parts` puts that one together from the halves of two of these.
const JOINED := {
	UP | RIGHT | DOWN: Vector2i(0, 0), RIGHT | DOWN | LEFT: Vector2i(1, 0),
	UP | RIGHT | LEFT: Vector2i(0, 1), UP | DOWN | LEFT: Vector2i(1, 1), RIGHT | LEFT: Vector2i(2, 1),
	UP | DOWN: Vector2i(3, 1),
	UP: Vector2i(0, 2), DOWN: Vector2i(1, 2), RIGHT | DOWN: Vector2i(2, 2), DOWN | LEFT: Vector2i(3, 2),
	RIGHT: Vector2i(0, 3), LEFT: Vector2i(1, 3), UP | RIGHT: Vector2i(2, 3), UP | LEFT: Vector2i(3, 3),
}


## The sides on which `tile` joins another of `tiles`.
static func joins(tiles: Array, tile: Vector2i) -> int:
	# The line above is one row deeper.
	return (UP if tiles.has(tile + Vector2i(1, 0)) else 0) | (DOWN if tiles.has(tile - Vector2i(1, 0)) else 0) \
		| (RIGHT if tiles.has(tile + Vector2i(0, 1)) else 0) | (LEFT if tiles.has(tile - Vector2i(0, 1)) else 0)


## The pieces of the picture, `{"at", "tile", "from", "rows"}`: `rows` pixel rows
## of the set's `tile`, from its row `from` on, for the square whose top left is
## `at`. The drawing and the probe both read this.
static func parts(tiles: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tile in Grid.all_tiles():
		var at := Vector2i(tile.y, Grid.DEPTH - 1 - tile.x) * CELL
		var sides := joins(tiles, tile)
		if not tiles.has(tile):
			out.append({"at": at, "tile": EMPTY, "from": 0, "rows": CELL})
		elif tile == CENTRE:
			out.append({"at": at, "tile": AIMED, "from": 0, "rows": CELL})
		elif JOINED.has(sides):
			out.append({"at": at, "tile": JOINED[sides], "from": 0, "rows": CELL})
		else:
			out.append({"at": at, "tile": JOINED[UP | RIGHT | LEFT], "from": 0, "rows": CELL / 2})
			out.append({"at": at, "tile": JOINED[RIGHT | DOWN | LEFT], "from": CELL / 2, "rows": CELL / 2})
	return out


## Draws the grid with its top left at `at`, the squares of `tiles` (depth, lane) lit.
static func draw(canvas: CanvasItem, at: Vector2i, tiles: Array, alpha: float) -> void:
	for part in parts(tiles):
		var row := Vector2i(0, part["from"])
		var size := Vector2i(CELL, part["rows"])
		canvas.draw_texture_rect_region(SHEET, Rect2(at + part["at"] + row, size),
			Rect2(ORIGIN + part["tile"] * CELL + row, size), Color(1, 1, 1, alpha))
