## The formation battle's scene, played with real key and mouse events.
##
## 1. SELECTION. It opens on the team selection over an empty stage. Teams of two
##    and of four stand where the placement rule puts them.
## 2. TURN. Menu, step, step back, aiming a strike, cancelling, striking: each by
##    key and by mouse. A strike shows one number per blow. Once the camera has
##    glided, the acting unit is in view above the menu, and every tile it can step
##    to, and every foe it can strike, is in view under the prompt.
## 3. AREA. A shape is aimed by key and by mouse, lands on the tiles shown, and one
##    that is not aimed waits for a confirmation. Every tile it can be aimed at is in
##    view under the prompt, with the camera's perspective and without.
## 4. AUTO. Switched on while aiming, through Options and off again; nobody ever
##    acts twice in a round.
## 5. SUMMONS. With an injected spell table a turret and a monster appear, get a
##    bar and a board, act from the next round and leave with their summoner.
## 6. WHOLE BATTLE. On Auto it ends, and leads back to the selection. Leaving in
##    the middle of a turn is safe.
## 7. WINDOWS. At 1280x720 and 1920x1080 every window keeps the screen margin, for
##    every monster's kit, and Options' text stays inside and apart. A creature's tag
##    shows its whole name, in two lines at most, and its HP on its bar. Its line ends on
##    the creature and bends at 45 degrees only. While the camera turns around the board
##    the tag keeps its place at the creature, and two tags never lie on each other for long.
## 8. STILL BOARD. A roster put up with `stand` stands still, the same every time, and no
##    key gives it a turn. `play` shows a list written by hand with an event of every kind,
##    each signalled once and in time, without the rules changing. `act` plays a real
##    action there, and leaving in the middle of one is safe.
## 9. MOMENTS. F9 in the middle of an action saves the battle as a case that the Lab finds.
##    Its station puts up what the battle showed before that action, summons and fallen
##    included, and plays it with the same events to the same end. It stops before any
##    command, goes on by hand, and says so when a moment no longer fits.
##
## With `-- --keep` it checks nothing and records the kept case KEPT anew. Do that when the
## Lab's check says that this case no longer opens:
##
##   ./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_formation_battle.gd --rendering-method gl_compatibility --audio-driver Dummy -- --keep

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Playback = preload("res://battle/formation/FormationPlayback.gd")
const Curves = preload("res://battle/formation/FormationCurves.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Grid = preload("res://battle/formation/FormationGrid.gd")
const AI = preload("res://battle/formation/FormationAI.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Tags = preload("res://battle/formation/FormationTags.gd")
const LabCase = preload("res://tools/lab/LabCase.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")
const SCENE := "res://scenes/FormationBattle.tscn"
const KEPT := "res://tools/lab/cases/moment_summon_and_fall.json"

const MARKER_OK := "FORMATION_BATTLE_OK"
const MARKER_FAIL := "FORMATION_BATTLE_FAILURE"
const VIEWS := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const SPEED := 8.0
## Frames to wait for something that should happen, at any speed.
const PATIENCE := 60000

const WALKER := 0
const CAT := 2
const HEALER := 3
const KRAKEN := 5
const WIZARD := 6
const SNOWZILLA := 7

## Catalog spells turned into summons for this probe only. The turret has no sheet
## in the table, so it borrows the pool's.
const TURRET_SPELL := "Corrupting Splatter"
const MONSTER_SPELL := "Ice Statue"
const TABLE := {
	TURRET_SPELL: {"SUMMON": {"MONSTER": "Humility", "BEHAVIOUR": "turret"}},
	MONSTER_SPELL: {"SUMMON": {"MONSTER": "Megidos", "BEHAVIOUR": "monster",
		"TEXTURE": "res://assets/textures/Hillslingon.png", "FRAME": [64, 80, 32, 32]}},
}

var failures: Array[String] = []
var _scene
## Every action of the battle now on: {"round", "actor", "action", "aim", "events"}.
var _log: Array[Dictionary] = []
var _numbers := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	# The times below are the usual ones, whatever curves are saved.
	Curves.clear()
	root.size = VIEWS[0]
	Engine.time_scale = SPEED
	_scene = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_scene)
	_scene.acted.connect(func(actor: int, action: String, aim: Variant, events: Array) -> void:
		for past in _log:
			_require(past["round"] != _scene.rules.round_number or past["actor"] != actor,
				"unit %d acted twice in round %d" % [actor, _scene.rules.round_number])
		_require(not events.is_empty(), "the rules refused %s at %s" % [action, aim])
		_log.append({"round": _scene.rules.round_number, "actor": actor, "action": action, "aim": aim,
			"events": events}))
	_scene._number_layer.child_entered_tree.connect(func(_node: Node) -> void: _numbers += 1)
	await _frames(3)
	if OS.get_cmdline_user_args().has("--keep"):
		await _keep()
		quit(0 if failures.is_empty() else 1)
		return
	await _check_selection()
	await _check_turn()
	await _check_area()
	await _check_auto()
	await _check_summons()
	await _check_whole_battle()
	await _check_windows()
	await _check_tags()
	await _check_still()
	await _check_moment()
	_finish()


func _check_tags() -> void:
	var tag = Tags.TagScript.new()
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	_require(catalog.size() > 30, "no monsters to name")
	for entry: Dictionary in catalog:
		var monster := str(entry["NAME"])
		var lines: Array[String] = tag.name_lines(monster)
		_require(lines.size() <= 2 and " ".join(lines) == monster, "the name %s is shown as %s" % [monster, lines])
		_require(lines.all(func(line: String) -> bool: return tag.width(line) <= tag.NAME_ROOM or not " " in line),
			"the name %s is too wide" % monster)
	_require(tag.width("9999/9999") + 2 <= tag.BAR.x, "9999/9999 does not fit on the bar")
	tag.set_label("Snowzilla")
	var far: Vector2i = tag.text_size()
	_require(Rect2i(Vector2i.ZERO, Vector2i(tag._edge_ink.size)) == Rect2i(Vector2i.ZERO, far),
		"the edge of the text is cut at %s, not %s" % [tag._edge_ink.size, far])
	for side in [-1, 1]:
		for off in [Vector2i(12, 0), Vector2i(40, 20), Vector2i(40, -36), Vector2i(20, 60), Vector2i(90, -8)]:
			tag.side = side
			tag.reach = Vector2i(-off.x if side > 0 else far.x - 1 + off.x, tag.line_y() + off.y)
			var route: Array[Vector2i] = tag.line_route()
			_require(route[2] == tag.reach and route[1].y == tag.line_y() and route[0] == Vector2i(
				far.x - 1 if side > 0 else 0, tag.line_y()), "the line to %s runs %s" % [tag.reach, route])
			_require((route[0].x - route[1].x) * side > 0 and not Rect2i(Vector2i.ZERO, far).has_point(route[1]),
				"the line to %s bends under its name: %s" % [tag.reach, route])
	tag.free()

	# Once around the board with four aimed at, in 24 seconds.
	var roster: Array = _scene.pool.roster([0, 3, 6, 2])
	for entry: Dictionary in roster:
		entry["extra_spells"] = ["Falling Ceiling"]
	_scene.start_battle(roster + Battle.ENEMIES)
	await _until(Battle.PHASE_COMMAND)
	_scene.rules.stand_ready(_scene.rules.current_id)
	_scene._choose_action("Falling Ceiling")
	await _settle()
	_check_aimed_tags()
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	var tags = _scene._boards
	var ids: Array = _scene.aimed_units()
	_require(ids.size() == 4, "Falling Ceiling is aimed at %s" % [ids])
	var last := {}
	var meeting := 0
	var longest := 0
	var slowest := 0
	for step in 720:
		_scene._stage.hold(Vector2(step * 0.5, 0.0), 0.0)
		_scene._place_boards_and_bars()
		var began := Time.get_ticks_usec()
		tags._process(1.0 / 30.0)
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		var meets := false
		for id: int in ids:
			var tag_box: Rect2 = tags.tag_screen_box(id)
			if not tags.is_shown(id):
				last.erase(id)
				continue
			_require(Rect2(Vector2.ZERO, tags.get_viewport_rect().size).encloses(tag_box),
				"at %d degrees the tag of unit %d is off the screen" % [step / 2, id])
			# A glide goes at most about a third of the way in a frame; a jump shows as more.
			_require(not last.has(id) or tag_box.position.distance_to(last[id]) < 60.0,
				"at %d degrees the tag of unit %d jumped while in sight" % [step / 2, id])
			last[id] = tag_box.position
			for other: int in ids:
				meets = meets or (other > id and tags.is_shown(other) and tag_box.intersects(tags.tag_screen_box(other)))
		meeting = meeting + 1 if meets else 0
		longest = maxi(longest, meeting)
	_require(longest <= 15, "two tags lay on each other for %.1f s" % (longest / 30.0))
	print("FORMATION_BATTLE the tags' slowest frame: %.1f ms" % (slowest / 1000.0))
	_scene.process_mode = Node.PROCESS_MODE_INHERIT
	_scene.open_selection()
	await _frames(3)


## With the camera settled: everyone aimed at has its tag up, and nobody else; and the tags
## keep off each other, the windows, the creatures aimed at and the screen's edge.
func _check_aimed_tags() -> void:
	var tags = _scene._boards
	var ids: Array = _scene.aimed_units()
	var bodies: Dictionary = tags._bodies()
	var view := Rect2(Vector2.ZERO, tags.get_viewport_rect().size)
	for id: int in _scene.playback.units:
		_require(tags.is_shown(id) == (id in ids), "aiming at %s, the tag of unit %d is %s" % [
			ids, id, "up" if tags.is_shown(id) else "not up"])
		if not id in ids:
			continue
		var box: Rect2 = tags.tag_screen_box(id)
		_require(view.encloses(box), "the tag of unit %d is off the screen: %s" % [id, box])
		_require(not _scene._board_keep_out().any(func(window: Rect2) -> bool: return window.intersects(box)),
			"the tag of unit %d lies on a window" % id)
		for other: int in ids:
			_require(other == id or not box.intersects(tags.tag_screen_box(other)),
				"the tags of units %d and %d lie on each other" % [id, other])


# --- 1 ---


func _check_selection() -> void:
	_require(_scene._phase == Battle.PHASE_SELECT and _scene._select.visible and _scene.playback.units.is_empty(),
		"it does not open on the selection over an empty stage")
	await _start([WALKER, CAT])
	_check_tiles({0: Vector2i(2, 2), 1: Vector2i(0, 2), 2: Vector2i(0, 2), 3: Vector2i(0, 1),
		4: Vector2i(0, 3), 5: Vector2i(2, 2)})
	_key(KEY_R)
	_require(_scene._phase == Battle.PHASE_SELECT and _scene.playback.units.is_empty(), "R does not lead back")
	_require(_scene._select.chosen() == ([WALKER, CAT] as Array[int]), "the last team is not remembered")
	await _start([WALKER, HEALER, WIZARD, CAT])
	_check_tiles({0: Vector2i(2, 2), 1: Vector2i(2, 1), 2: Vector2i(2, 3), 3: Vector2i(0, 2)})


func _check_tiles(expected: Dictionary) -> void:
	for id: int in expected:
		var entry: Dictionary = _scene.rules.fighter(id)
		_require(entry["tile"] == expected[id], "%s stands on %s" % [entry["label"], entry["tile"]])
		var ground: Dictionary = {"team": entry["team"], "tile": entry["tile"]}
		var stands: Vector3 = _scene._stage.tile_position(int(entry["team"]), entry["tile"])
		_require((_scene.playback.root(id) as Node3D).position.distance_to(stands) <= 0.01,
			"%s's sprite is not on %s" % [entry["label"], ground])


# --- 2 ---


func _check_turn() -> void:
	await _my_turn(3)
	_toughen()
	_require(_scene._menu.visible and _scene._menu.labels == (["Action", "Item", "Move", "Options", "Run"] as Array[String]),
		"the menu is %s" % [_scene._menu.labels])
	_require(_scene._menu.disabled == ([1, 4] as Array[int]), "dim entries: %s" % [_scene._menu.disabled])
	await _settle()
	_check_in_view(0, [_tile(3)], "the acting unit")

	# A step by key, and back.
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_MOVE and not _scene._menu.visible, "Move does not open")
	_key(KEY_ESCAPE)
	_require(_scene._phase == Battle.PHASE_COMMAND and _scene._menu.visible, "Esc does not leave Move")
	_key(KEY_ENTER)
	_key(KEY_UP)
	_require(_scene._move_tile == Vector2i(0, 1), "up chose %s" % _scene._move_tile)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _until(Battle.PHASE_COMMAND)
	_require(_tile(3) == Vector2i(0, 1) and _scene._menu.disabled.has(2) and _scene._menu.index() == 0,
		"after a step: %s, dim %s" % [_tile(3), _scene._menu.disabled])
	_require((_scene.playback.root(3) as Node3D).position.distance_to(_scene.playback.home(3)) < 0.05, "the sprite did not walk")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_COMMAND, "a dim Move opens")
	_key(KEY_ESCAPE)
	await _until(Battle.PHASE_COMMAND)
	_require(_tile(3) == Vector2i(0, 2) and not _scene._menu.disabled.has(2), "Esc does not take the step back")
	_key(KEY_ESCAPE)
	await _frames(2)
	_require(_scene._phase == Battle.PHASE_COMMAND and _tile(3) == Vector2i(0, 2), "Esc with no step does something")

	# The same with the mouse.
	_click_hud(_scene._menu.cell_rect(Battle.MENU_MOVE).get_center())
	_require(_scene._phase == Battle.PHASE_MOVE, "a click on Move does not open it")
	await _settle()
	_check_in_view(0, _scene._aims, "the tiles to step to")
	_click(_tile_point(0, Vector2i(2, 4)))
	_require(_scene._phase == Battle.PHASE_MOVE, "a click out of reach steps")
	_click(_tile_point(0, Vector2i(1, 2)))
	await _until(Battle.PHASE_COMMAND)
	_require(_tile(3) == Vector2i(1, 2), "a click steps to %s" % _tile(3))
	_click(Vector2(640, 20), MOUSE_BUTTON_RIGHT)
	await _until(Battle.PHASE_COMMAND)
	_require(_tile(3) == Vector2i(0, 2), "the right button does not take the step back")

	# A strike: aim, cancel, aim, strike.
	_scene._menu.select(0)
	_key(KEY_ENTER)
	_require(_scene._spell_window.visible and not _scene._menu.visible, "Action does not open")
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_TARGET and not _scene._spell_window.visible,
		"Punch does not ask for a target, or its window stays over the board")
	var reach: Array = _scene.rules.legal_aims(3, "Punch")
	await _settle()
	_check_in_view(1, reach.map(func(id: int) -> Vector2i: return _tile(id)), "the foes to strike")
	_require(_scene._aims == reach and reach.has(_scene._aim), "targets are %s, not %s" % [_scene._aims, reach])
	var first: int = _scene._aim
	_key(KEY_DOWN)
	_require(_scene._aim != first and reach.has(_scene._aim), "down does not change the target")
	_key(KEY_UP)
	_require(_scene._aim == first, "up does not return to it")
	_key(KEY_ESCAPE)
	_require(_scene._phase == Battle.PHASE_COMMAND and _scene._spell_window.visible and _log.filter(
		func(entry: Dictionary) -> bool: return entry["actor"] == 3).is_empty(), "Esc does not go back to the window")
	_key(KEY_ENTER)
	_numbers = 0
	var target: int = reach[-1]
	_click(_scene._boards.unit_screen_box(target).get_center())
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_BUSY and _last()["actor"] == 3 and _last()["aim"] == target,
		"a click on a foe does not strike it")
	var blows := (_last()["events"] as Array).filter(
		func(event: Dictionary) -> bool: return event["kind"] in [Rules.EVENT_HIT, Rules.EVENT_MISS]).size()
	var next := _log.size()
	while _log.size() == next:
		await process_frame
	_require(blows == 3 and _numbers >= blows, "%d blows from the front row, %d numbers" % [blows, _numbers])


