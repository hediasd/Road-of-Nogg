## The formation battle's spell window: the arc prototype's window, with one
## addition in the ledger. A spell that carries `"tiles"` (an Array of
## Vector2i, depth then lane, on the target's side) gets a small map of the
## 3 x 5 grid in the ledger's lower right, the tiles it hits lit. A spell may
## also carry `"reach"`, a short phrase that replaces the target word in the
## reach line ("Lane", "Cross", "3 x 3"). Everything else is the base window's.

extends "res://battle/arc_prototype/hud/ArcSpellWindow.gd"

const GRID_DEPTHS := 3
const GRID_LANES := 5
## One cell is MINI_CELL art px square, MINI_GAP apart.
const MINI_CELL := 3
const MINI_GAP := 1
## Space from the grid's bottom edge to the ledger's inner bottom.
const MINI_FLOOR := 15
## Clear space kept between description text and the grid.
const MINI_CLEAR := 4
const MINI_OFF := Color8(60, 66, 68)


## The mini grid's rectangle, in art pixels.
func mini_grid_rect() -> Rect2i:
	var rect := ledger_rect()
	var w := GRID_DEPTHS * MINI_CELL + (GRID_DEPTHS - 1) * MINI_GAP
	var h := GRID_LANES * MINI_CELL + (GRID_LANES - 1) * MINI_GAP
	var right := rect.end.x - FRAME_BORDER - LEDGER_PAD
	var bottom := rect.end.y - FRAME_BORDER - MINI_FLOOR
	return Rect2i(right - w, bottom - h, w, h)


func ledger_reach(spell: Dictionary) -> String:
	var phrase := str(spell.get("reach", ""))
	if phrase == "":
		return super(spell)
	var plain := spell.duplicate()
	plain["target"] = ""
	var rest := super(plain)
	return phrase if rest == "" else "%s   %s" % [phrase, rest.strip_edges()]


func ledger_text(spell: Dictionary) -> Dictionary:
	var out := super(spell)
	if (spell.get("tiles", []) as Array).is_empty():
		return out
	# Lines whose rows reach the grid are cut to stop MINI_CLEAR short of it.
	var grid := mini_grid_rect()
	var x := ledger_rect().position.x + FRAME_BORDER + LEDGER_PAD
	var y := ledger_rect().position.y + FRAME_BORDER + 3 + LEDGER_HEAD
	var lines: Array = out["lines"]
	for i in lines.size():
		var line_bottom := y + LEDGER_LINE * (i + 1)
		if line_bottom <= grid.position.y:
			continue
		var room := grid.position.x - MINI_CLEAR - x
		var line: String = lines[i]
		if name_width(line) > room:
			while line != "" and name_width(line + "...") > room:
				line = line.substr(0, line.length() - 1)
			lines[i] = line.strip_edges() + "..."
			out["cut"] = true
	return out


func _draw_ledger(spell: Dictionary, tint: Color) -> void:
	super(spell, tint)
	var tiles: Array = spell.get("tiles", [])
	if tiles.is_empty():
		return
	var fade := clampf(_ledger_t / LEDGER_FADE, 0.0, 1.0)
	var grid := mini_grid_rect()
	for depth in GRID_DEPTHS:
		for lane in GRID_LANES:
			var lit := tiles.has(Vector2i(depth, lane))
			var color := WEAK if lit else MINI_OFF
			fill(Rect2i(grid.position.x + depth * (MINI_CELL + MINI_GAP),
				grid.position.y + lane * (MINI_CELL + MINI_GAP), MINI_CELL, MINI_CELL), Color(color, fade))
