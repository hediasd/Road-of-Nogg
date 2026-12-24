## The small picture of a spell's area: the 3 x 5 grid of one side as three
## lines of five, as a team sees the side across from it: the front row is the
## bottom line, lane 0 the left column. The look is the user's autotile set in
## `assets/ui/arc_spell_icons.png`; this file only picks a tile for each square
## by which of its neighbours the spell also hits.
extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const SHEET := preload("res://assets/ui/arc_spell_icons.png")
## The set's top left in the sheet, and the side of one tile, in pixels.
const ORIGIN := Vector2i(80, 8)
const CELL := 6
const SIZE := Vector2i(Grid.LANES * CELL, Grid.DEPTH * CELL)

const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const EMPTY := Vector2i(2, 0)
## The set's tile for each combination of joined sides. It has none for a
## square on its own: `draw` puts that one together from two of these.
const JOINED := {
	UP | RIGHT | DOWN: Vector2i(0, 0), RIGHT | DOWN | LEFT: Vector2i(1, 0), UP | RIGHT | DOWN | LEFT: Vector2i(3, 0),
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


## Draws the grid with its top left at `at`, the squares of `tiles` (depth, lane) lit.
static func draw(canvas: CanvasItem, at: Vector2i, tiles: Array, alpha: float) -> void:
	for tile in Grid.all_tiles():
		var to := at + Vector2i(tile.y, Grid.DEPTH - 1 - tile.x) * CELL
		if not tiles.has(tile):
			_part(canvas, to, EMPTY, 0, CELL, alpha)
			continue
		var sides := joins(tiles, tile)
		if sides != 0:
			_part(canvas, to, JOINED[sides], 0, CELL, alpha)
		else:
			# The closed half of each of the two end pieces.
			_part(canvas, to, JOINED[DOWN], 0, CELL / 2, alpha)
			_part(canvas, to, JOINED[UP], CELL / 2, CELL / 2, alpha)


## `rows` pixel rows of a tile, from its row `from` on.
static func _part(canvas: CanvasItem, to: Vector2i, tile: Vector2i, from: int, rows: int, alpha: float) -> void:
	canvas.draw_texture_rect_region(SHEET, Rect2(to.x, to.y + from, CELL, rows),
		Rect2(ORIGIN.x + tile.x * CELL, ORIGIN.y + tile.y * CELL + from, CELL, rows), Color(1, 1, 1, alpha))