# --- 3 ---


func _check_area() -> void:
	await _my_turn(1)
	_open_spell("Holy Cross")
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_AIM and not _scene._spell_window.visible, "Holy Cross is not aimed")
	_require(_scene.aimed_units().size() >= 3, "it starts on %s, catching %s" % [_scene._aim, _scene.aimed_units()])
	_require(_marked(1) == Grid.tiles("cross", _scene._aim), "the marks are %s" % [_marked(1)])
	# By key: every press shows other tiles, and the corners are reachable.
	for code: Key in [KEY_LEFT, KEY_LEFT, KEY_UP, KEY_UP, KEY_UP, KEY_UP]:
		_key(code)
	_require(_scene._aim == Vector2i(0, 0), "left and up lead to %s" % _scene._aim)
	for code: Key in [KEY_RIGHT, KEY_DOWN]:
		_key(code)
	_require(_scene._aim == Vector2i(1, 1), "right and down lead to %s" % _scene._aim)
	# By mouse: the tile under the pointer, or the fighter whose sprite is in front of it.
	await _settle()
	_check_in_view(1, Grid.all_tiles(), "the tiles to aim at")
	await _check_flat_camera()
	for tile in Grid.all_tiles():
		var point := _tile_point(1, tile)
		_point(point)
		await _frames(2)
		var covering: int = _scene._boards.unit_at(point, 1)
		var wanted: Vector2i = tile if covering == -1 else _tile(covering)
		_require(_scene._aim == wanted, "pointing at %s aims at %s, not %s" % [tile, _scene._aim, wanted])
	_point(_tile_point(0, Vector2i(1, 1)))
	var kept: Vector2i = _scene._aim
	_click(_tile_point(0, Vector2i(1, 1)))
	_require(_scene._phase == Battle.PHASE_AIM and _scene._aim == kept, "a click on the wrong side casts")
	_click(_tile_point(1, Vector2i(2, 4)))
	_require(_last()["actor"] == 1 and _last()["action"] == "Holy Cross" and _last()["aim"] == Vector2i(2, 4),
		"a click casts %s at %s" % [_last()["action"], _last()["aim"]])

	# A heal goes through the allies; a shape around the caster shows its tiles and waits.
	await _my_turn(1)
	_open_spell("Mending")
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_TARGET and _scene._aims == [1, 3, 0, 2], "allies go %s" % [_scene._aims])
	_key(KEY_ENTER)
	await _my_turn(0)
	_open_spell("Gather")
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_AIM and _scene._aim == null and _marked(0) == Grid.tiles("square3", _tile(0)),
		"Gather does not show its tiles")
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	_require(_last()["actor"] == 0 and _last()["action"] == "Gather", "Gather is not cast")
	# One that lands on the caster alone is cast at once.
	await _my_turn(0)
	_open_spell("Stroll")
	_key(KEY_ENTER)
	_require(_last()["action"] == "Stroll", "Stroll is not cast at once")


