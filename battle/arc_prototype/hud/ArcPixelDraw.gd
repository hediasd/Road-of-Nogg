## Drawing base for the arc prototype's HUD.
##
## The HUD is drawn into a SubViewport about 240 lines tall and shown scaled up
## by a whole number with nearest filtering (see `build_host`), so frames, text
## and sprites share one art-pixel grid. Coordinates here are art pixels. The
## look is old-school; the behaviour (trembling, draining, sliding) runs per
## frame on top of it.
##
## Frames, bars and the selection highlight are drawn here in code, after the
## user's approved references (measured in
## `references/ui_02_battle_status_layouts.md`):
## - Panel: Hoshigami's thin frame, a 1-pixel dark outline and a 1-pixel grey
##   rule with rounded corners, around a nearly opaque body.
## - Highlight: Suikoden II's selection bar, a light line along the top and
##   left, a dark line along the bottom and right, and a pale slate fill.
## - Bar: Hoshigami's thin gauge, a 1-pixel track above and below a 2-pixel
##   fill.
## Fonts are the game's bitmap faces.

extends Control

const VIRTUAL_LINES := 240

## Every window keeps this much from the screen edge, and this much between
## its frame and its content.
const MARGIN := 8
const FRAME := 2
const PAD := 6

const TERMINAL := preload("res://assets/Fonts/NoggTerminal_NoggTerminal.res")
const TERMINAL_SIZE := 12
const HERALD := preload("res://assets/Fonts/NoggHerald_NoggHerald.res")
const HERALD_SIZE := 13

const INK := Color8(247, 247, 247)
const DIM := Color8(150, 154, 166)
const SHADOW := Color8(0, 0, 0)

## Hoshigami's frame and body, measured.
const OUTLINE := Color8(24, 24, 16)
const RULE := Color8(97, 97, 88)
const BODY_NAVY := Color(21 / 255.0, 33 / 255.0, 68 / 255.0, 0.94)
## Team B's body: a dark red, after Ogre Battle Gaiden's red enemy panel.
const BODY_WINE := Color(72 / 255.0, 20 / 255.0, 26 / 255.0, 0.94)

## Suikoden II's highlight, measured.
const HIGHLIGHT_LIGHT := Color8(255, 255, 255)
const HIGHLIGHT_DARK := Color8(9, 9, 9)
const HIGHLIGHT_FILL := Color(58 / 255.0, 83 / 255.0, 91 / 255.0, 0.92)

const BAR_TRACK := Color8(75, 75, 75)
const BAR_EMPTY := Color8(18, 18, 22)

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

## Hand-set 5x5 diamond marker: 1 is fill, 2 is outline.
const DIAMOND := [
	"00200",
	"02120",
	"21112",
	"02120",
	"00200",
]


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


## A rect with its corners cut by `cut` pixels, as three rects.
func _cut_rect(rect: Rect2i, cut: int, color: Color) -> void:
	if rect.size.x <= cut * 2 or rect.size.y <= cut * 2:
		fill(rect, color)
		return
	fill(Rect2i(rect.position.x + cut, rect.position.y, rect.size.x - cut * 2, rect.size.y), color)
	fill(Rect2i(rect.position.x, rect.position.y + cut, cut, rect.size.y - cut * 2), color)
	fill(Rect2i(rect.end.x - cut, rect.position.y + cut, cut, rect.size.y - cut * 2), color)


## A window: dark outline, grey rule, rounded corners, `body` inside. The
## content area is `rect.grow(-FRAME)`.
func panel(rect: Rect2i, body: Color = BODY_NAVY, tint: Color = Color.WHITE) -> void:
	_cut_rect(rect, 2, OUTLINE * tint)
	_cut_rect(rect.grow(-1), 2, RULE * tint)
	_cut_rect(rect.grow(-FRAME), 1, body * tint)


## The selection bar behind a row or a menu item. `strength` below 1 fades it
## (an earlier choice that is no longer live).
func highlight(rect: Rect2i, strength: float = 1.0) -> void:
	var fill_color := HIGHLIGHT_FILL
	fill_color.a *= strength
	fill(rect.grow(-1), fill_color)
	var light := HIGHLIGHT_LIGHT
	light.a = strength
	var dark := HIGHLIGHT_DARK
	dark.a = strength
	fill(Rect2i(rect.position.x, rect.position.y, rect.size.x - 1, 1), light)
	fill(Rect2i(rect.position.x, rect.position.y, 1, rect.size.y - 1), light)
	fill(Rect2i(rect.position.x + 1, rect.end.y - 1, rect.size.x - 1, 1), dark)
	fill(Rect2i(rect.end.x - 1, rect.position.y + 1, 1, rect.size.y - 1), dark)


## A gauge 4 pixels tall: track lines above and below a 2-pixel fill. `ratio`
## is the filled share; `chunk` (at least `ratio`) is the pale part still
## draining.
func bar(rect: Rect2i, ratio: float, color: Color, chunk: float = 0.0,
		chunk_color: Color = Color.WHITE) -> void:
	fill(Rect2i(rect.position.x, rect.position.y, rect.size.x, 1), BAR_TRACK)
	fill(Rect2i(rect.position.x, rect.end.y - 1, rect.size.x, 1), BAR_TRACK)
	var inner := Rect2i(rect.position.x, rect.position.y + 1, rect.size.x, rect.size.y - 2)
	fill(inner, BAR_EMPTY)
	var fill_w := int(round(inner.size.x * clampf(ratio, 0.0, 1.0)))
	var chunk_w := int(round(inner.size.x * clampf(chunk, 0.0, 1.0)))
	if chunk_w > fill_w:
		fill(Rect2i(inner.position.x + fill_w, inner.position.y, chunk_w - fill_w, inner.size.y), chunk_color)
	if fill_w > 0:
		fill(Rect2i(inner.position, Vector2i(fill_w, inner.size.y)), color)


func fill(rect: Rect2i, color: Color) -> void:
	draw_rect(Rect2(rect), color)


func text_width(value: String, font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> int:
	return int(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


## Text whose top-left cell corner is `pos`, with a one-pixel shadow down and
## to the right.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = SHADOW,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	var base := Vector2(pos.x, pos.y + int(font.get_ascent(size)))
	if shadow.a > 0.0:
		draw_string(font, base + Vector2(1, 1), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(font, base, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Text with a one-pixel outline all round, for lines drawn straight over the
## scene without a window.
func outlined_text(pos: Vector2i, value: String, color: Color, outline: Color = SHADOW,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	var base := Vector2(pos.x, pos.y + int(font.get_ascent(size)))
	for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		draw_string(font, base + offset, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
	draw_string(font, base, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _bitmap(rows: Array, pos: Vector2i, fill_color: Color, outline: Color, mirror: bool) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var px := pos.x + (row.length() - 1 - x if mirror else x)
			match row[x]:
				"1":
					fill(Rect2i(px, pos.y + y, 1, 1), fill_color)
				"2":
					fill(Rect2i(px, pos.y + y, 1, 1), outline)


func pointer(pos: Vector2i, fill_color: Color, outline: Color, facing_left: bool = false) -> void:
	_bitmap(POINTER, pos, fill_color, outline, facing_left)


func diamond(pos: Vector2i, fill_color: Color, outline: Color = SHADOW) -> void:
	_bitmap(DIAMOND, pos, fill_color, outline, false)
