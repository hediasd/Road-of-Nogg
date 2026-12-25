## The formation battle's team selection: its pool file, the placement rule and
## the screen.
##
## 1. POOL. The shipped file loads; every monster, sheet, frame and extra spell
##    is real; what `info` reports matches the catalog; bad data is refused with
##    a reason. Slots 0 and 9 both know a levelled Wood spell. An idle loop's pictures
##    share one size and the ground, and show for their time.
## 2. PLACEMENT. Four strikers, four leaders, a mixed team, the default team and
##    one alone stand where the rule puts them, labelled in the order chosen.
## 3. TEXT. For each owned monster, at 1280x720 and 1920x1080, with a full team
##    and a refusal showing, and with each of its spells' windows open, at rest
##    and mid-scroll: the windows keep the screen margin, everything written
##    stays inside its window and nothing written overlaps. Stats read LCK, not
##    LUCK; Archetype is not shown.
## 4. SCROLL. A name too long for its room rests cut with "...", scrolls in whole
##    pixels to its end, holds, and starts again cut.
## 5. MARKS. Chosen monsters carry the light blue outline and no number.
## 6. INPUT. Real key and mouse events, pushed through the window, move the
##    cursor, choose, remove, refuse a fifth, refuse an empty start, and start.
##    A click on a spell opens its window; a second click, a click elsewhere,
##    Esc, a right click or a key closes it, and while it is open the mouse
##    does not move the cursor or choose. The wheel and the scrollbar scroll the list.

extends SceneTree

