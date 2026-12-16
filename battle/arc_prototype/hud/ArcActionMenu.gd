## The action menu: one window at the bottom right, actions laid out in two
## columns and three rows (read left to right, then down). The selected action
## sits in Suikoden II's selection bar; there is no pointer. Cells past the
## last action stay empty.
##
## While a target is being chosen the window dims and the chosen action keeps
## a faded bar, so it is clear which action the target is for.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const COLUMNS := 2
const ROWS := 3
## Suikoden's bar: 12 pixels tall, text 3 pixels in from its left line.
const PITCH := 12
const TEXT_INSET := 3
const INNER_PAD := 4
const COLUMN_GAP := 4
const INACTIVE_TINT := Color(0.6, 0.6, 0.6)

var labels: Array[String] = []
var _index := 0
var _active := true


func open(items: Array[String], index: int) -> void:
	labels = items
	_index = clampi(index, 0, maxi(0, labels.size() - 1))
	_active = true
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func set_active(active: bool) -> void:
	_active = active
	queue_redraw()


func index() -> int:
	return _index


## Moves the selection by whole cells. It stops at the edges, and never lands
## on an empty cell: moving down into one goes to the last action in that row.
func move(dx: int, dy: int) -> void:
	var col := _index % COLUMNS
	var row := _index / COLUMNS
	var next_col := clampi(col + dx, 0, COLUMNS - 1)
	var next_row := clampi(row + dy, 0, ROWS - 1)
	var next := next_row * COLUMNS + next_col
	if next >= labels.size():
		var last := labels.size() - 1
		next = last if dy != 0 and last / COLUMNS == next_row else _index
	_index = next
	queue_redraw()


## The cell under a point in canvas pixels, or -1.
func cell_at(point: Vector2) -> int:
	if not visible:
		return -1
	for i in labels.size():
		if _cell_rect(i).has_point(Vector2i(point)):
			return i
	return -1


func _column_width(col: int) -> int:
	var w := 0
	for i in range(col, labels.size(), COLUMNS):
		w = maxi(w, text_width(labels[i]))
	return TEXT_INSET + w + TEXT_INSET


func window_rect() -> Rect2i:
	var w := FRAME + INNER_PAD + _column_width(0) + COLUMN_GAP + _column_width(1) + INNER_PAD + FRAME
	var h := FRAME + INNER_PAD + ROWS * PITCH + INNER_PAD + FRAME
	return Rect2i(int(size.x) - MARGIN - w, int(size.y) - MARGIN - h, w, h)


func _cell_rect(i: int) -> Rect2i:
	var window := window_rect()
	var col := i % COLUMNS
	var row := i / COLUMNS
	var x := window.position.x + FRAME + INNER_PAD
	if col == 1:
		x += _column_width(0) + COLUMN_GAP
	var y := window.position.y + FRAME + INNER_PAD + row * PITCH
	return Rect2i(x, y, _column_width(col), PITCH)


func _draw() -> void:
	if labels.is_empty():
		return
	panel(window_rect(), BODY_NAVY, Color.WHITE if _active else INACTIVE_TINT)
	highlight(_cell_rect(_index), 1.0 if _active else 0.45)
	for i in labels.size():
		var cell := _cell_rect(i)
		var color := INK if _active or i == _index else DIM
		text(cell.position + Vector2i(TEXT_INSET, 1), labels[i], color)
