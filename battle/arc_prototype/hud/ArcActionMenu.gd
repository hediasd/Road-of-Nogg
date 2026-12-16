## The action menu: a plain window, entries laid out in a grid (read left to
## right, then down). The selected entry sits in Suikoden II's selection bar;
## there is no pointer. Cells past the last entry stay empty.
##
## The main menu is three columns of equal width at the bottom centre, with
## room around its entries; entries with nothing behind them yet are drawn dim
## and cannot be chosen. A sub-list (the spells)
## is the same window with one column, opened above the entry that owns it
## (see `open_above`). Windows may overlap the cards; they draw above them.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const PITCH := 12
const PAD := 4
## Text sits this far inside its cell; the bar starts 2 pixels before it.
const GUTTER := 3
const COLUMN_GAP := 4
const BOTTOM_MARGIN := 3
## A sub-list sits this far above the cell it opens from.
const SUB_RISE := 2

const INK := Color8(247, 247, 247)
const DIM := Color8(140, 140, 140)
const SHADOW := Color8(0, 0, 0)
const INACTIVE_TINT := Color(0.6, 0.6, 0.6)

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
## Grid width. The row count follows from the number of entries.
var columns := 2
## Space between columns, and between the frame and the entries.
var column_gap := COLUMN_GAP
var pad := PAD
## Whether every column takes the widest entry's width.
var uniform := false
## Entries drawn dim that cannot be chosen.
var disabled: Array[int] = []
var _index := 0
var _active := true
## Where a sub-list's bottom-left corner goes; unset for the main menu.
var _anchor := Vector2i(-1, -1)


func open(items: Array[String], index: int) -> void:
	labels = items
	_index = clampi(index, 0, maxi(0, labels.size() - 1))
	_active = true
	visible = true
	queue_redraw()


## Opens as a sub-list whose bottom-left corner sits at `anchor`.
func open_above(items: Array[String], index: int, anchor: Vector2i) -> void:
	_anchor = anchor
	open(items, index)


func close() -> void:
	visible = false


func set_active(active: bool) -> void:
	_active = active
	queue_redraw()


func select(i: int) -> void:
	_index = clampi(i, 0, maxi(0, labels.size() - 1))
	queue_redraw()


func index() -> int:
	return _index


## The rows the entries need.
func rows() -> int:
	return maxi(1, ceili(float(labels.size()) / columns))


## Moves the selection by whole cells. It stops at the edges, and never lands on
## an empty cell: moving down into one goes to the last action in that row.
func move(dx: int, dy: int) -> void:
	var col := _index % columns
	var row := _index / columns
	var next_col := clampi(col + dx, 0, columns - 1)
	var next_row := clampi(row + dy, 0, rows() - 1)
	var next := next_row * columns + next_col
	if next >= labels.size():
		var last := labels.size() - 1
		next = last if dy != 0 and last / columns == next_row else _index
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


func is_disabled(i: int) -> bool:
	return disabled.has(i)


func _column_width(col: int) -> int:
	var w := 0
	for i in (range(labels.size()) if uniform else range(col, labels.size(), columns)):
		w = maxi(w, text_width(labels[i]))
	return GUTTER + w + HIGHLIGHT_AFTER


func window_rect() -> Rect2i:
	var w := FRAME_BORDER + pad + pad + FRAME_BORDER
	for col in columns:
		w += _column_width(col) + (column_gap if col > 0 else 0)
	var h := FRAME_BORDER + pad + rows() * PITCH + pad + FRAME_BORDER - 2
	if _anchor.x >= 0:
		var x := clampi(_anchor.x, 0, int(size.x) - w)
		return Rect2i(x, _anchor.y - SUB_RISE - h, w, h)
	return Rect2i((int(size.x) - w) / 2, int(size.y) - BOTTOM_MARGIN - h, w, h)


## A cell's rect in canvas pixels, for placing a sub-list or for tests.
func cell_rect(i: int) -> Rect2i:
	return _cell_rect(i)


func _cell_rect(i: int) -> Rect2i:
	var window := window_rect()
	var col := i % columns
	var row := i / columns
	var x := window.position.x + FRAME_BORDER + pad
	for c in col:
		x += _column_width(c) + column_gap
	var y := window.position.y + FRAME_BORDER + pad - 1 + row * PITCH
	return Rect2i(x, y, _column_width(col), PITCH)


func _draw() -> void:
	if labels.is_empty():
		return
	frame(window_rect(), Color.WHITE if _active else INACTIVE_TINT)
	if _active:
		_highlight(_index)
	for i in labels.size():
		var cell := _cell_rect(i)
		var color := DIM if is_disabled(i) or not (_active or i == _index) else INK
		text(cell.position + Vector2i(GUTTER, 0), labels[i], color, SHADOW)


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
