## What the game says of a spell, in the battle's spell window and on the team
## selection screen, and the one way both show a text too long for its room.
##
## 1. SOURCE. The selection screen has every property the battle's row has, with
##    the same value, but for those that depend on the battle.
## 2. TOLD. Changing any property changes both views, or only the ones listed in
##    TOLD with the reason. A property this list does not know fails: say where
##    a new one is told.
## 3. SAME. For every spell the owned monsters know, both views have the same name,
##    description, power, Level, area words and picture, word for word.
## 4. FIT. Every text and icon is inside its pane, clear of the others, with cubes
##    and texts on one middle, at rest and scrolling, at both screen sizes.
## 5. MARQUEE. The timing of a long text, and that no other script cuts or
##    scrolls one by itself.
##
## Pure data. Prints FORMATION_SPELL_DETAILS_OK; failures print
## FORMATION_SPELL_DETAILS_FAILURE and exit 1.
##
##   ./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_formation_spell_details.gd --rendering-method gl_compatibility --audio-driver Dummy

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Details = preload("res://battle/formation/FormationSpellDetails.gd")
const Painter = preload("res://battle/formation/FormationPainter.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Select = preload("res://battle/formation/FormationTeamSelect.gd")
const SpellWindow = preload("res://battle/formation/FormationSpellWindow.gd")
const Tip = preload("res://battle/formation/FormationStatusTip.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")

const VIEWS := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const FOLDER := "res://battle/formation"
## Properties the selection screen cannot know before a battle.
const OF_THE_BATTLE := ["cooldown", "castable", "bar", "charge_before", "charge_after", "matchups"]
## A property, another value for it, and where its change shows: B in the battle's
## panes, S on the selection screen, R in the row of the battle's list.
const TOLD := {
	"name": ["Another", "BS"], "elements": [["fire"], "BS"], "level": [3, "BS"], "desc": ["Other words.", "BS"],
	"power": [9, "BS"], "power_lines": [4, "BS"], "power_flat": [true, "BS"], "heals": [true, "BS"],
	"target": ["ally", "BS"], "tiles": [[Vector2i(1, 2)], "BS"], "reach": ["Row", "BS"],
	"rest": [7, "SR"], "status": ["burn", "BSR"], "negative": [false, "BSR"],
	"cooldown": [2, "R"], "castable": [false, "R"],
	"bar": ["ice", "B"], "charge_before": [0, "B"], "charge_after": [1, "B"],
	"matchups": [[{"label": "B9", "mult": 2.0}], "B"],
}
const SAME := ["name", "power", "level", "tiles", "element", "status"]
## Statuses to name, and what each is called; one with a code name has no wording.
const NAMED := {"poison": "Poison", "burn": "Burn", "petrify": "Petrify", "atk_buff": "TBD"}

var failures: Array[String] = []
var _spells := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_check_told()
	_check_balls()
	_check_icons()
	_check_cubes()
	_check_tip()
	_check_marquee()
	_check_scripts()
	var pool := Pool.new()
	_require(pool.load_file(), "the pool does not load")
	for view: Vector2i in VIEWS:
		var window := SpellWindow.new()
		window.pitch = Battle.MENU_PITCH
		window.cell_width = Battle.MENU_CELL_WIDTH
		window.column_gap = Battle.MENU_COLUMN_GAP
		window.pad = Battle.MENU_PAD
		var host := PixelDraw.build_host(window, view)
		root.add_child(host)
		await process_frame
		for slot in pool.size():
			_check_monster(pool, slot, window, view)
		host.queue_free()
	_finish()


func _check_monster(pool, slot: int, window, view: Vector2i) -> void:
	var rules := Rules.new()
	rules.setup(pool.roster([slot]) + Battle.ENEMIES, 1)
	var sets: Array = [rules.basic_set(0)]
	sets.append_array(rules.spell_sets(0))
	window.open_sets(sets, 0, 0)
	var chosen := {}
	for spell_set: Dictionary in pool.info(slot)["sets"]:
		for spell: Dictionary in spell_set["spells"]:
			chosen[spell["name"]] = spell
	for spell_set: Dictionary in sets:
		for row: Dictionary in spell_set["spells"]:
			_spells += 1
			var at := "%s at %s" % [row["name"], view]
			var panes := Details.select_panes(row, Vector2i(254, 8), Select.CARD_W)
			_require(panes[0].merge(panes[1]).size.y <= 224, "%s: the window is taller than the screen" % at)
			if chosen.has(row["name"]):
				_check_source(row, chosen[row["name"]], at)
			for seconds in [0.0, Marquee.HOLD + 0.3, 30.0]:
				window._scroll_t = seconds
				_check_fit(window.details(row), "%s, battle, %.1fs" % [at, seconds])
				_check_fit(Details.items(row, panes, Details.Place.SELECT, seconds), "%s, selection, %.1fs" % [at, seconds])
			window._scroll_t = 0.0
			var battle: Array = window.details(row)
			var select := Details.items(row, panes, Details.Place.SELECT, 0.0)
			for fact: String in SAME:
				_require(_shown(battle, fact) == _shown(select, fact), "%s: the views differ on its %s: %s, %s" % [
					at, fact, _shown(battle, fact), _shown(select, fact)])
			for fact in ["desc", "reach"]:
				_require(" ".join(_shown(battle, fact)) == " ".join(_shown(select, fact)),
					"%s: the views word its %s differently" % [at, fact])


func _check_source(row: Dictionary, chosen: Dictionary, at: String) -> void:
	for key: String in row:
		if not OF_THE_BATTLE.has(key):
			_require(chosen.has(key) and str(chosen[key]).to_lower() == str(row[key]).to_lower(),
				"%s: the selection screen has '%s' as %s, the battle as %s" % [at, key, chosen.get(key), row[key]])
		_require(TOLD.has(key), "%s: '%s' is new: say in TOLD where it is told" % [at, key])


## What the items of a fact say, whatever their place.
static func _shown(items: Array, fact: String) -> Array:
	return items.filter(func(item: Dictionary) -> bool: return item["fact"] == fact).map(
		func(item: Dictionary) -> Variant:
			if item.has("cubes"):
				return (item["cubes"] as Array).map(func(cube: Dictionary) -> String: return cube["element"])
			return item.get("full", item.get("grid", item.get("status", item.get("icon")))))


func _check_told() -> void:
	var spell := {"name": "Some spell", "elements": ["wood"], "level": 2, "desc": "Some words.", "power": 3,
		"power_lines": 2, "power_flat": false, "heals": false, "target": "foes", "tiles": [Vector2i(0, 2), Vector2i(1, 2)],
		"reach": "Lane", "rest": 3, "status": "something", "negative": true, "cooldown": 0, "castable": true,
		"bar": "wood", "charge_before": 2, "charge_after": 3, "matchups": [{"label": "B1", "mult": 0.5}]}
	_require(spell.size() == TOLD.size(), "the sample spell misses a property")
	for key: String in TOLD:
		var other := spell.duplicate(true)
		other[key] = TOLD[key][0]
		for place: Array in [["B", Details.Place.BATTLE], ["S", Details.Place.SELECT]]:
			var panes: Array[Rect2i] = [Rect2i(0, 0, 155, 91), Rect2i(151, 0, Details.AREA_WIDTH, 91)]
			var told := str(Details.items(spell, panes, place[1], 0.0)) != str(Details.items(other, panes, place[1], 0.0))
			_require(told == str(TOLD[key][1]).contains(place[0]), "'%s' is %s in view %s" % [
				key, "told" if told else "not told", place[0]])


## Each target has its ball, whole and unlike the others, on the sheet as painted.
func _check_balls() -> void:
	var sheet: Image = Painter.Icons.TEXTURE.get_image()
	var seen := {}
	for target: String in Painter.Sheet.TARGET_WORDS:
		_require(Painter.Icons.TARGETS.has(target), "'%s' has no ball" % target)
		var item := Painter.ball_item(Rect2i(), Vector2i.ZERO, target)
		var ball := sheet.get_region(item["icon"])
		_require(ball.get_used_rect().size.x == ball.get_width(), "the ball of '%s' is not %d wide" % [target, ball.get_width()])
		seen[ball.get_pixel(4, 3).to_html()] = true
	_require(seen.size() == 3, "the targets have %d colours of ball" % seen.size())


## Every status icon and the hourglass fill their places on the sheet, so an icon moved
## there but not in `SpellIconSheet.gd` is noticed.
func _check_icons() -> void:
	var sheet: Image = Painter.Icons.TEXTURE.get_image()
	var places: Dictionary = Painter.Icons.STATUSES.duplicate()
	places["hourglass"] = Painter.Icons.HOURGLASS
	for key: String in places:
		var place: Rect2i = places[key]
		_require(sheet.get_region(place).get_used_rect().size == place.size, "'%s' does not fill %s" % [key, place])


## The sheet's cubes are read whole: nothing painted around them is left out.
func _check_cubes() -> void:
	var sheet: Image = Painter.Icons.TEXTURE.get_image()
	for row: Vector2i in [Painter.Icons.SOLID, Painter.Icons.HOLLOW]:
		for col in Painter.Icons.ELEMENTS.find("none") + 1:
			var place := Painter.Icons.cube(Painter.Icons.ELEMENTS[col], row)
			var at := place.position
			_require(sheet.get_region(place).get_used_rect().size == Painter.CUBE, "no whole cube at %s" % at)
			if row == Painter.Icons.SOLID and Painter.Icons.ELEMENTS[col] != "none":
				for frame in range(1, Painter.Icons.TURN_FRAMES):
					var turned := sheet.get_region(Painter.Icons.cube(Painter.Icons.ELEMENTS[col], row, frame))
					_require(turned.get_used_rect().size.y >= Painter.CUBE.y - 2, "%s has no frame %d" % [
						Painter.Icons.ELEMENTS[col], frame])
			_require(sheet.get_region(Rect2i(at + Vector2i(0, Painter.CUBE.y), Vector2i(Painter.CUBE.x, 1))).is_invisible(),
				"the cube at %s goes on below" % at)


## The mouse over a status icon names it, beside the icon and inside the screen;
## nowhere else does the name stand.
func _check_tip() -> void:
	var tip := Tip.new()
	var bounds := Vector2i(427, 240)
	var safe := Rect2i(Vector2i.ZERO, bounds).grow(-PixelDraw.SCREEN_MARGIN)
	for status: String in NAMED:
		_require(Tip.word(status) == NAMED[status], "'%s' is called '%s'" % [status, Tip.word(status)])
		for at: Vector2i in [Vector2i(200, 150), Vector2i(8, 8), Vector2i(405, 214)]:
			var icon := Painter.status_item(Rect2i(), at, Painter.STATUS, status, true)
			var rect: Rect2i = icon["rect"]
			tip.look([icon], rect.position - Vector2i.ONE, bounds, 0.1)
			_require(tip.status == "" and not tip.window_rect().has_area(), "'%s' is named with the mouse beside it" % status)
			tip.look([icon], rect.end - Vector2i.ONE, bounds, 0.1)
			_require(tip.status == status, "the mouse over '%s' names '%s'" % [status, tip.status])
			_require(safe.encloses(tip.window_rect()) and not tip.window_rect().intersects(rect),
				"the name of '%s' at %s stands at %s" % [status, rect, tip.window_rect()])
			tip.look([icon], Tip.NOWHERE, bounds, 0.1)
			_require(tip.status == "", "'%s' stays named after the mouse left" % status)
	tip.free()


## Inside its pane, clear of the others, and the cubes on the middle of the texts
## beside them.
func _check_fit(items: Array, at: String) -> void:
	for index in items.size():
		var item: Dictionary = items[index]
		var rect: Rect2i = item["rect"]
		var label := "%s '%s'" % [item["fact"], item.get("text", "")]
		var inside := (item["window"] as Rect2i).grow(-PixelDraw.FRAME_BORDER)
		_require(inside.encloses(rect), "%s: %s at %s leaves its pane %s" % [at, label, rect, inside])
		if item.has("text"):
			var width := Marquee.width(item["text"], item["font"], item["size"])
			_require(rect.size.x > 0 and (int(item["scroll"]) >= 0 or width <= rect.size.x), "%s: %s does not fit" % [at, label])
			_require(item["font"] in [Fonts.name_font(), PixelDraw.TERMINAL], "%s: %s is in another font" % [at, label])
		for other: Dictionary in items.slice(0, index):
			# Text lines may touch by their empty top and bottom rows.
			var theirs := (other["rect"] as Rect2i).grow_individual(0, -1, 0, -1)
			_require(not rect.grow_individual(0, -1, 0, -1).intersects(theirs),
				"%s: %s overlaps %s '%s'" % [at, label, other["fact"], other.get("text", "")])
			var cubes: Dictionary = item if item.has("cubes") else other
			var line: Dictionary = other if item.has("cubes") else item
			if cubes.has("cubes") and line.has("line_top"):
				var middle: int = cubes["rect"].position.y * 2 + cubes["rect"].size.y - (int(line["line_top"]) + 5) * 2
				_require(absi(middle) > 12 or absi(middle) <= 1, "%s: cubes beside '%s' are off its middle" % [at, line["text"]])


func _check_marquee() -> void:
	var font := Fonts.name_font()
	var name := "Roses at Summers End"
	var room := 98
	var over := Marquee.width(name, font, Fonts.NAME_FONT_SIZE) - room
	var end := Marquee.HOLD + over / Marquee.SPEED
	for pair: Array in [[0.0, -1], [Marquee.HOLD - 0.05, -1], [Marquee.HOLD + 0.56, 11], [end + 0.5, over],
			[end + Marquee.HOLD - 0.05, over], [end + Marquee.HOLD + 0.05, -1]]:
		var fitted := Marquee.fit(name, room, font, Fonts.NAME_FONT_SIZE, pair[0])
		_require(fitted["scroll"] == pair[1] and fitted["cut"] == (pair[1] == -1) and fitted["width"] == room,
			"at %.2fs a long name is %s" % [pair[0], fitted])
		if fitted["cut"]:
			_require(str(fitted["text"]).ends_with("...") and Marquee.width(fitted["text"], font, Fonts.NAME_FONT_SIZE) <= room,
				"a long name is cut to '%s'" % fitted["text"])
	var short := Marquee.fit("Stroll", room, font, Fonts.NAME_FONT_SIZE, 9.0)
	_require(short["text"] == "Stroll" and not short["cut"] and short["scroll"] == -1, "a short name moves: %s" % short)


## Clipping and "..." belong to the marquee alone.
func _check_scripts() -> void:
	for file in DirAccess.get_files_at(FOLDER):
		if file.get_extension() != "gd" or file == "FormationMarquee.gd":
			continue
		var code := ""
		for line in FileAccess.get_file_as_string(FOLDER.path_join(file)).split("\n"):
			if not line.strip_edges().begins_with("#"):
				code += line + "\n"
		for sign: String in ["canvas_item_set_clip", "\"...\"", "clip_text", "text_overrun"]:
			_require(not code.contains(sign), "%s cuts or scrolls a text by itself (%s)" % [file, sign])


func _require(condition: bool, message: String) -> void:
	if not condition and failures.size() < 40:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("%d spells and views" % _spells)
		print("FORMATION_SPELL_DETAILS_OK")
	for failure in failures:
		print("FORMATION_SPELL_DETAILS_FAILURE: ", failure)
	quit(0 if failures.is_empty() else 1)
