## The spell window: the action menu's one-column list, with one element tab per
## spell set along its top edge. Each row reads, left to right: who the spell
## targets, its name, the status it causes, its cooldown, and the element cubes
## its Level calls for (one, two, three for Levels II, III, IV; a hollow cube,
## the outline only, for Level I and unlevelled spells, which need no charge). Each tab shows the set's element code and its charge
## as three cubes. A set marked `"charged": false` (the elementless actions)
## has no bar: its tab shows the code alone, and each row shows as many hollow
## cubes as its Level, since none of it needs charge.
##
## Every icon is a tile of `assets/ui/arc_spell_icons.png`, baked by
## `arc_spell_icons_generate_tiles.py` beside it; this file only picks tiles.
## The cubes are the element cube sheet's silhouette and palettes at 8 px. A
## cube the set's charge has reached is drawn in its element's palette; one it
## has not is the grey cube of the same shape, so an empty slot reads on any
## backdrop.
##
## Cooldown: grey is the turns a spell rests after it is cast; amber is the
## turns left while it rests.
##
## The ledger: a pane joined to the list's right edge (the two share one
## border) says what the row does not. Its top line is the element cube, the
## name and the Level; then the catalog description, up to LEDGER_DESC_LINES
## lines (cut with "..." past that; "TBC" when there is none yet); then who it
## reaches and its power; then the bar it climbs, as its cubes before and
## after a cast with the newly lit one ringed ("No climb" when a cast now
## would leave it), and the foes whose race resists
## (blue, down) or is weak to (orange, up) its element. The list and ledger
## sit centred together; the window keeps one height across every tab, tall
## enough for the ledger, so switching tabs never moves it. A new row's
## ledger text fades in over LEDGER_FADE seconds.
##
## It draws from plain data (see `open_sets`) and does not read the rules.

extends "res://battle/arc_prototype/hud/ArcActionMenu.gd"

const ICONS := preload("res://assets/ui/arc_spell_icons.png")
const ElementCode = preload("res://content/ElementReferences.gd")
## The sheet's grid (see its generator): tile (col, row) starts at col*ICON_CELL.
const ICON_CELL := 10
const TARGET_TILES := {"foe": 0, "foes": 1, "ally": 2, "allies": 3, "self": 4}
const STATUS_TILES := {"poison": 0, "burn": 1, "petrify": 2, "up": 3, "down": 4}
const CUBE_TILES := ["wind", "fire", "ice", "water", "wood", "earth", "steel", "darkness", "light",
	"thunder", "none", "ghost"]
const ROW_TARGET := 0
const ROW_HOURGLASS := 1
const ROW_CHIP := 2
const ROW_CHIP_DIM := 3
const ROW_CUBE := 4
## Hollow cubes: the element cube minus the mask, for spells that need no charge.
const ROW_HOLLOW := 5

## Gap between neighbouring tabs, and between the title tab and the first.
const TAB_GAP := 2
## Space from a tab's code to its cubes, and the cubes' spacing in a tab.
const TAB_CUBE_GAP := 5
const TAB_CUBE_STEP := 9

const CUBE_SIZE := 8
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

## Ledger: width range, padding, description lines, and the fade on a new row.
const LEDGER_MIN_W := 150
const LEDGER_MAX_W := 220
const LEDGER_PAD := 5
## Least space between the name and its right-aligned Level.
const LEDGER_LEVEL_GAP := 3
const LEDGER_DESC_LINES := 3
const LEDGER_LINE := 12
const LEDGER_HEAD := 14
const LEDGER_FADE := 0.12
const WEAK := Color8(255, 170, 70)
const RESIST := Color8(120, 170, 230)
const RING := Color8(255, 255, 255)
const TARGET_WORDS := {"foe": "One foe", "foes": "All foes", "ally": "One ally",
	"allies": "All allies", "self": "Self"}
const LEVEL_WORDS := ["", "Lv I", "Lv II", "Lv III", "Lv IV"]

var _sets: Array = []
var _set := 0
## Seconds since the ledger's row last changed.
var _ledger_t := LEDGER_FADE
var _ledger_key := ""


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


