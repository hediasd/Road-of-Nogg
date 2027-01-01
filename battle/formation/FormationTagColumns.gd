## Where the creatures' name tags stand in the formation battle: in a column at either side
## of the crowd, so that no name covers a creature and the names have air between them.
##
##   Snowzilla  -------\  (o)
##   1400/1400          (o)   (o)-------- Kraken
##                         (o)----\       Summoner
##                                 \----- Megidos
##
## It works in art pixels on what `FormationTags` hands it, and knows no nodes, camera or
## rules. Within a column the tags follow their creatures' order from top to bottom, so
## their lines cannot cross. Which creature goes to which side is chosen for all together:
## the lines should be short and level, and run over nobody else.
##
## Since the camera never rests, it keeps what it has chosen until something else has been
## clearly better for a while.

extends RefCounted

const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const TagScript = preload("res://battle/formation/FormationTag.gd")

const SIDES := [-1, 1]
## Between two tags, from the crowd to a column, and from a window to a tag.
const APART := 10.0
const OFF := 10.0
const CLEAR := 5.0
## A column steps farther out by this much at a time, up to so far, to clear creatures the
## group has nothing to do with.
const STEP_OUT := 10
const STEP_OUT_MOST := 120
const COST_STEP_OUT := 6.0
const KEEP_STEP := 400.0

## What an arrangement costs: for each art pixel, or for each one of area.
const COST_LONG := 2.0
const COST_RISE := 5.0
## Where the line has no room to climb at 45 degrees.
const COST_STEEP := 30.0
## The line over somebody else, who would then seem to be the owner.
const COST_LINE_OVER := 10.0
const LINE_SAMPLE := 4
const COST_COVER := 1.0
## What does not fit between the windows.
const COST_NO_ROOM := 200.0
## Holding on to a less good point of the creature, for each place in the list.
const COST_LOW_HOLD := 15.0

## The sides are looked at anew this often. How much better others would be adds up, and when
## that reaches PATIENCE, in cost times seconds, they are taken; less than WORTH_IT never counts.
const LOOK_EVERY := 0.1
const WORTH_IT := 250.0
const PATIENCE := 900.0
## The line lets go of its point for one this much better.
const BETTER_HOLD := 180.0
## How far a creature must be past another before their tags change places.
const PASSED := 9.0

## id -> its side, and which of its points its line holds on to.
var _sides := {}
var _holds := {}
## side -> ids from top to bottom.
var _order := {-1: [], 1: []}
## side -> how far the column has stepped out.
var _stepped := {-1: 0, 1: 0}
var _look := 0.0
var _annoyed := 0.0

# What `arrange` was last given.
var _tags := {}
var _bodies := {}
var _windows: Array[Rect2] = []
var _view := Vector2.ZERO
## side -> the crowd's edge there, after the step out.
var _edges := {}


func clear() -> void:
	_sides.clear()
	_holds.clear()
	_order = {-1: [], 1: []}
	_stepped = {-1: 0, 1: 0}
	_annoyed = 0.0


## Places the tags that are up or about to come up.
##   tags      id -> {"size": Vector2 of the text, "line": from its top to its line,
##             "holds": {side: the points its line may hold on to, the best first}}
##   bodies    id -> the box of each creature in sight, of these and all others
##   windows   boxes the tags keep off
## Returns id -> {"side", "hold": the place of its point in the list, "at": the top left of
## the text, "passed": whether it just changed places with a neighbour}. A tag that gets
## another side, or has passed, should go and come up again there, not slide.
func arrange(tags: Dictionary, bodies: Dictionary, windows: Array[Rect2], view: Vector2, delta: float) -> Dictionary:
	_tags = tags
	_bodies = bodies
	_windows = windows
	_view = view
	for id: int in _sides.keys():
		if not tags.has(id):
			_sides.erase(id)
			_holds.erase(id)
	_look -= delta
	if tags.is_empty():
		_annoyed = 0.0
		return {}
	_find_edges()
	if _sides.size() < tags.size() or _look <= 0.0:
		_look = LOOK_EVERY
		_choose_sides()
	return _places()


