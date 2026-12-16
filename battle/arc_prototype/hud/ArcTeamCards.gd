## The two card columns: team A down the left edge, team B down the right, one
## card per fighter in roster order, stacked from the top (sized for up to six
## a side). A card is narrow: a portrait cropped from the top of the fighter's
## sprite with the name and a status line beside it, then a full-width
## current/max HP row and gauge. The status line is the room kept for more
## information later.
##
## Old-school look, modern behaviour:
## - A hit makes the card tremble: a decaying side-to-side shake, whole pixels.
## - The HP number counts down to its new value; the gauge drops at once and
##   leaves a pale chunk where the lost HP was, which holds, then drains.
## - Cards rest tucked against the screen edge, only a strip showing. A card
##   slides out while it matters: its fighter is acting, it can be targeted
##   right now, it was just hit or healed (until the count and drain end, plus
##   a short hold), the mouse is near its column, or the peek-all key is held.
## - The acting fighter's card slides a little further toward the centre; a
##   target's card does too and gets a bobbing pointer.
## - A downed fighter's card greys out.
##
## Observes the battle; never touches rules state. The prototype calls `sync`
## with the rules' fighters and `hit`/`heal` as each event lands.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const MAX_PER_SIDE := 6
const MARGIN := 4
## The columns start this far down, below the prompt's line.
const TOP := 18
const GAP := 3
const CARD_WIDTH := 88
## Four cards at this height end above the action menu.
const CARD_HEIGHT_MAX := 42
## The portrait: the top of the sprite, centred, at its own pixel size.
const PORTRAIT := Vector2i(24, 18)
const PAD := 3
## Slide toward the centre for the actor or a target, in art pixels, and how
## long the slide takes.
const LIFT := 6
const LIFT_TIME := 0.08

## How much of a tucked card stays on screen, in art pixels.
const PEEK := 28
## Slide times, out and back.
const OUT_TIME := 0.10
const IN_TIME := 0.08
## A hit or heal keeps the card out this long after it lands (count and
## drain take 0.20 s of it).
const NEWS_TIME := 1.0
## The mouse brings a column out within this distance of its tucked strip,
## and keeps it out within this distance of the card's out edge; it stays out
## this long after the mouse leaves.
const HOVER_REACH := 32
const HOVER_KEEP := 12
const HOVER_LINGER := 0.1

const TREMBLE_TIME := 0.20
const TREMBLE_PIXELS := 3.0
const TREMBLE_HZ := 24.0
const COUNT_TIME := 0.15
const CHUNK_HOLD := 0.08
const CHUNK_DRAIN := 0.12

const INK := Color8(247, 247, 247)
const DIM := Color8(148, 148, 148)
const SHADOW := Color8(0, 0, 0)
const LOW := Color8(255, 115, 99)
const GAUGE_OK := Color8(115, 222, 140)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const GAUGE_EMPTY := Color8(33, 33, 33)
const GAUGE_CHUNK := Color8(255, 255, 255)
const DOWN_TINT := Color(0.45, 0.45, 0.45)
const POINTER_FILL := Color8(255, 214, 90)

## Words shown on the status line. Placeholders for the user to rename.
const STATUS_DEFEND := "Defend"
const STATUS_DOWN := "Down"

## id -> card state.
var _cards := {}
## Ordered ids per team.
var _order := {0: [], 1: []}
var _active := -1
var _target := -1
## Fighters that can be targeted right now.
var _candidates: Array = []
var _peek_all := false
var _pointer := Vector2.ZERO
var _pointer_known := false
## Per team: whether the mouse is near the column, and seconds since it was.
var _hovering := {0: false, 1: false}
var _hover_t := {0: HOVER_LINGER, 1: HOVER_LINGER}
var _clock := 0.0


## Sets up a card per fighter. `sprites` maps id to the fighter's fitted
## sprite texture.
func setup(fighters: Array, sprites: Dictionary) -> void:
	_cards.clear()
	_order = {0: [], 1: []}
	_active = -1
	_target = -1
	for entry: Dictionary in fighters:
		var id := int(entry["id"])
		var team := int(entry["team"])
		if (_order[team] as Array).size() >= MAX_PER_SIDE:
			push_warning("ArcTeamCards: more than %d fighters on team %d; extra cards are not shown." % [MAX_PER_SIDE, team])
			continue
		(_order[team] as Array).append(id)
		var hp := float(entry["hp"])
		_cards[id] = {
			"team": team, "label": str(entry["label"]), "max": float(entry["max_hp"]),
			"hp": hp, "shown": hp, "count_from": hp, "count_t": COUNT_TIME,
			"chunk": hp, "chunk_t": CHUNK_HOLD + CHUNK_DRAIN, "chunk_from": hp,
			"tremble_t": TREMBLE_TIME, "lift": 0.0, "defending": false,
			"out": 0.0, "news_t": NEWS_TIME,
			"sprite": sprites.get(id),
		}
	queue_redraw()


