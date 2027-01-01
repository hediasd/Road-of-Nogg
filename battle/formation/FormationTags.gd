## The creatures' name tags (`FormationTag`): whose is up, what it says and how it moves.
##
## A tag is up only while its creature matters:
##   - an action is aimed at it or lands on it, alone or with others, until just after;
##   - its turn begins, for TURN_TIME;
##   - the pointer is over it;
##   - it was just hit or healed by something aimed elsewhere (for NEWS_TIME), unless `quiet`.
##
## The tags stand in columns beside the crowd; `FormationTagColumns` says where. The text
## stays put on the screen while the camera sways, and only its line follows the creature.
## It glides when its place has moved away by more than SLACK. To get to the other side, or
## past a neighbour, it goes and comes up again there, rather than slide across.
##
## It reads the units the scene built and never touches the rules. Screen pixels, except
## where it says art pixels.

extends Control

const TagScript = preload("res://battle/formation/FormationTag.gd")
const ColumnsScript = preload("res://battle/formation/FormationTagColumns.gd")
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

## How far down the creature the line may hold on, as shares of its height, the best first;
## and how many of its heights a second the line's end moves from one to another.
const HOLDS := [0.35, 0.6, 0.15, 0.03, 0.85]
const HOLD_SPEED := 3.0

## How long a tag says whose turn begins, and stays after an action has landed.
const TURN_TIME := 1.5
const LINGER := 0.6
## How far a tag may be off its place before it moves, in art pixels; when it is there; and
## about how long it takes.
const SLACK := 7.0
const ARRIVED := 0.6
const GLIDE := 0.30
## A tag waits for the camera to swing to a new view, but not for its sway: until its
## creature moves slower than this, in screen pixels a second, or for so long at most.
const STEADY := 70.0
const STEADY_WAIT := 0.9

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
				_states[id]["tag"].refresh()

var _camera: Camera3D
var _units := {}
## id -> {"tag", "team", "code", "hp", "shown", "most", "alive", "defending", "up", "news",
## "tremble", "outline"; "feet" and "waited", until the camera has settled; "side", "at",
## "speed", "moving" and "share", where the tag is; "leaving", to come up elsewhere}.
var _states := {}
var _columns := ColumnsScript.new()
## Whom the action is aimed at or lands on, whether that is still so, and how much longer
## their tags stay once it is not.
var _aimed: Array[int] = []
var _aiming := false
var _stay := 0.0
## Whose turn began, and how long ago.
var _beginner := -1
var _begun := TURN_TIME
var _hovered := -1
var _pointer := Vector2(-1.0, -1.0)
var _keep_out: Array[Rect2] = []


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
	_columns.clear()
	_aimed = []
	_aiming = false
	_beginner = -1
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


## A unit's turn begins: its tag says who it is for a moment.
func begin_turn(id: int) -> void:
	_beginner = id
	_begun = 0.0


## Takes that down early, say because tiles are being chosen.
func end_introduction() -> void:
	_begun = TURN_TIME


## Whom an action is aimed at, or, while it plays, whom it `lands` on; told every frame.
func set_aimed(ids: Array[int], lands: bool) -> void:
	_aiming = not ids.is_empty()
	if _aiming:
		_aimed = ids
		_stay = LINGER if lands else 0.0


## The pointer; a negative point means no pointer.
func set_pointer(point: Vector2) -> void:
	_pointer = point
	_hovered = unit_at(point)


## Boxes no tag may cover: the prompt and open windows.
func set_keep_out(boxes: Array[Rect2]) -> void:
	_keep_out = boxes


# --- What the scene asks it ---------------------------------------------------

func has_tag(id: int) -> bool:
	return _states.has(id)


func is_down(id: int) -> bool:
	return not bool(_states[id]["alive"])


func shown_hp(id: int) -> int:
	return roundi(_states[id]["shown"])


## Whether a tag's text can be seen, or begins to.
func is_shown(id: int) -> bool:
	return _states.has(id) and float(_states[id]["up"]) > TagScript.LINE_ARRIVES


## What a tag's text and bar cover.
func tag_screen_box(id: int) -> Rect2:
	var tag: TagScript = _states[id]["tag"]
	return Rect2(tag.position, Vector2(tag.text_size()) * tag.scale)


func wants(id: int) -> bool:
	var state: Dictionary = _states[id]
	if id in _aimed or float(state["news"]) < NEWS_TIME:
		return true
	return bool(state["alive"]) and (id == _hovered or (id == _beginner and _begun < TURN_TIME))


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
	# Its time runs from when it can be read.
	if is_shown(_beginner):
		_begun += delta
	if not _aiming:
		_stay -= delta
		if _stay <= 0.0:
			_aimed = []
	var wanted: Array[int] = []
	for id: int in _states:
		var state: Dictionary = _states[id]
		state["news"] = float(state["news"]) + delta
		state["tremble"] = float(state["tremble"]) + delta
		_count(state, delta)
		if wants(id):
			wanted.append(id)
		else:
			state["waited"] = 0.0
	var places := _places(_ready_ones(wanted, delta), delta)
	for id: int in _states:
		_move(id, _states[id], places.get(id, {}), delta)


