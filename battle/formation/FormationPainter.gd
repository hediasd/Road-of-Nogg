## Things to put on a pixel-canvas window, as plain data, and the painter that
## draws them. A window builds a list of items and draws that same list, so a
## probe that reads the list checks what is drawn.
##
## Every item has `window` (the window it belongs to), `rect` (what it covers) and
## one of:
## - `text`, as shown now: with `full`, `cut`, `scroll` and `width` (see
##   `FormationMarquee.fit`), `color`, `font`, `size` and `line_top`;
## - `cubes`: element cubes, `{"element", "at"}` each, from the sheet's `row`;
##   `ringed` holds the numbers of those with a white ring;
## - `tile`: an icon of the spell sheet, (column, row) counted in cells of `cell`
##   pixels, `px` wide, tinted `tint`;
## - `status`: the name of a status, shown as its icon, the sheet's `icon`th, tinted
##   `tint`; nothing says the name but `FormationStatusTip.gd`, under the mouse;
## - `grid`: the squares of a spell's area, with the `light` crossing it (see
##   `FormationAreaTiles.light_at`);
## - `arrow`: a small triangle, true for up, tinted `tint`;
## - `chevron`: the "becomes" sign between two bars, tinted `tint`.
## Whatever is in `options` is added to the item.

extends RefCounted

const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Sheet = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const AreaTiles = preload("res://battle/formation/FormationAreaTiles.gd")

const INK_SAMPLE := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789()'.,+-/"
## Whom a spell reaches, one ball each on the sheet's top row, 8 pixels apart: red for
## foes, green for allies, yellow for the caster alone.
const TARGET_BALLS := {"foe": 0, "foes": 0, "ally": 1, "allies": 1, "self": 2}
const BALL := 8

## The room a status icon takes: twice as large as painted beside the area, and in a
## row of the battle's list, where a pixel stays free above and below it.
const STATUS := 18
const STATUS_ROW := 12
## An element cube on the sheet. It is a pixel taller than the arc prototype reads,
## and starts that much above the prototype's place for it.
const CUBE := Vector2i(8, 9)
const CUBE_ABOVE := CUBE.y - Sheet.CUBE_SIZE

const ARROW := ["00100", "01110", "11111"]

static var _inks := {}
static var _window_box: StyleBoxTexture

var marquee: Marquee
## The status icons painted since `begin`, as their items.
var statuses: Array = []
var _area: AreaTiles
var _canvas: CanvasItem


func _init(canvas: CanvasItem) -> void:
	_canvas = canvas
	marquee = Marquee.new(canvas)
	_area = AreaTiles.new(canvas)


# --- Items --------------------------------------------------------------------


## A text whose line top is `at`. With `room` in the options it takes no more
## than that: a longer text is cut and scrolls, `seconds` after it appeared.
static func text_item(window: Rect2i, at: Vector2i, value: String, color: Color, font: Font, size: int,
		seconds: float, options: Dictionary = {}) -> Dictionary:
	var ink := ink_rows(font, size)
	var item := Marquee.fit(value, int(options.get("room", 1 << 20)), font, size, seconds)
	item.merge({"window": window, "full": value, "color": color, "font": font, "size": size, "line_top": at.y,
		"rect": Rect2i(at.x, at.y + ink.x, item["width"], ink.y - ink.x)})
	item.merge(options)
	return item


## Cubes in a row, `step` apart, centred on the text line whose top is `at`.
static func cubes_item(window: Rect2i, at: Vector2i, elements: Array, step: int = Sheet.TAB_CUBE_STEP,
		row: int = Sheet.ROW_CUBE, options: Dictionary = {}) -> Dictionary:
	var places: Array = range(elements.size()).map(func(k: int) -> Vector2i: return Vector2i(k * step, 0))
	return _placed_cubes(window, at, elements, places, row, options)


## The cubes a spell's Level calls for, as the action window's rows draw them: one
## to three, piled, for Levels II to IV; one hollow cube for Level I and none.
static func cluster_item(window: Rect2i, at: Vector2i, elements: Array, level: int,
		options: Dictionary = {}) -> Dictionary:
	return _placed_cubes(window, at, cost_elements(elements, level), Sheet.CLUSTER_LAYOUT[maxi(1, Sheet.pip_count(level))],
		cost_row(level), options)


## The element of each cube a spell costs; its own element once when it costs none.
static func cost_elements(elements: Array, level: int) -> Array:
	return range(maxi(1, Sheet.pip_count(level))).map(func(k: int) -> String:
		return "none" if elements.is_empty() else str(elements[k % elements.size()]))


