## What the game says of a spell, laid out for both places that say it: the battle's
## spell window and the team selection screen. Change how a spell is described here
## and both change; `checks/battle/probe_formation_spell_details.gd` fails when a
## property of the spell is told in neither, and
## `checks/battle/capture_formation_spell_sheet.gd` pictures every spell in both.
##
## Two panes. The first holds the name beside the element's cube, the description,
## then on its floor two lines: the power with the Level at its right, and a last
## line that belongs to the place. The second is the area: its picture and words, and
## the icon of the status the spell leaves, which only the mouse over it names.
##
## Only this differs between the two places (`Place`):
## - BATTLE: the last line tells what a cast now does to the Resonance bar and which
##   living foes are weak to it or resist it, a line higher. Cost and cooldown are in
##   the list's row beside the panes. Three description lines, two over a line of
##   foes, the last one scrolling when there is more. The area stands at the right.
## - SELECT: the last line tells the cost and cooldown. The whole description. The
##   area lies below.
##
## `items` returns the content for `FormationPainter.gd`. Every item has a `fact`
## naming what it tells.

extends RefCounted

const Painter = preload("res://battle/formation/FormationPainter.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const AreaTiles = preload("res://battle/formation/FormationAreaTiles.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Sheet = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")

enum Place { BATTLE, SELECT }

const BORDER := PixelDraw.FRAME_BORDER
const PAD := 5
const TOP := 3
const HEAD := 14
const LINE := 12
## Each of the two lines on the pane's floor.
const FLOOR_LINE := 13
const FLOOR_GAP := 2
const DESC_LINES := 3
## From the pane's edge to a text inside it.
const INSET := BORDER + PAD
## The name stands right of its cube, the power right of its target ball.
const NAME_X := 16
const POWER_X := 12
const LEVEL_GAP := 4

## The area pane at the right: its padding, and the picture's distance to its words.
const AREA_PAD := 2
const AREA_GAP := 2
const AREA_WIDTH := AreaTiles.SIZE.x + (BORDER + AREA_PAD) * 2
## The area pane below.
const STRIP_PAD := 1
const STRIP_HEIGHT := AreaTiles.SIZE.y + (BORDER + STRIP_PAD) * 2

const INK := Sheet.INK
const SOFT := Sheet.SOFT
const DIM := Sheet.DIM

const WORD_TBD := "TBD"
const WORD_POWER := "Power"
const WORD_HEALS := "Heals"
const WORD_NO_CLIMB := "No climb"


## Seconds after which the texts of a spell just shown have faded in.
const FADE := 0.12


static func width(value: String) -> int:
	return Marquee.width(value, Fonts.name_font(), Fonts.NAME_FONT_SIZE)


# --- Words --------------------------------------------------------------------


## "Power ATK+3", "Power ATK+3 x2", "Heals 40"; "" when it neither hits nor heals.
static func power_words(spell: Dictionary) -> String:
	var power := int(spell.get("power", -1))
	if power < 0:
		return ""
	var amount := str(power) if bool(spell.get("power_flat", false)) else ("ATK+%d" % power if power > 0 else "ATK")
	if int(spell.get("power_lines", 1)) > 1:
		amount += " x%d" % int(spell["power_lines"])
	return "%s %s" % [WORD_HEALS if bool(spell.get("heals", false)) else WORD_POWER, amount]


static func level_words(spell: Dictionary) -> String:
	return Sheet.LEVEL_WORDS[clampi(int(spell.get("level", 0)), 0, 4)]


## "3 x 3", "Lane", or whom it reaches when its area has no name of its own.
static func area_words(spell: Dictionary) -> String:
	var words := str(spell.get("reach", ""))
	return words if words != "" else str(Sheet.TARGET_WORDS.get(str(spell.get("target", "")), ""))


## The area's words one to a line, for the narrow pane; a size stays whole.
static func area_lines(spell: Dictionary) -> PackedStringArray:
	var words := area_words(spell)
	return PackedStringArray([words]) if words.contains(" x ") else words.split(" ", false)


## The description broken at spaces to fit `room`. With `most` lines, what is left
## over stays whole on the last one.
static func description(spell: Dictionary, room: int, most: int = 0) -> Array[String]:
	var lines: Array[String] = []
	for word in str(spell.get("desc", "")).split(" ", false):
		var full := most > 0 and lines.size() == most
		if not lines.is_empty() and (full or width(lines[-1] + " " + word) <= room):
			lines[-1] += " " + word
		else:
			lines.append(word)
	return lines


# --- Panes --------------------------------------------------------------------


## The height the first pane needs for `lines` lines of description.
static func height(lines: int) -> int:
	return BORDER * 2 + TOP + HEAD + maxi(1, lines) * LINE + FLOOR_LINE * 2 + FLOOR_GAP


## The selection screen's two panes at `at`: `[details, area]`, sharing a border.
static func select_panes(spell: Dictionary, at: Vector2i, pane_width: int) -> Array[Rect2i]:
	var pane := Rect2i(at, Vector2i(pane_width, height(description(spell, pane_width - INSET * 2).size())))
	return [pane, Rect2i(at.x, pane.end.y - BORDER, pane_width, STRIP_HEIGHT)]


## Everything said of `spell` in the two panes, `seconds` after it appeared there. The
## cubes of its bar have been turning for `turning` seconds, or stand still when negative.
static func items(spell: Dictionary, panes: Array[Rect2i], place: Place, seconds: float, turning: float = -1.0) -> Array:
	var out: Array = []
	var pane := panes[0]
	var x := pane.position.x + INSET
	var right := pane.end.x - INSET
	var y := pane.position.y + BORDER + TOP
	var level := int(spell.get("level", 0))
	var elements: Array = spell.get("elements", [])
	out.append(Painter.cubes_item(pane, Vector2i(x, y), Painter.cost_elements(elements, 0),
		Sheet.TAB_CUBE_STEP, Painter.Icons.SOLID, _turn({"fact": "element"}, turning if elements.has(str(spell.get("bar", ""))) else -1.0)))
	_say(out, "name", pane, Vector2i(x + NAME_X, y), str(spell["name"]), INK, right - x - NAME_X, seconds)
	y += HEAD
	var lines := description(spell, right - x, _most_lines(spell) if place == Place.BATTLE else 0)
	if lines.is_empty():
		_say(out, "desc", pane, Vector2i(x, y), WORD_TBD, DIM, right - x, seconds)
	for line in lines:
		_say(out, "desc", pane, Vector2i(x, y), line, SOFT, right - x, seconds)
		y += LINE

	y = pane.end.y - BORDER - FLOOR_GAP - FLOOR_LINE * 2
	var level_x := right
	if level > 0:
		level_x -= width(level_words(spell))
		_say(out, "level", pane, Vector2i(level_x, y), level_words(spell), SOFT, right - level_x, seconds)
		level_x -= LEVEL_GAP
	var power := power_words(spell)
	if power != "":
		_target(out, pane, Vector2i(x, y), spell)
		_say(out, "power", pane, Vector2i(x + POWER_X, y), power, SOFT, level_x - x - POWER_X, seconds)
	y += FLOOR_LINE
	if place == Place.BATTLE:
		_battle_line(out, pane, Vector2i(x, y), right, spell, seconds, turning)
	else:
		_select_line(out, pane, Vector2i(x, y), spell, seconds, power == "")
	_area(out, panes[1], spell, place, seconds)
	return out


static func _say(out: Array, fact: String, pane: Rect2i, at: Vector2i, value: String, color: Color, room: int,
		seconds: float) -> void:
	out.append(Painter.text_item(pane, at, value, color, Fonts.name_font(), Fonts.NAME_FONT_SIZE, seconds,
		{"room": room, "fact": fact}))


## The battle's lines of description: the foes take the place of the third.
static func _most_lines(spell: Dictionary) -> int:
	return DESC_LINES if (spell.get("matchups", []) as Array).is_empty() else DESC_LINES - 1


## The ball of whom the spell reaches: foes, allies, itself. False for none.
static func _target(out: Array, pane: Rect2i, at: Vector2i, spell: Dictionary) -> bool:
	var target := str(spell.get("target", ""))
	if not Painter.Icons.TARGETS.has(target):
		return false
	out.append(Painter.ball_item(pane, at, target, {"fact": "target"}))
	return true


## What the battle tells in the list's row: the cubes it costs and the turns it rests
## after a cast; the target ball too when the spell has no
## power for it to stand beside.
static func _select_line(out: Array, pane: Rect2i, at: Vector2i, spell: Dictionary, seconds: float,
		with_target: bool) -> void:
	if with_target and _target(out, pane, at, spell):
		at.x += POWER_X + 2
	var level := int(spell.get("level", 0))
	var cost := Painter.cost_elements(spell.get("elements", []), level)
	out.append(Painter.cubes_item(pane, at, cost, Sheet.TAB_CUBE_STEP, Painter.cost_row(level), {"fact": "cost"}))
	at.x += cost.size() * Sheet.TAB_CUBE_STEP + 6
	var rest := int(spell.get("rest", 0))
	if rest > 0:
		out.append(Painter.icon_item(pane, at + Vector2i(0, 3), Painter.Icons.HOURGLASS, SOFT,
			{"fact": "rest"}))
		var turns := Painter.text_item(pane, at + Vector2i(7, 0), str(rest), SOFT, PixelDraw.TERMINAL,
			PixelDraw.TERMINAL_SIZE, seconds, {"fact": "rest"})
		out.append(turns)


## "WO [cubes now] > [cubes after]" with the new cube ringed, or "No climb" when a
## cast now leaves the bar as it is; at the right, two lines higher, the foes weak to
## the spell (up) and resisting it (down), as many as fit.
static func _battle_line(out: Array, pane: Rect2i, at: Vector2i, right: int, spell: Dictionary,
		seconds: float, turning: float) -> void:
	var x := at.x
	var bar := str(spell.get("bar", ""))
	if bar != "":
		var before := int(spell["charge_before"])
		var after := int(spell["charge_after"])
		var code := Painter.text_item(pane, at, Sheet.ElementCode.code(bar), SOFT, PixelDraw.TERMINAL,
			PixelDraw.TERMINAL_SIZE, seconds, {"fact": "bar"})
		out.append(code)
		x = (code["rect"] as Rect2i).end.x + 5
		out.append(Painter.cubes_item(pane, Vector2i(x, at.y), _bar_cubes(bar, before), Sheet.TAB_CUBE_STEP,
			Painter.Icons.SOLID, _turn({"fact": "bar"}, turning)))
		x += 3 * Sheet.TAB_CUBE_STEP + 3
		if after == before:
			x += 2
			var room := width(WORD_NO_CLIMB)
			_say(out, "bar", pane, Vector2i(x, at.y), WORD_NO_CLIMB, DIM, room, seconds)
		else:
			out.append(Painter.chevron_item(pane, Vector2i(x, at.y), SOFT, {"fact": "bar"}))
			x += 7
			out.append(Painter.cubes_item(pane, Vector2i(x, at.y), _bar_cubes(bar, after), Sheet.TAB_CUBE_STEP,
				Painter.Icons.SOLID, {"fact": "bar", "ringed": range(before, after)}))
	var line := at.y - FLOOR_LINE - LINE
	var matchups: Array = spell.get("matchups", [])
	for i in range(matchups.size() - 1, -1, -1):
		var label := str(matchups[i]["label"])
		var room := width(label)
		if right - room - 8 < at.x:
			break
		_say(out, "matchups", pane, Vector2i(right - room, line), label, SOFT, room, seconds)
		var weak := float(matchups[i]["mult"]) > 1.0
		out.append(Painter.arrow_item(pane, Vector2i(right - room - 8, line + 6), weak,
			Sheet.WEAK if weak else Sheet.RESIST, {"fact": "matchups"}))
		right -= room + 14


static func _turn(options: Dictionary, turning: float) -> Dictionary:
	return options if turning < 0.0 else options.merged({"turning": turning})


static func _bar_cubes(bar: String, lit: int) -> Array:
	return range(3).map(func(k: int) -> String: return bar if k < lit else "ghost")


static func _area(out: Array, pane: Rect2i, spell: Dictionary, place: Place, seconds: float) -> void:
	var tiles: Array = spell.get("tiles", [])
	var status := str(spell.get("status", ""))
	var icon := 0 if status == "" else Painter.STATUS + AREA_GAP
	if place == Place.SELECT:
		var at := Vector2i(pane.end.x - INSET - AreaTiles.SIZE.x, pane.position.y + BORDER + STRIP_PAD)
		out.append(Painter.grid_item(pane, at, tiles, seconds, {"fact": "tiles"}))
		var x := pane.position.x + INSET
		var top := Fonts.line_top(pane.position.y, pane.size.y - icon)
		_say(out, "reach", pane, Vector2i(x, top), area_words(spell), SOFT, at.x - LEVEL_GAP - x, seconds)
		_status(out, pane, Vector2i(x, top + LINE), spell)
		return
	var lines := area_lines(spell)
	var y := pane.position.y + (pane.size.y - AreaTiles.SIZE.y - AREA_GAP - lines.size() * LINE - icon) / 2
	out.append(Painter.grid_item(pane, Vector2i(pane.position.x + (pane.size.x - AreaTiles.SIZE.x) / 2, y), tiles,
		seconds, {"fact": "tiles"}))
	y += AreaTiles.SIZE.y + AREA_GAP
	var most := pane.size.x - (BORDER + 1) * 2
	for line in lines:
		# The last column of a letter's cell is empty.
		var room := mini(width(line), most)
		_say(out, "reach", pane, Vector2i(pane.position.x + (pane.size.x - room + 1) / 2, y), line, SOFT, room, seconds)
		y += LINE
	_status(out, pane, Vector2i(pane.position.x + (pane.size.x - Painter.STATUS) / 2, y), spell)


## The icon of the status the spell leaves, AREA_GAP under the line that ends at `at`.
static func _status(out: Array, pane: Rect2i, at: Vector2i, spell: Dictionary) -> void:
	var status := str(spell.get("status", ""))
	if status == "":
		return
	out.append(Painter.status_item(pane, at + Vector2i(0, AREA_GAP), Painter.STATUS, status,
		bool(spell.get("negative", false)), {"fact": "status"}))
