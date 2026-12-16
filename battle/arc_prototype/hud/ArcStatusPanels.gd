## The battle status, organised after the user's approved references:
##
## - Header (Hoshigami): a pair of panels along the top. The left one is the
##   acting fighter: name, status, current/max HP, a thin bar, and the sprite
##   standing at the panel's inner edge. The right one is the target; it
##   slides in while a target is being chosen and while the action lands.
## - Rosters (Ogre Battle Gaiden): one panel per team on opposite corners,
##   matching the board's diagonal. Team A is bottom-left on navy, team B is
##   top-right on dark red. Each fighter is a slim row: marker, name,
##   current/max HP, bar. A whole team costs one frame.
## - The row being chosen as a target gets Suikoden II's selection bar and a
##   bobbing pointer from the centre side; the acting fighter's marker turns
##   gold.
##
## Modern behaviour on the old look: a hit trembles the fighter's row and its
## header panel (a decaying sideways shake in whole pixels), the HP number
## counts to its new value, and the bar drops at once and leaves a white chunk
## that holds, then drains. A downed fighter's row greys out.
##
## Observes the battle; never touches rules state. The prototype calls `sync`
## with the rules' fighters and `hit`/`heal` as each event lands.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const MAX_PER_SIDE := 6

const HEADER_HEIGHT := 44
const HEADER_GAP := 4
const HEADER_MAX_WIDTH := 200
## How far the target panel slides in from, and how long it takes.
const SLIDE_PIXELS := 8
const SLIDE_TIME := 0.08

## Roster rows: a text line, a 1-pixel gap, the 4-pixel bar, then 3 pixels
## before the next row.
const ROW_PITCH := 18
const MARKER_SPACE := 8
const LABEL_SPACE := 24
## Widest HP line a row must hold.
const HP_SAMPLE := "9999/9999"

const TREMBLE_TIME := 0.20
const TREMBLE_PIXELS := 3.0
const TREMBLE_HZ := 24.0
const COUNT_TIME := 0.15
const CHUNK_HOLD := 0.08
const CHUNK_DRAIN := 0.12

const LOW := Color8(255, 115, 99)
const GAUGE_OK := Color8(115, 222, 140)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const GAUGE_CHUNK := Color8(255, 255, 255)
const DOWN_TINT := Color(0.5, 0.5, 0.5)
const GOLD := Color8(255, 214, 90)
const TEAM_MARKER := [Color8(120, 160, 240), Color8(240, 120, 120)]

## Words shown as a fighter's status. Placeholders for the user to rename.
const STATUS_DEFEND := "Defend"
const STATUS_DOWN := "Down"

## id -> fighter state.
var _units := {}
## Ordered ids per team.
var _order := {0: [], 1: []}
var _active := -1
var _target := -1
## The fighter the target panel shows; kept while it slides out.
var _shown_target := -1
var _target_show := 0.0
var _clock := 0.0


## Sets up a row per fighter. `sprites` maps id to the fighter's sprite
## texture.
func setup(fighters: Array, sprites: Dictionary) -> void:
	_units.clear()
	_order = {0: [], 1: []}
	_active = -1
	_target = -1
	_shown_target = -1
	_target_show = 0.0
	for entry: Dictionary in fighters:
		var id := int(entry["id"])
		var team := int(entry["team"])
		if (_order[team] as Array).size() >= MAX_PER_SIDE:
			push_warning("ArcStatusPanels: more than %d fighters on team %d; extra rows are not shown." % [MAX_PER_SIDE, team])
			continue
		(_order[team] as Array).append(id)
		var hp := float(entry["hp"])
		_units[id] = {
			"team": team, "label": str(entry["label"]), "max": float(entry["max_hp"]),
			"hp": hp, "shown": hp, "count_from": hp, "count_t": COUNT_TIME,
			"chunk_t": CHUNK_HOLD + CHUNK_DRAIN, "chunk_from": hp,
			"tremble_t": TREMBLE_TIME, "defending": false,
			"sprite": sprites.get(id),
		}
	queue_redraw()


## Takes the rules' current values as the truth. Animations already running
## continue toward them.
func sync(fighters: Array) -> void:
	for entry: Dictionary in fighters:
		var id := int(entry["id"])
		if not _units.has(id):
			continue
		var unit: Dictionary = _units[id]
		var hp := float(entry["hp"])
		if hp != float(unit["hp"]):
			_set_hp(unit, hp)
		unit["defending"] = bool(entry.get("defending", false))


func hit(id: int, amount: int) -> void:
	if not _units.has(id):
		return
	var unit: Dictionary = _units[id]
	# The chunk starts from whatever the bar showed before this hit.
	if float(unit["chunk_t"]) >= CHUNK_HOLD + CHUNK_DRAIN:
		unit["chunk_from"] = float(unit["hp"])
	else:
		unit["chunk_from"] = maxf(float(unit["chunk_from"]), _chunk_value(unit))
	unit["chunk_t"] = 0.0
	unit["tremble_t"] = 0.0
	_set_hp(unit, maxf(0.0, float(unit["hp"]) - amount))


