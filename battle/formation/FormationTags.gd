## The creatures' name tags (`FormationTag`): whose is up, what it says and where it hangs.
##
## A tag is up only while its creature matters:
##   - the pointer is over the creature;
##   - it is the creature's turn;
##   - the creature is the selected target;
##   - it was just hit or healed (for NEWS_TIME), unless `quiet`.
##
## The camera never rests, so a tag must not look for its place anew every frame. It holds on
## to one point of its creature's outline and hangs from it in one of a few slots, text and
## line as one rigid piece: as the camera turns, the tag goes where the creature goes and
## nothing in it moves. It changes its slot only when the slot has been bad for a while and
## another is clearly better. It then goes and comes up again there, rather than slide across
## the creatures between.
##
## What makes a slot bad, from worst to least: being off the screen, on a window or on
## another tag; a line that runs over somebody else; covering a creature or a feet bar;
## holding on to a part of the creature that somebody nearer hides; being far away; being on
## the side where the others stand.
##
## It reads the units the scene built and never touches the rules. Screen pixels, except
## where it says art pixels.

extends Control

const TagScript = preload("res://battle/formation/FormationTag.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")

const APPEAR_TIME := 0.18
const VANISH_TIME := 0.10
## How long a hit or a heal keeps a tag up, and how long the shown HP takes over a whole bar.
const NEWS_TIME := 0.9
const COUNT_TIME := 0.15
## A short, fast shake on a hit, in art pixels.
const TREMBLE_TIME := 0.12
const TREMBLE_REACH := 1.5
const TREMBLE_HZ := 32.0
## A creature's screen box is at least this wide for the pointer.
const HOVER_MIN_WIDTH := 36.0

## [gap, rise] in art pixels, on either side; see `FormationTag.slot`.
const REACHES := [[10, 0], [14, -8], [14, 8], [20, 0], [24, -18], [24, 18], [34, -24], [34, 24], [36, -8],
	[36, -30], [36, 30], [46, -24], [46, 24], [52, -44], [52, 44], [56, -16], [56, 16], [66, -56], [66, 56]]
## How far down the creature the line may hold on, as shares of its height.
const HOLDS := [0.35, 0.6, 0.15, 0.03, 0.85]
## Art pixels a tag keeps from windows and from other tags.
const CLEARANCE := 3
## What a slot costs: for each art pixel covered, or once. A tag covers about 2800.
const COST_BLOCKED := 100000.0
const COST_BODY := 2.0
const COST_OWN_BODY := 3.0
## For each art pixel of the line on somebody else, who would then seem to be the owner.
const COST_LINE := 60.0
const LINE_SAMPLE := 4
const COST_BAR := 3.0
const COST_HIDDEN_HOLD := 900.0
const COST_LOW_HOLD := 15.0
const COST_FAR := 7.0
const COST_INWARD := 150.0
## A tag looks for a better slot this often. How much better the best one is adds up, and
## when that reaches PATIENCE, in cost times seconds, the tag goes there: soon from a very bad
## slot, slowly from one a little worse, never for less than WORTH_IT. MOST_AT_ONCE keeps a
## window that only passes by from sending it away.
const LOOK_EVERY := 0.1
const WORTH_IT := 300.0
const PATIENCE := 1500.0
const MOST_AT_ONCE := 5000.0
## For taking the place of a less important tag that is up.
const COST_OUSTING := 800.0

## While set, a blow raises no tag. Several at once would bury the creatures they belong
## to; the numbers and the feet bars say it all.
var quiet := false
## Whether tags also show the units' codes, for a window that speaks of units by them.
var codes := false:
	set(value):
		if value != codes:
			codes = value
			for id: int in _states:
				_states[id]["tag"].code = _states[id]["code"] if codes else ""
				_states[id]["tag"].queue_redraw()