static func cost_row(level: int) -> int:
	return Sheet.ROW_CUBE if Sheet.pip_count(level) > 0 else Sheet.ROW_HOLLOW


static func _placed_cubes(window: Rect2i, at: Vector2i, elements: Array, places: Array, row: int,
		options: Dictionary) -> Dictionary:
	var rect := Rect2i(at + places[0], CUBE)
	for place: Vector2i in places:
		rect = rect.merge(Rect2i(at + place, CUBE))
	var shift := Vector2i(0, Fonts.centred(at.y, rect.size.y) - rect.position.y)
	rect.position += shift
	var cubes: Array = []
	for k in elements.size():
		cubes.append({"element": str(elements[k]).to_lower(), "at": at + places[k] + shift})
	var item := {"window": window, "cubes": cubes, "row": row, "rect": rect}
	item.merge(options)
	return item


static func tile_item(window: Rect2i, at: Vector2i, tile: Vector2i, px: int, tint: Color,
		options: Dictionary = {}) -> Dictionary:
	var item := {"window": window, "tile": tile, "cell": Sheet.ICON_CELL, "px": px, "tint": tint,
		"rect": Rect2i(at, Vector2i(px, px))}
	item.merge(options, true)
	return item


## The ball of a target in TARGET_BALLS, centred on the text line whose top is `at`.
static func ball_item(window: Rect2i, at: Vector2i, target: String, options: Dictionary = {}) -> Dictionary:
	var item := tile_item(window, Vector2i(at.x, Fonts.centred(at.y, BALL)), Vector2i(TARGET_BALLS[target], 0), BALL,
		Color.WHITE, {"cell": BALL})
	item.merge(options, true)
	return item


## A status's icon in a box `px` wide whose top left is `at`. One without a picture
## of its own shows the arrow for better or worse.
static func status_item(window: Rect2i, at: Vector2i, px: int, status: String, negative: bool,
		options: Dictionary = {}) -> Dictionary:
	var key := status if Sheet.STATUS_TILES.has(status) else ("down" if negative else "up")
	var item := {"window": window, "status": status, "icon": Sheet.STATUS_TILES[key], "tint": Color.WHITE,
		"rect": Rect2i(at, Vector2i(px, px))}
	item.merge(options, true)
	return item


## The picture of an area, `seconds` after it appeared.
static func grid_item(window: Rect2i, at: Vector2i, tiles: Array, seconds: float, options: Dictionary = {}) -> Dictionary:
	var item := {"window": window, "grid": tiles, "light": AreaTiles.light_at(seconds), "rect": Rect2i(at, AreaTiles.SIZE)}
	item.merge(options)
	return item


static func arrow_item(window: Rect2i, at: Vector2i, up: bool, tint: Color, options: Dictionary = {}) -> Dictionary:
	var item := {"window": window, "arrow": up, "tint": tint, "rect": Rect2i(at, Vector2i(5, 3))}
	item.merge(options)
	return item


## Centred on the text line whose top is `at`.
static func chevron_item(window: Rect2i, at: Vector2i, tint: Color, options: Dictionary = {}) -> Dictionary:
	var item := {"window": window, "chevron": true, "tint": tint,
		"rect": Rect2i(at.x, Fonts.centred(at.y, 7), 3, 7)}
	item.merge(options)
	return item


## The rows a font's letters can cover, from the top of its line: (first, end).
## A text's box is these rows, not the font's whole line height, which for an
## outline font holds empty rows above and below.
static func ink_rows(font: Font, font_size: int) -> Vector2i:
	var key := [font.get_instance_id(), font_size]
	if _inks.has(key):
		return _inks[key]
	var server := TextServerManager.get_primary_interface()
	var shaped := server.create_shaped_text()
	server.shaped_text_add_string(shaped, INK_SAMPLE, font.get_rids(), font_size)
	var top := 0.0
	var bottom := 0.0
	for glyph: Dictionary in server.shaped_text_get_glyphs(shaped):
		var offset: Vector2 = server.font_get_glyph_offset(glyph["font_rid"], Vector2i(font_size, 0), glyph["index"])
		var size: Vector2 = server.font_get_glyph_size(glyph["font_rid"], Vector2i(font_size, 0), glyph["index"])
		top = minf(top, offset.y)
		bottom = maxf(bottom, offset.y + size.y)
	server.free_rid(shaped)
	var rows := Vector2i(Fonts.BASELINE + floori(top), Fonts.BASELINE + ceili(bottom))
	_inks[key] = rows
	return rows


# --- Drawing ------------------------------------------------------------------


## Clears what the last draw left on canvas items of their own. Call it first.
func begin() -> void:
	marquee.begin()
	_area.begin()
	statuses.clear()


