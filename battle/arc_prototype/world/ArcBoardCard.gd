## The face of one world board: the fighter card's content (portrait, label, a team mark,
## current/max HP and the HP gauge) drawn at art resolution inside the board's SubViewport.
## Its layout copies ArcTeamCards' card; the side cards stay as they were.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const SIZE := Vector2i(92, 46)
const INSET := 2
const PAD := 3
const PORTRAIT := Vector2i(24, 18)

const INK := Color8(247, 247, 247)
const DIM := Color8(148, 148, 148)
const SHADOW := Color8(0, 0, 0)
const LOW := Color8(255, 115, 99)
const GAUGE_OK := Color8(115, 222, 140)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const GAUGE_EMPTY := Color8(33, 33, 33)
const DOWN_TINT := Color(0.45, 0.45, 0.45)
const STATUS_DEFEND := "Defend"
const STATUS_DOWN := "Down"
const TEAM_COLORS := [Color8(110, 170, 255), Color8(255, 120, 110)]

var label := ""
var team := 0
var sprite: Texture2D
var shown := 0
var max_hp := 1
var defending := false
var alive := true


func _draw() -> void:
	var rect := Rect2i(Vector2i.ZERO, SIZE)
	var tint := Color.WHITE if alive else DOWN_TINT
	frame(rect, tint)
	var inner := rect.grow(-(FRAME_BORDER + INSET))
	var ink := INK if alive else DIM
	var portrait := Rect2i(inner.position + Vector2i(1, 0), PORTRAIT)
	if sprite != null:
		var tex := Vector2i(sprite.get_size())
		var crop := Vector2i(mini(tex.x, PORTRAIT.x), mini(tex.y, PORTRAIT.y))
		var source := Rect2i(Vector2i((tex.x - crop.x) / 2, 0), crop)
		var at := Vector2i(portrait.position.x + (PORTRAIT.x - crop.x) / 2, portrait.end.y - crop.y)
		draw_texture_rect_region(sprite, Rect2(at, crop), Rect2(source), tint)
	var text_x := portrait.end.x + 3
	fill(Rect2i(text_x, inner.position.y + 3, 2, 6), TEAM_COLORS[team] * tint)
	text(Vector2i(text_x + 4, inner.position.y + 1), label, ink, SHADOW, HERALD, HERALD_SIZE)
	if not alive:
		text(Vector2i(text_x + 4, inner.position.y + 10), STATUS_DOWN, DIM, SHADOW)
	elif defending:
		text(Vector2i(text_x + 4, inner.position.y + 10), STATUS_DEFEND, GAUGE_WARN, SHADOW)

	var ratio := clampf(float(shown) / float(maxi(1, max_hp)), 0.0, 1.0)
	var current := str(shown)
	var maximum := "/%d" % max_hp
	var right := inner.end.x - PAD
	var row_y := inner.position.y + 19
	text(Vector2i(right - text_width(maximum), row_y), maximum, DIM, SHADOW)
	text(Vector2i(right - text_width(maximum) - text_width(current), row_y), current,
		LOW if ratio < 0.25 and alive else ink, SHADOW)

	var gauge := Rect2i(inner.position.x + PAD, inner.end.y - 4, inner.size.x - PAD * 2, 4)
	fill(gauge, SHADOW)
	var g := gauge.grow(-1)
	fill(g, GAUGE_EMPTY)
	var fill_w := int(round(g.size.x * ratio))
	if fill_w > 0:
		var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
		fill(Rect2i(g.position, Vector2i(fill_w, g.size.y)), color * tint)