# --- 4 ---


func _check_auto() -> void:
	# A while aiming: that fighter's turn goes to the AI, once.
	var id := await _my_turn()
	_scene._menu.select(0)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_TARGET, "no aim to interrupt")
	var acts := _log.size()
	_key(KEY_A)
	for press in 3:
		_key(KEY_ENTER)
	_require(_scene.auto_team_a and _scene._phase == Battle.PHASE_BUSY and _scene._auto_tag.visible
		and _log.size() == acts, "A while aiming does not hand the turn over")
	while _log.size() == acts:
		await process_frame
	_require(_last()["actor"] == id, "the handed turn was played by %d" % _last()["actor"])
	# Esc while it plays: this turn ends as it is, the next is the player's.
	_key(KEY_ESCAPE)
	_require(not _scene.auto_team_a and not _scene._auto_tag.visible, "Esc does not take control back")
	var next := await _my_turn()
	_require(next != id, "control came back to the same fighter")
	_require(_last()["actor"] != next, "the AI played the next fighter after Esc")

	# A after a step, and off again while the AI thinks: still one action.
	_scene._menu.select(Battle.MENU_MOVE)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _until(Battle.PHASE_COMMAND)
	acts = _log.size()
	_key(KEY_A)
	_key(KEY_A)
	while _log.size() == acts:
		await process_frame
	_require(_last()["actor"] == next and not _scene.auto_team_a, "Auto on and off did not play the turn once")

	# Options by key: Auto and back again changes nothing; the orders apply.
	id = await _my_turn()
	_scene._menu.select(Battle.MENU_OPTIONS)
	_key(KEY_ENTER)
	_require(_scene._options.visible and not _scene._menu.visible, "Options does not open")
	_key(KEY_RIGHT)
	_key(KEY_LEFT)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	await _frames(3)
	_require(_scene._phase == Battle.PHASE_COMMAND and _scene._menu.visible and not _scene.auto_team_a
		and _scene.order == AI.ORDER_WEAKEST, "Options left with %s, auto %s" % [_scene.order, _scene.auto_team_a])
	# By mouse, and Auto goes on when it closes.
	_click_hud(_scene._menu.cell_rect(Battle.MENU_OPTIONS).get_center())
	_click_hud(_scene._options.value_rect(Battle.ROW_ORDERS, 2).get_center())
	_click_hud(_scene._options.value_rect(Battle.ROW_ALLIES, 1).get_center())
	_require(_scene.order == AI.ORDER_STRONGEST and not _scene.auto_team_a, "clicks in Options are not taken")
	_click(Vector2(640, 20), MOUSE_BUTTON_RIGHT)
	_require(_scene.auto_team_a and _scene._phase == Battle.PHASE_BUSY, "Auto does not start when Options closes")
	_scene.order = AI.ORDER_ANY


