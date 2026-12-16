## The action menu: a plain window at the bottom centre, actions laid out in
## two columns and three rows (read left to right, then down), with a pointer
## that jumps between cells. Cells past the last action stay empty.
##
## It may overlap the bottom cards; it is drawn above them.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const COLUMNS := 2
const ROWS := 3
const PITCH := 12
const PAD := 4
const GUTTER := 12
const COLUMN_GAP := 10
const BOTTOM_MARGIN := 3

const INK := Color8(247, 247, 247)
const DIM := Color8(140, 140, 140)
const SHADOW := Color8(0, 0, 0)
const INACTIVE_TINT := Color(0.6, 0.6, 0.6)
const POINTER_FILL := Color8(255, 255, 255)

## The selected action's bar, measured from Suikoden II's command window: a
## white line along the top and left, a near-black line along the bottom and
## right, a slate fill between. It starts 2 pixels before the text and ends 4
## after it.
const HIGHLIGHT_LIGHT := Color8(255, 255, 255)
const HIGHLIGHT_DARK := Color8(9, 9, 9)
const HIGHLIGHT_FILL := Color(58 / 255.0, 83 / 255.0, 91 / 255.0, 0.92)
const HIGHLIGHT_BEFORE := 2
const HIGHLIGHT_AFTER := 4

var labels: Array[String] = []
var _index := 0
var _active := true
var _clock := 0.0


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


## Moves the pointer by whole cells. It stops at the edges, and never lands on
## an empty cell: moving down into one goes to the last action in that row.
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


func _process(delta: float) -> void:
	if visible:
		_clock += delta
		queue_redraw()


func _column_width(col: int) -> int:
	var w := 0
	for i in range(col, labels.size(), COLUMNS):
		w = maxi(w, text_width(labels[i]))
	return GUTTER + w


func _window_rect() -> Rect2i:
	var w := FRAME_BORDER + PAD + _column_width(0) + COLUMN_GAP + _column_width(1) + PAD + FRAME_BORDER
	var h := FRAME_BORDER + PAD + ROWS * PITCH + PAD + FRAME_BORDER - 2
	return Rect2i((int(size.x) - w) / 2, int(size.y) - BOTTOM_MARGIN - h, w, h)


func _cell_rect(i: int) -> Rect2i:
	var window := _window_rect()
	var col := i % COLUMNS
	var row := i / COLUMNS
	var x := window.position.x + FRAME_BORDER + PAD
	if col == 1:
		x += _column_width(0) + COLUMN_GAP
	var y := window.position.y + FRAME_BORDER + PAD - 1 + row * PITCH
	return Rect2i(x, y, _column_width(col), PITCH)


func _draw() -> void:
	if labels.is_empty():
		return
	frame(_window_rect(), Color.WHITE if _active else INACTIVE_TINT)
	if _active:
		_highlight(_index)
	for i in labels.size():
		var cell := _cell_rect(i)
		var color := INK if _active or i == _index else DIM
		text(cell.position + Vector2i(GUTTER, 0), labels[i], color, SHADOW)
	if _active:
		var cell := _cell_rect(_index)
		var bob := int(_clock * 3.75) % 2
		pointer(cell.position + Vector2i(bob, 2), POINTER_FILL, SHADOW)


## Suikoden II's selection bar behind action `i`'s label.
func _highlight(i: int) -> void:
	var cell := _cell_rect(i)
	var bar := Rect2i(cell.position.x + GUTTER - HIGHLIGHT_BEFORE, cell.position.y - 1,
		HIGHLIGHT_BEFORE + text_width(labels[i]) + HIGHLIGHT_AFTER, PITCH)
	fill(bar.grow(-1), HIGHLIGHT_FILL)
	fill(Rect2i(bar.position.x, bar.position.y, bar.size.x - 1, 1), HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x, bar.position.y, 1, bar.size.y - 1), HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x + 1, bar.end.y - 1, bar.size.x - 1, 1), HIGHLIGHT_DARK)
	fill(Rect2i(bar.end.x - 1, bar.position.y + 1, 1, bar.size.y - 1), HIGHLIGHT_DARK)