func _find_edges() -> void:
	_edges = {-1: INF, 1: -INF}
	for id: int in _tags:
		var body := _body(id)
		_edges[-1] = minf(_edges[-1], body.position.x)
		_edges[1] = maxf(_edges[1], body.end.x)
	# Past those the group has nothing to do with, when the column would stand on them.
	var strangers := _bodies.keys().filter(func(id: int) -> bool: return not _tags.has(id))
	for side: int in SIDES:
		var least := INF
		var pick := 0
		for step in range(0, STEP_OUT_MOST + 1, STEP_OUT):
			var column := _column(_tags.keys(), side, _edges[side] + side * step)
			var cost := step * COST_STEP_OUT - (KEEP_STEP if step == _stepped[side] else 0.0)
			for id: int in _tags:
				var tag: Dictionary = _tags[id]
				var text := Rect2(Vector2(column, tag["holds"][side][0].y - tag["line"]), tag["size"])
				for other: int in strangers:
					cost += text.intersection(_bodies[other]).get_area() * COST_COVER
			if cost < least:
				least = cost
				pick = step
		_stepped[side] = pick
		_edges[side] += side * pick


## A creature's box; one that has just left the board is where its tag's line ends.
func _body(id: int) -> Rect2:
	return _bodies.get(id, Rect2(_tags[id]["holds"][1][0], Vector2.ONE))


# --- Sides --------------------------------------------------------------------

func _choose_sides() -> void:
	var ids: Array = _tags.keys()
	var holds := {}
	for id: int in ids:
		for side: int in SIDES:
			holds[[id, side]] = _hold_costs(id, side)
	var known := ids.filter(func(id: int) -> bool: return _sides.has(id))
	var now := INF
	if known.size() == ids.size():
		now = _cost_of(ids, _sides, holds)
		# Nothing can cost less than the lines' lengths, so mostly there is nothing to look for.
		var floor_cost := 0.0
		for id: int in ids:
			floor_cost += minf(holds[[id, -1]]["long"], holds[[id, 1]]["long"])
		if now - floor_cost <= WORTH_IT:
			_annoyed = 0.0
			_choose_holds(holds, [])
			return
	# The ways to share them out, as bits: one for each on the right. Once all have a side,
	# only those that move one or two of them, so a look stays short with six.
	var all := (1 << ids.size()) - 1
	var fixed := 0
	var right := 0
	for k in ids.size():
		if _sides.has(ids[k]):
			fixed |= 1 << k
			right |= 1 << k if _sides[ids[k]] > 0 else 0
	var costs := {}
	var best := 0
	var least := INF
	var stay := 0
	var stay_least := INF
	for part in all + 1:
		if fixed == all and _count_bits(part ^ right) > 2:
			continue
		var cost := 0.0
		for side: int in SIDES:
			var key := [part if side > 0 else all ^ part, side]
			if not costs.has(key):
				costs[key] = _side_cost(_picked(ids, key[0]), side, holds)
			cost += costs[key]
		if cost < least:
			least = cost
			best = part
		if cost < stay_least and part & fixed == right:
			stay_least = cost
			stay = part
	_annoyed = _annoyed + (stay_least - least) * LOOK_EVERY if stay_least - least > WORTH_IT else 0.0
	# Until that is enough, only the new ones get a side.
	if _annoyed < PATIENCE and not known.is_empty():
		best = stay
	else:
		_annoyed = 0.0
	var changed: Array = []
	for k in ids.size():
		var side := 1 if best & (1 << k) else -1
		if _sides.get(ids[k], 0) != side:
			changed.append(ids[k])
		_sides[ids[k]] = side
	_choose_holds(holds, changed)


