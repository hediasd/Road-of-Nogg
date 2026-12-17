## The spell window: the action menu's one-column list, with one element tab per
## spell set along its top edge. Each row reads, left to right: who the spell
## targets, its name, the status it causes, its cooldown, and the element cubes
## its Level calls for (none for Level I and unlevelled spells; one, two, three
## for Levels II, III, IV). Each tab shows the set's element code and its charge
## as three cubes.
##
## The cubes are the element cube sheet's silhouette and palettes
## (`CubePlaceholderProfile`) at 8 px. A cube the set's charge has reached is
## drawn in its element's palette; one it has not is a grey cube of the same
## shape, so an empty slot reads on any backdrop.
##
## Cooldown: grey is the turns a spell rests after it is cast; amber is the
## turns left while it rests.
##
## It draws from plain data (see `open_sets`) and does not read the rules.

extends "res://battle/arc_prototype/hud/ArcActionMenu.gd"

const CubeProfile = preload("res://effects/cube_placeholders/CubePlaceholderProfile.gd")

## Gap between neighbouring tabs, and between the title tab and the first.
const TAB_GAP := 2
## Space from a tab's code to its cubes, and the cubes' spacing in a tab.
const TAB_CUBE_GAP := 5
const TAB_CUBE_STEP := 9

## The element cube at 8 px: top face D, right face M, left face S.
const CUBE_SIZE := 8
const CUBE := ["...DD...", ".DDDDDD.", "DDDDDDDD", "SSDDDDMM", "SSSSMMMM", "SSSSMMMM", ".SSSMMM.", "...SM..."]
const GHOST := [Color8(78, 86, 90), Color8(52, 58, 62), Color8(38, 43, 46)]
## Where each cube sits in the 16x13 cluster box, by count: one alone, two side
## by side, three as a pyramid with the top one drawn last, resting on the pair.
const CLUSTER_W := 16
const CLUSTER_LAYOUT := {
	1: [Vector2i(4, 3)],
	2: [Vector2i(0, 3), Vector2i(8, 3)],
	3: [Vector2i(0, 5), Vector2i(8, 5), Vector2i(4, 0)],
}

## Row columns, in art pixels. The name starts NAME_X from the cell; the status
## chip and cooldown share a STAT_W column CUBE_GAP left of the cubes.
const NAME_X := 12
const NAME_GAP := 8
const STAT_W := 28
const CUBE_GAP := 5
const RIGHT_INSET := 4
const CHIP := 9

const SOFT := Color8(176, 184, 186)
const RESTING := Color8(240, 200, 90)
const OUTLINE := Color8(10, 12, 14)

## 7x7 target glyphs, by `target` kind.
const TARGET_GLYPHS := {
	"foe": ["...#...", "...#...", "...#...", "###.###", "...#...", "...#...", "...#..."],
	"foes": [".......", ".......", "##.##.#", "##.##.#", ".......", "##.##.#", "......."],
	"ally": [".......", "...#...", "...#...", ".#####.", "...#...", "...#...", "......."],
	"allies": [".......", ".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."],
	"self": [".......", "..###..", ".#...#.", ".#.#.#.", ".#...#.", "..###..", "......."],
}
## 7x7 status glyphs inside a CHIP-square chip, and the chip's colour.
const STATUS_GLYPHS := {
	"poison": ["...#...", "...#...", "..###..", ".#####.", ".#####.", "..###..", "......."],
	"burn": ["...#...", "..##...", "..###..", ".####..", ".#####.", "..###..", "......."],
	"petrify": [".......", ".#####.", ".#.#.#.", ".#####.", ".#.#.#.", ".#####.", "......."],
	"up": ["...#...", "..###..", ".#####.", "...#...", "...#...", "...#...", "......."],
	"down": ["...#...", "...#...", "...#...", ".#####.", "..###..", "...#...", "......."],
}
const STATUS_COLORS := {
	"poison": Color8(150, 90, 190),
	"burn": Color8(220, 110, 60),
	"petrify": Color8(150, 140, 120),
	"up": Color8(90, 170, 110),
	"down": Color8(200, 80, 80),
}

var _sets: Array = []
var _set := 0


## `sets`: one Dictionary per tab with "element", "code", "charge" (0-3) and
## "spells", each spell {"name", "elements", "level", "cooldown", "castable"}
## and optionally "target", "status", "negative" and "rest".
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


func name_width(value: String) -> int:
	return text_width(value, HERALD, HERALD_SIZE)


## Every set's rows share one width, so switching tabs never resizes the window.
func _column_width() -> int:
	var names := 0
	var stats := false
	for set: Dictionary in _sets:
		for spell: Dictionary in set.get("spells", []):
			names = maxi(names, name_width(str(spell["name"])))
			stats = stats or _has_stats(spell)
	var need := 1 + NAME_X + names + NAME_GAP + (STAT_W + CUBE_GAP if stats else 0) + CLUSTER_W + RIGHT_INSET
	need = maxi(need, cell_width)
	var fixed := (FRAME_BORDER + pad) * 2 + column_gap * (columns - 1)
	return maxi(need, (min_width - fixed) / columns)


