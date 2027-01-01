## One creature's name tag in the formation battle, after Crimson Shroud: no box, only the
## name, a thin line in the team's colour and the HP standing on its bar.
##
##   Kraken            <- who it is, in one line or two, never cut
##   Summoner
##   -------------\    <- the team; underlines the name and runs to the creature
##   ## 540/3000   \   <- how hurt it is: the bar at a glance, the number exactly
##
## The tag is one rigid drawing whose origin is the point where its line holds on to the
## creature, so it can only move with it. `FormationTags` says where that point is and which
## `slot` the tag hangs in; this script draws, in art pixels, and decides nothing.
##
## The sizes and what each part is for are in docs/UI_DESIGN.md, "Creature tags".

extends Control

const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const DIGITS := PixelDraw.TERMINAL
const DIGITS_SIZE := PixelDraw.TERMINAL_SIZE

const INK := Color8(250, 250, 250)
## The maximum, and a unit's code: there to be read, not to be seen first.
const QUIET := Color8(206, 212, 224)
const DOWN := Color8(148, 148, 148)
const OUTLINE := Color8(8, 10, 14)
const EMPTY := Color8(44, 46, 54)
const HEALTHY := Color8(96, 208, 122)
const HURT := Color8(242, 200, 60)
const NEARLY_DOWN := Color8(240, 74, 62)
## Fuller than the caps of the feet bars, to hold on snow as well as on sky.
const TEAM_COLORS := [Color8(70, 142, 255), Color8(255, 88, 74)]
const WORD_DEFEND := "Defend"

## A name longer than this takes two lines, if it has two words.
const NAME_ROOM := 98
const NAME_PITCH := 11
## From the last name line's baseline to the line, and from the line to the bar's top.
const LINE_DROP := 4
const BAR_DROP := 8
## The bar is as long for everyone, so two bars can be compared; it holds "9999/9999".
const BAR := Vector2i(74, 8)
## The digits' baseline below the bar's top: their lower part covers it, and three rows
## of it stay clear underneath.
const DIGIT_SINK := 3
const WORD_DROP := 11
const CODE_GAP := 5
const AROUND := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
## Of the time a tag takes to come up, when its line has reached the name.
const LINE_ARRIVES := 0.55

var team := 0
var shown := 0
var most := 1
var alive := true
var defending := false
## The unit's short code, while a window speaks of units by it; else "".
var code := ""
## {"side": -1 left or 1 right of the creature, "gap": from the creature to the name,
## "rise": from the creature's holding point to the line, negative for up}. The gap is
## longer than the rise, since the line climbs at 45 degrees.
var slot := {"side": 1, "gap": 12, "rise": 0}
## How far the tag has come up, 0 to 1: first its line runs out, then the text appears.
var up := 0.0

var _lines: Array[String] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_label(value: String) -> void:
	_lines = name_lines(value)
	queue_redraw()


## A name in one line, or in the two most even ones when it is longer than NAME_ROOM. A
## single word longer than that stays whole.
static func name_lines(value: String) -> Array[String]:
	if name_width(value) <= NAME_ROOM:
		return [value]
	var best: Array[String] = [value]
	var least := name_width(value)
	var words := value.split(" ")
	for k in range(1, words.size()):
		var first := " ".join(words.slice(0, k))
		var second := " ".join(words.slice(k))
		var wide := maxi(name_width(first), name_width(second))
		if wide < least:
			least = wide
			best = [first, second]
	return best


static func name_width(value: String) -> int:
	return Marquee.width(value, Fonts.name_font(), Fonts.NAME_FONT_SIZE) - 1


static func digits_width(value: String) -> int:
	return Marquee.width(value, DIGITS, DIGITS_SIZE) - 1


## From the top of the text to the line.
func line_y() -> int:
	return Fonts.BASELINE + (_lines.size() - 1) * NAME_PITCH + LINE_DROP


func text_size() -> Vector2i:
	var wide := BAR.x
	for k in _lines.size():
		var extra := digits_width(code) + CODE_GAP if code != "" and k == _lines.size() - 1 else 0
		wide = maxi(wide, name_width(_lines[k]) + extra)
	return Vector2i(wide, line_y() + BAR_DROP + BAR.y + (WORD_DROP if defending else 0))