## The list's own size: columns as the base menu, height for the longest set
## and never less than the ledger needs.
func _list_size() -> Vector2i:
	var w := (FRAME_BORDER + pad) * 2 + columns * _column_width() + column_gap * (columns - 1)
	var most := labels.size()
	for set: Dictionary in _sets:
		most = maxi(most, (set.get("spells", []) as Array).size())
	var h := (FRAME_BORDER + pad) * 2 + maxi(1, most) * pitch - ROW_GAP
	var ledger_h := FRAME_BORDER * 2 + 3 + LEDGER_HEAD + LEDGER_DESC_LINES * LEDGER_LINE + 2 + 13 + 13 + 2
	return Vector2i(w, maxi(h, ledger_h))


func _ledger_width(list_w: int) -> int:
	var room := int(size.x) - SCREEN_MARGIN * 2 - list_w + FRAME_BORDER
	return clampi(room, LEDGER_MIN_W, LEDGER_MAX_W)


func window_rect() -> Rect2i:
	var list := _list_size()
	var pair := list.x + _ledger_width(list.x) - FRAME_BORDER
	return Rect2i((int(size.x) - pair) / 2, int(size.y) - SCREEN_MARGIN - list.y, list.x, list.y)


## The ledger pane: from the list's right border (shared) to its own.
func ledger_rect() -> Rect2i:
	var list := window_rect()
	return Rect2i(list.end.x - FRAME_BORDER, list.position.y, _ledger_width(list.size.x), list.size.y)


func covered_rect() -> Rect2i:
	return window_rect().merge(ledger_rect())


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
	var cubes := TAB_CUBE_GAP + 2 * TAB_CUBE_STEP + CUBE_SIZE if _charged(i) else 0
	return FRAME_BORDER * 2 + TAB_PAD * 2 + text_width(str(_sets[i]["code"])) + cubes


## Whether set `i` has a Resonance bar to show.
func _charged(i: int) -> bool:
	return i < _sets.size() and bool(_sets[i].get("charged", true))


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
	var spell := selected_spell()
	if not spell.is_empty():
		_draw_ledger(spell, tint)


func _process(delta: float) -> void:
	var key := "%d/%d" % [_set, _index]
	if key != _ledger_key:
		_ledger_key = key
		_ledger_t = 0.0
	if _ledger_t < LEDGER_FADE:
		_ledger_t += delta
		queue_redraw()


## The ledger's text for `spell`: its description lines (cut to fit) and
## whether it was cut. The probe reads it to check every row fits.
func ledger_text(spell: Dictionary) -> Dictionary:
	var inner := ledger_rect().size.x - (FRAME_BORDER + LEDGER_PAD) * 2
	var desc := str(spell.get("desc", ""))
	var lines: Array[String] = []
	var line := ""
	for word in desc.split(" ", false):
		var next := word if line == "" else line + " " + word
		if name_width(next) > inner and line != "":
			lines.append(line)
			line = word
		else:
			line = next
	if line != "":
		lines.append(line)
	var cut := lines.size() > LEDGER_DESC_LINES
	if cut:
		lines.resize(LEDGER_DESC_LINES)
		var last := lines[-1]
		while last != "" and name_width(last + "...") > inner:
			last = last.substr(0, last.length() - 1)
		lines[-1] = last.strip_edges() + "..."
	return {"lines": lines, "cut": cut}


## The target-and-power line's text.
func ledger_reach(spell: Dictionary) -> String:
	var reach := str(TARGET_WORDS.get(str(spell.get("target", "")), ""))
	var power := int(spell.get("power", -1))
	if power < 0:
		return reach
	var word := "Heals" if bool(spell.get("heals", false)) else "Power"
	var amount := str(power) if bool(spell.get("power_flat", false)) \
		else ("ATK+%d" % power if power > 0 else "ATK")
	if int(spell.get("power_lines", 1)) > 1:
		amount += " x%d" % int(spell["power_lines"])
	return "%s   %s %s" % [reach, word, amount]


