## The spell window: the action menu's one-column list, with one element tab per
## spell set along its top edge and, in each spell's button, the charge pips its
## Level calls for (none for Level I and unlevelled spells; one, two, three for
## Levels II, III, IV). The tab shows the set's element code and its 3-cell
## Resonance bar. Pips are drawn in the spell's element colour, lit while the
## set's charge reaches them and dark otherwise.
##
## It draws from plain data (see `open_sets`) and does not read the rules.

extends "res://battle/arc_prototype/hud/ArcActionMenu.gd"

const MeshFactory = preload("res://battle/BattleMeshFactory.gd")

## Gap between neighbouring tabs, and between the title tab and the first.
const TAB_GAP := 2
## Space from a tab's code to its charge bar, and the bar's cell geometry.
const BAR_GAP := 3
const CELL_W := 4
const CELL_H := 6
const CELL_GAP := 1
const BAR_CELLS := 3
const EMPTY_CELL := Color8(33, 33, 33)

## Pip: an 8x8 disc. Each row's first and last filled x.
const PIP_SIZE := 8
const PIP_SPANS := [[2, 5], [1, 6], [0, 7], [0, 7], [0, 7], [0, 7], [1, 6], [2, 5]]
const PIP_BOX := 15
## Where each pip sits in the 14x14 box, by pip count.
const PIP_LAYOUT := {
	1: [Vector2i(3, 3)],
	2: [Vector2i(6, 0), Vector2i(0, 6)],
	3: [Vector2i(3, 0), Vector2i(0, 7), Vector2i(7, 7)],
}
const PIP_DARK := Color(0.35, 0.35, 0.35)
## Gap between the pips and the cooldown number, and the button's right inset.
const PIP_NUMBER_GAP := 3
const RIGHT_INSET := 4

var _sets: Array = []
var _set := 0


## `sets`: one Dictionary per tab with "element", "code", "charge" (0-3) and
## "spells", each spell {"name", "elements", "level", "cooldown", "castable"}.
func open_sets(sets: Array, set_index: int, row_index: int) -> void:
	_sets = sets
	columns = 1
	_set = clampi(set_index, 0, maxi(0, _sets.size() - 1))
	_load_set()
	open(labels, row_index)


func selected_set() -> int:
	return _set


func selected_spell() -> Dictionary:
	var spells := _spells()
	if _index < 0 or _index >= spells.size():
		return {}
	return spells[_index]


## Moves across sets, clamped at the ends; the row stays inside the new ladder.
func move_set(d: int) -> void:
	var next := clampi(_set + d, 0, maxi(0, _sets.size() - 1))
	if next == _set:
		return
	_set = next
	_load_set()
	_index = clampi(_index, 0, maxi(0, labels.size() - 1))
	queue_redraw()


## `dx` changes set, `dy` moves within the ladder.
func move(dx: int, dy: int) -> void:
	if dx != 0:
		move_set(dx)
	if dy != 0:
		_index = clampi(_index + dy, 0, maxi(0, labels.size() - 1))
		queue_redraw()


## The tab under a point in canvas pixels, or -1.
func tab_at(point: Vector2) -> int:
	if not visible:
		return -1
	for i in _sets.size():
		if _set_tab_rect(i).has_point(Vector2i(point)):
			return i
	return -1


func is_disabled(i: int) -> bool:
	var spells := _spells()
	return i < spells.size() and not spells[i].get("castable", true)


func _spells() -> Array:
	if _set >= _sets.size():
		return []
	return _sets[_set].get("spells", [])


func _load_set() -> void:
	var names: Array[String] = []
	for spell: Dictionary in _spells():
		names.append(str(spell["name"]))
	labels = names


static func pip_count(level: int) -> int:
	return clampi(level - 1, 0, 3)


## Room a button's right end needs for its pips and cooldown number.
func _extra_width() -> int:
	var w := RIGHT_INSET
	var widest := 0
	for spell: Dictionary in _spells():
		var need := 0
		if pip_count(int(spell.get("level", 0))) > 0:
			need += PIP_BOX + PIP_NUMBER_GAP
		if int(spell.get("cooldown", 0)) > 0:
			need += text_width(str(spell["cooldown"])) + PIP_NUMBER_GAP
		widest = maxi(widest, need)
	return w + widest