# --- 5 ---


func _check_summons() -> void:
	_key(KEY_R)
	_scene.spell_table = TABLE
	await _start([SNOWZILLA, KRAKEN])
	await _my_turn(1)
	_toughen()
	_open_spell(TURRET_SPELL)
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_AIM and _scene._aims.size() == 13, "%d tiles to summon on" % _scene._aims.size())
	_require(_scene._aim == Vector2i(1, 2), "it starts on %s" % _scene._aim)
	# Up the free lane, and on past the tile Snowzilla holds.
	_key(KEY_UP)
	_require(_scene._aim == Vector2i(1, 1), "up leads to %s" % _scene._aim)
	var turret: int = _scene.rules.fighters.size()
	_key(KEY_ENTER)
	_require(_last()["action"] == TURRET_SPELL, "the turret is not summoned")
	await _my_turn(0)
	_check_summon(turret, Vector2i(1, 1))
	_open_spell(MONSTER_SPELL)
	_key(KEY_ENTER)
	var monster: int = _scene.rules.fighters.size()
	_click(_tile_point(0, Vector2i(0, 4)))
	_require(_last()["action"] == MONSTER_SPELL, "a click does not summon")
	var round_now: int = _scene.rules.round_number
	while _scene.rules.round_number < round_now + 2 and _scene._phase != Battle.PHASE_OVER:
		var before := _log.size()
		await _my_turn()
		_check_summon(turret, Vector2i(1, 1))
		_key(KEY_A)
		while _log.size() == before:
			await process_frame
		_key(KEY_A)
	var of_monster := _log.filter(func(entry: Dictionary) -> bool: return entry["actor"] == monster)
	var of_turret := _log.filter(func(entry: Dictionary) -> bool: return entry["actor"] == turret)
	_require(not of_monster.is_empty() and of_monster[0]["round"] == round_now + 1,
		"the monster does not act from the next round on")
	_require(not of_turret.is_empty() and of_turret.all(func(entry: Dictionary) -> bool:
		return entry["action"] in [Rules.ACTION_PUNCH, Rules.ACTION_WAIT]), "the turret did not act, or did too much")
	_require(_tile(turret) == Vector2i(1, 1), "the turret moved")

	# Its summoner falls: it goes with it, off the board and out of the bars.
	await _my_turn()
	for id: int in _scene.rules.living(Rules.TEAM_A):
		_scene.rules.fighter(id)["hp"] = 1
	_scene._boards.sync(_scene.rules.fighters)
	_key(KEY_A)
	var left := false
	while not left and _scene._phase != Battle.PHASE_OVER:
		await process_frame
		left = not _log.is_empty() and (_last()["events"] as Array).any(
			func(event: Dictionary) -> bool: return event["kind"] == Rules.EVENT_LEAVE)
	_require(left, "no summon left with its summoner")
	await _until(Battle.PHASE_OVER)
	await _settle()
	for id: int in _scene.playback.units:
		if not _scene.rules.is_alive(id):
			_require(not (_scene.playback.root(id) as Node3D).visible and not _scene._boards.is_shown(id)
				and _scene._boards.is_down(id), "unit %d fell or left and is still seen" % id)
	_require(_scene._prompt.line.begins_with("The enemy wins"), "the end says '%s'" % _scene._prompt.line)
	_key(KEY_ENTER)
	_require(_scene._phase == Battle.PHASE_SELECT, "accept does not lead back to the selection")
	_scene.spell_table = {}


func _check_summon(id: int, tile: Vector2i) -> void:
	_require(_scene.playback.units.has(id) and _scene._boards.has_tag(id) and not _scene._boards.is_down(id)
		and _tile(id) == tile, "summon %d is not on the board" % id)
	if not _scene.playback.units.has(id):
		return
	_require((_scene.playback.root(id) as Node3D).position.distance_to(_scene._stage.tile_position(0, tile)) < 0.05,
		"summon %d stands elsewhere" % id)
	_require((_scene._feet_bars._units as Array).any(
		func(unit: Dictionary) -> bool: return unit["id"] == id and int(unit["hp"]) > 0), "summon %d has no bar" % id)
	_scene._boards.set_pointer(_scene._boards.unit_screen_box(id).get_center())
	_require(_scene._boards._hovered == id, "the mouse does not find summon %d" % id)
	_scene._boards.set_pointer(Vector2(-1.0, -1.0))


# --- 6 ---


func _check_whole_battle() -> void:
	# Leaving while something plays, then playing on.
	await _start([WALKER, HEALER, WIZARD, CAT])
	# Wait for something to be playing. The first step may already be over when the
	# first frames are slow, and a fighter of the player's may be waiting: Auto
	# hands it to the AI, which then plays.
	var waited := 0
	while _scene._phase != Battle.PHASE_BUSY and waited < PATIENCE:
		if _scene._phase == Battle.PHASE_COMMAND and not _scene.auto_team_a:
			_key(KEY_A)
		waited += 1
		await process_frame
	_require(_scene._phase == Battle.PHASE_BUSY, "nothing is playing at the start")
	_key(KEY_R)
	await create_timer(3.0).timeout
	_require(_scene._phase == Battle.PHASE_SELECT and _scene.playback.units.is_empty() and _scene._prompt.line == "",
		"a battle left in the middle of a turn goes on")
	await _start([WALKER, HEALER, WIZARD, CAT])
	await _my_turn()
	_key(KEY_A)
	var turns := 0
	while _scene._phase != Battle.PHASE_OVER and turns < PATIENCE * 4:
		turns += 1
		await process_frame
	_require(_scene._phase == Battle.PHASE_OVER and _scene.rules.winner() != -1, "the battle does not end")
	_require(not _scene._auto_tag.visible, "the Auto tag outlives the battle")
	print("FORMATION_BATTLE whole battle: %d rounds, %d actions, winner %d" % [_scene.rules.round_number,
		_log.size(), _scene.rules.winner()])
	_click(Vector2(640, 300))
	_require(_scene._phase == Battle.PHASE_SELECT, "a click after the end does not lead back")


