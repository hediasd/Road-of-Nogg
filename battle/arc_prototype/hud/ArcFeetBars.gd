## Always-on HP bars under every living fighter's feet: a thin 26 x 4 art-pixel gauge with a
## team-coloured cap on its left, as in the approved floating-plates sketch. The boards carry
## the detail; these keep everyone's health readable at a glance.
##
## The scene hands it each fighter's feet point in art pixels and its HP every frame, plus
## two lists of art-pixel boxes: open menus, which a bar lifts above rather than hide under,
## and shown world boards, which a bar never draws over (the HUD sits above the 3D view, so
## it would otherwise cut across a board). It draws and owns nothing else.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const BAR := Vector2i(26, 4)
const CAP_W := 2
## Art pixels between the feet point and the bar's top.
const DROP := 3

const OUTLINE := Color8(10, 12, 14)
const EMPTY := Color8(33, 33, 33)
const GAUGE_OK := Color8(115, 222, 140)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const TEAM_COLORS := [Color8(110, 170, 255), Color8(255, 120, 110)]

## [{id, team, feet: Vector2 (art px), hp, max_hp}]
var _units: Array = []
var _menus: Array[Rect2i] = []
var _boards: Array[Rect2i] = []


func set_units(units: Array, menus: Array[Rect2i] = [], boards: Array[Rect2i] = []) -> void:
	_units = units
	_menus = menus
	_boards = boards
	queue_redraw()


## Where a fighter's bar is drawn, or an empty rect when it is not drawn (down, or under a
## shown board).
func placed_rect(feet: Vector2, hp: int) -> Rect2i:
	if hp <= 0:
		return Rect2i()
	var r := bar_rect(feet)
	var with_cap := r.grow_side(SIDE_LEFT, CAP_W)
	for menu in _menus:
		if menu.intersects(with_cap):
			r.position.y = menu.position.y - BAR.y - 1
			with_cap = r.grow_side(SIDE_LEFT, CAP_W)
	for board in _boards:
		if board.intersects(with_cap):
			return Rect2i()
	return r


## The bar's rect for a feet point, in art pixels (cap excluded).
static func bar_rect(feet: Vector2) -> Rect2i:
	return Rect2i(int(round(feet.x)) - BAR.x / 2, int(round(feet.y)) + DROP, BAR.x, BAR.y)


func _draw() -> void:
	# Back to front by feet height, so nearer bars overlap farther ones.
	var order := _units.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["feet"] as Vector2).y < (b["feet"] as Vector2).y)
	for u: Dictionary in order:
		var r := placed_rect(u["feet"], int(u["hp"]))
		if r.size == Vector2i.ZERO:
			continue
		fill(r, OUTLINE)
		var inner := r.grow(-1)
		fill(inner, EMPTY)
		var ratio := clampf(float(u["hp"]) / float(maxi(1, int(u["max_hp"]))), 0.0, 1.0)
		var w := maxi(1, int(round(inner.size.x * ratio)))
		var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
		fill(Rect2i(inner.position, Vector2i(w, inner.size.y)), color)
		fill(Rect2i(r.position.x - CAP_W, r.position.y, CAP_W, r.size.y), TEAM_COLORS[int(u["team"])])
