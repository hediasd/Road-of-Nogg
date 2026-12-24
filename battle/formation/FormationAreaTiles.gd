## The small picture of a spell's area: the 3 x 5 grid of one side as three
## lines of five, as a team sees the side across from it: the front row is the
## bottom line, lane 0 the left column. The look is the user's, painted in
## `assets/ui/arc_spell_icons.png`; `ui/SpellIconSheet.gd` says where on it the set
## is, and this file only picks a tile for each square
## by which of its neighbours the spell also hits.
##
## The set starts at ORIGIN, 8 x 8 a tile, and is shown SCALE times as large. Its first four columns and rows are
## laid out as the shapes they make, so they can be painted as such:
##
##   a 3 x 3 area      a lane
##   a row             a square on its own
##
## Right of them, past an empty column: the aimed tile, and two lines below it a
## square the spell does not hit.
##
## Every so often a light crosses the picture. The whole set stands a second time
## at LIT, as it looks fully lit, and the light itself is painted at LIGHT: its
## shape is where the lit tiles show, half of them where it is half see-through.
## `area_light.gdshader` puts the three together; `light_at` moves the light.
extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const Icons = preload("res://ui/SpellIconSheet.gd")
const SHEET := Icons.TEXTURE
## The set's top left in the sheet, and the side of one tile, in pixels.
const ORIGIN := Icons.AREA
const CELL := 8
## The set again, fully lit, and the light that crosses the picture.
const LIT := Icons.AREA_LIT
const LIGHT := Icons.AREA_LIGHT
## The whole picture as painted; how much larger it is shown, the art itself
## untouched; and the room it takes.
const ART := Vector2i(Grid.LANES * CELL, Grid.DEPTH * CELL)
const SCALE := 1.5
const SIZE := Vector2i(ART * SCALE)

const LIGHT_SHADER := preload("res://battle/formation/area_light.gdshader")
## The light comes FIRST seconds after a picture appears, then every EVERY seconds,
## and moves at SPEED art pixels a second, in whole pixels.
const FIRST := 0.6
const EVERY := 4.0
const SPEED := 64.0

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


## How many art pixels right of the picture's left edge the light's own is, `seconds`
## after the picture appeared. Before and after it crosses, it is outside.
static func light_at(seconds: float) -> int:
	var t := fmod(seconds, EVERY) - FIRST
	return clampi(floori(t * SPEED) - LIGHT.size.x, -LIGHT.size.x, ART.x)


# --- One canvas's picture -----------------------------------------------------

## The picture is drawn on a canvas item of its own, which has the light's shader.
## One canvas shows one picture at a time.
var _canvas: CanvasItem
var _item := RID()
var _material := ShaderMaterial.new()


func _init(canvas: CanvasItem) -> void:
	_canvas = canvas
	_material.shader = LIGHT_SHADER
	_material.set_shader_parameter("twin", LIT - ORIGIN)
	_material.set_shader_parameter("scale", SCALE)
	_material.set_shader_parameter("light", Vector4i(LIGHT.position.x, LIGHT.position.y, LIGHT.size.x, LIGHT.size.y))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _item.is_valid():
		RenderingServer.free_rid(_item)


## Clears the last draw's picture.
func begin() -> void:
	if _item.is_valid():
		RenderingServer.canvas_item_clear(_item)


## Draws the grid with its top left at `at`, the squares of `tiles` (depth, lane)
## lit, and the light `light` art pixels from its left edge (see `light_at`).
func draw(at: Vector2i, tiles: Array, light: int, alpha: float) -> void:
	if not _item.is_valid():
		_item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_item, _canvas.get_canvas_item())
		RenderingServer.canvas_item_set_material(_item, _material.get_rid())
	_material.set_shader_parameter("picture_at", Vector2(at))
	_material.set_shader_parameter("light_x", light)
	for part in parts(tiles):
		RenderingServer.canvas_item_add_texture_rect_region(_item, Rect2(Vector2(at) + Vector2(part["at"]) * SCALE, Vector2(CELL, CELL) * SCALE),
			SHEET.get_rid(), Rect2(ORIGIN + part["tile"] * CELL, Vector2(CELL, CELL)), Color(1, 1, 1, alpha))