# --- 7 ---


func _check_windows() -> void:
	await _start([WALKER, HEALER, WIZARD, CAT])
	await _my_turn()
	var longest := {}
	for view: Vector2i in VIEWS:
		root.size = view
		await _frames(3)
		var canvas := Rect2i(Vector2i.ZERO, Vector2i(_scene._menu.size)).grow(-PixelDraw.SCREEN_MARGIN)
		var tabs := PixelDraw.FRAME_BORDER + 13
		_scene._show_menu()
		_inside(canvas, _scene._menu.window_rect(), "the menu", view)
		_scene._open_options()
		_inside(canvas, _scene._options.window_rect().merge(_scene._options.tab_rect()), "Options", view)
		for row in 2:
			var previous := -1
			for i in (Battle.OPTION_ROWS[row]["values"] as Array).size():
				var box: Rect2i = _scene._options.value_rect(row, i)
				_require(box.position.x > previous and _scene._options.cell_rect(row).encloses(box),
					"value %d of row %d does not fit at %s" % [i, row, view])
				previous = box.end.x
		_inside(canvas, _scene._auto_tag.window_rect(), "the Auto tag", view)
		# Every owned monster's kit, in its window and in the prompt.
		for slot in _scene.pool.size():
			var rules := Rules.new()
			rules.setup(_scene.pool.roster([slot]) + Battle.ENEMIES, 1)
			var sets: Array = [rules.basic_set(0)]
			sets.append_array(rules.spell_sets(0))
			_scene._spell_window.open_sets(sets, 0, 0)
			_inside(canvas, _scene._spell_window.covered_rect().grow_side(SIDE_TOP, tabs), "slot %d's actions" % slot, view)
			for index in sets.size():
				_inside(canvas, _scene._spell_window._set_tab_rect(index), "slot %d's tab %d" % [slot, index], view)
				for spell: Dictionary in sets[index]["spells"]:
					var line: String = _scene.action_line(spell["name"], {"team": 1, "targets": []}, "AS1: ")
					_require(_scene._prompt.fits(line), "the prompt is too long at %s: %s" % [view, line])
					_check_name(spell, longest)
		_scene._spell_window.close()
		await _check_long_prompt(view)
	print("FORMATION_BATTLE names of the spell list that scroll: %s" % [longest.keys()])
	root.size = VIEWS[0]


## What the panes at the right say is checked by probe_formation_spell_details.gd.
func _check_name(spell: Dictionary, found: Dictionary) -> void:
	var window = _scene._spell_window
	_require(window.name_room() >= 56, "%s: its name has only %d px" % [spell["name"], window.name_room()])
	if window.name_width(str(spell["name"])) > window.name_room():
		found[spell["name"]] = true


## A line longer than the screen is cut and scrolls in the widest plate.
func _check_long_prompt(view: Vector2i) -> void:
	var prompt = _scene._prompt
	var before: String = prompt.line
	prompt.set_line("A1: " + "Roses at Summers End ".repeat(8))
	_require(not prompt.fits(prompt.line), "the long line fits at %s" % view)
	prompt.queue_redraw()
	await _frames(2)
	_require(prompt._marquee.scrolling, "a prompt too long for %s does not scroll" % view)
	prompt.set_line(before)
	await _frames(2)
	_require(not prompt._marquee.scrolling, "a short prompt scrolls at %s" % view)


func _inside(canvas: Rect2i, box: Rect2i, what: String, view: Vector2i) -> void:
	_require(canvas.encloses(box), "%s is at %s, outside %s at %s" % [what, box, canvas, view])


# --- 8 ---


