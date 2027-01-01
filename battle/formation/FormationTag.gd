## One creature's name tag in the formation battle, after Crimson Shroud: no box, only the
## name, a thin line in the team's colour and the HP standing on its bar.
##
##   Kraken            <- who it is, in one line or two, never cut
##   Summoner
##   -------------\    <- the team; underlines the name and runs to the creature
##   ## 540/3000   \   <- how hurt it is: the bar at a glance, the number exactly
##
## The tag's origin is the top left of its text, which stands beside the crowd and stays put;
## only the line follows the creature. `FormationTags` says where the text stands and what the
## line holds on to; this script draws, in art pixels, and decides nothing.
##
## The sizes and what each part is for are in docs/UI_DESIGN.md, "Creature tags".

extends Control

const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Prompt = preload("res://battle/arc_prototype/hud/ArcPromptPlate.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")

## All the text looks like the line at the top of the screen: its font, ink and shadow.
const FONT := PixelDraw.TERMINAL
const FONT_SIZE := PixelDraw.TERMINAL_SIZE
const INK := Prompt.INK
const SHADOW := Prompt.SHADOW
## The maximum, and a unit's code: there to be read, not to be seen first.
const QUIET := Color8(206, 212, 224)
const DOWN := Color8(148, 148, 148)
## That line has a dark plate behind it and this text has not, so here an edge holds it on
## clouds and snow: black, this much of it, on the four straight sides of each letter pixel.
## Without the corners it follows the letters instead of boxing them in.
const EDGE := 0.25
const EDGE_SIDES := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]

const BAR_BORDER := Color8(8, 10, 14)
const EMPTY := Color8(44, 46, 54)
const HEALTHY := Color8(96, 208, 122)
const HURT := Color8(242, 200, 60)
const NEARLY_DOWN := Color8(240, 74, 62)
## Fuller than the caps of the feet bars, to hold on snow as well as on sky.
const TEAM_COLORS := [Color8(70, 142, 255), Color8(255, 88, 74)]
const WORD_DEFEND := "Defend"

## A name longer than this takes two lines, if it has two words.
const NAME_ROOM := 112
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
## The line is level at least this far before it reaches the name.
const LEVEL := 3
## Of the time a tag takes to come up, when its line has reached the name.
const LINE_ARRIVES := 0.55

var team := 0
var shown := 0
var most := 1
var alive := true
var defending := false
## The unit's short code, while a window speaks of units by it; else "".
var code := ""
## Which side of its creature the text stands on, -1 left or 1 right.
var side := 1
## Where the line holds on to the creature.
var reach := Vector2i.ZERO
## How far the tag has come up, 0 to 1: first its line runs out, then the text appears.
var up := 0.0

var _lines: Array[String] = []
var _edge := CanvasGroup.new()
var _edge_ink := Ink.new()
var _ink := Ink.new()


## The tag's texts, drawn by the script that draws the line at the top.
class Ink:
	extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

	## [the left end of the baseline, the text, its colour] each.
	var texts: Array = []
	var edge := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rise := Vector2i(0, int(TERMINAL.get_ascent(TERMINAL_SIZE)))
		for entry: Array in texts:
			if edge:
				for step: Vector2i in EDGE_SIDES:
					text(entry[0] - rise + step, entry[1], Color.BLACK, Color.TRANSPARENT)
			else:
				text(entry[0] - rise, entry[1], entry[2], SHADOW)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The edge's strokes lie on each other. Drawn solid in a group that is then made
	# see-through as a whole, they come out in one even tone.
	_edge_ink.edge = true
	_edge.add_child(_edge_ink)
	add_child(_edge)
	add_child(_ink)


func set_label(value: String) -> void:
	_lines = name_lines(value)
	refresh()


## A name in one line, or in the two most even ones when it is longer than NAME_ROOM. A
## single word longer than that stays whole.
static func name_lines(value: String) -> Array[String]:
	if width(value) <= NAME_ROOM:
		return [value]
	var best: Array[String] = [value]
	var least := width(value)
	var words := value.split(" ")
	for k in range(1, words.size()):
		var first := " ".join(words.slice(0, k))
		var second := " ".join(words.slice(k))
		var wide := maxi(width(first), width(second))
		if wide < least:
			least = wide
			best = [first, second]
	return best