## Shake only, with no HP change: for test hits that move nothing in the rules.
func tremble(id: int) -> void:
	if _units.has(id):
		_units[id]["tremble_t"] = 0.0


func heal(id: int, amount: int) -> void:
	if not _units.has(id):
		return
	var unit: Dictionary = _units[id]
	_set_hp(unit, minf(float(unit["max"]), float(unit["hp"]) + amount))


func set_active(id: int) -> void:
	_active = id


func set_target(id: int) -> void:
	_target = id
	if id != -1:
		_shown_target = id


## The fighter under a point in canvas pixels (a roster row or a header
## panel), or -1.
func unit_at(point: Vector2) -> int:
	var p := Vector2i(point)
	for id in _units:
		if row_rect(int(id)).has_point(p):
			return int(id)
	if _active != -1 and header_rect(0).has_point(p):
		return _active
	if _target != -1 and header_rect(1).has_point(p):
		return _target
	return -1


## Whether a fighter's row is still trembling, for tests.
func is_trembling(id: int) -> bool:
	return _units.has(id) and float(_units[id]["tremble_t"]) < TREMBLE_TIME


## The number a fighter's row is showing right now, for tests.
func shown_hp(id: int) -> int:
	return int(round(float(_units[id]["shown"]))) if _units.has(id) else -1


## Decaying shake for a tremble `t` seconds old, in whole art pixels.
static func tremble_offset(t: float) -> int:
	if t < 0.0 or t >= TREMBLE_TIME:
		return 0
	var decay := 1.0 - t / TREMBLE_TIME
	return int(round(sin(t * TAU * TREMBLE_HZ) * TREMBLE_PIXELS * decay))


# --- Layout ------------------------------------------------------------------

func roster_width() -> int:
	return FRAME * 2 + PAD * 2 + MARKER_SPACE + LABEL_SPACE + text_width(HP_SAMPLE)


func roster_rect(team: int) -> Rect2i:
	var n := maxi(1, (_order[team] as Array).size())
	var w := roster_width()
	var h := FRAME * 2 + PAD * 2 + n * ROW_PITCH - 3
	if team == 0:
		return Rect2i(MARGIN, int(size.y) - MARGIN - h, w, h)
	return Rect2i(int(size.x) - MARGIN - w, MARGIN + HEADER_HEIGHT + MARGIN, w, h)


## A fighter's row: the area its highlight covers and a click picks.
func row_rect(id: int) -> Rect2i:
	if not _units.has(id):
		return Rect2i()
	var team := int(_units[id]["team"])
	var inner := roster_rect(team).grow(-FRAME)
	var y := inner.position.y + PAD + (_order[team] as Array).find(id) * ROW_PITCH
	return Rect2i(inner.position.x + 2, y - 3, inner.size.x - 4, ROW_PITCH + 1)


## Header panel 0 (the actor) or 1 (the target), before any slide or shake.
func header_rect(side: int) -> Rect2i:
	return header_rect_for(Vector2i(size), side)


static func header_rect_for(canvas: Vector2i, side: int) -> Rect2i:
	var w := mini(HEADER_MAX_WIDTH, (canvas.x - MARGIN * 2 - HEADER_GAP) / 2)
	var x := (canvas.x - (w * 2 + HEADER_GAP)) / 2 + side * (w + HEADER_GAP)
	return Rect2i(x, MARGIN, w, HEADER_HEIGHT)


func header_bottom() -> int:
	return MARGIN + HEADER_HEIGHT


# --- Animation ---------------------------------------------------------------

func _set_hp(unit: Dictionary, hp: float) -> void:
	unit["count_from"] = float(unit["shown"])
	unit["count_t"] = 0.0
	unit["hp"] = hp


func _chunk_value(unit: Dictionary) -> float:
	var t := float(unit["chunk_t"])
	if t < CHUNK_HOLD:
		return float(unit["chunk_from"])
	var p := clampf((t - CHUNK_HOLD) / CHUNK_DRAIN, 0.0, 1.0)
	return lerpf(float(unit["chunk_from"]), float(unit["hp"]), p)


func _process(delta: float) -> void:
	_clock += delta
	for id in _units:
		var unit: Dictionary = _units[id]
		unit["tremble_t"] = float(unit["tremble_t"]) + delta
		unit["chunk_t"] = float(unit["chunk_t"]) + delta
		unit["count_t"] = minf(COUNT_TIME, float(unit["count_t"]) + delta)
		unit["shown"] = lerpf(float(unit["count_from"]), float(unit["hp"]),
			float(unit["count_t"]) / COUNT_TIME)
	_target_show = move_toward(_target_show, 1.0 if _target != -1 else 0.0, delta / SLIDE_TIME)
	queue_redraw()


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	for team in [0, 1]:
		if not (_order[team] as Array).is_empty():
			_draw_roster(team)
	if _active != -1 and _units.has(_active):
		_draw_header(header_rect(0), _active, false)
	if _target_show > 0.0 and _units.has(_shown_target):
		var rect := header_rect(1)
		rect.position.x += int(round((1.0 - _target_show) * SLIDE_PIXELS))
		_draw_header(rect, _shown_target, true)


