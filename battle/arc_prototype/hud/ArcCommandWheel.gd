## The command wheel: only the selected action sits in a frame, full strength.
## The ones before and after it trail above and below, fading out and leaning
## to the right, as if printed on a drum turned toward the player. Moving the
## selection turns the drum: every item glides to its new place, so stepping
## past the last action wraps round to the first.
##
## Old-school frame and fonts; the turning, the fading neighbours and the lean
## are the "technology" on top.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

## Vertical distance between neighbouring items, and how far right each step
## away from the selection leans.
const PITCH := 13
const LEAN := 9
## Opacity by distance from the selection: 0, 1, 2 steps away.
const ALPHAS := [1.0, 0.42, 0.14]
## How many neighbours show on each side.
const REACH := 2
## How quickly the drum catches up with the selection (per second, exponential).
const TURN_RATE := 22.0
const PAD := 6
const GUTTER := 12
const BOTTOM_MARGIN := 4

const INK := Color8(247, 247, 247)
const SHADOW := Color8(0, 0, 0)
const INACTIVE_TINT := Color(0.55, 0.55, 0.55)
const POINTER_FILL := Color8(255, 255, 255)

var labels: Array[String] = []
## The selection, unwrapped: moving down adds one even past the end, so the
## drum always turns the short way.
var _goal := 0.0
var _turn := 0.0
var _active := true
var _clock := 0.0


func open(items: Array[String], index: int) -> void:
	labels = items
	_goal = float(index)
	_turn = _goal
	_active = true
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func set_active(active: bool) -> void:
	_active = active


func index() -> int:
	return posmod(int(round(_goal)), maxi(1, labels.size()))


func step(direction: int) -> void:
	_goal += direction


## Where the drum is now, for tests: the selection's unwrapped position.
func turn_position() -> float:
	return _turn


## Opacity for an item `d` steps (fractional while turning) from the selection.
static func alpha_at(d: float) -> float:
	var a := absf(d)
	if a >= ALPHAS.size():
		return 0.0
	var i := int(floor(a))
	var next: float = ALPHAS[i + 1] if i + 1 < ALPHAS.size() else 0.0
	return lerpf(float(ALPHAS[i]), next, a - i)


## Offset of an item `d` steps from the selection, from the selection's place.
static func offset_at(d: float) -> Vector2:
	return Vector2(absf(d) * LEAN, d * PITCH)


## The item at a point in canvas pixels: 0 for the selection, -1/+1 and so on
## for its neighbours, or null when the point misses them all.
func item_at(point: Vector2) -> Variant:
	if not visible or labels.is_empty():
		return null
	var plate := _plate_rect()
	if plate.has_point(Vector2i(point)):
		return 0
	for d in range(-REACH, REACH + 1):
		if d == 0:
			continue
		var at := _row_origin() + Vector2i(offset_at(d))
		if Rect2i(at.x, at.y - 2, _longest(), PITCH).has_point(Vector2i(point)):
			return d
	return null


func _process(delta: float) -> void:
	_clock += delta
	_turn = lerpf(_turn, _goal, 1.0 - exp(-TURN_RATE * delta))
	if absf(_turn - _goal) < 0.01:
		_turn = _goal
	queue_redraw()


func _longest() -> int:
	var w := 0
	for label in labels:
		w = maxi(w, text_width(label))
	return w


func _plate_rect() -> Rect2i:
	var w := FRAME_BORDER + PAD + GUTTER + _longest() + PAD + FRAME_BORDER
	var h := FRAME_BORDER * 2 + PITCH + 3
	var x := (int(size.x) - w) / 2 - LEAN
	var y := int(size.y) - BOTTOM_MARGIN - REACH * PITCH - h + 4
	return Rect2i(x, y, w, h)


## Where the selected label's top-left cell corner sits.
func _row_origin() -> Vector2i:
	var plate := _plate_rect()
	return Vector2i(plate.position.x + FRAME_BORDER + PAD + GUTTER, plate.position.y + FRAME_BORDER + 2)


func _draw() -> void:
	if labels.is_empty():
		return
	var tint := Color.WHITE if _active else INACTIVE_TINT
	var plate := _plate_rect()
	frame(plate, tint)
	var origin := _row_origin()
	var n := labels.size()
	var base := int(round(_turn))
	for k in range(-REACH - 1, REACH + 2):
		var slot := base + k
		var d := float(slot) - _turn
		var a := alpha_at(d)
		if a <= 0.0:
			continue
		if not _active and absf(d) > 0.5:
			continue
		var at := origin + Vector2i(offset_at(d).round())
		var color := INK * tint
		color.a = a
		var shadow := SHADOW
		shadow.a = a
		text(at, labels[posmod(slot, n)], color, shadow)
	if _active:
		var bob := int(_clock * 3.75) % 2
		pointer(Vector2i(plate.position.x + FRAME_BORDER + 2 + bob, origin.y + 2), POINTER_FILL, SHADOW)