const PoolScript = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const SelectScript = preload("res://battle/formation/FormationTeamSelect.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const AnimationScript = preload("res://battle/formation/FormationAnimation.gd")
const HP_SCALE := preload("res://battle/arc_prototype/ArcBattleRules.gd").HP_SCALE

const MARKER_OK := "FORMATION_SELECT_OK"
const MARKER_FAIL := "FORMATION_SELECT_FAILURE"
const VIEWS := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const OWNED := ["Walker of the Woods", "Lesser Bigua", "Paper Cat", "Healer Mage", "Humility",
	"Kraken Summoner", "Polar Weather Wizard", "Snowzilla", "Megidos", "Lilypad Tender",
	"Winter Night Mage", "Ruby Priest Cockatiel", "Polysaccasaurus"]
## Slot -> its spells as the screen lists them, where the pool adds some to the catalog's.
const WITH_EXTRAS := {9: [["Splash"], ["Wood Splinter", "Empower", "Barricade", "Thornlash"]]}
## Least space between text and the inside of its window's frame.
const INSET := 2

var failures: Array[String] = []
var _pool
var _screen
var _started: Array = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_pool = PoolScript.new()
	_require(_pool.load_file(), "the shipped pool file does not load")
	if failures.is_empty():
		_check_pool()
		_check_shared_wood()
		_check_refusals()
		_check_animation()
		_check_placement()
		await _check_text()
		await _check_scroll()
		await _check_input()
	_finish()


func _check_pool() -> void:
	_require(_pool.team_size == 4, "team size is %d" % _pool.team_size)
	_require(_pool.default_team == ([0, 3, 6, 2] as Array[int]), "default team is %s" % [_pool.default_team])
	_require(_pool.size() == OWNED.size(), "%d monsters owned" % _pool.size())
	for slot in mini(_pool.size(), OWNED.size()):
		var info: Dictionary = _pool.info(slot)
		var catalog := MonsterReferences.getReference(OWNED[slot])
		_require(info["monster"] == OWNED[slot], "slot %d is %s" % [slot, info["monster"]])
		var stats: Dictionary = catalog["STATS"]
		_require(info["hp"] == int(stats["HP"]) * HP_SCALE and info["atk"] == int(stats["ATK"])
			and info["def"] == int(stats["DEF"]) and info["spd"] == int(stats["SPD"])
			and info["luck"] == int(stats["LUCK"]), "%s: stats differ from the catalog" % OWNED[slot])
		for key in ["race", "family", "archetype"]:
			_require(info[key] == str(catalog[key.to_upper()]), "%s: %s is %s" % [OWNED[slot], key, info[key]])
		var names: Array = info["sets"].map(func(spell_set: Dictionary) -> Array:
			return spell_set["spells"].map(func(spell: Dictionary) -> String: return spell["name"]))
		_require(str(names) == str(WITH_EXTRAS.get(slot, catalog["SPELLS"])), "%s: spells are %s" % [OWNED[slot], names])
		_require(str(info["passives"]) == str(catalog.get("PASSIVES", [])), "%s: passives differ" % OWNED[slot])
		for spell_set: Dictionary in info["sets"]:
			for spell: Dictionary in spell_set["spells"]:
				for key in PoolScript.DETAIL_KEYS:
					_require(spell.has(key), "%s: %s has no %s for its window" % [OWNED[slot], spell["name"], key])
		var image: Image = SelectScript._load_image(info["texture"])
		var region: Rect2i = info.get("frame", Rect2i(Vector2i.ZERO, image.get_size()))
		_require(Rect2i(Vector2i.ZERO, image.get_size()).encloses(region),
			"%s: frame %s leaves its %s sheet" % [OWNED[slot], region, image.get_size()])
		_require(image.get_region(region).get_used_rect().size != Vector2i.ZERO,
			"%s: frame %s is blank" % [OWNED[slot], region])


## The Walker and the Tender climb Wood together: in a battle, each knows a levelled
## Wood spell.
func _check_shared_wood() -> void:
	var roster: Array = _pool.roster([0, 9])
	roster.append({"label": "B1", "team": 1, "monster": "Humility", "tile": Vector2i(0, 2)})
	var rules := Rules.new()
	_require(rules.setup(roster, 1), "the Walker and the Tender cannot start a battle")
	for id in 2:
		var levels := []
		for spell_set: Dictionary in rules.spell_sets(id):
			for spell: Dictionary in spell_set["spells"]:
				if spell["bar"] == "wood":
					levels.append(spell["level"])
		_require(not levels.is_empty(), "%s knows no levelled Wood spell" % roster[id]["monster"])


func _check_refusals() -> void:
	var good := {"TEAM_SIZE": 4, "DEFAULT_TEAM": [0],
		"OWNED": [{"MONSTER": "Snowzilla", "LEVEL": 1, "TEXTURE": "res://assets/textures/Ice Golem.png"}]}
	_require(PoolScript.validate(good) == "", "a good pool is refused: %s" % PoolScript.validate(good))
	_require(PoolScript.validate(null) != "", "an unreadable file is accepted")
	for change: Array in [["TEAM_SIZE", 5], ["TEAM_SIZE", 1.5], ["OWNED", []], ["DEFAULT_TEAM", []],
			["DEFAULT_TEAM", [1]], ["DEFAULT_TEAM", [0, 0]]]:
		var bad := good.duplicate(true)
		bad[change[0]] = change[1]
		_require(PoolScript.validate(bad) != "", "%s %s is accepted" % change)
	for change: Array in [["MONSTER", "Nobody"], ["LEVEL", 0], ["TEXTURE", "res://nothing.png"],
			["FRAME", [0, 0, 32]], ["EXTRA_SPELLS", ["Nothing"]], ["IDLE", [[0, 100]]]]:
		var bad := good.duplicate(true)
		bad["OWNED"][0][change[0]] = change[1]
		_require(PoolScript.validate(bad) != "", "%s %s is accepted" % change)
	# The Ice Golem's sheet is 144 wide: three pictures of 48, not four.
	var moving := good.duplicate(true)
	moving["OWNED"][0].merge({"FRAME": [0, 0, 48, 144], "IDLE": [[0, 100], [2, 50]]})
	_require(PoolScript.validate(moving) == "", "a good idle loop is refused: %s" % PoolScript.validate(moving))
	for key: String in PoolScript.ANIMATIONS:
		for steps: Variant in [[], [[0]], [[0, 0]], [[-1, 100]], [[3, 100]], "none"]:
			var bad := moving.duplicate(true)
			bad["OWNED"][0][key] = steps
			_require(PoolScript.validate(bad) != "", "%s %s is accepted" % [key, steps])
	moving["OWNED"][0].erase("IDLE")
	moving["OWNED"][0]["ATTACK"] = [[1, 100]]
	_require(PoolScript.validate(moving) != "", "an attack without an idle loop is accepted")


## Polysaccasaurus's idle loop and attack: the pictures share one size, nothing drawn is cut
## off, the feet stay on the ground, each shows for its time, and the attack plays once.
func _check_animation() -> void:
	var info: Dictionary = _pool.info(OWNED.find("Polysaccasaurus"))
	var image: Image = SelectScript._load_image(info["texture"])
	var frame: Rect2i = info["frame"]
	var pictures := AnimationScript.cut(image, frame, AnimationScript.count(info["idle"] + info["attack"]))
	_require(pictures.size() == 15, "the animations have %d pictures" % pictures.size())
	for index in pictures.size():
		var cell := image.get_region(Rect2i(frame.position + Vector2i(index * frame.size.x, 0), frame.size))
		var used := pictures[index].get_used_rect()
		_require(pictures[index].get_size() == pictures[0].get_size() and used.size == cell.get_used_rect().size,
			"idle picture %d is cut to %s" % [index, used])
		_require(used.end.y == pictures[index].get_height(), "idle picture %d leaves the ground" % index)
	var sprite := Sprite3D.new()
	var textures: Array[Texture2D] = []
	for picture in pictures:
		textures.append(ImageTexture.create_from_image(picture))
	var idle := AnimationScript.new()
	idle.setup(sprite, textures, info["idle"], info["attack"])
	_require(sprite.texture == textures[0], "the idle loop does not open on its first picture")
	# 110 ms of picture 0, then 60 of picture 1; the second round (1.1 s in) opens on the blink.
	for moment: Array in [[0.10, 0], [0.12, 1], [0.18, 2], [1.05, 11], [1.15, 12], [1.25, 1]]:
		_require(AnimationScript.picture_at(info["idle"], moment[0]) == moment[1],
			"at %s s the loop shows %d" % [moment[0], AnimationScript.picture_at(info["idle"], moment[0])])
	idle._process(0.12)
	_require(sprite.texture == textures[1], "the idle loop does not change the sprite")
	idle.attack()
	var seen: Array = [textures.find(sprite.texture)]
	for step in 37:
		idle._process(0.02)
		var shown := textures.find(sprite.texture)
		if shown != seen[-1]:
			seen.append(shown)
	_require(seen == [13, 14, 13, 0, 1], "an attack shows the pictures %s" % [seen])
	idle.free()
	sprite.free()


func _check_placement() -> void:
	# Slots: 0 and 3 leaders, 5 and 6 controllers, 4 and 9 defenders, the rest strikers.
	_expect_tiles([1, 2, 7, 8], [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 4)])
	_expect_tiles([4, 1, 9, 2], [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 4)])
	_expect_tiles([6, 0, 5, 3], [Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 3), Vector2i(2, 0)])
	_expect_tiles([0, 3, 6, 2], [Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 3), Vector2i(0, 2)])
	_expect_tiles([8], [Vector2i(0, 2)])
	_expect_tiles([3], [Vector2i(2, 2)])
	# Four leaders: the owned pool has only two, so a pool of four is built.
	var four = PoolScript.new()
	four.team_size = 4
	for copy in 4:
		four._owned.append({"MONSTER": "Healer Mage", "LEVEL": 1, "TEXTURE": "x", "EXTRA_SPELLS": ["Chill"]})
	var leaders: Array = four.roster([0, 1, 2, 3])
	_require(leaders.map(func(f: Dictionary) -> Vector2i: return f["tile"])
		== [Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 3), Vector2i(2, 0)], "four leaders stand at %s" % [leaders])
	_require(leaders[0]["extra_spells"] == ["Chill"], "extra spells do not reach the roster")
	_require(PoolScript.team_problem([0, 1, 2, 3, 4], 10, 4) != "", "a team of five is accepted")