func _is_down(unit: Dictionary) -> bool:
	return float(unit["hp"]) <= 0.0 and float(unit["shown"]) < 0.5


func _status_word(unit: Dictionary) -> String:
	if _is_down(unit):
		return STATUS_DOWN
	return STATUS_DEFEND if bool(unit["defending"]) else ""


func _gauge_color(ratio: float) -> Color:
	return GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)


## "cur" then a dimmer "/max", right-aligned so it ends at `right`.
func _hp_line(right: int, y: int, unit: Dictionary, down: bool) -> void:
	var ratio := float(unit["hp"]) / float(unit["max"])
	var current := str(int(round(float(unit["shown"]))))
	var maximum := "/%d" % int(unit["max"])
	var max_x := right - text_width(maximum)
	text(Vector2i(max_x, y), maximum, DIM)
	text(Vector2i(max_x - text_width(current), y), current,
		DIM if down else (LOW if ratio < 0.25 else INK))


func _draw_roster(team: int) -> void:
	var rect := roster_rect(team)
	panel(rect, BODY_NAVY if team == 0 else BODY_WINE)
	var inner := rect.grow(-FRAME)
	for id in _order[team]:
		var unit: Dictionary = _units[id]
		var row := row_rect(int(id))
		var down := _is_down(unit)
		if int(id) == _target:
			highlight(row)
			var bob := int(_clock * 7.5) % 2
			if team == 0:
				pointer(Vector2i(rect.end.x + 2 + bob, row.position.y + 6), GOLD, SHADOW, true)
			else:
				pointer(Vector2i(rect.position.x - 10 - bob, row.position.y + 6), GOLD, SHADOW)
		var shake := tremble_offset(float(unit["tremble_t"]))
		var x := inner.position.x + PAD + shake
		var y := row.position.y + 3
		var marker: Color = GOLD if int(id) == _active else TEAM_MARKER[team]
		diamond(Vector2i(x, y + 2), DIM * DOWN_TINT if down else marker)
		text(Vector2i(x + MARKER_SPACE, y), str(unit["label"]), DIM if down else INK)
		var right := inner.end.x - PAD + shake
		_hp_line(right, y, unit, down)
		var bar_x := x + MARKER_SPACE
		var ratio := float(unit["hp"]) / float(unit["max"])
		bar(Rect2i(bar_x, y + 11, right - bar_x, 4), ratio,
			_gauge_color(ratio) * (DOWN_TINT if down else Color.WHITE),
			_chunk_value(unit) / float(unit["max"]), GAUGE_CHUNK)


## A header panel. The sprite stands at the panel's inner edge (right for the
## actor, left for the target, so the two face each other) at its own pixel
## size, feet on the bottom rule.
func _draw_header(rect: Rect2i, id: int, mirrored: bool) -> void:
	var unit: Dictionary = _units[id]
	var team := int(unit["team"])
	var down := _is_down(unit)
	rect.position.x += tremble_offset(float(unit["tremble_t"]))
	panel(rect, BODY_NAVY if team == 0 else BODY_WINE)
	var inner := rect.grow(-FRAME)

	var sprite_w := 0
	var texture := unit["sprite"] as Texture2D
	if texture != null:
		var tex := Vector2i(texture.get_size())
		var crop := Vector2i(tex.x, mini(tex.y, inner.size.y))
		sprite_w = crop.x
		var sx := inner.position.x + PAD if mirrored else inner.end.x - PAD - crop.x
		draw_texture_rect_region(texture, Rect2(Vector2i(sx, inner.end.y - crop.y), crop),
			Rect2(Vector2i(0, 0), crop), DOWN_TINT if down else Color.WHITE)

	var left := inner.position.x + PAD + (sprite_w + PAD if mirrored else 0)
	var right := inner.end.x - PAD - (0 if mirrored else sprite_w + PAD)
	var top := inner.position.y + PAD - 2
	text(Vector2i(left, top), str(unit["label"]), DIM if down else INK, SHADOW, HERALD, HERALD_SIZE)
	var word := _status_word(unit)
	if word != "":
		text(Vector2i(right - text_width(word), top + 2), word, DIM if down else GAUGE_WARN)
	var hp_y := top + 14
	text(Vector2i(left, hp_y), "HP", DIM)
	_hp_line(right, hp_y, unit, down)
	var ratio := float(unit["hp"]) / float(unit["max"])
	bar(Rect2i(left, hp_y + 11, right - left, 4), ratio,
		_gauge_color(ratio) * (DOWN_TINT if down else Color.WHITE),
		_chunk_value(unit) / float(unit["max"]), GAUGE_CHUNK)
