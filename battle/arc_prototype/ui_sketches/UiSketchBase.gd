## Shared drawing for the arc prototype's interface sketches.
##
## A sketch is drawn into a SubViewport VIRTUAL_SIZE big and shown scaled up by
## a whole number with nearest filtering (see `build_host`), so every edge,
## glyph and mid-animation position lands on one art-pixel grid by
## construction. Coordinates here are art pixels.
##
## Sketches observe a fixed battle state (`UiSketchState`) and a clock: `clock`
## is seconds since the windows began to open, and drawing is a pure function
## of it, so a capture can sample any moment exactly.
##
## Owned by the sketches only. Nothing here touches NoggTheme, NoggWindow or
## MenuCursor; the fonts are the game's bitmap faces, loaded directly.

extends Control

const StateScript = preload("res://battle/arc_prototype/ui_sketches/UiSketchState.gd")

## 240 lines, 16:9. Scaled x3 at 720p.
const VIRTUAL_SIZE := Vector2i(427, 240)
const FRAME := 1.0 / 60.0

const TERMINAL := preload("res://assets/Fonts/NoggTerminal_NoggTerminal.res")
const TERMINAL_SIZE := 12
const HERALD := preload("res://assets/Fonts/NoggHerald_NoggHerald.res")
const HERALD_SIZE := 13

## The pointer, hand-set: 1 is fill, 2 is outline.
const POINTER := [
	"22200000",
	"21122000",
	"21111220",
	"21111112",
	"21111220",
	"21122000",
	"22200000",
]

var clock := 10.0:
	set(value):
		clock = value
		queue_redraw()


## Builds the scaled host and puts `sketch` in it. Returns the container.
static func build_host(sketch: Control, view: Vector2i) -> SubViewportContainer:
	var scale := maxi(1, view.y / VIRTUAL_SIZE.y)
	var container := SubViewportContainer.new()
	container.name = "SketchHost"
	container.stretch = true
	container.stretch_shrink = scale
	container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.size = Vector2(VIRTUAL_SIZE * scale)
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	container.add_child(viewport)
	sketch.size = Vector2(VIRTUAL_SIZE)
	viewport.add_child(sketch)
	return container


## Frames elapsed since opening, whole.
func frames() -> int:
	return int(floor(clock / FRAME + 0.0001))


func fill(rect: Rect2i, color: Color) -> void:
	draw_rect(Rect2(rect), color)


## Concentric one-pixel rings, outermost first, then nothing inside.
func rings(rect: Rect2i, colors: Array) -> void:
	var r := rect
	for color in colors:
		fill(Rect2i(r.position, Vector2i(r.size.x, 1)), color)
		fill(Rect2i(r.position + Vector2i(0, r.size.y - 1), Vector2i(r.size.x, 1)), color)
		fill(Rect2i(r.position, Vector2i(1, r.size.y)), color)
		fill(Rect2i(r.position + Vector2i(r.size.x - 1, 0), Vector2i(1, r.size.y)), color)
		r = r.grow(-1)


## A vertical gradient in bands of `band` lines, each channel quantised to the
## 5-bit (1/31) steps the hardware had.
func banded(rect: Rect2i, top: Color, bottom: Color, band: int) -> void:
	var y := 0
	while y < rect.size.y:
		var t := float(y) / float(maxi(1, rect.size.y - 1))
		var c := top.lerp(bottom, t)
		c = Color(roundf(c.r * 31.0) / 31.0, roundf(c.g * 31.0) / 31.0, roundf(c.b * 31.0) / 31.0, 1.0)
		var h := mini(band, rect.size.y - y)
		fill(Rect2i(rect.position.x, rect.position.y + y, rect.size.x, h), c)
		y += band


func text_width(text: String, font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> int:
	return int(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


## Text whose top-left cell corner is `pos`. `edge` is "shadow" (one pixel
## down-right, for text inside a window) or "outline" (all eight neighbours,
## for text on the scene) or "" for none.
func text(pos: Vector2i, value: String, color: Color, edge: String = "shadow",
		edge_color: Color = Color.BLACK, font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	var base := Vector2(pos.x, pos.y + int(font.get_ascent(size)))
	if edge == "shadow":
		draw_string(font, base + Vector2(1, 1), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge_color)
	elif edge == "outline":
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx != 0 or dy != 0:
					draw_string(font, base + Vector2(dx, dy), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge_color)
	draw_string(font, base, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Right-aligned so its last cell ends at `right_x`.
func text_right(right_x: int, y: int, value: String, color: Color, edge: String = "shadow",
		edge_color: Color = Color.BLACK) -> void:
	text(Vector2i(right_x - text_width(value), y), value, color, edge, edge_color)


## A gauge: one-pixel dark outline, flat fill, flat empty part.
func gauge(rect: Rect2i, ratio: float, fill_color: Color, empty_color: Color, outline: Color) -> void:
	fill(rect, outline)
	var inner := rect.grow(-1)
	fill(inner, empty_color)
	var w := int(round(inner.size.x * clampf(ratio, 0.0, 1.0)))
	if w > 0:
		fill(Rect2i(inner.position, Vector2i(w, inner.size.y)), fill_color)


func pointer(pos: Vector2i, fill_color: Color, outline: Color) -> void:
	for y in POINTER.size():
		var row: String = POINTER[y]
		for x in row.length():
			match row[x]:
				"1":
					fill(Rect2i(pos.x + x, pos.y + y, 1, 1), fill_color)
				"2":
					fill(Rect2i(pos.x + x, pos.y + y, 1, 1), outline)


## The pointer's bob: one art pixel, toggled every `half_period` frames.
func bob(half_period: int) -> int:
	return (frames() / half_period) % 2


static func hp_ratio(entry: Dictionary) -> float:
	return float(entry["hp"]) / float(entry["max_hp"])