func _expect_tiles(slots: Array, tiles: Array) -> void:
	var roster: Array = _pool.roster(slots)
	_require(roster.size() == slots.size(), "team %s gives %d fighters" % [slots, roster.size()])
	for index in roster.size():
		var fighter: Dictionary = roster[index]
		_require(fighter["tile"] == tiles[index] and fighter["label"] == "A%d" % (index + 1)
			and fighter["team"] == 0 and fighter["monster"] == OWNED[slots[index]]
			and fighter.has("texture") and fighter.has("extra_spells"),
			"team %s, pick %d: %s" % [slots, index + 1, fighter])
		_require(fighter.has("frame") == _pool.info(slots[index]).has("frame"), "pick %d loses its frame" % index)


func _monsters() -> Array:
	return range(_pool.size()).map(func(slot: int) -> Dictionary: return _pool.info(slot))


func _check_text() -> void:
	_screen = SelectScript.new()
	var host := PixelDraw.build_host(_screen, VIEWS[0])
	root.add_child(host)
	var monsters := _monsters()
	# The fullest case the pool file may hold later: an extra spell in a set of its own.
	var crowded: Dictionary = (monsters[0] as Dictionary).duplicate(true)
	crowded["sets"].append({"element": "darkness", "spells": [{"name": "Chill", "level": 1, "elements": ["darkness"]}]})
	monsters.append(crowded)
	for view: Vector2i in VIEWS:
		PixelDraw.fit_host(host, view)
		await process_frame
		for slot in monsters.size():
			_screen.open(monsters, _pool.team_size, [slot])
			_check_windows("%s, slot %d" % [view, slot])
			_require(_shows("LCK") and not _shows("LUCK") and not _shows("Archetype"),
				"%s, slot %d: the stats read LUCK, or Archetype is shown" % [view, slot])
			for word in [SelectScript.WORD_FULL, SelectScript.WORD_EMPTY]:
				_screen._refuse(word)
				for step in 12:
					_screen._refuse_t = step * 0.015
					_check_windows("%s, slot %d, refusing" % [view, slot])
			_screen._refuse_t = SelectScript.REFUSE_TIME
			for spell in _screen._spell_list().size():
				_screen._open_card(spell)
				for seconds in [0.0, Marquee.HOLD + 0.3, Marquee.HOLD + 2.0, 30.0]:
					_screen._scroll_t = seconds
					_screen._card_t = seconds
					_check_windows("%s, slot %d, spell %d at %.1fs" % [view, slot, spell, seconds])
			_screen._close_card()
		_check_marks("%s" % view)
	host.queue_free()
	await process_frame