func _choose_holds(holds: Dictionary, changed: Array) -> void:
	for id: int in _sides:
		var found: Dictionary = holds[[id, _sides[id]]]
		if id in changed or found["costs"][_holds[id]] > found["costs"][found["best"]] + BETTER_HOLD:
			_holds[id] = found["best"]


static func _count_bits(value: int) -> int:
	var count := 0
	while value:
		count += value & 1
		value >>= 1
	return count


static func _picked(ids: Array, part: int) -> Array:
	var out: Array = []
	for k in ids.size():
		if part & (1 << k):
			out.append(ids[k])
	return out


func _cost_of(ids: Array, sides: Dictionary, holds: Dictionary) -> float:
	var cost := 0.0
	for side: int in SIDES:
		cost += _side_cost(ids.filter(func(id: int) -> bool: return sides[id] == side), side, holds)
	return cost


## What each point of a creature costs if its line leaves level to a side: {"costs", "best":
## the place of the cheapest, "long": what the line's length alone costs from there}.
func _hold_costs(id: int, side: int) -> Dictionary:
	var edge: float = _edges[side] + side * OFF
	var costs: Array[float] = []
	var points: Array = _tags[id]["holds"][side]
	var best := 0
	for k in points.size():
		var at: Vector2 = points[k]
		var cost := k * COST_LOW_HOLD + absf(edge - at.x) * COST_LONG
		for other: int in _bodies:
			var body: Rect2 = _bodies[other]
			if other != id and at.y > body.position.y and at.y < body.end.y:
				cost += maxf(0.0, minf(maxf(at.x, edge), body.end.x) - maxf(minf(at.x, edge), body.position.x)) \
					* COST_LINE_OVER
		costs.append(cost)
		if cost < costs[best]:
			best = k
	return {"costs": costs, "best": best, "long": absf(edge - points[best].x) * COST_LONG}


## What a side costs with these in it, as it would be drawn.
func _side_cost(ids: Array, side: int, holds: Dictionary) -> float:
	if ids.is_empty():
		return 0.0
	var wanted := {}
	for id: int in ids:
		wanted[id] = _tags[id]["holds"][side][holds[[id, side]]["best"]].y
	var order := ids.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return wanted[a] < wanted[b])
	var column := _column(ids, side, _edges[side])
	var rows := _rows(order, wanted, _room(ids, column))
	var cost: float = rows["over"] * COST_NO_ROOM
	for id: int in ids:
		var tag: Dictionary = _tags[id]
		var at: Vector2 = tag["holds"][side][holds[[id, side]]["best"]]
		var text := Rect2(Vector2(column, rows[id] - tag["line"]), tag["size"])
		var long := maxf(0.0, ((column if side > 0 else text.end.x) - at.x) * side)
		var rise: float = rows[id] - at.y
		cost += long * COST_LONG + absf(rise) * COST_RISE \
			+ maxf(0.0, absf(rise) - maxf(0.0, long - TagScript.LEVEL)) * COST_STEEP
		for other: int in _bodies:
			var body: Rect2 = _bodies[other]
			cost += text.intersection(body).get_area() * COST_COVER
			if other != id:
				cost += _line_over(at, side, long, rise, body) * COST_LINE_OVER
	return cost


## How many art pixels of a line, up to its text, lie on a box.
static func _line_over(at: Vector2, side: int, long: float, rise: float, box: Rect2) -> float:
	var end := Vector2(at.x + side * long, at.y + rise)
	if not box.intersects(Rect2(at, Vector2.ZERO).expand(end).grow(1.0)):
		return 0.0
	var on := 0.0
	for k in range(0, int(long), LINE_SAMPLE):
		if box.has_point(at + Vector2(side * k, signf(rise) * minf(k, absf(rise)))):
			on += LINE_SAMPLE
	return on


# --- Places -------------------------------------------------------------------