## The game's window frame.
func frame(rect: Rect2i, tint: Color = Color.WHITE) -> void:
	if _window_box == null:
		_window_box = frame_style(true)
	_window_box.modulate_color = tint
	_canvas.draw_style_box(_window_box, Rect2(rect))


static func frame_style(body: bool) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = PixelDraw.FRAME_TEXTURE
	box.set_texture_margin_all(PixelDraw.FRAME_SLICE)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.draw_center = body
	return box


func paint(item: Dictionary, alpha: float) -> void:
	var at: Vector2i = (item["rect"] as Rect2i).position
	if item.has("text"):
		marquee.write_fit(Vector2i(at.x, int(item["line_top"])), item, Color(item["color"], alpha),
			Color(Sheet.SHADOW, alpha), item["font"], int(item["size"]))
	elif item.has("cubes"):
		var cubes: Array = item["cubes"]
		for k in cubes.size():
			var col := Sheet.CUBE_TILES.find(cubes[k]["element"])
			cube(cubes[k]["at"], col if col != -1 else Sheet.CUBE_TILES.find("none"), int(item["row"]),
				Color(Color.WHITE, alpha))
			if k in item.get("ringed", []):
				_ring(Rect2i(cubes[k]["at"], CUBE).grow(1), Color(Sheet.RING, alpha))
	elif item.has("tile"):
		var tint: Color = item["tint"]
		_icon(at, item["tile"], int(item["px"]), Color(tint, tint.a * alpha), int(item["cell"]))
	elif item.has("status"):
		var tint: Color = item["tint"]
		_canvas.draw_texture_rect_region(Sheet.ICONS, _even(item["rect"], Sheet.CHIP),
			Rect2(Vector2(int(item["icon"]), Sheet.ROW_CHIP) * Sheet.ICON_CELL, Vector2.ONE * Sheet.CHIP),
			Color(tint, tint.a * alpha))
		statuses.append(item)
	elif item.has("grid"):
		_area.draw(at, item["grid"], int(item["light"]), alpha)
	elif item.has("arrow"):
		_arrow(at, bool(item["arrow"]), Color(item["tint"], alpha))
	elif item.has("chevron"):
		for k in 3:
			_canvas.draw_rect(Rect2(at.x + k, at.y + k, 1, 7 - 2 * k), Color(item["tint"], alpha))


## The largest square centred in `box` that shows `art` painted pixels each as the
## same whole number of screen pixels.
func _even(box: Rect2i, art: int) -> Rect2:
	var pixel := (_canvas.get_viewport().get_final_transform() * _canvas.get_global_transform_with_canvas()).x.x
	var side := art * maxf(1.0, floorf(box.size.x * pixel / art)) / pixel
	return Rect2(Vector2(box.position) + Vector2.ONE * floorf((box.size.x - side) / 2.0 * pixel) / pixel,
		Vector2.ONE * side)


## An element cube, `col` along the sheet's `row`, whole.
func cube(at: Vector2i, col: int, row: int, tint: Color) -> void:
	_canvas.draw_texture_rect_region(Sheet.ICONS, Rect2(at, CUBE),
		Rect2(Vector2(col, row) * Sheet.ICON_CELL - Vector2(0, CUBE_ABOVE), CUBE), tint)


func _icon(at: Vector2i, tile: Vector2i, px: int, tint: Color, cell: int = Sheet.ICON_CELL) -> void:
	_canvas.draw_texture_rect_region(Sheet.ICONS, Rect2(at, Vector2(px, px)),
		Rect2(Vector2(tile * cell), Vector2(px, px)), tint)


func _ring(rect: Rect2i, color: Color) -> void:
	for side: Rect2i in [Rect2i(rect.position, Vector2i(rect.size.x, 1)),
			Rect2i(rect.position.x, rect.end.y - 1, rect.size.x, 1),
			Rect2i(rect.position.x, rect.position.y + 1, 1, rect.size.y - 2),
			Rect2i(rect.end.x - 1, rect.position.y + 1, 1, rect.size.y - 2)]:
		_canvas.draw_rect(Rect2(side), color)


## A 5 x 3 triangle with a dark outline.
func _arrow(at: Vector2i, up: bool, color: Color) -> void:
	for outline in [true, false]:
		for y in 3:
			for x in 5:
				if ARROW[y if up else 2 - y][x] == "1":
					var dot := Rect2(at.x + x, at.y + y, 1, 1)
					_canvas.draw_rect(dot.grow(1) if outline else dot, Color(Sheet.SHADOW, color.a) if outline else color)
