## The face of a raised card in the formation battle: the arc prototype's box, laid out
## like Crimson Shroud's name tags (Henri's reference of 2027-01-01).
##
##   - A rule in the team's colour underlines the portrait and the name, and runs out
##     through the frame on the fighter's side, where the tether takes it on.
##   - The HP stands on its bar, whose colour alone says how low it is.
##   - Names and numbers are white with a one-pixel black outline.

extends "res://battle/arc_prototype/world/ArcBoardCard.gd"

const Fonts = preload("res://battle/formation/FormationFonts.gd")

## The rule, in card pixels: its top, below the portrait, and its height. It only guides
## the eye from the card to its fighter, so it stays thin and has no outline.
const RULE_Y := FRAME_BORDER + INSET + PORTRAIT.y + 1
const RULE_H := 1
const BAR_H := 7
## The digits' baseline above the bar's bottom, so they stick out over its top.
const DIGIT_LIFT := 4
## The pixels around a letter that its outline fills: not the corners, which would close
## the gaps between the digits and hide the bar.
const OUTLINE_AT := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]

## Where the rule leaves the frame: -1 left, 1 right, 0 nowhere (the tether then hangs
## from the bottom).
var exit := 0


func _draw() -> void:
	var rect := Rect2i(Vector2i.ZERO, SIZE)
	var tint := Color.WHITE if alive else DOWN_TINT
	var ink := INK if alive else DIM
	frame(rect, tint)
	var inner := rect.grow(-(FRAME_BORDER + INSET))
	_portrait(Rect2i(inner.position + Vector2i(1, 0), PORTRAIT), tint)
	_rule(inner, TEAM_COLORS[team] * tint)
	var text_x := inner.position.x + 1 + PORTRAIT.x + 4
	text(Vector2i(text_x, inner.position.y), label, ink, SHADOW, HERALD, HERALD_SIZE)
	if not alive:
		text(Vector2i(text_x, inner.position.y + 9), STATUS_DOWN, DIM, SHADOW)
	elif defending:
		text(Vector2i(text_x, inner.position.y + 9), STATUS_DEFEND, GAUGE_WARN, SHADOW)
	_hp(Rect2i(inner.position.x + 1, inner.end.y - BAR_H, inner.size.x - 2, BAR_H), ink, tint)


func _portrait(box: Rect2i, tint: Color) -> void:
	if sprite == null:
		return
	var tex := Vector2i(sprite.get_size())
	var crop := Vector2i(mini(tex.x, box.size.x), mini(tex.y, box.size.y))
	var at := Vector2i(box.position.x + (box.size.x - crop.x) / 2, box.end.y - crop.y)
	draw_texture_rect_region(sprite, Rect2(at, crop), Rect2(Vector2((tex.x - crop.x) / 2, 0), crop), tint)


func _rule(inner: Rect2i, color: Color) -> void:
	var from := 0 if exit < 0 else inner.position.x
	var to := SIZE.x if exit > 0 else inner.end.x
	fill(Rect2i(from, RULE_Y, to - from, RULE_H), color)


func _hp(bar: Rect2i, ink: Color, tint: Color) -> void:
	var ratio := clampf(float(shown) / float(maxi(1, max_hp)), 0.0, 1.0)
	fill(bar, SHADOW)
	var gauge := bar.grow(-1)
	fill(gauge, GAUGE_EMPTY)
	var width := int(round(gauge.size.x * ratio))
	if shown > 0:
		width = maxi(1, width)
	var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
	fill(Rect2i(gauge.position, Vector2i(width, gauge.size.y)), color * tint)
	var value := "%d/%d" % [shown, max_hp]
	var at := Vector2i(bar.position.x + (bar.size.x - text_width(value)) / 2,
		bar.end.y - DIGIT_LIFT - int(TERMINAL.get_ascent(TERMINAL_SIZE)))
	text(at, value, ink, SHADOW)


## The base asks for Nogg Herald where a name goes; it gets the name font, on the same
## baseline. Every text has an outline in place of the base's shadow.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = Color.BLACK,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	if font == HERALD:
		font = Fonts.name_font()
		size = Fonts.NAME_FONT_SIZE
		pos.y += Fonts.BASELINE - int(font.get_ascent(size))
	for step: Vector2i in OUTLINE_AT:
		super(pos + step, value, shadow, Color.TRANSPARENT, font, size)
	super(pos, value, color, Color.TRANSPARENT, font, size)
