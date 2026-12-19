## The action menu: a window of button cells laid out in a grid (read left to
## right, then down). Each cell is a button as wide as `cell_width` at least
## and `pitch` tall; the selected one carries Suikoden II's selection bar
## across its whole width. There is no pointer. Cells past the last entry stay
## empty, and entries with nothing behind them yet are drawn dim.
##
## The main menu is two columns at the bottom centre. A list behind one of
## its entries (the spells) is the same window, one column, opened in the
## main menu's place with a title tab on its top edge, as Romancing SaGa 3,
## FF6 and Sea of Stars do it. Windows may overlap the cards; they draw above
## them.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

## Defaults; each window sets its own below.
const PITCH := 12
const PAD := 4
## Text sits this far inside its cell.
const GUTTER := 4
const COLUMN_GAP := 4
## Space left between stacked buttons, so their bars do not touch.
const ROW_GAP := 2
## The title tab: text padding inside it, and how far in from the window's
## left edge it sits.
const TAB_PAD := 5
const TAB_INSET := 6

const INK := Color8(247, 247, 247)
const DIM := Color8(140, 140, 140)
const SHADOW := Color8(0, 0, 0)
const INACTIVE_TINT := Color(0.6, 0.6, 0.6)

## The selected entry's bar, measured from Suikoden II's command window: a
## white line along the top and left, a near-black line along the bottom and
## right, a slate fill between.
const HIGHLIGHT_LIGHT := Color8(255, 255, 255)
const HIGHLIGHT_DARK := Color8(9, 9, 9)
const HIGHLIGHT_FILL := Color(58 / 255.0, 83 / 255.0, 91 / 255.0, 0.92)

var labels: Array[String] = []
## Grid width. The row count follows from the number of entries.
var columns := 2
## Space between columns, and between the frame and the entries.
var column_gap := COLUMN_GAP
var pad := PAD
## Row height; the button is this less `ROW_GAP`.
var pitch := PITCH
## Narrowest a button may be; wider labels widen their column.
var cell_width := 0
## Narrowest the whole window may be.
var min_width := 0
## Text on a tab over the window's top edge; empty for none.
var title := ""
## Entries drawn dim that cannot be chosen.
var disabled: Array[int] = []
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


## Every column is as wide as the widest label in the window needs, and at
## least `cell_width`; spare window width (from `min_width`) goes to the
## columns too.
func _column_width() -> int:
	var w := 0
	for label in labels:
		w = maxi(w, text_width(label))
	var need := maxi(cell_width, GUTTER + w + GUTTER)
	var fixed := (FRAME_BORDER + pad) * 2 + column_gap * (columns - 1)
	return maxi(need, (min_width - fixed) / columns)


func window_rect() -> Rect2i:
	var w := (FRAME_BORDER + pad) * 2 + columns * _column_width() + column_gap * (columns - 1)
	var h := (FRAME_BORDER + pad) * 2 + rows() * pitch - ROW_GAP
	return Rect2i((int(size.x) - w) / 2, int(size.y) - SCREEN_MARGIN - h, w, h)


## Everything the window covers below its tabs; a window with extra panes widens it.
func covered_rect() -> Rect2i:
	return window_rect()


## The title tab's rect: a small window sitting over the top edge.
func tab_rect() -> Rect2i:
	if title == "":
		return Rect2i()
	var window := window_rect()
	var h := FRAME_BORDER * 2 + 13
	return Rect2i(window.position.x + TAB_INSET, window.position.y - h + FRAME_BORDER,
		FRAME_BORDER * 2 + TAB_PAD * 2 + text_width(title), h)


## A cell's rect in canvas pixels, for tests and for clicks.
func cell_rect(i: int) -> Rect2i:
	return _cell_rect(i)


func _cell_rect(i: int) -> Rect2i:
	var window := window_rect()
	var col := i % columns
	var row := i / columns
	var w := _column_width()
	var x := window.position.x + FRAME_BORDER + pad + col * (w + column_gap)
	var y := window.position.y + FRAME_BORDER + pad + row * pitch
	return Rect2i(x, y, w, pitch - ROW_GAP)


func _draw() -> void:
	if labels.is_empty():
		return
	var tint := Color.WHITE if _active else INACTIVE_TINT
	frame(window_rect(), tint)
	if title != "":
		var tab := tab_rect()
		frame(tab, tint)
		text(tab.position + Vector2i(FRAME_BORDER + TAB_PAD, FRAME_BORDER + 1), title, INK, SHADOW)
	if _active:
		_highlight(_cell_rect(_index))
	for i in labels.size():
		var cell := _cell_rect(i)
		var color := DIM if is_disabled(i) or not (_active or i == _index) else INK
		# The glyphs sit 2 pixels below the text cell's top and are 8 tall;
		# centre them in the button.
		var y := cell.position.y + (cell.size.y - 8) / 2 - 2
		text(Vector2i(cell.position.x + GUTTER, y), labels[i], color, SHADOW)


## Suikoden II's selection bar across a whole button.
func _highlight(bar: Rect2i) -> void:
	fill(bar.grow(-1), HIGHLIGHT_FILL)
	fill(Rect2i(bar.position.x, bar.position.y, bar.size.x - 1, 1), HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x, bar.position.y, 1, bar.size.y - 1), HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x + 1, bar.end.y - 1, bar.size.x - 1, 1), HIGHLIGHT_DARK)
	fill(Rect2i(bar.end.x - 1, bar.position.y + 1, 1, bar.size.y - 1), HIGHLIGHT_DARK)