func _draw_ledger(spell: Dictionary, tint: Color) -> void:
	var rect := ledger_rect()
	frame(rect, tint)
	var fade := clampf(_ledger_t / LEDGER_FADE, 0.0, 1.0)
	var ink := Color(INK, fade)
	var soft := Color(SOFT, fade)
	var shade := Color(SHADOW, fade)
	var x := rect.position.x + FRAME_BORDER + LEDGER_PAD
	var right := rect.end.x - FRAME_BORDER - LEDGER_PAD
	var y := rect.position.y + FRAME_BORDER + 3
	var elements: Array = spell.get("elements", [])
	var element := str(elements[0]) if not elements.is_empty() else "none"
	_draw_cube(Vector2i(x, y + 3), element, true)
	text(Vector2i(x + 11, y), str(spell["name"]), ink, shade, HERALD, HERALD_SIZE)
	var level := int(spell.get("level", 0))
	if level > 0:
		var lv: String = LEVEL_WORDS[clampi(level, 0, 4)]
		text(Vector2i(right - name_width(lv), y), lv, soft, shade, HERALD, HERALD_SIZE)
	y += LEDGER_HEAD
	var desc := ledger_text(spell)
	if (desc["lines"] as Array).is_empty():
		text(Vector2i(x, y), "TBC", Color(DIM, fade), shade, HERALD, HERALD_SIZE)
	for line: String in desc["lines"]:
		text(Vector2i(x, y), line, soft, shade, HERALD, HERALD_SIZE)
		y += LEDGER_LINE
	# The two bottom lines sit on the frame's floor, whatever the text above.
	y = rect.end.y - FRAME_BORDER - 2 - 13 - 13
	var target := str(spell.get("target", ""))
	if TARGET_TILES.has(target):
		_tile(Vector2i(x, y + 4), TARGET_TILES[target], ROW_TARGET, 7, soft)
	text(Vector2i(x + 10, y), ledger_reach(spell), soft, shade, HERALD, HERALD_SIZE)
	y += 13
	var mx := right
	var bar_end := x
	var bar := str(spell.get("bar", ""))
	if bar != "":
		bar_end = _draw_bar_change(Vector2i(x, y), bar, int(spell["charge_before"]), int(spell["charge_after"]), soft)
	var matchups: Array = spell.get("matchups", [])
	for i in range(matchups.size() - 1, -1, -1):
		var m: Dictionary = matchups[i]
		var label := str(m["label"])
		var need := name_width(label) + 8
		if mx - need < bar_end + 6:
			break
		mx -= name_width(label)
		text(Vector2i(mx, y), label, soft, shade, HERALD, HERALD_SIZE)
		mx -= 8
		var weak := float(m["mult"]) > 1.0
		_arrow(Vector2i(mx, y + 6), weak, Color(WEAK if weak else RESIST, fade))
		mx -= 6


## "WO [cubes before] > [cubes after]", the newly lit cube ringed; when a cast
## now would leave the bar as it is (a Level out of order), "WO [cubes] No
## climb". Returns the x where it ends.
func _draw_bar_change(at: Vector2i, bar: String, before: int, after: int, color: Color) -> int:
	var x := at.x
	var code := ElementCode.code(bar)
	text(Vector2i(x, at.y), code, color, Color(SHADOW, color.a))
	x += text_width(code) + 5
	for c in 3:
		_draw_cube(Vector2i(x + c * TAB_CUBE_STEP, at.y + 3), bar, c < before)
	x += 3 * TAB_CUBE_STEP + 3
	if after == before:
		x += 2
		text(Vector2i(x, at.y), "No climb", Color(DIM, color.a), Color(SHADOW, color.a), HERALD, HERALD_SIZE)
		return x + name_width("No climb")
	for k in 3:
		fill(Rect2i(x + k, at.y + 4 + k, 1, 7 - 2 * k), color)
	x += 7
	for c in 3:
		_draw_cube(Vector2i(x + c * TAB_CUBE_STEP, at.y + 3), bar, c < after)
		if c < after and c >= before:
			_ring(Rect2i(x + c * TAB_CUBE_STEP - 1, at.y + 2, CUBE_SIZE + 2, CUBE_SIZE + 2), Color(RING, color.a))
	return x + 3 * TAB_CUBE_STEP


func _ring(r: Rect2i, color: Color) -> void:
	fill(Rect2i(r.position.x, r.position.y, r.size.x, 1), color)
	fill(Rect2i(r.position.x, r.end.y - 1, r.size.x, 1), color)
	fill(Rect2i(r.position.x, r.position.y + 1, 1, r.size.y - 2), color)
	fill(Rect2i(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), color)


## A 5 x 3 triangle with a dark outline, pointing up (weak) or down (resists).
func _arrow(at: Vector2i, up: bool, color: Color) -> void:
	var rows := ["00100", "01110", "11111"] if up else ["11111", "01110", "00100"]
	for pass_ in 2:
		for y in 3:
			for x in 5:
				if rows[y][x] != "1":
					continue
				if pass_ == 0:
					fill(Rect2i(at.x + x - 1, at.y + y - 1, 3, 3), Color(SHADOW, color.a))
				else:
					fill(Rect2i(at.x + x, at.y + y, 1, 1), color)