func _check_windows(at: String) -> void:
	var safe := Rect2i(Vector2i.ZERO, Vector2i(_screen.size)).grow(-PixelDraw.SCREEN_MARGIN)
	var windows: Array = [_screen.plate_rect(), _screen.stats_rect(), _screen.spells_rect(), _screen.pool_rect()]
	if not _screen.card_spell().is_empty():
		windows.append(_screen.card_rect())
	for window: Rect2i in windows:
		_require(safe.encloses(window), "%s: window %s leaves the margin %s" % [at, window, safe])
	var cells: Array = range(_screen._monsters.size()).map(_screen.cell_rect).filter(_screen.list_rect().encloses)
	_require(cells.size() > 0 and cells.has(_screen.cell_rect(_screen.cursor())), "%s: the cursor is out of view" % at)
	cells.append(_screen.bar_rect())
	_require(_screen.bar_rect().encloses(_screen.handle_rect()), "%s: the scrollbar's handle leaves it" % at)
	cells.append(_screen.start_rect())
	for index in cells.size():
		_require(_screen.pool_rect().grow(-PixelDraw.FRAME_BORDER).encloses(cells[index]), "%s: cell %d leaves the pool" % [at, index])
		for other in index:
			_require(not (cells[index] as Rect2i).intersects(cells[other]), "%s: cells %d and %d overlap" % [at, other, index])
	var items: Array = _screen.items()
	var portrait_x: int = _screen.plate_rect().end.x - PixelDraw.FRAME_BORDER - SelectScript.PORTRAIT_W
	_require(items.size() > 20, "%s: only %d things are written" % [at, items.size()])
	for index in items.size():
		var rect: Rect2i = items[index]["rect"]
		var window: Rect2i = items[index]["window"]
		var label := str(items[index].get("text", items[index].get("cubes")))
		var inside := window.grow(-PixelDraw.FRAME_BORDER).grow_individual(-INSET, 0, -INSET, 0)
		_require(inside.encloses(rect), "%s: '%s' at %s leaves %s" % [at, label, rect, inside])
		_require(window != _screen.plate_rect() or rect.end.x < portrait_x, "%s: '%s' runs into the portrait" % [at, label])
		if items[index].has("font"):
			_require(items[index]["font"] in [PixelDraw.TERMINAL, _screen.name_font], "%s: '%s' is not in a game font" % [at, label])
			_check_fit(at, items[index])
		if items[index].has("cubes"):
			# On the middle of the capitals of the text beside it, to the pixel. A
			# spell with no Level may have its cube alone on the row.
			var beside := items.filter(func(item: Dictionary) -> bool:
				return item.has("line_top") and item["window"] == window \
					and absi(rect.get_center().y - int(item["line_top"]) - 5) <= 4)
			_require(beside.all(func(item: Dictionary) -> bool:
				return absi((rect.position.y * 2 + rect.size.y) - (int(item["line_top"]) + 5) * 2) <= 1),
				"%s: the cubes at %s are not centred on a text" % [at, rect])
		for other in index:
			# The spell's window lies over the pool; what it covers may sit under it.
			if bool(items[index]["card"]) != bool(items[other]["card"]):
				continue
			# Line cells may touch by their empty top and bottom rows.
			var mine := rect.grow_individual(0, -1, 0, -1)
			_require(not mine.intersects((items[other]["rect"] as Rect2i).grow_individual(0, -1, 0, -1)),
				"%s: '%s' overlaps '%s'" % [at, label, items[other].get("text", items[other].get("cubes"))])


