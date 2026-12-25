## An element's charge as the game shows it, everywhere: a trio of cubes, one lit for
## each charge, which turn while all three are lit; and the tab with the element's code
## before them. Whatever shows a charge asks this script, so all look and move alike.
## `checks/battle/probe_ui_standards.gd` fails when a script draws its own.
##
## A window keeps one of these as its clock: `advance` it every frame with the charges
## it shows and draw again when it says so. What the functions that draw call `canvas`
## is an `ArcPixelDraw`, drawing in its own `_draw`.

extends RefCounted

const Icons = preload("res://ui/SpellIconSheet.gd")

## The charge that fills the trio.
const FULL := 3
## From one cube of the trio to the next.
const STEP := 13
const TRIO_WIDTH := STEP * (FULL - 1) + Icons.CUBE.x

## Inside a tab's border: before the code and after the cubes, and between the two.
const TAB_PAD := 5
const TAB_GAP := 5
const TAB_LINE := 13

var _seconds := 0.0
## The elements whose charge was full when the cubes began to turn. One more or less
## starts them all from rest again.
var _full: Array = []


## `charges`: element -> 0 to FULL, all that is shown. Returns whether it looks
## different now.
func advance(charges: Dictionary, delta: float) -> bool:
	var full := charges.keys().filter(func(element: String) -> bool:
		return int(charges[element]) >= FULL).map(func(element: String) -> String: return element.to_lower())
	var before := Icons.turn_frame(_seconds)
	var same := full == _full
	_seconds = _seconds + delta if same else 0.0
	_full = full
	return not same or (not full.is_empty() and Icons.turn_frame(_seconds) != before)


## How long the cubes of `element` have been turning, or -1 when they stand still.
func turning(element: String) -> float:
	return _seconds if _full.has(element.to_lower()) else -1.0


## The frame the cube of `element` at `place` in its group shows: 0, at rest, unless the
## charge is full.
func frame(element: String, place: int) -> int:
	return Icons.turn_frame(_seconds, place) if _full.has(element.to_lower()) else 0


## The trio, with its top left at `at`.
func draw_trio(canvas: CanvasItem, at: Vector2i, element: String, charge: int) -> void:
	for place in FULL:
		var region := Icons.cube(element, Icons.SOLID, frame(element, place)) if place < charge else Icons.cube("ghost")
		canvas.draw_texture_rect_region(Icons.TEXTURE, Rect2(at + Vector2i(place * STEP, 0), region.size), region)


## A tab's size: the code, and with `charged` the trio after it.
static func tab_size(canvas, code: String, charged: bool = true) -> Vector2i:
	return Vector2i((canvas.FRAME_BORDER + TAB_PAD) * 2 + canvas.text_width(code)
		+ (TAB_GAP + TRIO_WIDTH if charged else 0), canvas.FRAME_BORDER * 2 + TAB_LINE)


## The tab in `rect`, its frame tinted `tint`. A `charge` below 0 is a tab without cubes.
func draw_tab(canvas, rect: Rect2i, code: String, element: String, charge: int, ink: Color, tint: Color) -> void:
	canvas.frame(rect, tint)
	var x: int = rect.position.x + canvas.FRAME_BORDER + TAB_PAD
	canvas.text(Vector2i(x, rect.position.y + canvas.FRAME_BORDER + 1), code, ink, Color.BLACK)
	if charge >= 0:
		draw_trio(canvas, Vector2i(x + canvas.text_width(code) + TAB_GAP,
			rect.position.y + (rect.size.y - Icons.CUBE.y) / 2), element, charge)