## Takes the rules' current values as the truth. Animations already running
## continue toward them.
func sync(fighters: Array) -> void:
	for entry: Dictionary in fighters:
		var id := int(entry["id"])
		if not _cards.has(id):
			continue
		var card: Dictionary = _cards[id]
		var hp := float(entry["hp"])
		if hp != float(card["hp"]):
			_set_hp(card, hp)
		card["defending"] = bool(entry.get("defending", false))


func hit(id: int, amount: int) -> void:
	if not _cards.has(id):
		return
	var card: Dictionary = _cards[id]
	# The chunk starts from whatever the gauge showed before this hit.
	if float(card["chunk_t"]) >= CHUNK_HOLD + CHUNK_DRAIN:
		card["chunk_from"] = float(card["hp"])
	else:
		card["chunk_from"] = maxf(float(card["chunk_from"]), _chunk_value(card))
	card["chunk_t"] = 0.0
	card["tremble_t"] = 0.0
	card["news_t"] = 0.0
	_set_hp(card, maxf(0.0, float(card["hp"]) - amount))


## Shake only, with no HP change: for test hits that move nothing in the rules.
func tremble(id: int) -> void:
	if _cards.has(id):
		_cards[id]["tremble_t"] = 0.0
		_cards[id]["news_t"] = 0.0


func heal(id: int, amount: int) -> void:
	if not _cards.has(id):
		return
	var card: Dictionary = _cards[id]
	card["news_t"] = 0.0
	_set_hp(card, minf(float(card["max"]), float(card["hp"]) + amount))


func set_active(id: int) -> void:
	_active = id


func set_target(id: int) -> void:
	_target = id


## The fighters that can be targeted right now; their cards come out. An
## empty list clears it.
func set_candidates(ids: Array) -> void:
	_candidates = ids.duplicate()


## Holds every card out while `held`.
func set_peek_all(held: bool) -> void:
	_peek_all = held


## The mouse position in canvas pixels; cards near it come out.
func set_pointer(point: Vector2) -> void:
	_pointer = point
	_pointer_known = true


## Whether a card is out or on its way out, for tests.
func is_out(id: int) -> bool:
	return _cards.has(id) and _wants_out(id)


## The card under a point in canvas pixels, or -1.
func card_at(point: Vector2) -> int:
	for id in _cards:
		if _card_rect(int(id)).has_point(Vector2i(point)):
			return int(id)
	return -1


## Whether a card is still trembling, for tests.
func is_trembling(id: int) -> bool:
	return _cards.has(id) and float(_cards[id]["tremble_t"]) < TREMBLE_TIME


## The number a card is showing right now, for tests.
func shown_hp(id: int) -> int:
	return int(round(float(_cards[id]["shown"]))) if _cards.has(id) else -1


## Decaying shake for a tremble `t` seconds old, in whole art pixels.
static func tremble_offset(t: float) -> int:
	if t < 0.0 or t >= TREMBLE_TIME:
		return 0
	var decay := 1.0 - t / TREMBLE_TIME
	return int(round(sin(t * TAU * TREMBLE_HZ) * TREMBLE_PIXELS * decay))


func _set_hp(card: Dictionary, hp: float) -> void:
	card["count_from"] = float(card["shown"])
	card["count_t"] = 0.0
	card["hp"] = hp


func _chunk_value(card: Dictionary) -> float:
	var t := float(card["chunk_t"])
	if t < CHUNK_HOLD:
		return float(card["chunk_from"])
	var p := clampf((t - CHUNK_HOLD) / CHUNK_DRAIN, 0.0, 1.0)
	return lerpf(float(card["chunk_from"]), float(card["hp"]), p)


func _process(delta: float) -> void:
	_clock += delta
	for id in _cards:
		var card: Dictionary = _cards[id]
		card["tremble_t"] = float(card["tremble_t"]) + delta
		card["chunk_t"] = float(card["chunk_t"]) + delta
		card["count_t"] = minf(COUNT_TIME, float(card["count_t"]) + delta)
		card["shown"] = lerpf(float(card["count_from"]), float(card["hp"]),
			float(card["count_t"]) / COUNT_TIME)
		card["news_t"] = float(card["news_t"]) + delta
		var lifted := int(id) == _active or int(id) == _target
		card["lift"] = move_toward(float(card["lift"]), 1.0 if lifted else 0.0, delta / LIFT_TIME)
		var out := _wants_out(int(id))
		card["out"] = move_toward(float(card["out"]), 1.0 if out else 0.0,
			delta / (OUT_TIME if out else IN_TIME))
	for team in [0, 1]:
		_hovering[team] = _pointer_near(team)
		_hover_t[team] = 0.0 if _hovering[team] else float(_hover_t[team]) + delta
	queue_redraw()


func _wants_out(id: int) -> bool:
	var card: Dictionary = _cards[id]
	return _peek_all or id == _active or id == _target or _candidates.has(id) \
		or float(card["news_t"]) < NEWS_TIME \
		or float(_hover_t[int(card["team"])]) < HOVER_LINGER