func _check_still() -> void:
	var roster: Array = _scene.pool.roster([WALKER, WIZARD]) + Battle.ENEMIES
	roster[1]["extra_spells"] = ["Falling Ceiling"]
	var looks: Array[String] = []
	for time in 2:
		_require(_scene.stand(roster, 1), "a roster cannot be stood up")
		looks.append(_look_of_board())
		for code: Key in [KEY_A, KEY_R, KEY_ENTER, KEY_ESCAPE, KEY_DOWN]:
			_key(code)
		await create_timer(2.0).timeout
		_require(_look_of_board() == looks[time], "a still board moves")
	_require(looks[0] == looks[1], "a roster stood up twice looks different")
	_require(_scene._phase == Battle.PHASE_STILL and _scene.rules.current_id == -1 and not _scene.auto_team_a
		and not _scene._menu.visible, "a still board has a turn")
	var playback = _scene.playback
	for id: int in playback.units:
		_require(playback.root(id).position == playback.home(id),
			"unit %d does not stand where it should" % id)

	# An event of every kind, most of which no rule would allow here.
	var before := var_to_str(_scene.rules.fighters)
	var twin: Dictionary = _scene.rules.fighter(0).duplicate()
	twin.merge({"id": 40, "tile": Vector2i(0, 0), "label": "AS1"}, true)
	var events := [_event(Rules.EVENT_HIT, 2, {"amount": 12}), _event(Rules.EVENT_HIT, 3, {"amount": 34, "crit": true}),
		_event(Rules.EVENT_MISS, 4), _event(Rules.EVENT_HEAL, 5, {"amount": 56}), _event(Rules.EVENT_EFFECT, 5),
		_event(Rules.EVENT_PUSH, 3, {"to": Vector2i(1, 1)}), _event(Rules.EVENT_DOWN, 2),
		_event(Rules.EVENT_LEAVE, 4), _event(Rules.EVENT_SUMMON, 40, {"to": Vector2i(0, 0)}),
		_event(Rules.EVENT_MOVE, 1, {"to": Vector2i(2, 3)}), _event(Rules.EVENT_DEFEND, -1),
		_event(Rules.EVENT_WAIT, -1), _event(Rules.EVENT_EMPTY, -1)]
	for kind: String in Rules.EVENT_KINDS:
		_require(events.any(func(event: Dictionary) -> bool: return event["kind"] == kind), "no %s is played" % kind)
	var seen: Array = []
	var note := func(event: Dictionary, seconds: float) -> void: seen.append([event, seconds])
	playback.started.connect(note)
	_numbers = 0
	await _scene.play(1, "Falling Ceiling", events, {}, [twin])
	_require(seen.size() == events.size() and events.all(func(event: Dictionary) -> bool:
		return seen.any(func(entry: Array) -> bool: return is_same(entry[0], event))),
		"%d of %d events were signalled" % [seen.size(), events.size()])
	for entry: Array in seen:
		var least: float = Curves.MOVEMENTS["flash"]["seconds"]
		match entry[0]["kind"]:
			Rules.EVENT_MISS:
				least += Playback.TARGET_STAGGER * 2.0
			Rules.EVENT_DOWN:
				least += Playback.DOWN_DELAY
		_require(entry[1] >= least - 0.001, "a %s began after %.3f s, not %.3f" % [entry[0]["kind"], entry[1], least])
	_require(_numbers == 4, "%d numbers for two hits, a miss and a heal" % _numbers)
	_require(var_to_str(_scene.rules.fighters) == before and _scene.rules.history.is_empty(),
		"events written by hand changed the rules")
	_require(not playback.root(2).visible and not playback.root(4).visible, "who fell or left is still seen")
	_require(playback.units.has(40) and _scene._boards.has_tag(40)
		and playback.root(40).position == _scene._stage.tile_position(0, Vector2i(0, 0)), "the summon did not join")
	_require(playback.root(3).position.distance_to(_scene._stage.tile_position(1, Vector2i(1, 1))) < 0.001,
		"the pushed unit is elsewhere")
	_require(playback.root(1).position.distance_to(_scene._stage.tile_position(0, Vector2i(2, 3))) < 0.001,
		"the actor did not walk, or did not step back")
	_require(_scene._phase == Battle.PHASE_STILL and _scene._landing.is_empty(), "the board does not stand still again")

	# Bare events have nothing before them; strikes follow each other.
	_require(_scene.stand(roster, 0), "a roster cannot be stood up again")
	seen.clear()
	await _scene.play(0, "", [_event(Rules.EVENT_HEAL, 0, {"amount": 7})])
	_require(seen.size() == 1 and seen[0][1] == 0.0 and _scene._prompt.line == "", "a bare event waits")
	seen.clear()
	await _scene.play(0, "Punch", range(3).map(func(strike: int) -> Dictionary:
		return _event(Rules.EVENT_HIT, 2, {"amount": 1, "strike": strike})))
	for strike in seen.size():
		# The usual lunge is at its farthest halfway.
		_require(seen[strike][1] >= Curves.MOVEMENTS["lunge"]["seconds"] * 0.5 + strike * Playback.STRIKE_GAP - 0.001,
			"strike %d lands after %.3f s" % [strike, seen[strike][1]])
	playback.started.disconnect(note)

	# A real action, and leaving in the middle of one.
	_log.clear()
	_require(_scene.stand(roster, 1), "a roster cannot be stood up again")
	_scene.rules.stand_ready(1)
	var real: Array = await _scene.act(1, "Falling Ceiling", Vector2i(1, 2))
	_require(not real.is_empty() and _last()["events"] == real and _scene._phase == Battle.PHASE_STILL
		and _scene.rules.current_id == 1, "an action on a still board does not play, or starts a turn")
	_require(playback.root(1).position.distance_to(playback.home(1)) < 0.001, "the actor does not return to its tile")
	_log.clear()
	_require(_scene.stand(roster, 1), "a roster cannot be stood up again")
	_scene.rules.stand_ready(1)
	_scene.act(1, "Falling Ceiling", Vector2i(1, 2))
	await create_timer(Curves.MOVEMENTS["flash"]["seconds"] + 0.05).timeout
	_scene.stand(roster, 1)
	await create_timer(3.0).timeout
	_require(_look_of_board() == looks[0], "an action left in the middle goes on")
	_scene.open_selection()


# --- 9 ---


func _check_moment() -> void:
	var before := _saved_moments()
	_key(KEY_F9)
	_require(_scene._phase == Battle.PHASE_SELECT and _saved_moments() == before, "F9 saves on the selection screen")

	# A dozen turns: a step and back, a summon, falls. Snowzilla is strong enough for those.
	var roster: Array = _scene.pool.roster([SNOWZILLA, KRAKEN]) + Battle.ENEMIES
	roster[0]["level"] = 30
	_scene.spell_table = TABLE
	_scene.order = AI.ORDER_WEAKEST
	_log.clear()
	# The still boards before this left it off.
	_scene._stage.orbit_enabled = true
	_scene.start_battle(roster)
	await _my_turn(1)
	_scene._menu.select(Battle.MENU_MOVE)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _until(Battle.PHASE_COMMAND)
	_key(KEY_ESCAPE)
	await _until(Battle.PHASE_COMMAND)
	_open_spell(TURRET_SPELL)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_key(KEY_A)
	# The rules have taken an action, and the screen does not show any of it yet.
	var saved := {}
	var note := func(_actor: int, _action: String, _aim: Variant, events: Array) -> void:
		saved.merge({"shown": _shown(_scene), "events": var_to_str(events),
			"fighters": var_to_str(_scene.rules.fighters)}, true)
	_scene.acted.connect(note)
	while _scene._phase != Battle.PHASE_OVER and not (_log.size() > 12 and saved.has("shown")
			and _seen_before_last(Rules.EVENT_SUMMON) and _seen_before_last(Rules.EVENT_DOWN)):
		await process_frame
	_scene.acted.disconnect(note)
	_require(_scene._phase == Battle.PHASE_BUSY, "the battle was over before a moment could be saved")
	_key(KEY_F9)
	var told: String = _scene._prompt.line
	var case_name := told.trim_prefix("Saved as ").trim_suffix(".")
	_require(_saved_moments() == before + 1 and told.begins_with("Saved as moment_"), "F9 says '%s'" % told)
	while _scene._notice != "":
		await process_frame
	_require(_scene._prompt.line == _scene._line and _scene._line != told, "the prompt still tells of the moment")
	_key(KEY_R)
	_scene.spell_table = {}
	_scene.order = AI.ORDER_ANY

	var found := LabCase.find(case_name)
	_require(found.size() == 1, "the Lab does not find %s" % case_name)
	if found.is_empty():
		return
	var case := LabCase.read(found[0])
	DirAccess.remove_absolute(found[0])
	_require(not case.has("problem") and case["view"] == [VIEWS[0].x, VIEWS[0].y], "the case is %s" % [case])
	var text: String = case["setup"]["moment"]
	var moment: Dictionary = str_to_var(text)
	var history: Array = moment["history"]
	var last := history.size() - 1
	_require(history[last]["do"] == "act" and moment["traces"].size() == history.size() + 1, "the moment ends in %s"
		% [history[last]])

	# Before the last action, and that action.
	var station := await _open_moment(text)
	if station.problem != "":
		return
	var battle = station._battle
	_require(battle._phase == Battle.PHASE_STILL and battle._actor == history[last]["id"]
		and battle.rules.history.size() == last, "it does not stand before the last action")
	_require(moment["clock"] > 0.0 and battle._stage.orbit_enabled and absf(battle._stage._orbit_t - moment["clock"]) < 5.0,
		"the camera is at %.2f s of its orbit, not %.2f" % [battle._stage._orbit_t, moment["clock"]])
	var shown := _shown(battle)
	_require(shown == saved["shown"], "it shows %s, not %s" % [shown, saved["shown"]])
	_require(shown.values().any(func(unit: Array) -> bool: return not unit[2]) and shown.size() > roster.size(),
		"nobody has fallen, or the summon is missing")
	var again := {}
	battle.acted.connect(func(_actor: int, _action: String, _aim: Variant, events: Array) -> void:
		again.merge({"events": var_to_str(events), "fighters": var_to_str(battle.rules.fighters)}))
	var beats: Array[String] = []
	station.beat.connect(func(what: String, _detail: String) -> void: beats.append(what))
	await station.play()
	_require(again.get("events") == saved["events"], "the action goes %s, not %s" % [again.get("events"), saved["events"]])
	_require(again.get("fighters") == saved["fighters"], "the fighters are other ones after it")
	_require(not beats.is_empty() and not beats.has("differs"), "it plays %s" % [beats])
	await _close_moment(station)

	# Any other command to stop before: the rules stand and end there as they did.
	var undo: int = history.find_custom(func(command: Dictionary) -> bool: return command["do"] == "undo")
	_require(undo != -1, "no step was taken back")
	for stop: int in [0, undo - 1, undo, last + 1]:
		station = await _open_moment(text, {"before": stop})
		_require(station._battle != null and Battle.trace(station._battle.rules) == moment["traces"][stop],
			"stopped before command %d it is elsewhere" % stop)
		await station.play()
		var end: int = station._battle.rules.history.size()
		_require(Battle.trace(station._battle.rules) == moment["traces"][end] and (stop > last or
			history[end - 1]["do"] == "act"), "played from command %d it ends elsewhere, at %d" % [stop, end])
		await _close_moment(station)

	# On by hand, after the action and instead of it.
	for then: String in ["both", "hand"]:
		station = await _open_moment(text, {"then": then})
		battle = station._battle
		await station.play()
		_require(battle._phase == Battle.PHASE_COMMAND and battle._menu.visible and not battle.auto_team_a
			and battle.order == AI.ORDER_WEAKEST, "%s: it does not wait for a command" % then)
		_key(KEY_ENTER, station.get_viewport())
		_require(battle._spell_window.visible, "%s: keys do not reach it" % then)
		await _close_moment(station)

	# Changed since. Where it still is the same battle, it opens.
	var changed := moment.duplicate(true)
	changed["traces"][undo + 1] += 1
	await _refuses(var_to_str(changed), {}, "leads elsewhere")
	station = await _open_moment(var_to_str(changed), {"before": undo - 1, "then": "hand"})
	await _close_moment(station)
	changed = moment.duplicate(true)
	changed["traces"][last + 1] += 1
	station = await _open_moment(var_to_str(changed))
	beats.clear()
	station.beat.connect(func(what: String, _detail: String) -> void: beats.append(what))
	await station.play()
	_require(beats.has("differs"), "an action that goes differently now does not say so")
	await _close_moment(station)
	print("FORMATION_BATTLE the errors that follow, down to the marker, are asked for")
	changed = moment.duplicate(true)
	changed["history"][last]["action"] = "No Such Spell"
	await _refuses(var_to_str(changed), {}, "they refuse")
	station = await _open_moment(var_to_str(changed), {"then": "hand"})
	await _close_moment(station)
	changed["table"]["No Such Spell"] = {}
	await _refuses(var_to_str(changed), {}, "cannot begin")
	await _refuses("no moment", {}, "no saved moment")