func _has_stats(spell: Dictionary) -> bool:
	return str(spell.get("status", "")) != "" or int(spell.get("rest", 0)) > 0 \
		or int(spell.get("cooldown", 0)) > 0


func _set_tab_rect(i: int) -> Rect2i:
	var title_tab := tab_rect()
	var window := window_rect()
	var h := FRAME_BORDER * 2 + 13
	var x := title_tab.end.x + TAB_GAP if title != "" else window.position.x + TAB_INSET
	for k in i:
		x += _set_tab_width(k) + TAB_GAP
	return Rect2i(x, window.position.y - h + FRAME_BORDER, _set_tab_width(i), h)


func _set_tab_width(i: int) -> int:
	var cubes := 2 * TAB_CUBE_STEP + CUBE_SIZE
	return FRAME_BORDER * 2 + TAB_PAD * 2 + text_width(str(_sets[i]["code"])) + TAB_CUBE_GAP + cubes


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
		_draw_row(_cell_rect(i), spells[i], charge, not is_disabled(i) and (_active or i == _index))


func _draw_row(cell: Rect2i, spell: Dictionary, charge: int, bright: bool) -> void:
	# The rows were drawn on a 16-pixel cell; centre that on taller cells.
	var top := cell.position.y + (cell.size.y - 16) / 2
	# No gutter: the target glyph is the row's left margin.
	var x := cell.position.x + 1
	var detail := SOFT if bright else DIM
	var target := str(spell.get("target", ""))
	if TARGET_GLYPHS.has(target):
		_glyph(Vector2i(x, top + 5), TARGET_GLYPHS[target], detail)
	text(Vector2i(x + NAME_X, top + 2), str(spell["name"]), INK if bright else DIM, SHADOW, HERALD, HERALD_SIZE)
	var cubes_x := cell.end.x - RIGHT_INSET - CLUSTER_W
	var count := pip_count(int(spell.get("level", 0)))
	if count > 0:
		_draw_cluster(Vector2i(cubes_x, top + 1), spell.get("elements", []), count, charge)
	var sx := cubes_x - CUBE_GAP - STAT_W
	var status := str(spell.get("status", ""))
	if status != "":
		_draw_chip(Vector2i(sx, top + 3), _status_key(status, bool(spell.get("negative", false))), bright)
	var left := int(spell.get("cooldown", 0))
	var rest := int(spell.get("rest", 0))
	if left > 0 or rest > 0:
		var color := RESTING if left > 0 else detail
		_glyph(Vector2i(sx + 11, top + 5), ["#####", ".###.", "..#..", ".###.", "#####"], color)
		text(Vector2i(sx + 18, top + 2), str(left if left > 0 else rest), color, SHADOW)


func _status_key(status: String, negative: bool) -> String:
	if STATUS_GLYPHS.has(status):
		return status
	return "down" if negative else "up"


func _draw_chip(at: Vector2i, key: String, bright: bool) -> void:
	var color: Color = STATUS_COLORS[key]
	if not bright:
		color = color.darkened(0.45)
	fill(Rect2i(at, Vector2i(CHIP, CHIP)), OUTLINE)
	fill(Rect2i(at + Vector2i.ONE, Vector2i(CHIP - 2, CHIP - 2)), color.darkened(0.5))
	_glyph(at + Vector2i.ONE, STATUS_GLYPHS[key], color.lightened(0.3))


func _glyph(at: Vector2i, rows: Array, color: Color) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				fill(Rect2i(at.x + x, at.y + y, 1, 1), color)


func _draw_set_tab(i: int, tint: Color) -> void:
	var tab := _set_tab_rect(i)
	frame(tab, tint)
	var set: Dictionary = _sets[i]
	var code := str(set["code"])
	var x := tab.position.x + FRAME_BORDER + TAB_PAD
	text(Vector2i(x, tab.position.y + FRAME_BORDER + 1), code, INK if i == _set else SOFT, SHADOW)
	x += text_width(code) + TAB_CUBE_GAP
	var y := tab.position.y + (tab.size.y - CUBE_SIZE) / 2
	for c in 3:
		_draw_cube(Vector2i(x + c * TAB_CUBE_STEP, y), str(set["element"]), c < int(set.get("charge", 0)))


## Draws `count` cubes in the cluster box at `origin`. Cube k takes the spell's
## elements in turn; it is lit when k is below the set's charge.
func _draw_cluster(origin: Vector2i, elements: Array, count: int, charge: int) -> void:
	var layout: Array = CLUSTER_LAYOUT[count]
	for k in count:
		var element := str(elements[k % elements.size()]) if not elements.is_empty() else "none"
		_draw_cube(origin + layout[k], element, k < charge)


func _draw_cube(at: Vector2i, element: String, lit: bool) -> void:
	var palette: Array = CubeProfile.paletteForElement(element) if lit else GHOST
	for y in CUBE.size():
		var row: String = CUBE[y]
		for x in row.length():
			var role := "DMS".find(row[x])
			if role >= 0:
				fill(Rect2i(at.x + x, at.y + y, 1, 1), palette[role])