func _column_width() -> int:
	var w := 0
	for label in labels:
		w = maxi(w, text_width(label))
	var need := maxi(cell_width, GUTTER + w + _extra_width())
	var fixed := (FRAME_BORDER + pad) * 2 + column_gap * (columns - 1)
	return maxi(need, (min_width - fixed) / columns)


func _set_tab_rect(i: int) -> Rect2i:
	var title_tab := tab_rect()
	var window := window_rect()
	var h := FRAME_BORDER * 2 + 13
	var x := title_tab.end.x + TAB_GAP if title != "" else window.position.x + TAB_INSET
	for k in i:
		x += _set_tab_width(k) + TAB_GAP
	return Rect2i(x, window.position.y - h + FRAME_BORDER, _set_tab_width(i), h)


func _set_tab_width(i: int) -> int:
	var bar := BAR_CELLS * CELL_W + (BAR_CELLS - 1) * CELL_GAP
	return FRAME_BORDER * 2 + TAB_PAD * 2 + text_width(str(_sets[i]["code"])) + BAR_GAP + bar


func _draw() -> void:
	if labels.is_empty() and _sets.is_empty():
		return
	var tint := Color.WHITE if _active else INACTIVE_TINT
	frame(window_rect(), tint)
	if title != "":
		var tab := tab_rect()
		frame(tab, tint)
		text(tab.position + Vector2i(FRAME_BORDER + TAB_PAD, FRAME_BORDER + 1), title, INK, SHADOW)
	# Unselected tabs first, so the selected one's frame draws over their edges.
	for i in _sets.size():
		if i != _set:
			_draw_set_tab(i, tint * INACTIVE_TINT)
	if _set < _sets.size():
		_draw_set_tab(_set, tint)
	if _active and not labels.is_empty():
		_highlight(_cell_rect(_index))
	var charge := int(_sets[_set].get("charge", 0)) if _set < _sets.size() else 0
	var spells := _spells()
	for i in labels.size():
		var cell := _cell_rect(i)
		var spell: Dictionary = spells[i]
		var color := DIM if is_disabled(i) or not (_active or i == _index) else INK
		# Glyphs sit 2 pixels below the text cell's top and are 8 tall.
		var y := cell.position.y + (cell.size.y - 8) / 2 - 2
		text(Vector2i(cell.position.x + GUTTER, y), labels[i], color, SHADOW)
		var right := cell.end.x - RIGHT_INSET
		var count := pip_count(int(spell.get("level", 0)))
		if count > 0:
			right -= PIP_BOX
			_draw_pips(Vector2i(right, cell.position.y + (cell.size.y - PIP_BOX) / 2),
				spell.get("elements", []), count, charge)
			right -= PIP_NUMBER_GAP
		var cooldown := int(spell.get("cooldown", 0))
		if cooldown > 0:
			var number := str(cooldown)
			text(Vector2i(right - text_width(number), y), number, DIM, SHADOW)


func _draw_set_tab(i: int, tint: Color) -> void:
	var tab := _set_tab_rect(i)
	frame(tab, tint)
	var set: Dictionary = _sets[i]
	var code := str(set["code"])
	var x := tab.position.x + FRAME_BORDER + TAB_PAD
	text(Vector2i(x, tab.position.y + FRAME_BORDER + 1), code, INK, SHADOW)
	x += text_width(code) + BAR_GAP
	var color := MeshFactory.elementColor(str(set["element"]))
	var top := tab.position.y + (tab.size.y - CELL_H) / 2
	for c in BAR_CELLS:
		fill(Rect2i(x + c * (CELL_W + CELL_GAP), top, CELL_W, CELL_H),
			color if c < int(set.get("charge", 0)) else EMPTY_CELL)


## Draws `count` pips in a 15x15 box (the triangle layout spans 15) at `origin`. Pip k takes the spell's
## elements in turn; it is lit when k is below the set's charge.
func _draw_pips(origin: Vector2i, elements: Array, count: int, charge: int) -> void:
	var layout: Array = PIP_LAYOUT[count]
	for k in count:
		var color := MeshFactory.elementColor(str(elements[k % elements.size()])) if not elements.is_empty() \
			else MeshFactory.elementColor("")
		if k >= charge:
			color *= PIP_DARK
			color.a = 1.0
		_draw_pip(origin + layout[k], color)


func _draw_pip(at: Vector2i, color: Color) -> void:
	for row in PIP_SIZE:
		var span: Array = PIP_SPANS[row]
		fill(Rect2i(at.x + span[0], at.y + row, span[1] - span[0] + 1, 1), color)