## Whether the mouse is near a team's column: close to the tucked strip, or,
## once the column is out, anywhere over it.
func _pointer_near(team: int) -> bool:
	if not _pointer_known:
		return false
	var reach := MARGIN + CARD_WIDTH + HOVER_KEEP if _hovering[team] else PEEK + HOVER_REACH
	var from_edge := _pointer.x if team == 0 else size.x - _pointer.x
	return from_edge >= 0.0 and from_edge < reach and _pointer.y >= 0.0 and _pointer.y < size.y


func _card_height(team: int) -> int:
	var n := maxi(1, (_order[team] as Array).size())
	return mini(CARD_HEIGHT_MAX, (int(size.y) - TOP - MARGIN - GAP * (n - 1)) / n)


func _card_rect(id: int) -> Rect2i:
	var card: Dictionary = _cards[id]
	var team := int(card["team"])
	var ids: Array = _order[team]
	var h := _card_height(team)
	var y := TOP + ids.find(id) * (h + GAP)
	var lift := int(round(float(card["lift"]) * LIFT))
	var shake := tremble_offset(float(card["tremble_t"]))
	# Eased so the slide starts fast and settles.
	var p := 1.0 - pow(1.0 - float(card["out"]), 2.0)
	var reach := int(round(lerpf(PEEK - CARD_WIDTH, MARGIN, p)))
	var x := reach + lift if team == 0 else int(size.x) - reach - CARD_WIDTH - lift
	return Rect2i(x + shake, y, CARD_WIDTH, h)


func _draw() -> void:
	for id in _cards:
		_draw_card(int(id))


func _draw_card(id: int) -> void:
	var card: Dictionary = _cards[id]
	var rect := _card_rect(id)
	var down := float(card["hp"]) <= 0.0 and float(card["shown"]) < 0.5
	var tint := DOWN_TINT if down else Color.WHITE
	frame(rect, tint)

	var inner := rect.grow(-FRAME_BORDER)
	var ink := INK if not down else DIM
	# Portrait: the top of the sprite at its own size, centred, never scaled.
	var portrait := Rect2i(inner.position + Vector2i(1, 0), PORTRAIT)
	var texture := card["sprite"] as Texture2D
	if texture != null:
		var tex := Vector2i(texture.get_size())
		var crop := Vector2i(mini(tex.x, PORTRAIT.x), mini(tex.y, PORTRAIT.y))
		var source := Rect2i(Vector2i((tex.x - crop.x) / 2, 0), crop)
		var at := Vector2i(portrait.position.x + (PORTRAIT.x - crop.x) / 2, portrait.end.y - crop.y)
		draw_texture_rect_region(texture, Rect2(at, crop), Rect2(source), tint)

	var text_x := portrait.end.x + 3
	text(Vector2i(text_x, inner.position.y + 1), str(card["label"]), ink, SHADOW, HERALD, HERALD_SIZE)
	var status := STATUS_DOWN if down else (STATUS_DEFEND if bool(card["defending"]) else "")
	if status != "":
		text(Vector2i(text_x, inner.position.y + 10), status, DIM if down else GAUGE_WARN, SHADOW)

	# Current / max across the full width; the max is quieter than the current.
	var ratio := float(card["hp"]) / float(card["max"])
	var current := str(int(round(float(card["shown"]))))
	var maximum := "/%d" % int(card["max"])
	var right := inner.end.x - PAD
	var row_y := inner.position.y + 19
	text(Vector2i(right - text_width(maximum), row_y), maximum, DIM, SHADOW)
	text(Vector2i(right - text_width(maximum) - text_width(current), row_y), current,
		LOW if ratio < 0.25 and not down else ink, SHADOW)

	var gauge := Rect2i(inner.position.x + PAD, inner.end.y - 4, inner.size.x - PAD * 2, 4)
	fill(gauge, SHADOW)
	var g := gauge.grow(-1)
	fill(g, GAUGE_EMPTY)
	var fill_w := int(round(g.size.x * clampf(ratio, 0.0, 1.0)))
	var chunk_w := int(round(g.size.x * clampf(_chunk_value(card) / float(card["max"]), 0.0, 1.0)))
	if chunk_w > fill_w:
		fill(Rect2i(g.position.x + fill_w, g.position.y, chunk_w - fill_w, g.size.y), GAUGE_CHUNK)
	if fill_w > 0:
		var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
		fill(Rect2i(g.position, Vector2i(fill_w, g.size.y)), color * tint)

	if id == _target:
		var bob := int(_clock * 7.5) % 2
		var py := rect.position.y + rect.size.y / 2 - 3
		if int(card["team"]) == 0:
			pointer(Vector2i(rect.end.x + 2 + bob, py), POINTER_FILL, SHADOW, true)
		else:
			pointer(Vector2i(rect.position.x - 10 - bob, py), POINTER_FILL, SHADOW)