func _places() -> Dictionary:
	var out := {}
	for side: int in SIDES:
		var ids: Array = _tags.keys().filter(func(id: int) -> bool: return _sides[id] == side)
		var wanted := {}
		for id: int in ids:
			wanted[id] = _tags[id]["holds"][side][_holds[id]].y
		var order: Array = _order[side].filter(func(id: int) -> bool: return id in ids)
		for id: int in ids:
			if not id in order:
				var k := 0
				while k < order.size() and wanted[order[k]] < wanted[id]:
					k += 1
				order.insert(k, id)
		var passed: Array = []
		for k in range(1, order.size()):
			if wanted[order[k - 1]] > wanted[order[k]] + PASSED:
				var lower: int = order[k - 1]
				order[k - 1] = order[k]
				order[k] = lower
				passed.append_array([order[k - 1], lower])
		_order[side] = order
		if ids.is_empty():
			continue
		var column := _column(ids, side, _edges[side])
		var rows := _rows(order, wanted, _room(ids, column))
		for id: int in ids:
			out[id] = {"side": side, "hold": _holds[id], "passed": id in passed,
				"at": Vector2(column, rows[id] - _tags[id]["line"])}
	return out


func _widest(ids: Array) -> float:
	var wide := 0.0
	for id: int in ids:
		wide = maxf(wide, _tags[id]["size"].x)
	return wide


## The left edge of a column beside the crowd, inside the screen.
func _column(ids: Array, side: int, edge: float) -> float:
	var margin := float(PixelDraw.SCREEN_MARGIN)
	if side < 0:
		return maxf(margin, edge - OFF - _widest(ids))
	return minf(_view.x - margin - _widest(ids), edge + OFF)


## The stretch of a column clear of the windows: [top, bottom].
func _room(ids: Array, column: float) -> Array:
	var top := float(PixelDraw.SCREEN_MARGIN)
	var bottom := _view.y - PixelDraw.SCREEN_MARGIN
	var wide := _widest(ids)
	for window in _windows:
		if window.end.x + CLEAR < column or window.position.x - CLEAR > column + wide:
			continue
		if window.get_center().y < _view.y * 0.5:
			top = maxf(top, window.end.y + CLEAR)
		else:
			bottom = minf(bottom, window.position.y - CLEAR)
	return [top, bottom]


## The height of each tag's line, as near to `wanted` as they fit in this order; and "over",
## by how much they do not fit.
func _rows(order: Array, wanted: Dictionary, room: Array) -> Dictionary:
	var above := {}
	var below := {}
	for id: int in order:
		above[id] = float(_tags[id]["line"])
		below[id] = _tags[id]["size"].y - above[id]
	# Those that would touch are one block, which stands where its tags want to on average.
	var blocks: Array = []
	for id: int in order:
		blocks.append({"ids": [id], "offsets": [0.0], "sum": wanted[id], "at": wanted[id]})
		while blocks.size() > 1:
			var upper: Dictionary = blocks[-2]
			var lower: Dictionary = blocks[-1]
			var step: float = upper["offsets"][-1] + below[upper["ids"][-1]] + APART + above[lower["ids"][0]]
			if upper["at"] + step <= lower["at"]:
				break
			for k in lower["ids"].size():
				upper["ids"].append(lower["ids"][k])
				upper["offsets"].append(step + lower["offsets"][k])
			upper["sum"] += lower["sum"] - step * lower["ids"].size()
			upper["at"] = upper["sum"] / upper["ids"].size()
			blocks.pop_back()
	var out := {}
	for block: Dictionary in blocks:
		for k in block["ids"].size():
			out[block["ids"][k]] = block["at"] + block["offsets"][k]
	# Up from the bottom, then down from the top, which has the last word.
	var bottom: float = room[1]
	for k in range(order.size() - 1, -1, -1):
		out[order[k]] = minf(out[order[k]], bottom - below[order[k]])
		bottom = out[order[k]] - above[order[k]] - APART
	var top: float = room[0]
	for id: int in order:
		out[id] = maxf(out[id], top + above[id])
		top = out[id] + below[id] + APART
	out["over"] = maxf(0.0, top - APART - float(room[1]))
	return out