var _camera: Camera3D
var _units := {}
## id -> {"tag", "team", "code", "hp", "shown", "most", "alive", "defending", "up", "news",
## "tremble", "look", "slot" (null: none yet), "leaving", "bad", "outline"}.
var _states := {}
var _active := -1
var _target := -1
var _hovered := -1
var _pointer := Vector2(-1.0, -1.0)
var _keep_out: Array[Rect2] = []
var _bars := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# --- What the scene tells it --------------------------------------------------

## `units` is the scene's id -> {"root", "sprite", "height"}, read live; `sprites` id -> Texture2D.
func setup(camera: Camera3D, units: Dictionary, fighters: Array, sprites: Dictionary) -> void:
	for id: int in _states:
		_states[id]["tag"].queue_free()
	_states.clear()
	_camera = camera
	_units = units
	_active = -1
	_target = -1
	_hovered = -1
	for entry: Dictionary in fighters:
		_add(entry, sprites.get(int(entry["id"])))


func sync(fighters: Array) -> void:
	for entry: Dictionary in fighters:
		var state: Dictionary = _states.get(int(entry["id"]), {})
		if state.is_empty():
			continue
		state["hp"] = int(entry["hp"])
		state["most"] = maxi(1, int(entry["max_hp"]))
		state["alive"] = int(entry["hp"]) > 0
		state["defending"] = bool(entry.get("defending", false))


## Gives a unit that joined in the middle of a battle its tag, up for a moment. It must
## already be in the scene's unit table.
func join(entry: Dictionary, sprite: Texture2D) -> void:
	if _states.has(int(entry["id"])):
		_states[int(entry["id"])]["tag"].queue_free()
	_add(entry, sprite)
	_states[int(entry["id"])]["news"] = 0.0


## The unit fell or left: its tag shows it down, then goes.
func lay_down(id: int) -> void:
	_states[id]["hp"] = 0
	_states[id]["shown"] = 0.0
	_states[id]["alive"] = false


func hit(id: int, amount: int) -> void:
	if not _states.has(id):
		return
	_states[id]["hp"] = maxi(0, int(_states[id]["hp"]) - amount)
	_states[id]["tremble"] = 0.0
	_raise(id)


func heal(id: int, amount: int) -> void:
	if not _states.has(id):
		return
	_states[id]["hp"] = mini(int(_states[id]["most"]), int(_states[id]["hp"]) + amount)
	_raise(id)


func _raise(id: int) -> void:
	if not quiet:
		_states[id]["news"] = 0.0


func set_active(id: int) -> void:
	_active = id


func set_target(id: int) -> void:
	_target = id


## The pointer; a negative point means no pointer.
func set_pointer(point: Vector2) -> void:
	_pointer = point
	_hovered = unit_at(point)


## Boxes no tag may cover: the prompt and open windows.
func set_keep_out(boxes: Array[Rect2]) -> void:
	_keep_out = boxes


## The feet bars, id -> box, which a tag had better not cover.
func set_bars(boxes: Dictionary) -> void:
	_bars = boxes


# --- What the scene asks it ---------------------------------------------------

func has_tag(id: int) -> bool:
	return _states.has(id)


func is_down(id: int) -> bool:
	return not bool(_states[id]["alive"])


func shown_hp(id: int) -> int:
	return roundi(_states[id]["shown"])


func is_shown(id: int) -> bool:
	return _states.has(id) and float(_states[id]["up"]) > 0.5


## What a tag's text and bar cover.
func tag_screen_box(id: int) -> Rect2:
	var tag: TagScript = _states[id]["tag"]
	var box := tag.text_box(tag.slot)
	return Rect2(tag.position + Vector2(box.position) * tag.scale, Vector2(box.size) * tag.scale)


func wants(id: int) -> bool:
	if id == _hovered:
		return true
	var state: Dictionary = _states[id]
	if not bool(state["alive"]):
		return float(state["news"]) < NEWS_TIME
	return id == _active or id == _target or float(state["news"]) < NEWS_TIME