## Those whose tag is up, and the others once the camera has settled on them all, so that
## the sides are chosen for the view that stays.
func _ready_ones(wanted: Array[int], delta: float) -> Array[int]:
	var settled := true
	for id in wanted:
		var state: Dictionary = _states[id]
		if float(state["up"]) <= 0.0:
			var feet := _feet(id)
			if state["waited"] == 0.0 or feet.distance_to(state["feet"]) > STEADY * delta:
				settled = false
			state["feet"] = feet
			state["waited"] = float(state["waited"]) + delta
	return wanted.filter(func(id: int) -> bool:
		return float(_states[id]["up"]) > 0.0 or settled or float(_states[id]["waited"]) > STEADY_WAIT)


## Where the columns put these tags, in art pixels.
func _places(ids: Array[int], delta: float) -> Dictionary:
	var art := _art()
	var tags := {}
	for id in ids:
		var tag: TagScript = _states[id]["tag"]
		var holds := {}
		for side: int in ColumnsScript.SIDES:
			holds[side] = HOLDS.map(func(share: float) -> Vector2: return _hold(id, side, share) / art)
		tags[id] = {"size": Vector2(tag.text_size()), "line": tag.line_y(), "holds": holds}
	var bodies := {}
	if not ids.is_empty():
		var boxes := _bodies()
		for id: int in boxes:
			bodies[id] = Rect2(boxes[id].position / art, boxes[id].size / art)
	var windows: Array[Rect2] = []
	for box in _keep_out:
		windows.append(Rect2(box.position / art, box.size / art))
	return _columns.arrange(tags, bodies, windows, get_viewport_rect().size / art, delta)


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
		tag.refresh()


## Brings a tag up at its place, keeps it there, or lets it go when `place` is empty.
func _move(id: int, state: Dictionary, place: Dictionary, delta: float) -> void:
	var tag: TagScript = state["tag"]
	if float(state["up"]) <= 0.0:
		state["leaving"] = false
		if place.is_empty():
			tag.visible = false
			return
		state["side"] = place["side"]
		state["at"] = place["at"]
		state["share"] = HOLDS[place["hold"]]
		state["speed"] = Vector2.ZERO
		state["moving"] = false
	elif not place.is_empty() and (place["side"] != state["side"] or place["passed"]):
		state["leaving"] = true
	var stays: bool = not place.is_empty() and not state["leaving"]
	if stays:
		_glide(state, place["at"], delta)
		state["share"] = move_toward(float(state["share"]), HOLDS[place["hold"]], HOLD_SPEED * delta)
	var art := _art()
	var up := move_toward(float(state["up"]), 1.0 if stays else 0.0, delta / (APPEAR_TIME if stays else VANISH_TIME))
	# Its line may come first, but the text waits until its place is free.
	if stays and float(state["up"]) <= TagScript.LINE_ARRIVES and _is_taken(id, Rect2(place["at"] * art,
			Vector2(tag.text_size()) * art)):
		up = minf(up, TagScript.LINE_ARRIVES)
	state["up"] = up
	var shake := 0.0
	if float(state["tremble"]) < TREMBLE_TIME:
		shake = sin(float(state["tremble"]) * TAU * TREMBLE_HZ) * TREMBLE_REACH \
			* (1.0 - float(state["tremble"]) / TREMBLE_TIME)
	# By whole art pixels, as all text in the menus.
	var at: Vector2 = (state["at"] + Vector2(shake, 0.0)).round()
	var reach := Vector2i((_hold(id, state["side"], state["share"]) / art - at).round())
	tag.scale = Vector2.ONE * art
	tag.position = at * art
	tag.visible = up > 0.0
	if up != tag.up or reach != tag.reach or state["side"] != tag.side:
		tag.up = up
		tag.reach = reach
		tag.side = state["side"]
		tag.queue_redraw()


## Takes a tag toward its place like a spring that does not swing over, once it is too far
## off; the rest of the time the text does not move at all.
func _glide(state: Dictionary, goal: Vector2, delta: float) -> void:
	var off := goal.distance_to(state["at"])
	state["moving"] = off > (ARRIVED if state["moving"] else SLACK)
	if not state["moving"]:
		state["speed"] = Vector2.ZERO
		return
	var pull := 2.0 / GLIDE
	var change: Vector2 = state["at"] - goal
	var push: Vector2 = (state["speed"] + change * pull) * delta
	var left := exp(-pull * delta)
	state["speed"] = (state["speed"] - push * pull) * left
	state["at"] = goal + (change + push) * left


func _is_taken(id: int, box: Rect2) -> bool:
	return _states.keys().any(func(other: int) -> bool:
		return other != id and is_shown(other) and tag_screen_box(other).intersects(box))


# --- Creatures on the screen --------------------------------------------------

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


## The point at a share of a creature's height where a line to one side holds on to it: on
## the edge of what is drawn.
func _hold(id: int, side: int, share: float) -> Vector2:
	var outline: Dictionary = _states[id]["outline"]
	var tall := _tall(id)
	var pixel := tall / float(outline["size"].y)
	var row := clampi(int(share * outline["size"].y), 0, outline["size"].y - 1)
	var column: int = outline["left" if side < 0 else "right"][row]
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
		"news": NEWS_TIME, "tremble": TREMBLE_TIME, "feet": Vector2.ZERO, "waited": 0.0, "side": 1,
		"at": Vector2.ZERO, "speed": Vector2.ZERO, "moving": false, "share": HOLDS[0], "leaving": false,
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