## Whether an action before the last one had such an event.
func _seen_before_last(kind: String) -> bool:
	return _log.slice(0, -1).any(func(entry: Dictionary) -> bool: return (entry["events"] as Array).any(
		func(event: Dictionary) -> bool: return event["kind"] == kind))


func _saved_moments() -> int:
	var folder := Paths.pathFor(Paths.LAB, LabCase.MOMENTS)
	return DirAccess.get_files_at(folder).size() if DirAccess.dir_exists_absolute(folder) else 0


## Of every unit: tile, where it stands, whether it is seen, and its board's HP and state.
func _shown(battle) -> Dictionary:
	var out := {}
	for id: int in battle.playback.units:
		var unit: Dictionary = battle.playback.units[id]
		out[id] = [unit["tile"], unit["rest"], unit["root"].visible, battle._boards.shown_hp(id),
			battle._boards.is_down(id)]
	return out


## The Lab's station for a moment, opened in a screen of its own.
func _open_moment(text: String, more: Dictionary = {}, opens: bool = true) -> Node:
	var station: Node = LabCase.stations()["moment"].new()
	var given := {"moment": text}
	given.merge(more)
	var misfits := LabCase.fit(station, given)
	_require(misfits.is_empty(), "the case does not fit its station: %s" % [misfits])
	var screen := SubViewport.new()
	screen.size = VIEWS[0]
	screen.own_world_3d = true
	root.add_child(screen)
	screen.add_child(station)
	await station.open(station.setup)
	_require(not opens or station.problem == "", "before %s it does not open: %s" % [more, station.problem])
	return station


func _close_moment(station: Node) -> void:
	station.close()
	station.get_parent().queue_free()
	await _frames(2)


## It says why, and puts nothing up.
func _refuses(text: String, more: Dictionary, words: String) -> void:
	var station := await _open_moment(text, more, false)
	_require(station.problem.contains(words) and station.get_child_count() == 0,
		"where '%s' was wanted it says '%s' and shows %d things" % [words, station.problem, station.get_child_count()])
	await station.play()
	await _close_moment(station)


## Plays out by rote a battle that hardly depends on the data, and keeps it as KEPT: the
## Kraken Summoner summons, Snowzilla is strong enough to fell a foe with any blow, and the
## Healer Mage casts on where that one stood. The others only defend. The traces are left
## out, so the case goes on opening when a number changes, as long as the rules take its
## commands.
func _keep() -> void:
	var roster: Array = _scene.pool.roster([SNOWZILLA, KRAKEN, HEALER]) + Battle.ENEMIES
	roster[0]["level"] = 99
	_scene.spell_table = {TURRET_SPELL: TABLE[TURRET_SPELL]}
	_require(_scene.stand(roster), "the fighters are refused")
	var rules = _scene.rules
	var foe := 3
	for turn in 40:
		await _scene.take({"do": "turn"})
		var id: int = rules.current_id
		var summoned: bool = rules.fighters.size() > roster.size()
		var ends: bool = id == 2 and summoned and not rules.is_alive(foe)
		var action := Rules.ACTION_DEFEND
		var aim: Variant = null
		if ends:
			action = "Holy Cross"
			aim = rules.fighter(foe)["tile"]
		elif id == 0 and rules.is_alive(foe):
			action = Rules.ACTION_PUNCH
			aim = foe
		elif id == 1 and not summoned:
			action = TURRET_SPELL
			aim = Vector2i(0, 4)
		elif rules.is_turret(id):
			action = rules.actions_for(id)[0]
			aim = rules.legal_aims(id, action)[0]
		await _scene.take({"do": "act", "id": id, "action": action, "aim": aim})
		if ends:
			break
	_require(_last()["action"] == "Holy Cross", "the battle did not come to its last action")
	var path: String = _scene.save_moment()
	var case := LabCase.read(path)
	DirAccess.remove_absolute(path)
	var moment: Dictionary = str_to_var(case["setup"]["moment"])
	moment.erase("traces")
	case["setup"]["moment"] = var_to_str(moment)
	case["title"] = "A summon stands and a fighter has fallen"
	LabCase.write(KEPT, case)
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	print("FORMATION_BATTLE kept %s" % KEPT)