## The standing unit under a point, the nearest to the camera first, or -1; `team` narrows
## it to one side.
func unit_at(point: Vector2, team: int = -1) -> int:
	if _camera == null or point.x < 0.0:
		return -1
	var best := -1
	var least := INF
	for id: int in _units:
		if not _states.has(id) or is_down(id) or (team != -1 and int(_states[id]["team"]) != team):
			continue
		if unit_screen_box(id).has_point(point):
			var depth := _camera.global_position.distance_to((_units[id]["root"] as Node3D).global_position)
			if depth < least:
				best = id
				least = depth
	return best


## A unit's box for the pointer, from its feet up to its head.
func unit_screen_box(id: int) -> Rect2:
	var feet := _feet(id)
	var tall := _tall(id)
	var wide := maxf(tall * 0.8, HOVER_MIN_WIDTH)
	return Rect2(feet.x - wide * 0.5, feet.y - tall, wide, tall)


# --- Every frame --------------------------------------------------------------

func _process(delta: float) -> void:
	if _camera == null:
		return
	# The pointer stays put while creatures move, so re-test what it is over.
	_hovered = unit_at(_pointer)
	var bodies := _bodies()
	# The ids of the tags that have their place already.
	var taken: Array[int] = []
	for id: int in _by_importance():
		var state: Dictionary = _states[id]
		state["news"] = float(state["news"]) + delta
		state["tremble"] = float(state["tremble"]) + delta
		_count(state, delta)
		_hang(id, state, delta, taken, bodies)


## The acting unit and the target keep their place; the others make way for them.
func _by_importance() -> Array:
	var ids := _states.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ranks := [a, b].map(func(id: int) -> int: return [_active, _target, _hovered].find(id) + (0 if id in
			[_active, _target, _hovered] else 9))
		return ranks[0] < ranks[1] or (ranks[0] == ranks[1] and a < b))
	return ids


func _count(state: Dictionary, delta: float) -> void:
	var step := maxf(1.0, float(state["most"]) * delta / COUNT_TIME)
	state["shown"] = move_toward(float(state["shown"]), float(state["hp"]), step)
	var tag: TagScript = state["tag"]
	var now := [roundi(state["shown"]), int(state["most"]), bool(state["alive"]), bool(state["defending"])]
	if now != [tag.shown, tag.most, tag.alive, tag.defending]:
		tag.shown = now[0]
		tag.most = now[1]
		tag.alive = now[2]
		tag.defending = now[3]
		tag.queue_redraw()


func _hang(id: int, state: Dictionary, delta: float, taken: Array[int], bodies: Dictionary) -> void:
	var tag: TagScript = state["tag"]
	var wanted := wants(id)
	if float(state["up"]) <= 0.0:
		state["leaving"] = false
		state["slot"] = null
		if not wanted:
			tag.visible = false
			return
	tag.scale = Vector2.ONE * _art()
	state["look"] = float(state["look"]) - delta
	if state["slot"] == null:
		_take(state, _best(id, _around(id, taken, bodies), INF)["slot"])
	elif wanted and not state["leaving"] and float(state["look"]) <= 0.0:
		state["look"] = LOOK_EVERY
		var around := _around(id, taken, bodies)
		var now := _cost(id, state["slot"], around, INF)
		# No slot costs less than nothing, so most of the time there is nothing to search.
		var best := {} if now < WORTH_IT else _best(id, around, now - WORTH_IT)
		if best.is_empty():
			state["bad"] = 0.0
		else:
			state["bad"] = float(state["bad"]) + minf(now - float(best["cost"]), MOST_AT_ONCE) * LOOK_EVERY
			state["leaving"] = float(state["bad"]) >= PATIENCE
	var goal := 1.0 if wanted and not state["leaving"] else 0.0
	var up := move_toward(float(state["up"]), goal, delta / (APPEAR_TIME if goal > 0.0 else VANISH_TIME))
	if up != tag.up:
		tag.up = up
		tag.queue_redraw()
	state["up"] = up
	tag.visible = up > 0.0
	var shake := 0.0
	if float(state["tremble"]) < TREMBLE_TIME:
		shake = sin(float(state["tremble"]) * TAU * TREMBLE_HZ) * TREMBLE_REACH * _art() \
			* (1.0 - float(state["tremble"]) / TREMBLE_TIME)
	tag.position = (_hold(id, state["slot"]) + Vector2(shake, 0.0)).round()
	if goal > 0.0:
		taken.append(id)


