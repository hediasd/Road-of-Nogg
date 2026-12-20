## The formation battle's team selection: its pool file, the placement rule and
## the screen.
##
## 1. POOL. The shipped file loads; every monster, sheet, frame and extra spell
##    is real; what `info` reports matches the catalog; bad data is refused with
##    a reason.
## 2. PLACEMENT. Four strikers, four leaders, a mixed team, the default team and
##    one alone stand where the rule puts them, labelled in the order chosen.
## 3. TEXT. For each owned monster, at 1280x720 and 1920x1080, with a full team
##    and a refusal showing: the windows keep the screen margin, everything
##    written stays inside its window and nothing written overlaps.
## 4. INPUT. Real key and mouse events, pushed through the window, move the
##    cursor, choose, remove, refuse a fifth, refuse an empty start, and start.

extends SceneTree

const PoolScript = preload("res://battle/formation/FormationPool.gd")
const SelectScript = preload("res://battle/formation/FormationTeamSelect.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const HP_SCALE := preload("res://battle/arc_prototype/ArcBattleRules.gd").HP_SCALE

const MARKER_OK := "FORMATION_SELECT_OK"
const MARKER_FAIL := "FORMATION_SELECT_FAILURE"
const VIEWS := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const OWNED := ["Walker of the Woods", "Lesser Bigua", "Paper Cat", "Healer Mage", "Humility",
	"Kraken Summoner", "Polar Weather Wizard", "Snowzilla", "Megidos", "Lilypad Tender"]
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
		_check_refusals()
		_check_placement()
		await _check_text()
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
		_require(str(names) == str(catalog["SPELLS"]), "%s: spells are %s" % [OWNED[slot], names])
		_require(str(info["passives"]) == str(catalog.get("PASSIVES", [])), "%s: passives differ" % OWNED[slot])
		var image: Image = SelectScript._load_image(info["texture"])
		var region: Rect2i = info.get("frame", Rect2i(Vector2i.ZERO, image.get_size()))
		_require(Rect2i(Vector2i.ZERO, image.get_size()).encloses(region),
			"%s: frame %s leaves its %s sheet" % [OWNED[slot], region, image.get_size()])
		_require(image.get_region(region).get_used_rect().size != Vector2i.ZERO,
			"%s: frame %s is blank" % [OWNED[slot], region])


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
			["FRAME", [0, 0, 32]], ["EXTRA_SPELLS", ["Nothing"]]]:
		var bad := good.duplicate(true)
		bad["OWNED"][0][change[0]] = change[1]
		_require(PoolScript.validate(bad) != "", "%s %s is accepted" % change)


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
			for word in [SelectScript.WORD_FULL, SelectScript.WORD_EMPTY]:
				_screen._refuse(word)
				for step in 12:
					_screen._refuse_t = step * 0.015
					_check_windows("%s, slot %d, refusing" % [view, slot])
	host.queue_free()
	await process_frame


func _check_windows(at: String) -> void:
	var safe := Rect2i(Vector2i.ZERO, Vector2i(_screen.size)).grow(-PixelDraw.SCREEN_MARGIN)
	for window: Rect2i in [_screen.plate_rect(), _screen.stats_rect(), _screen.spells_rect(), _screen.pool_rect()]:
		_require(safe.encloses(window), "%s: window %s leaves the margin %s" % [at, window, safe])
	var cells: Array = range(_pool.size()).map(_screen.cell_rect)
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
			_require(items[index]["font"] in [PixelDraw.TERMINAL, PixelDraw.HERALD], "%s: '%s' is not in a game font" % [at, label])
		for other in index:
			# Line cells may touch by their empty top and bottom rows.
			var mine := rect.grow_individual(0, -1, 0, -1)
			_require(not mine.intersects((items[other]["rect"] as Rect2i).grow_individual(0, -1, 0, -1)),
				"%s: '%s' overlaps '%s'" % [at, label, items[other].get("text", items[other].get("cubes"))])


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
	for step in 3:
		_key(KEY_DOWN)
	_require(_screen.is_on_start() and _screen.cursor() == 8, "three Downs do not reach Start")
	_key(KEY_ENTER)
	_require(_started.is_empty() and _screen.refusal() != "", "an empty team starts, or is refused silently")
	_key(KEY_UP)
	_require(not _screen.is_on_start() and _screen.cursor() == 8, "Up from Start goes to %d" % _screen.cursor())
	_key(KEY_ENTER)
	_require(_screen.chosen() == ([8] as Array[int]) and _screen.refusal() == "", "Enter chooses %s" % [_screen.chosen()])
	for slot in [0, 6, 3]:
		_mouse(slot, true)
	_require(_screen.chosen() == ([8, 0, 6, 3] as Array[int]), "clicks choose %s" % [_screen.chosen()])
	_mouse(5, false)
	_require(_screen.cursor() == 5 and _screen.chosen().size() == 4, "hovering does not only move the cursor")
	_mouse(5, true)
	_require(_screen.chosen() == ([8, 0, 6, 3] as Array[int]) and _shows(SelectScript.WORD_FULL),
		"a fifth pick is taken, or refused silently")
	_mouse(0, true)
	_require(_screen.chosen() == ([8, 6, 3] as Array[int]), "a click on a chosen monster leaves %s" % [_screen.chosen()])
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_screen.chosen() == ([6, 3] as Array[int]), "Enter on a chosen monster leaves %s" % [_screen.chosen()])
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_started == [[6, 3]], "Start by key emits %s" % [_started])
	_click((_screen.start_rect() as Rect2i).get_center(), true)
	_require(_started == [[6, 3], [6, 3]], "Start by click emits %s" % [_started])
	_screen.close()
	_key(KEY_ENTER)
	_require(_started.size() == 2, "a closed screen still takes input")
	scene.queue_free()
	await process_frame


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