func _draw_row(cell: Rect2i, spell: Dictionary, charge: int, bright: bool) -> void:
	# The rows were drawn on a 16-pixel cell; centre that on taller cells.
	var top := cell.position.y + (cell.size.y - 16) / 2
	# No gutter: the target glyph is the row's left margin.
	var x := cell.position.x + 1
	var detail := SOFT if bright else DIM
	var target := str(spell.get("target", ""))
	if TARGET_TILES.has(target):
		_tile(Vector2i(x, top + 5), TARGET_TILES[target], ROW_TARGET, 7, detail)
	text(Vector2i(x + NAME_X, top + 2), str(spell["name"]), INK if bright else DIM, SHADOW, HERALD, HERALD_SIZE)
	var cubes_x := cell.end.x - RIGHT_INSET - CLUSTER_W
	var count := pip_count(int(spell.get("level", 0)))
	if not _charged(_set):
		var elements: Array = spell.get("elements", [])
		var element := str(elements[0]) if not elements.is_empty() else "none"
		var hollow: Array = CLUSTER_LAYOUT[clampi(int(spell.get("level", 1)), 1, 3)]
		for at: Vector2i in hollow:
			_draw_hollow(Vector2i(cubes_x, top + 1) + at, element)
	elif count > 0:
		_draw_cluster(Vector2i(cubes_x, top + 1), spell.get("elements", []), count, charge)
	else:
		var elements: Array = spell.get("elements", [])
		_draw_hollow(Vector2i(cubes_x, top + 1) + CLUSTER_LAYOUT[1][0], str(elements[0]) if not elements.is_empty() else "none")
	var sx := cubes_x - CUBE_GAP - STAT_W
	var status := str(spell.get("status", ""))
	if status != "":
		_draw_chip(Vector2i(sx, top + 3), _status_key(status, bool(spell.get("negative", false))), bright)
	var left := int(spell.get("cooldown", 0))
	var rest := int(spell.get("rest", 0))
	if left > 0 or rest > 0:
		var color := RESTING if left > 0 else detail
		_tile(Vector2i(sx + 11, top + 5), 0, ROW_HOURGLASS, 5, color)
		text(Vector2i(sx + 18, top + 2), str(left if left > 0 else rest), color, SHADOW)


func _status_key(status: String, negative: bool) -> String:
	if STATUS_TILES.has(status):
		return status
	return "down" if negative else "up"


func _draw_chip(at: Vector2i, key: String, bright: bool) -> void:
	_tile(at, STATUS_TILES[key], ROW_CHIP if bright else ROW_CHIP_DIM, CHIP)


## Draws the size-square tile at (col, row) of the icon sheet, tinted.
func _tile(at: Vector2i, col: int, row: int, size_px: int, tint: Color = Color.WHITE) -> void:
	draw_texture_rect_region(ICONS, Rect2(at, Vector2(size_px, size_px)),
		Rect2(col * ICON_CELL, row * ICON_CELL, size_px, size_px), tint)


func _draw_set_tab(i: int, tint: Color) -> void:
	var tab := _set_tab_rect(i)
	frame(tab, tint)
	var set: Dictionary = _sets[i]
	var code := str(set["code"])
	var x := tab.position.x + FRAME_BORDER + TAB_PAD
	text(Vector2i(x, tab.position.y + FRAME_BORDER + 1), code, INK if i == _set else SOFT, SHADOW)
	if not _charged(i):
		return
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


## A spell that needs no charge (Level I or no Level) shows its element as a
## hollow cube: the cube's coloured outline only.
func _draw_hollow(at: Vector2i, element: String) -> void:
	var col := CUBE_TILES.find(element.to_lower())
	if col < 0 or col > CUBE_TILES.find("none"):
		col = CUBE_TILES.find("none")
	_tile(at, col, ROW_HOLLOW, CUBE_SIZE)


func _draw_cube(at: Vector2i, element: String, lit: bool) -> void:
	var key := element.to_lower() if lit else "ghost"
	var col := CUBE_TILES.find(key)
	if col < 0:
		col = CUBE_TILES.find("none")
	_tile(at, col, ROW_CUBE, CUBE_SIZE)