func _take(state: Dictionary, slot: Dictionary) -> void:
	state["slot"] = slot
	state["bad"] = 0.0
	state["tag"].slot = slot
	state["tag"].queue_redraw()


# --- Slots --------------------------------------------------------------------

## The cheapest slot, or {} when none costs less than `limit`.
func _best(id: int, around: Dictionary, limit: float) -> Dictionary:
	var best := {}
	for reach: Array in REACHES:
		if float(reach[0]) * COST_FAR >= limit:
			continue
		for side: int in [-1, 1]:
			for hold: float in HOLDS:
				var slot := {"side": side, "gap": reach[0], "rise": reach[1], "hold": hold}
				var cost := _cost(id, slot, around, limit)
				if cost < limit:
					limit = cost
					best = {"cost": cost, "slot": slot}
	return best


## What a tag has to mind where it hangs, the same for all its slots: {"blocks": boxes it must
## keep off, "ousted": the less important tags in sight, "own": its creature, "others":
## [box, whether it is nearer to the camera], "bars", "out": the side away from the others}.
func _around(id: int, taken: Array[int], bodies: Dictionary) -> Dictionary:
	var clear := CLEARANCE * _art()
	var feet := _feet(id)
	var blocks: Array[Rect2] = []
	for window in _keep_out:
		blocks.append(window.grow(clear))
	var ousted: Array[Rect2] = []
	for other: int in _states:
		if other == id:
			continue
		if taken.has(other):
			blocks.append(tag_screen_box(other).grow(clear))
		elif is_shown(other):
			ousted.append(tag_screen_box(other))
	var others: Array = []
	var middle := 0.0
	for other: int in bodies:
		var body: Rect2 = bodies[other]
		middle += body.get_center().x / bodies.size()
		if other != id:
			# Lower on the screen is nearer to the camera.
			others.append([body, body.end.y > feet.y])
	var bars: Array[Rect2] = []
	for other: int in _bars:
		if other != id:
			bars.append(_bars[other])
	return {"blocks": blocks, "ousted": ousted, "own": bodies.get(id, Rect2()), "others": others, "bars": bars,
		"out": 1 if feet.x >= middle else -1}


## What is in a slot's way; some number over `limit` once it is over it.
func _cost(id: int, slot: Dictionary, around: Dictionary, limit: float) -> float:
	var art := _art()
	var pixel := art * art
	var hold := _hold(id, slot)
	var text := (_states[id]["tag"] as TagScript).text_box(slot)
	var box := Rect2(hold + Vector2(text.position) * art, Vector2(text.size) * art)
	var cost := float(slot["gap"]) * COST_FAR + HOLDS.find(slot["hold"]) * COST_LOW_HOLD
	if slot["side"] != around["out"]:
		cost += COST_INWARD
	var view := Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-PixelDraw.SCREEN_MARGIN * art)
	var outside := box.get_area() - box.intersection(view).get_area()
	if outside > 1.0:
		cost += COST_BLOCKED + outside / pixel
	for block: Rect2 in around["blocks"]:
		if box.intersects(block):
			cost += COST_BLOCKED + box.intersection(block).get_area() / pixel
	cost += box.intersection(around["own"]).get_area() / pixel * COST_OWN_BODY
	for other: Rect2 in around["ousted"]:
		if box.intersects(other):
			cost += COST_OUSTING
	for bar: Rect2 in around["bars"]:
		cost += box.intersection(bar).get_area() / pixel * COST_BAR
	for other: Array in around["others"]:
		if cost >= limit:
			break
		var body: Rect2 = other[0]
		cost += box.intersection(body).get_area() / pixel * COST_BODY + line_over(hold, slot, body) * COST_LINE
		if other[1] and body.has_point(hold):
			cost += COST_HIDDEN_HOLD
	return cost