## A text shown whole fits its rect; a cut one ends in "..." and fits its room;
## a scrolling one has moved a whole number of pixels, no further than its end.
func _check_fit(at: String, item: Dictionary) -> void:
	var rect: Rect2i = item["rect"]
	var shown := str(item["text"])
	var width: int = _screen.text_width(shown, item["font"], item["size"])
	var full: int = _screen.text_width(str(item["full"]), item["font"], item["size"])
	if bool(item["cut"]):
		_require(shown.ends_with(Marquee.ELLIPSIS) and width <= rect.size.x and full > rect.size.x,
			"%s: '%s' is cut wrongly to '%s'" % [at, item["full"], shown])
	elif int(item["scroll"]) >= 0:
		_require(shown == item["full"] and int(item["scroll"]) <= full - rect.size.x,
			"%s: '%s' scrolls %d, past its end" % [at, item["full"], item["scroll"]])
	else:
		_require(shown == item["full"] and width == rect.size.x, "%s: '%s' is shown as '%s'" % [at, item["full"], shown])


## Chosen monsters have the light blue outline over their cell, and nothing is
## written in any cell.
func _check_marks(at: String) -> void:
	_screen.open(_monsters(), _pool.team_size, [0, 3, 6])
	var marks: Array = _screen.chosen_marks()
	_require(marks.map(func(mark: Dictionary) -> int: return mark["slot"]) == [0, 3, 6],
		"%s: chosen monsters are marked %s" % [at, marks])
	for mark: Dictionary in marks:
		_require(mark["rect"] == _screen.cell_rect(mark["slot"]) and mark["tint"] == SelectScript.MARK_FILL,
			"%s: the mark on %d is %s" % [at, mark["slot"], mark])
	for item: Dictionary in _screen.items():
		if not item.has("text"):
			continue
		_require(not (item["rect"] as Rect2i).intersects(_screen.list_rect()),
			"%s: '%s' is written over the monsters" % [at, item["text"]])
	for sprite: Texture2D in _screen._sprites:
		_require(sprite.get_width() <= SelectScript.CELL_W and sprite.get_height() <= SelectScript.CELL_H - 6,
			"%s: a sprite of %s does not fit its cell" % [at, sprite.get_size()])


## Walker's last spell: cut at first, then a pixel every 1/SPEED s up to
## its end, held there, and cut again once the cycle is over.
func _check_scroll() -> void:
	_screen = SelectScript.new()
	var host := PixelDraw.build_host(_screen, VIEWS[0])
	root.add_child(host)
	await process_frame
	_screen.open(_monsters(), _pool.team_size, [])
	var spell := "Roses at Summers End"
	var item := _item_for(spell)
	_require(bool(item.get("cut", false)) and str(item.get("text", "")).ends_with("..."),
		"'%s' does not rest cut with '...': %s" % [spell, item])
	if failures.is_empty():
		var over: int = _screen.text_width(spell, item["font"], item["size"]) - (item["rect"] as Rect2i).size.x
		var cycle: float = Marquee.HOLD * 2.0 + over / Marquee.SPEED
		var expected := [[Marquee.HOLD - 0.05, -1], [Marquee.HOLD + 0.01, 0],
			[Marquee.HOLD + 0.56, 11], [Marquee.HOLD + over / Marquee.SPEED + 0.5, over],
			[cycle - 0.05, over], [cycle + 0.05, -1], [cycle + Marquee.HOLD + 0.56, 11]]
		for pair: Array in expected:
			_screen._scroll_t = pair[0]
			item = _item_for(spell)
			_require(int(item["scroll"]) == int(pair[1]) and bool(item["cut"]) == (int(pair[1]) == -1),
				"at %.2fs '%s' scrolls %d, cut %s, not %d" % [pair[0], spell, item["scroll"], item["cut"], pair[1]])
	host.queue_free()
	await process_frame