## What the text and the bar cover in a slot, in art pixels from the holding point.
func text_box(of: Dictionary) -> Rect2i:
	var box := text_size()
	var x: int = of["gap"] if of["side"] > 0 else -int(of["gap"]) - box.x
	return Rect2i(Vector2i(x, int(of["rise"]) - line_y()), box)


## The line in a slot: its far end under the name, its bend, and the creature.
func line_route(of: Dictionary) -> Array[Vector2i]:
	var box := text_box(of)
	var far := box.end.x - 1 if of["side"] > 0 else box.position.x
	return [Vector2i(far, of["rise"]), Vector2i(int(of["side"]) * absi(of["rise"]), of["rise"]), Vector2i.ZERO]


func _draw() -> void:
	var color: Color = TEAM_COLORS[team] if alive else DOWN
	_draw_line(line_route(slot), color)
	var seen := clampf((up - LINE_ARRIVES) / (1.0 - LINE_ARRIVES), 0.0, 1.0)
	if seen <= 0.0:
		return
	var at := text_box(slot).position
	var ink := INK if alive else DOWN
	var base := at + Vector2i(0, Fonts.BASELINE)
	for k in _lines.size():
		_write(base + Vector2i(0, k * NAME_PITCH), _lines[k], ink, seen, Fonts.name_font(), Fonts.NAME_FONT_SIZE)
	if code != "":
		_write(base + Vector2i(name_width(_lines[-1]) + CODE_GAP, (_lines.size() - 1) * NAME_PITCH), code, QUIET, seen)
	var bar := Rect2i(at + Vector2i(0, line_y() + BAR_DROP), BAR)
	_draw_bar(bar, seen)
	# The maximum keeps its place at the right while the current HP counts.
	var maximum := "/%d" % most
	var x := bar.end.x - 1 - digits_width(maximum)
	_write(Vector2i(x, bar.position.y + DIGIT_SINK), maximum, QUIET if alive else DOWN, seen)
	_write(Vector2i(x - digits_width(str(shown)) - 1, bar.position.y + DIGIT_SINK), str(shown), ink, seen)
	if defending and alive:
		_write(Vector2i(at.x, bar.end.y + WORD_DROP - 1), WORD_DEFEND, HURT, seen)


## One pixel thin and without an outline: it only leads the eye from the creature to its
## name. It runs out of the creature as the tag comes up.
func _draw_line(route: Array[Vector2i], color: Color) -> void:
	var pixels: Array[Rect2i] = []
	var at := route[2]
	var step := (route[1] - at).sign()
	while at != route[1]:
		pixels.append(Rect2i(at, Vector2i.ONE))
		at += step
	var way := signi(route[0].x - route[1].x)
	var whole := pixels.size() + absi(route[0].x - route[1].x) + 1
	var long := ceili(whole * clampf(up / LINE_ARRIVES, 0.0, 1.0))
	for k in mini(long, pixels.size()):
		draw_rect(Rect2(pixels[k]), color)
	var level := long - pixels.size()
	if level > 0:
		draw_rect(Rect2(route[1].x if way > 0 else route[1].x - level + 1, route[1].y, level, 1), color)


func _draw_bar(bar: Rect2i, seen: float) -> void:
	var share := clampf(float(shown) / float(maxi(1, most)), 0.0, 1.0)
	var inside := bar.grow(-1)
	draw_rect(Rect2(bar), Color(OUTLINE, seen))
	draw_rect(Rect2(inside), Color(EMPTY, seen))
	if shown > 0:
		var color := HEALTHY if share >= 0.5 else (HURT if share >= 0.25 else NEARLY_DOWN)
		draw_rect(Rect2(inside.position, Vector2(maxi(1, roundi(inside.size.x * share)), inside.size.y)),
			Color(color, seen))


## Text from the left end of its baseline, with a one-pixel outline.
func _write(base: Vector2i, value: String, color: Color, seen: float, font: Font = DIGITS, font_size: int = DIGITS_SIZE) -> void:
	for step: Vector2i in AROUND:
		draw_string(font, Vector2(base + step), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(OUTLINE, seen))
	draw_string(font, Vector2(base), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, seen))