## What a text covers, without the empty column after its last letter.
static func width(value: String) -> int:
	return Marquee.width(value, FONT, FONT_SIZE) - 1


## From the top of the text to the line.
func line_y() -> int:
	return Fonts.BASELINE + (_lines.size() - 1) * NAME_PITCH + LINE_DROP


func text_size() -> Vector2i:
	var wide := BAR.x
	for k in _lines.size():
		var extra := width(code) + CODE_GAP if code != "" and k == _lines.size() - 1 else 0
		wide = maxi(wide, width(_lines[k]) + extra)
	return Vector2i(wide, line_y() + BAR_DROP + BAR.y + (WORD_DROP if defending else 0))


## The line: its far end under the name, its bend, and the creature. It leaves the creature
## at 45 degrees, or steeper where there is no room for that.
func line_route() -> Array[Vector2i]:
	var last := text_size().x - 1
	var y := line_y()
	var near := 0 if side > 0 else last
	var room := maxi(0, (near - reach.x) * side - LEVEL)
	return [Vector2i(last if side > 0 else 0, y),
		Vector2i(reach.x + side * mini(absi(y - reach.y), room), y), reach]


## Puts the text into words again, after something it says has changed.
func refresh() -> void:
	var texts: Array = []
	var ink := INK if alive else DOWN
	for k in _lines.size():
		texts.append([Vector2i(0, Fonts.BASELINE + k * NAME_PITCH), _lines[k], ink])
	if code != "" and not _lines.is_empty():
		texts.append([Vector2i(width(_lines[-1]) + CODE_GAP, line_y() - LINE_DROP), code, QUIET])
	# The maximum keeps its place at the right while the current HP counts.
	var top := line_y() + BAR_DROP
	var maximum := "/%d" % most
	var x := BAR.x - 1 - width(maximum)
	texts.append([Vector2i(x, top + DIGIT_SINK), maximum, QUIET if alive else DOWN])
	texts.append([Vector2i(x - width(str(shown)) - 1, top + DIGIT_SINK), str(shown), ink])
	if defending and alive:
		texts.append([Vector2i(0, top + BAR.y + WORD_DROP - 1), WORD_DEFEND, HURT])
	for canvas: Ink in [_edge_ink, _ink]:
		canvas.texts = texts
		# A group draws only what lies in its children's boxes, and a few pixels around.
		canvas.size = Vector2(text_size())
		canvas.queue_redraw()
	queue_redraw()


## How much of the text can be seen, 0 to 1.
func _seen() -> float:
	return clampf((up - LINE_ARRIVES) / (1.0 - LINE_ARRIVES), 0.0, 1.0)


func _draw() -> void:
	var seen := _seen()
	_ink.self_modulate.a = seen
	_edge.self_modulate.a = seen * EDGE
	_draw_line(line_route(), TEAM_COLORS[team] if alive else DOWN)
	if seen > 0.0:
		_draw_bar(Rect2i(Vector2i(0, line_y() + BAR_DROP), BAR), seen)


## One pixel thin and without an outline: it only leads the eye from the creature to its
## name. It runs out of the creature as the tag comes up.
func _draw_line(route: Array[Vector2i], color: Color) -> void:
	var climb := (route[1] - route[2]).abs()
	var steps := maxi(climb.x, climb.y)
	var level := absi(route[0].x - route[1].x) + 1
	var long := ceili((steps + level) * clampf(up / LINE_ARRIVES, 0.0, 1.0))
	for k in mini(long, steps):
		draw_rect(Rect2(Vector2(route[2]).lerp(Vector2(route[1]), float(k) / steps).round(), Vector2.ONE), color)
	level = long - steps
	if level > 0:
		draw_rect(Rect2(route[1].x if side > 0 else route[1].x - level + 1, route[1].y, level, 1), color)


func _draw_bar(bar: Rect2i, seen: float) -> void:
	var share := clampf(float(shown) / float(maxi(1, most)), 0.0, 1.0)
	var inside := bar.grow(-1)
	draw_rect(Rect2(bar), Color(BAR_BORDER, seen))
	draw_rect(Rect2(inside), Color(EMPTY, seen))
	if shown > 0:
		var color := HEALTHY if share >= 0.5 else (HURT if share >= 0.25 else NEARLY_DOWN)
		draw_rect(Rect2(inside.position, Vector2(maxi(1, roundi(inside.size.x * share)), inside.size.y)),
			Color(color, seen))
