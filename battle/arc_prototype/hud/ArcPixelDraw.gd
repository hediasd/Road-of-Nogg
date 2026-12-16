## Drawing base for the arc prototype's HUD.
##
## The HUD is drawn into a SubViewport about 240 lines tall and shown scaled up
## by a whole number with nearest filtering (see `build_host`), so frames, text
## and sprites share one art-pixel grid. Coordinates here are art pixels. The
## look is old-school; the behaviour (trembling, draining, scrolling) runs per
## frame on top of it.
##
## Frame art is the old black-and-white window, `assets/ui/MenuFull.png`, read
## as a nine-patch and never modified. Fonts are the game's bitmap faces.

extends Control

const VIRTUAL_LINES := 240

## Every window keeps at least this much from the screen edge, in art pixels.
const SCREEN_MARGIN := 8

const FRAME_TEXTURE := preload("res://assets/ui/MenuFull.png")
## MenuFull is 48x48: a 4-pixel border (black, white, white, black) with
## corners rounded inside 6 pixels, so a 6-pixel slice keeps them whole.
const FRAME_SLICE := 6
const FRAME_BORDER := 4

const TERMINAL := preload("res://assets/Fonts/NoggTerminal_NoggTerminal.res")
const TERMINAL_SIZE := 12
const HERALD := preload("res://assets/Fonts/NoggHerald_NoggHerald.res")
const HERALD_SIZE := 13

## Hand-set pointer, pointing right: 1 is fill, 2 is outline.
const POINTER := [
	"22200000",
	"21122000",
	"21111220",
	"21111112",
	"21111220",
	"21122000",
	"22200000",
]

static var _frame_box: StyleBoxTexture


## Wraps `canvas` in a scaled host filling `view`. The canvas's size is the
## view divided by the scale, rounded up.
static func build_host(canvas: Control, view: Vector2i) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.name = "PixelHud"
	container.stretch = true
	container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.name = "Canvas"
	viewport.transparent_bg = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	container.add_child(viewport)
	viewport.add_child(canvas)
	fit_host(container, view)
	return container


static func scale_for(view: Vector2i) -> int:
	return maxi(1, view.y / VIRTUAL_LINES)


static func fit_host(container: SubViewportContainer, view: Vector2i) -> void:
	var scale := scale_for(view)
	var virtual := Vector2i(ceili(float(view.x) / scale), ceili(float(view.y) / scale))
	container.stretch_shrink = scale
	container.size = Vector2(virtual * scale)
	var viewport := container.get_child(0) as SubViewport
	for child in viewport.get_children():
		if child is Control:
			(child as Control).size = Vector2(virtual)


func frame(rect: Rect2i, tint: Color = Color.WHITE) -> void:
	if _frame_box == null:
		_frame_box = StyleBoxTexture.new()
		_frame_box.texture = FRAME_TEXTURE
		_frame_box.set_texture_margin_all(FRAME_SLICE)
		_frame_box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		_frame_box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	_frame_box.modulate_color = tint
	draw_style_box(_frame_box, Rect2(rect))


func fill(rect: Rect2i, color: Color) -> void:
	draw_rect(Rect2(rect), color)


func text_width(value: String, font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> int:
	return int(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


## Text whose top-left cell corner is `pos`, with a one-pixel shadow down and
## to the right.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = Color.BLACK,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	var base := Vector2(pos.x, pos.y + int(font.get_ascent(size)))
	if shadow.a > 0.0:
		draw_string(font, base + Vector2(1, 1), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(font, base, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func pointer(pos: Vector2i, fill_color: Color, outline: Color, facing_left: bool = false) -> void:
	for y in POINTER.size():
		var row: String = POINTER[y]
		for x in row.length():
			var px := pos.x + (row.length() - 1 - x if facing_left else x)
			match row[x]:
				"1":
					fill(Rect2i(px, pos.y + y, 1, 1), fill_color)
				"2":
					fill(Rect2i(px, pos.y + y, 1, 1), outline)
