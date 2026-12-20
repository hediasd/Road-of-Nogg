## The formation battle's Options window: one row per setting, its name on the
## left and every value it can take beside it, the one in force marked with the
## game's pointer. It opens in the action menu's place and is drawn with the same
## frame, title tab, fonts and selection bar.
##
## Up and down change the row, left and right the value; the window keeps the
## values and tells nobody. The scene reads `value` after every input and decides
## what a setting does.

extends "res://battle/arc_prototype/hud/ArcActionMenu.gd"

## Space between the names and the first value, and between two values. A value's
## pointer sits inside its own box.
const NAME_GAP := 10
const VALUE_GAP := 8
const POINTER_W := 8
const POINTER_GAP := 3
const SOFT := Color8(176, 184, 186)

## One entry per row: {"label": String, "values": Array of String}.
var _rows: Array = []
## The value in force on each row.
var _chosen: Array[int] = []


## Opens on row `row`. `chosen` holds one value index per row.
func open_rows(rows_data: Array, chosen: Array[int], row: int = 0) -> void:
	_rows = rows_data
	_chosen = chosen.duplicate()
	columns = 1
	var names: Array[String] = []
	for entry: Dictionary in _rows:
		names.append(str(entry["label"]))
	open(names, row)


func value(row: int) -> int:
	return _chosen[row]


func set_value(row: int, i: int) -> void:
	_chosen[row] = clampi(i, 0, _values(row).size() - 1)
	queue_redraw()


## Moves the selected row's value, stopping at the ends.
func shift_value(d: int) -> void:
	set_value(_index, _chosen[_index] + d)


## The next value of the selected row, around the end.
func cycle_value() -> void:
	set_value(_index, posmod(_chosen[_index] + 1, _values(_index).size()))


## The value under a point in canvas pixels: Vector2i(row, value), or (-1, -1).
func value_at(point: Vector2) -> Vector2i:
	if visible:
		for row in _rows.size():
			for i in _values(row).size():
				if value_rect(row, i).has_point(Vector2i(point)):
					return Vector2i(row, i)
	return Vector2i(-1, -1)


## A value's clickable box: its pointer's room, its text, and the row's height.
func value_rect(row: int, i: int) -> Rect2i:
	var cell := cell_rect(row)
	var x := cell.position.x + GUTTER + _names_width() + NAME_GAP
	for k in i:
		x += _value_width(row, k) + VALUE_GAP
	return Rect2i(x, cell.position.y, _value_width(row, i), cell.size.y)


func _values(row: int) -> Array:
	return _rows[row]["values"]


func _value_width(row: int, i: int) -> int:
	return POINTER_W + POINTER_GAP + text_width(str(_values(row)[i]))


func _names_width() -> int:
	var w := 0
	for label in labels:
		w = maxi(w, text_width(label))
	return w


## Wide enough for the longest row, measured.
func _column_width() -> int:
	var widest := 0
	for row in _rows.size():
		var w := 0
		for i in _values(row).size():
			w += _value_width(row, i) + (VALUE_GAP if i > 0 else 0)
		widest = maxi(widest, w)
	var need := GUTTER + _names_width() + NAME_GAP + widest + GUTTER
	return maxi(maxi(need, cell_width), min_width - (FRAME_BORDER + pad) * 2)


func _draw() -> void:
	if _rows.is_empty():
		return
	frame(window_rect())
	if title != "":
		var tab := tab_rect()
		frame(tab)
		text(tab.position + Vector2i(FRAME_BORDER + TAB_PAD, FRAME_BORDER + 1), title, INK, SHADOW)
	_highlight(cell_rect(_index))
	for row in _rows.size():
		var cell := cell_rect(row)
		# As in the base: the glyphs sit 2 pixels below the text cell's top and are 8 tall.
		var y := cell.position.y + (cell.size.y - 8) / 2 - 2
		text(Vector2i(cell.position.x + GUTTER, y), labels[row], INK if row == _index else SOFT, SHADOW)
		for i in _values(row).size():
			var box := value_rect(row, i)
			var on := i == _chosen[row]
			if on:
				pointer(Vector2i(box.position.x, cell.position.y + (cell.size.y - 7) / 2), INK, SHADOW)
			text(Vector2i(box.position.x + POINTER_W + POINTER_GAP, y), str(_values(row)[i]),
				INK if on else DIM, SHADOW)
