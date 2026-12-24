## The small picture of a spell's area: the 3 x 5 grid of one side as three
## lines of five, as a team sees the side across from it: the front row is the
## bottom line, lane 0 the left column. The look is the user's, painted in
## `assets/ui/arc_spell_icons.png`; this file only picks a tile for each square
## by which of its neighbours the spell also hits.
##
## The set starts at ORIGIN, 8 x 8 a tile. Its first four columns and rows are
## laid out as the shapes they make, so they can be painted as such:
##
##   a 3 x 3 area      a lane
##   a row             a square on its own
##
## Right of them, past an empty column: the aimed tile, and two lines below it a
## square the spell does not hit.
extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const SHEET := preload("res://assets/ui/arc_spell_icons.png")
## The set's top left in the sheet, and the side of one tile, in pixels.
const ORIGIN := Vector2i(0, 64)
const CELL := 8
const SIZE := Vector2i(Grid.LANES * CELL, Grid.DEPTH * CELL)

const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const EMPTY := Vector2i(5, 2)
## The big diamond: the tile the spell is aimed at, and no other.
const AIMED := Vector2i(5, 0)
## Where every action is pictured as aimed, the middle of the grid.
const CENTRE := Vector2i(Grid.DEPTH / 2, Grid.LANES / 2)
## The set's tile for each combination of joined sides.
const JOINED := {
	RIGHT | DOWN: Vector2i(0, 0), RIGHT | DOWN | LEFT: Vector2i(1, 0), DOWN | LEFT: Vector2i(2, 0),
	UP | RIGHT | DOWN: Vector2i(0, 1), UP | RIGHT | DOWN | LEFT: Vector2i(1, 1), UP | DOWN | LEFT: Vector2i(2, 1),
	UP | RIGHT: Vector2i(0, 2), UP | RIGHT | LEFT: Vector2i(1, 2), UP | LEFT: Vector2i(2, 2),
	DOWN: Vector2i(3, 0), UP | DOWN: Vector2i(3, 1), UP: Vector2i(3, 2),
	RIGHT: Vector2i(0, 3), RIGHT | LEFT: Vector2i(1, 3), LEFT: Vector2i(2, 3), 0: Vector2i(3, 3),
}


## The sides on which `tile` joins another of `tiles`.
static func joins(tiles: Array, tile: Vector2i) -> int:
	# The line above is one row deeper.
	return (UP if tiles.has(tile + Vector2i(1, 0)) else 0) | (DOWN if tiles.has(tile - Vector2i(1, 0)) else 0) \
		| (RIGHT if tiles.has(tile + Vector2i(0, 1)) else 0) | (LEFT if tiles.has(tile - Vector2i(0, 1)) else 0)


## The tiles of the picture: `{"at", "tile"}` for each square, `at` its top left
## and `tile` its place in the set. The drawing and the probe both read this.
static func parts(tiles: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tile in Grid.all_tiles():
		var shown: Vector2i = EMPTY if not tiles.has(tile) else (AIMED if tile == CENTRE else JOINED[joins(tiles, tile)])
		out.append({"at": Vector2i(tile.y, Grid.DEPTH - 1 - tile.x) * CELL, "tile": shown})
	return out


## Draws the grid with its top left at `at`, the squares of `tiles` (depth, lane) lit.
static func draw(canvas: CanvasItem, at: Vector2i, tiles: Array, alpha: float) -> void:
	for part in parts(tiles):
		canvas.draw_texture_rect_region(SHEET, Rect2(at + part["at"], Vector2(CELL, CELL)),
			Rect2(ORIGIN + part["tile"] * CELL, Vector2(CELL, CELL)), Color(1, 1, 1, alpha))