func _item_for(full: String) -> Dictionary:
	for item: Dictionary in _screen.items():
		if item.get("full", "") == full and not bool(item["card"]):
			return item
	return {}


func _check_input() -> void:
	var view: Vector2i = VIEWS[0]
	root.size = view
	_screen = SelectScript.new()
	var host := PixelDraw.build_host(_screen, view)
	var scene := InputHost.new()
	scene.screen = _screen
	scene.add_child(host)
	root.add_child(scene)
	_screen.confirmed.connect(func(slots: Array) -> void: _started.append(slots))
	await process_frame
	_screen.open(_monsters(), _pool.team_size, [])
	_require(_screen.cursor() == 0, "the cursor opens on %d" % _screen.cursor())
	_key(KEY_RIGHT)
	_require(_screen.cursor() == 1, "Right goes to %d" % _screen.cursor())
	_require(_shows("Lesser Bigua") and not _shows("Walker of the Woods"), "the left half does not follow at once")
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	_key(KEY_UP)
	_require(_screen.cursor() == 0, "the cursor leaves the top left corner for %d" % _screen.cursor())
	for step in 5:
		_key(KEY_DOWN)
	_require(_screen.is_on_start() and _screen.cursor() == 12, "five Downs do not reach Start")
	_key(KEY_ENTER)
	_require(_started.is_empty() and _screen.refusal() != "", "an empty team starts, or is refused silently")
	_key(KEY_UP)
	_require(not _screen.is_on_start() and _screen.cursor() == 12, "Up from Start goes to %d" % _screen.cursor())
	_key(KEY_ENTER)
	_require(_screen.chosen() == ([12] as Array[int]) and _screen.refusal() == "", "Enter chooses %s" % [_screen.chosen()])
	_require(_screen.slot_at((_screen.cell_rect(0) as Rect2i).get_center()) == -1, "a monster out of view can be pointed at")
	_check_scrolling()
	for slot in [0, 6, 3]:
		_mouse(slot, true)
	_require(_screen.chosen() == ([12, 0, 6, 3] as Array[int]), "clicks choose %s" % [_screen.chosen()])
	_mouse(5, false)
	_require(_screen.cursor() == 5 and _screen.chosen().size() == 4, "hovering does not only move the cursor")
	_mouse(5, true)
	_require(_screen.chosen() == ([12, 0, 6, 3] as Array[int]) and _shows(SelectScript.WORD_FULL),
		"a fifth pick is taken, or refused silently")
	_mouse(0, true)
	_require(_screen.chosen() == ([12, 6, 3] as Array[int]), "a click on a chosen monster leaves %s" % [_screen.chosen()])
	for step in 4:
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_screen.chosen() == ([6, 3] as Array[int]), "Enter on a chosen monster leaves %s" % [_screen.chosen()])
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_started == [[6, 3]], "Start by key emits %s" % [_started])
	_click((_screen.start_rect() as Rect2i).get_center(), true)
	_require(_started == [[6, 3], [6, 3]], "Start by click emits %s" % [_started])
	_check_card_input()
	_screen.close()
	_key(KEY_ENTER)
	_require(_started.size() == 2, "a closed screen still takes input")
	scene.queue_free()
	await process_frame


## From the bottom of the list: the wheel, a click on the scrollbar and a drag of its handle
## all scroll it, and it stops at both ends. Leaves it at the top.
func _check_scrolling() -> void:
	var over: Vector2i = (_screen.list_rect() as Rect2i).get_center()
	var last: int = _screen._last_top()
	_require(last == 2 and _screen._top == last, "the list ends on row %d, and stands on %d" % [last, _screen._top])
	for step in last + 2:
		_press(over, MOUSE_BUTTON_WHEEL_UP, true)
	_require(_screen._top == 0 and _screen.cursor() == _screen.slot_at(over), "the wheel leaves row %d and the cursor on %d"
		% [_screen._top, _screen.cursor()])
	_press(over, MOUSE_BUTTON_WHEEL_DOWN, true)
	_require(_screen._top == 1, "the wheel scrolls down to row %d" % _screen._top)
	var bar: Rect2i = _screen.bar_rect()
	var chosen: Array[int] = _screen.chosen()
	_press(Vector2i(bar.position.x + 1, bar.end.y - 1), MOUSE_BUTTON_LEFT, true)
	_require(_screen._top == last, "a click at the scrollbar's end scrolls to row %d" % _screen._top)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(bar.position * PixelDraw.scale_for(root.size))
	root.push_input(motion, true)
	_require(_screen._top == 0, "dragging the handle up scrolls to row %d" % _screen._top)
	_press(bar.position, MOUSE_BUTTON_LEFT, false)
	motion.position = Vector2(Vector2i(bar.position.x, bar.end.y - 1) * PixelDraw.scale_for(root.size))
	root.push_input(motion, true)
	_require(_screen._top == 0 and _screen.chosen() == chosen, "the handle is still held after it was let go")