## How many art pixels of a slot's line, up to its text, lie on a box.
func line_over(hold: Vector2, slot: Dictionary, box: Rect2) -> int:
	var art := _art()
	var side := float(slot["side"])
	var rise := int(slot["rise"])
	var on := 0
	for k in range(0, int(slot["gap"]), LINE_SAMPLE):
		var at := Vector2(side * k, signi(rise) * mini(k, absi(rise)))
		if box.has_point(hold + at * art):
			on += LINE_SAMPLE
	return on


## The boxes of the creatures in sight, as drawn.
func _bodies() -> Dictionary:
	var out := {}
	for id: int in _units:
		if not _states.has(id) or not (_units[id]["root"] as Node3D).visible:
			continue
		var feet := _feet(id)
		var tall := _tall(id)
		var outline: Dictionary = _states[id]["outline"]
		var wide := tall * float(outline["size"].x) / float(outline["size"].y)
		out[id] = Rect2(feet.x - wide * 0.5, feet.y - tall, wide, tall)
	return out


## Where on the screen a slot's line holds on to its creature: on the edge of what is drawn.
func _hold(id: int, slot: Dictionary) -> Vector2:
	var outline: Dictionary = _states[id]["outline"]
	var tall := _tall(id)
	var pixel := tall / float(outline["size"].y)
	var row := clampi(int(float(slot["hold"]) * outline["size"].y), 0, outline["size"].y - 1)
	var column: int = outline["left" if slot["side"] < 0 else "right"][row]
	return _feet(id) + Vector2((column + 0.5 - outline["size"].x * 0.5) * pixel, (row + 0.5) * pixel - tall)


func _feet(id: int) -> Vector2:
	return _camera.unproject_position((_units[id]["root"] as Node3D).global_position)


func _tall(id: int) -> float:
	var head := (_units[id]["root"] as Node3D).global_position + Vector3.UP * float(_units[id]["height"])
	return maxf(_feet(id).y - _camera.unproject_position(head).y, 1.0)


## Screen pixels to an art pixel: the menus', so all text is on one grid.
func _art() -> float:
	return float(PixelDraw.scale_for(Vector2i(get_viewport_rect().size)))


# --- Tags ---------------------------------------------------------------------

func _add(entry: Dictionary, sprite: Texture2D) -> void:
	var tag := TagScript.new()
	tag.name = "Tag_%d" % int(entry["id"])
	tag.team = int(entry["team"])
	tag.shown = int(entry["hp"])
	tag.most = maxi(1, int(entry["max_hp"]))
	tag.alive = int(entry["hp"]) > 0
	tag.defending = bool(entry.get("defending", false))
	tag.code = str(entry["label"]) if codes else ""
	tag.set_label(str(entry["monster"]))
	tag.visible = false
	add_child(tag)
	_states[int(entry["id"])] = {"tag": tag, "team": tag.team, "code": str(entry["label"]), "hp": tag.shown,
		"shown": float(tag.shown), "most": tag.most, "alive": tag.alive, "defending": tag.defending, "up": 0.0,
		"news": NEWS_TIME, "tremble": TREMBLE_TIME, "slot": null, "leaving": false, "bad": 0.0,
		# Each at a moment of its own, so that they do not all look in one frame.
		"look": fmod(int(entry["id"]) * 0.037, LOOK_EVERY),
		"outline": _outline(sprite)}


## The first and last drawn column of each row of a sprite; an empty row takes those of the
## row before it.
static func _outline(sprite: Texture2D) -> Dictionary:
	var image := sprite.get_image()
	var wide := image.get_width()
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	for y in image.get_height():
		var first := -1
		var last := -1
		for x in wide:
			if image.get_pixel(x, y).a > 0.5:
				first = x if first < 0 else first
				last = x
		if first < 0:
			first = left[y - 1] if y > 0 else 0
			last = right[y - 1] if y > 0 else wide - 1
		left.append(first)
		right.append(last)
	return {"size": image.get_size(), "left": left, "right": right}