## An event as `FormationRules` writes it, from unit 1.
func _event(kind: String, target: int, more: Dictionary = {}) -> Dictionary:
	var event := {"kind": kind, "actor": 1, "target": target, "amount": 0, "crit": false, "spell": "",
		"element": "none", "multiplier": 1.0, "strike": 0, "from": Rules.HERE, "to": Rules.HERE}
	event.merge(more, true)
	return event


## Where the camera and every unit are, how they are lit, and their HP on the boards.
func _look_of_board() -> String:
	var out := var_to_str(_scene._stage.camera().global_transform)
	for id: int in _scene.playback.units:
		var unit: Dictionary = _scene.playback.units[id]
		out += var_to_str([id, unit["root"].position, unit["root"].visible, unit["sprite"].modulate,
			_scene._boards.shown_hp(id)])
	return out + str(_scene._number_layer.get_child_count())


# --- Playing ---


## Chooses a team on the selection screen with the mouse, in this order, and starts.
func _start(slots: Array) -> void:
	_log.clear()
	var select = _scene._select
	for slot: int in select.chosen():
		select.show_slot(slot)
		_click_hud(select.cell_rect(slot).get_center())
	for slot: int in slots:
		select.show_slot(slot)
		_click_hud(select.cell_rect(slot).get_center())
	_click_hud(select.start_rect().get_center())
	_require(not select.visible and _scene.playback.units.size() == slots.size() + 4, "Start does not begin the battle")
	await _frames(2)


## Waits until a fighter of the player's waits for a command and returns its id. With `id`,
## hands every other fighter's turn to the AI until that one's comes.
func _my_turn(id: int = -1) -> int:
	while true:
		await _until(Battle.PHASE_COMMAND)
		var actor: int = _scene.rules.current_id
		if id == -1 or actor == id or _scene._phase != Battle.PHASE_COMMAND:
			return actor
		_key(KEY_A)
		_key(KEY_A)
	return -1


func _until(phase: String) -> void:
	for frame in PATIENCE:
		if _scene._phase == phase:
			return
		if _scene._phase == Battle.PHASE_OVER:
			break
		await process_frame
	_require(_scene._phase == phase, "waited for '%s', got '%s'" % [phase, _scene._phase])


## Nobody falls while the input is being checked.
func _toughen() -> void:
	for entry: Dictionary in _scene.rules.fighters:
		entry["hp"] = 90000
		entry["max_hp"] = 90000
	_scene._boards.sync(_scene.rules.fighters)


## Opens the action window and puts its cursor on a spell, by key.
func _open_spell(spell_name: String) -> void:
	_scene._menu.select(0)
	_key(KEY_ENTER)
	for index in _scene._spell_window._sets.size():
		_key(KEY_LEFT)
	for row in 8:
		_key(KEY_UP)
	for index in _scene._spell_window._sets.size():
		for row in _scene._spell_window.labels.size():
			if _scene._spell_window.selected_spell()["name"] == spell_name:
				_require(_scene._spell_window.selected_spell()["castable"], "%s cannot be cast" % spell_name)
				return
			_key(KEY_DOWN)
		_key(KEY_RIGHT)
		for row in 8:
			_key(KEY_UP)
	_require(false, "no %s in the window" % spell_name)


## P takes the camera's perspective away: the same tiles are in view and found, and a sprite's
## pixel is a whole number of screen pixels. A second P gives it back.
func _check_flat_camera() -> void:
	var cam: Camera3D = _scene._stage.camera()
	_key(KEY_P)
	_require(cam.projection == Camera3D.PROJECTION_ORTHOGONAL, "P does not flatten the camera")
	await create_timer(2.5).timeout
	_check_in_view(1, Grid.all_tiles(), "the tiles to aim at, without perspective")
	var scale := root.get_visible_rect().size.y * Battle.SPRITE_PIXEL_SIZE / cam.size
	_require(absf(scale - roundf(scale)) < 0.01 and scale > 0.9, "a sprite's pixel is %.3f screen pixels" % scale)
	_key(KEY_P)
	_require(cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "a second P leaves the camera flat")
	await create_timer(2.5).timeout


## The camera's entrance and lean come to rest.
func _settle() -> void:
	await create_timer(4.0).timeout


## Each tile's ground is inside the box the camera frames now, which keeps clear of the
## prompt and the open window, and `tile_at` finds it there.
func _check_in_view(team: int, tiles: Array, what: String) -> void:
	var box: Rect2 = _scene.camera_frame()["box"]
	var cam: Camera3D = _scene._stage.camera()
	for tile: Vector2i in tiles:
		var centre: Vector3 = _scene._stage.tile_position(team, tile)
		var along: Vector3 = _scene._stage.toward_enemy(team) * 0.45
		var across := along.rotated(Vector3.UP, PI * 0.5)
		for point: Vector3 in [centre, centre + along + across, centre + along - across,
				centre - along - across, centre - along + across]:
			_require(box.grow(1.0).has_point(cam.unproject_position(point)),
				"%s: tile %s of team %d is not inside %s" % [what, tile, team, box])
		_require(_scene._stage.tile_at(cam.unproject_position(centre)) == {"team": team, "tile": tile},
			"%s: tile_at misses tile %s of team %d" % [what, tile, team])


func _tile(id: int) -> Vector2i:
	return _scene.rules.fighter(id)["tile"]


func _tile_point(team: int, tile: Vector2i) -> Vector2:
	return _scene._stage.camera().unproject_position(_scene._stage.tile_position(team, tile))


## The tiles the aim would land on, as the scene marks them.
func _marked(team: int) -> Array:
	var landing: Dictionary = _scene.rules.affected(_scene.rules.current_id, _scene._action, _scene._aim)
	return landing["tiles"] if landing["team"] == team else []


func _last() -> Dictionary:
	return _log[-1]


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _key(code: Key, screen: Viewport = root) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		screen.push_input(event, true)


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)


func _click_hud(point: Vector2i) -> void:
	var at := Vector2(point * PixelDraw.scale_for(root.size)) + Vector2.ONE
	_point(at)
	_click(at)


func _require(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)


func _finish() -> void:
	Engine.time_scale = 1.0
	if failures.is_empty():
		print(MARKER_OK)
		quit(0)
		return
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(1)