func _press(at: Vector2i, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = Vector2(at * PixelDraw.scale_for(root.size)) + Vector2.ONE
	event.pressed = pressed
	root.push_input(event, true)


## Opens and closes the spell's window every way it may be, on Walker.
func _check_card_input() -> void:
	_mouse(0, false)
	var spells: Array = _screen._spell_list()
	var last: int = spells.size() - 1
	_spell_click(last, MOUSE_BUTTON_LEFT)
	_require(_screen.card_spell().get("name", "") == spells[last]["name"], "a click on a spell opens %s" % [_screen.card_spell()])
	var safe := Rect2i(Vector2i.ZERO, Vector2i(_screen.size)).grow(-PixelDraw.SCREEN_MARGIN)
	_require(safe.encloses(_screen.card_rect()), "the last spell's window %s leaves the margin" % _screen.card_rect())
	_spell_click(0, MOUSE_BUTTON_LEFT)
	_require(_screen.card_spell().get("name", "") == spells[0]["name"], "a click on another spell opens %s" % [_screen.card_spell()])
	_spell_click(0, MOUSE_BUTTON_LEFT)
	_require(_screen.card_spell().is_empty(), "a second click leaves the window open")
	var chosen: Array[int] = _screen.chosen()
	_spell_click(0, MOUSE_BUTTON_LEFT)
	# The top edge of a monster in the top row, clear of the window.
	var edge: Vector2i = (_screen.cell_rect(1) as Rect2i).position + Vector2i(SelectScript.CELL_W / 2, 2)
	_require(not _screen.card_rect().has_point(edge) and _screen.slot_at(edge) == 1, "the window covers the top row")
	_click(edge, true)
	_require(_screen.card_spell().is_empty() and _screen.chosen() == chosen and _screen.cursor() == 0,
		"a click on a monster with the window open does more than close it")
	_spell_click(0, MOUSE_BUTTON_LEFT)
	_click((_screen.card_rect() as Rect2i).get_center(), true)
	_require(not _screen.card_spell().is_empty(), "a click inside the window closes it")
	_key(KEY_ESCAPE)
	_require(_screen.card_spell().is_empty(), "Esc leaves the window open")
	_spell_click(0, MOUSE_BUTTON_LEFT)
	_spell_click(0, MOUSE_BUTTON_RIGHT)
	_require(_screen.card_spell().is_empty(), "a right click leaves the window open")
	_spell_click(0, MOUSE_BUTTON_LEFT)
	_key(KEY_RIGHT)
	_require(_screen.card_spell().is_empty() and _screen.cursor() == 1, "Right with the window open goes to %d" % _screen.cursor())


func _spell_click(index: int, button: MouseButton) -> void:
	var at := Vector2((_screen.spell_rect(index) as Rect2i).get_center() * PixelDraw.scale_for(root.size)) + Vector2.ONE
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)


func _shows(value: String) -> bool:
	return _screen.items().any(func(item: Dictionary) -> bool: return item.get("text", "") == value)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _mouse(slot: int, click: bool) -> void:
	_screen.show_slot(slot)
	_click((_screen.cell_rect(slot) as Rect2i).get_center(), click)


func _click(point: Vector2i, click: bool) -> void:
	var at := Vector2(point * PixelDraw.scale_for(root.size)) + Vector2.ONE
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	if not click:
		return
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)


func _require(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print(MARKER_OK)
		quit(0)
		return
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(1)


## Hands unhandled events to the screen, as the battle scene will.
class InputHost:
	extends Node

	var screen

	func _unhandled_input(event: InputEvent) -> void:
		if screen.handle_input(event, PixelDraw.scale_for(Vector2i(get_viewport().get_visible_rect().size))):
			get_viewport().set_input_as_handled()
