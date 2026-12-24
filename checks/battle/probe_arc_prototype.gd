## The arc battle prototype: its rules finish and replay, its hop number hops
## left to right and lands, its dodge comes home, and its scene loads.
##
## 1. RULES. Auto-played battles over many seeds all end with one team
##    standing, no HP goes negative or above its maximum, every event names a
##    known kind, and one seed replays the same event log twice.
## 2. HOP NUMBER. In every style each digit sits still before its hop, rises
##    during it and is back on its line after it; digit i+1 starts after digit
##    i, so the hop walks left to right. The number is removed at most
##    MAX_HOLD after the last digit lands, and the node is gone once its tween
##    ends -- no fade, no lingering.
## 3. DODGE AND KNOCK. The miss hop leaves sideways, away from the attackers,
##    and is home at the end of its clock. The hit knock is a pure sideways
##    step away from the attackers, with no vertical part.
## 4. SPRITES. Every roster sprite fits a SPRITE_BOX square.
## 5. SCENE. The scene instantiates headless, places all eight fighters on
##    their two arcs on the board, and survives a few frames of its turn loop.
## 6. WORLD BOARDS. Each fighter's board stays on screen and clear of the
##    prompt and the open menu, and shows only while it matters: the actor's board is up and the rest are
##    down; hovering a fighter, selecting it as the target or hitting it raises
##    its board, and the board falls again once that ends. Every living fighter
##    has a feet HP bar on screen that is never under an open menu.
## 7. ORBIT. The camera's entrance starts at its full yaw and swings past rest;
##    its idle sway stays in its band. The lean toward the focus settles on its
##    goal and swings to the focus's side. With any fighter as the focus, at
##    any orbit pose, no fighter ever leaves the screen.

extends SceneTree

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const HopNumberScript = preload("res://effects/HopDamageNumber.gd")
const PrototypeScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const CardsScript = preload("res://battle/arc_prototype/hud/ArcTeamCards.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const BoardsScript = preload("res://battle/arc_prototype/world/ArcWorldBoards.gd")
const SCENE := "res://scenes/ArcBattlePrototype.tscn"

const MARKER_OK := "ARC_PROTOTYPE_OK"
const MARKER_FAIL := "ARC_PROTOTYPE_FAILURE"
const SEEDS := 40
const TURN_LIMIT := 400
const EPSILON := 0.0001
## The longest a still number may stay before it vanishes.
const MAX_HOLD := 0.25

var failures: Array[String] = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_check_rules()
	_check_hop_number()
	_check_dodge()
	_check_sprites()
	_check_hud_math()
	await _check_number_node()
	await _check_scene()
	_finish()


func _auto_battle(seed_value: int) -> Array:
	var rules = RulesScript.new()
	rules.setup(PrototypeScript.ROSTER, seed_value)
	var log: Array = []
	for turn in range(TURN_LIMIT):
		var id: int = rules.begin_turn()
		if id == -1:
			return [rules, log]
		var choice: Dictionary = rules.choose_ai(id)
		var events: Array[Dictionary] = rules.act(id, str(choice["action"]), int(choice["target"]))
		log.append(events)
		for entry in rules.fighters:
			var hp := int(entry["hp"])
			_require(hp >= 0 and hp <= int(entry["max_hp"]),
				"seed %d: %s has hp %d of %d" % [seed_value, entry["label"], hp, entry["max_hp"]])
		for event in events:
			_require(str(event["kind"]) in RulesScript.EVENT_KINDS,
				"seed %d: unknown event %s" % [seed_value, event])
	return [rules, log]


func _check_rules() -> void:
	var misses := 0
	for seed_value in range(1, SEEDS + 1):
		var result := _auto_battle(seed_value)
		var rules = result[0]
		_require(rules.winner() != -1, "seed %d: no winner after %d turns" % [seed_value, TURN_LIMIT])
		for events in result[1]:
			for event in events:
				if str(event["kind"]) == RulesScript.EVENT_MISS:
					misses += 1
	_require(misses > 0, "no battle produced a miss, so the dodge is never seen")
	_require(str(_auto_battle(7)[1]) == str(_auto_battle(7)[1]), "seed 7 does not replay")


func _check_hop_number() -> void:
	for style in range(HopNumberScript.style_count()):
		var count := 4
		var span: float = HopNumberScript.hop_span(style)
		var landed: float = HopNumberScript.landed_at(style, count)
		var gone: float = HopNumberScript.lifetime(style, count)
		_require(gone > landed and gone - landed <= MAX_HOLD,
			"style %d: holds %.2f s after landing, limit %.2f" % [style, gone - landed, MAX_HOLD])
		for index in range(count):
			var start: float = HopNumberScript.hop_start(style, index)
			if index > 0:
				_require(start > HopNumberScript.hop_start(style, index - 1),
					"style %d: digit %d does not hop after digit %d" % [style, index, index - 1])
			_require(absf(HopNumberScript.digit_offset(style, index, start - 0.01)) < EPSILON,
				"style %d: digit %d moves before its hop" % [style, index])
			_require(HopNumberScript.digit_offset(style, index, start + span * 0.25) < -EPSILON,
				"style %d: digit %d does not rise during its hop" % [style, index])
			_require(absf(HopNumberScript.digit_offset(style, index, start + span + 0.001)) < EPSILON,
				"style %d: digit %d does not land" % [style, index])
			_require(absf(HopNumberScript.digit_offset(style, index, landed)) < EPSILON,
				"style %d: digit %d still moving after the last digit lands" % [style, index])
		_require(HopNumberScript.lifetime(style, 4) > HopNumberScript.lifetime(style, 1),
			"style %d: a longer number does not last longer" % style)


func _check_dodge() -> void:
	var away := Vector3.LEFT
	var total: float = PrototypeScript.DODGE_OUT + PrototypeScript.DODGE_HOLD + PrototypeScript.DODGE_BACK
	var out: Vector3 = PrototypeScript.dodge_offset(PrototypeScript.DODGE_OUT, away)
	_require(out.x < -0.1, "the dodge does not leave sideways, away from the attackers")
	_require(PrototypeScript.dodge_offset(total, away).length() < EPSILON,
		"the dodge does not end at home")
	_require(PrototypeScript.dodge_offset(PrototypeScript.DODGE_OUT * 0.5, away).y > 0.0,
		"the dodge does not leave the ground")
	for team in [RulesScript.TEAM_A, RulesScript.TEAM_B]:
		var knock: Vector3 = PrototypeScript.knock_offset(team)
		var back: Vector3 = -PrototypeScript.toward_centre(team)
		_require(knock.dot(back) > 0.0 and absf(knock.y) < EPSILON
				and knock.normalized().dot(back.normalized()) > 1.0 - EPSILON,
			"team %d: the knock is not a flat step away from the attackers" % team)


func _check_sprites() -> void:
	for entry in PrototypeScript.ROSTER:
		var image := Image.load_from_file(str(entry["texture"]))
		var frame: Rect2i = entry.get("frame", Rect2i(Vector2i.ZERO, image.get_size()))
		var art: Image = PrototypeScript.fit_sprite(image, frame)
		_require(art.get_width() <= PrototypeScript.SPRITE_BOX
			and art.get_height() <= PrototypeScript.SPRITE_BOX,
			"%s is %dx%d, over the %d box" % [entry["label"], art.get_width(), art.get_height(),
				PrototypeScript.SPRITE_BOX])


## The node itself leaves the tree when its clock runs out.
func _check_number_node() -> void:
	var layer := Control.new()
	root.add_child(layer)
	var tween: Tween = HopNumberScript.spawn(layer, Vector2(100, 100), "512", Color.WHITE)
	tween.pause()
	tween.custom_step(HopNumberScript.lifetime(HopNumberScript.STYLE_WAVE, 3) + 0.01)
	await process_frame
	await process_frame
	_require(layer.get_child_count() == 0, "the number is still in the tree after its lifetime")
	layer.queue_free()
	await process_frame


func _check_scene() -> void:
	var packed := load(SCENE) as PackedScene
	_require(packed != null, "scene does not load")
	if packed == null:
		return
	# Headless windows are tiny; give the HUD the size it is laid out for.
	root.size = Vector2i(1280, 720)
	var scene = packed.instantiate()
	root.add_child(scene)
	for frame in range(10):
		await process_frame
	var sprites := 0
	var own_half := 0
	for id in scene._units:
		var unit: Dictionary = scene._units[id]
		if (unit["sprite"] as Sprite3D).texture != null:
			sprites += 1
		# Every fighter stands on its own team's side of the line through the
		# centre: behind the centre, seen along its team's facing direction.
		var team := int(scene.rules.fighter(int(id))["team"])
		if (unit["home"] as Vector3).dot(PrototypeScript.toward_centre(team)) < 0.0:
			own_half += 1
	_require(sprites == PrototypeScript.ROSTER.size(),
		"scene shows %d of %d fighters" % [sprites, PrototypeScript.ROSTER.size()])
	_require(own_half == PrototypeScript.ROSTER.size(),
		"%d of %d fighters stand on their own side of the board" % [own_half, PrototypeScript.ROSTER.size()])
	# Team A's line faces up-right (toward the far right corner), team B's
	# faces down-left.
	var facing_a: Vector3 = PrototypeScript.toward_centre(0)
	_require(facing_a.x > 0.0 and facing_a.z < 0.0, "team A should face up and to the right")
	var facing_b: Vector3 = PrototypeScript.toward_centre(1)
	_require(facing_b.x < 0.0 and facing_b.z > 0.0, "team B should face down and to the left")
	for unit in scene._units.values():
		# The board turns with the formation, so test in the board's own frame.
		var home: Vector3 = (unit["home"] as Vector3).rotated(Vector3.UP,
			-deg_to_rad(PrototypeScript.FORMATION_TURN_DEGREES))
		var half: float = PrototypeScript.BOARD_SIZE * 0.5
		_require(absf(home.x) < half and absf(home.z) < half, "a fighter stands off the board")
	await _check_hud(scene)
	await _check_boards(scene)
	_check_orbit(scene)
	scene.queue_free()
	await process_frame


## The orbit's entrance starts at its full yaw and swings past rest once; its idle stays
## inside its band; and at every pose over five minutes all eight fighters stay on screen.
func _check_orbit(scene: Node) -> void:
	var start: Vector2 = scene.orbit_pose(0.0)
	_require(is_equal_approx(start.x, PrototypeScript.ORBIT_ENTRANCE_YAW), "the orbit does not start at its entrance yaw")
	var dipped := false
	for i in 40:
		if scene.orbit_pose(i * 0.1).x < 0.0:
			dipped = true
	_require(dipped, "the orbit entrance never swings past rest")
	var view := Rect2(Vector2.ZERO, Vector2(root.size))
	var camera: Camera3D = scene._camera
	var saved := camera.global_transform
	var saved_lean: Vector3 = scene._lean
	var saved_velocity: Vector3 = scene._lean_velocity
	# The lean settles on its goal, and swings toward the focus's side.
	var right_most: int = scene._units.keys()[0]
	for id in scene._units:
		if scene._root(int(id)).global_position.x > scene._root(right_most).global_position.x:
			right_most = int(id)
	var goal: Vector3 = PrototypeScript.lean_goal(scene._root(right_most).global_position)
	_require(goal.y > 0.0, "the lean does not swing toward a fighter on the right")
	scene._lean = Vector3.ZERO
	scene._lean_velocity = Vector3.ZERO
	var strike: int = scene._lean_strike
	scene._lean_strike = -1
	# Point the lean at that fighter by making it the only target.
	var saved_targets: Array[int] = scene._targets.duplicate()
	var saved_index: int = scene._target_index
	var saved_phase: String = scene._phase
	scene._phase = PrototypeScript.PHASE_TARGET
	scene._targets = [right_most] as Array[int]
	scene._target_index = 0
	for i in 300:
		scene._step_lean(0.01)
	_require((scene._lean - goal).length() < 0.02 * maxf(1.0, goal.length()), "the lean does not settle on its goal")
	scene._phase = saved_phase
	scene._targets = saved_targets
	scene._target_index = saved_index
	scene._lean_strike = strike
	var worst := ""
	# Every fighter as the focus, with the spring's overshoot, over the orbit's poses.
	var leans: Array[Vector3] = [Vector3.ZERO]
	for id in scene._units:
		leans.append(PrototypeScript.lean_goal(scene._root(int(id)).global_position) * 1.08)
	for i in 600:
		var pose: Vector2 = scene.orbit_pose(i * 0.5)
		if i * 0.5 > 10.0:
			_require(absf(pose.x) <= PrototypeScript.ORBIT_IDLE_YAW * 0.75, "the orbit idle leaves its band: %.1f" % pose.x)
		scene._lean = leans[i % leans.size()]
		scene._place_camera(pose)
		for id in scene._units:
			var root3d := scene._units[id]["root"] as Node3D
			var feet := camera.unproject_position(root3d.global_position)
			var head := camera.unproject_position(root3d.global_position + Vector3(0.0, float(scene._units[id]["height"]), 0.0))
			if not (view.has_point(feet) and view.has_point(head)) and worst == "":
				worst = "fighter %d leaves the screen at yaw %.1f" % [int(id), pose.x]
	camera.global_transform = saved
	scene._lean = saved_lean
	scene._lean_velocity = saved_velocity
	_require(worst == "", worst)


func _check_boards(scene: Node) -> void:
	var boards = scene._boards
	var settle := BoardsScript.VANISH_TIME + BoardsScript.APPEAR_TIME + 0.1
	_require(not scene._cards.visible, "the side cards still show while the world boards are on")
	# Let any news from the HUD checks run out first.
	boards.set_pointer(Vector2(-1.0, -1.0))
	boards.set_target(-1)
	await create_timer(BoardsScript.NEWS_TIME + settle).timeout
	# The scene's active fighter; earlier checks point rules.current_id elsewhere by hand.
	var actor: int = boards._active
	_require(actor >= 0, "no fighter is active")
	var shown: Array[int] = []
	for id in scene._units:
		if boards.is_shown(int(id)):
			shown.append(int(id))
	_require(shown.size() == 1 and shown[0] == actor, "only the actor's board should show at rest, shown: %s" % [shown])
	for id in scene._units:
		boards.set_target(int(id))
		await create_timer(settle).timeout
		# Wherever it lands, a board stays on screen and off the prompt and the open menu.
		var box: Rect2 = boards.board_screen_box(int(id))
		_require(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(box), "fighter %d's board leaves the screen" % int(id))
		for keep: Rect2 in scene._board_keep_out():
			_require(not keep.intersects(box), "fighter %d's board covers the prompt or a menu" % int(id))
	boards.set_target(-1)
	await create_timer(settle).timeout
	var other: int = scene.rules.living(RulesScript.TEAM_B)[0]
	_require(not boards.is_shown(other), "an idle foe's board shows")
	# Feet bars: every living fighter has one on screen, never under an open menu.
	scene._process(0.0)
	var bars = scene._feet_bars
	var drawn := 0
	for u: Dictionary in scene._feet_bar_units():
		var bar: Rect2i = bars.placed_rect(u["feet"], int(u["hp"]))
		if bar.size == Vector2i.ZERO:
			continue
		drawn += 1
		_require(Rect2i(Vector2i.ZERO, Vector2i(bars.size)).encloses(bar), "fighter %d's feet bar leaves the screen" % int(u["id"]))
		for menu in [scene._menu, scene._sub_menu]:
			if menu.visible:
				_require(not menu.covered_rect().intersects(bar), "fighter %d's feet bar is under a menu" % int(u["id"]))
	_require(drawn >= scene.rules.living(RulesScript.TEAM_A).size() + scene.rules.living(RulesScript.TEAM_B).size() - 1,
		"only %d feet bars are drawn" % drawn)
	# Hover raises it, leaving drops it.
	var box: Rect2 = boards.unit_screen_box(other)
	boards.set_pointer(box.get_center())
	_require(boards.unit_at(box.get_center()) == other, "the pointer does not find the fighter under it")
	await create_timer(settle).timeout
	_require(boards.is_shown(other), "hovering a fighter does not show its board")
	boards.set_pointer(Vector2(-1.0, -1.0))
	await create_timer(settle).timeout
	_require(not boards.is_shown(other), "a board stays up after the pointer leaves")
	# Target selection raises it.
	boards.set_target(other)
	await create_timer(settle).timeout
	_require(boards.is_shown(other), "the selected target's board does not show")
	boards.set_target(-1)
	await create_timer(settle).timeout
	_require(not boards.is_shown(other), "a board stays up after targeting ends")
	# A hit raises it for the news, counts down, then lets it fall.
	var before: int = boards.shown_hp(other)
	boards.hit(other, 100)
	await create_timer(BoardsScript.COUNT_TIME + 0.15).timeout
	_require(boards.is_shown(other), "a hit fighter's board does not show")
	_require(boards.shown_hp(other) == maxi(0, before - 100), "the board's HP did not count down")
	await create_timer(BoardsScript.NEWS_TIME + settle).timeout
	_require(not boards.is_shown(other), "a board stays up after the news of a hit")


## The card tremble shakes, decays and stops, and a card is wide enough for a
## four-digit current/max HP line.
func _check_hud_math() -> void:
	_require(CardsScript.tremble_offset(0.0) == 0, "a tremble should start centred")
	var moved := false
	var biggest := 0
	var t := 0.0
	while t < CardsScript.TREMBLE_TIME:
		var x: int = CardsScript.tremble_offset(t)
		moved = moved or x != 0
		biggest = maxi(biggest, absi(x))
		t += 1.0 / 60.0
	_require(moved, "a card tremble never moves the card")
	_require(biggest <= int(CardsScript.TREMBLE_PIXELS), "a card tremble shakes past its amplitude")
	_require(CardsScript.tremble_offset(CardsScript.TREMBLE_TIME) == 0, "a card tremble does not stop")
	var draw = CardsScript.new()
	var inner_width: int = CardsScript.CARD_WIDTH - (CardsScript.FRAME_BORDER + CardsScript.INSET) * 2 \
		- CardsScript.PAD * 2
	_require(draw.text_width("9999/9999") <= inner_width, "a card is too narrow for its HP line")
	draw.free()


## In the running scene: one card per fighter, team A's on the left half and
## team B's on the right; a hit trembles its card and the number counts down;
## the action menu moves by cells and never lands on an empty one. Cards rest
## tucked with only a strip on screen, and come out for a hit, for targeting,
## for the mouse near their column and for the peek-all key. The spells share
## one main-menu entry that opens the spell window in its place.
func _check_hud(scene: Node) -> void:
	var cards = scene._cards
	var hud_width: float = (cards as Control).size.x
	for id in scene._units:
		var team := int(scene.rules.fighter(int(id))["team"])
		var rect: Rect2i = cards._card_rect(int(id))
		var left := rect.get_center().x < hud_width * 0.5
		_require(left == (team == RulesScript.TEAM_A),
			"fighter %d's card is on the wrong side" % int(id))
		_require(cards.card_at(Vector2(rect.get_center())) == int(id), "a card does not answer a click")
	var victim: int = scene.rules.living(RulesScript.TEAM_B)[0]
	var before: int = cards.shown_hp(victim)
	cards.hit(victim, 300)
	_require(cards.is_trembling(victim), "a hit does not tremble its card")
	await create_timer(CardsScript.COUNT_TIME + 0.1).timeout
	_require(cards.shown_hp(victim) == maxi(0, before - 300), "the card's HP did not count down to the new value")
	_require(not cards.is_trembling(victim), "a card keeps trembling")
	_require(cards.is_out(victim), "a hit card does not stay out for the news")
	await _check_tucking(scene, cards, hud_width)
	var menu = scene._menu
	var labels: Array[String] = ["a", "b", "c", "d", "e"]
	# Grid movement, checked on two columns whatever the menu's own layout.
	var own_columns: int = menu.columns
	menu.columns = 2
	menu.open(labels, 0)
	menu.move(1, 0)
	_require(menu.index() == 1, "the menu does not move right")
	menu.move(0, 1)
	_require(menu.index() == 3, "the menu does not move down")
	menu.move(0, 1)
	_require(menu.index() == 4, "moving down into an empty cell should land on the row's last action")
	menu.move(1, 0)
	_require(menu.index() == 4, "the menu moved into an empty cell")
	var cell: Rect2i = menu._cell_rect(1)
	_require(menu.cell_at(Vector2(cell.get_center())) == 1, "a menu cell does not answer a click")
	menu.columns = own_columns
	scene._show_commands()
	var spell := -1
	for i in scene._entries.size():
		if bool(scene._entries[i].get("spells", false)):
			spell = i
	_require(spell != -1, "no main-menu entry opens the spell window")
	_require(menu.columns == 2 and menu.rows() == 3, "the main menu is not two columns by three rows")
	var screen := Rect2i(Vector2i.ZERO, Vector2i((menu as Control).size)).grow(-MenuScript.SCREEN_MARGIN)
	_require(screen.encloses(menu.window_rect()), "the main menu breaks the screen margin")
	var first_width: int = menu.cell_rect(0).size.x
	for i in menu.labels.size():
		_require(menu.cell_rect(i).size.x == first_width, "the main menu's columns differ in width")
	for i in scene._entries.size():
		if (scene._entries[i]["actions"] as Array).is_empty() and not bool(scene._entries[i].get("spells", false)):
			_require(menu.is_disabled(i), "an entry with no actions is not shown dim")
			var phase: String = scene._phase
			scene._choose_command(i)
			_require(scene._phase == phase and not scene._sub_open,
				"choosing an entry with no actions did something")
	# Walker of the Woods (A1, id 0) has the full Level I-IV wood ladder; the
	# player's turn is waiting, so borrowing it for the window is harmless.
	scene.rules.current_id = 0
	var actor := 0
	# The window's tabs: the elementless actions first, then the spell sets.
	var sets: Array = [scene.rules.basic_set(actor)]
	sets.append_array(scene.rules.spell_sets(actor))
	var basic_names: Array = []
	for row: Dictionary in sets[0]["spells"]:
		basic_names.append(row["name"])
	_require(basic_names == ["Punch", "Slash", "Press"] and str(sets[0]["element"]) == "none",
		"the first tab is not the elementless Punch, Slash, Press: %s" % [basic_names])
	scene._choose_command(spell)
	var window = scene._sub_menu
	_require(scene._sub_open and window.visible, "the Action entry does not open the action window")
	_require(window.title == "Action", "the action window is not titled Action")
	_require(not menu.visible, "the main menu stays up under the spell window")
	_require(sets.size() >= 3, "the acting fighter has fewer than two spell sets")
	var tabs := 0
	for i in sets.size():
		if window.tab_at(Vector2(window._set_tab_rect(i).get_center())) == i:
			tabs += 1
	_require(tabs == sets.size(), "the spell window shows %d tabs for %d sets" % [tabs, sets.size()])
	var window_rect: Rect2i = window.window_rect()
	_require(screen.encloses(window_rect) and screen.encloses(window.tab_rect()),
		"the spell window or its tab breaks the screen margin")
	for i in sets.size():
		_require(screen.encloses(window._set_tab_rect(i)), "spell tab %d breaks the screen margin" % i)
	_require(window_rect.size.x >= menu.window_rect().size.x, "the spell window is narrower than the main menu")
	_check_ledger(scene, window, screen)
	_require(window.selected_set() == 0, "the spell window does not open on the first set")
	window.move(1, 0)
	_require(window.selected_set() == 1, "right does not change the set")
	window.move(-1, 0)
	_require(window.selected_set() == 0, "left does not change the set")
	# A row that cannot be cast is ignored on accept: Walker's wood set (the
	# third tab) ends in a Level IV that needs three bars and starts empty.
	window.move(2, 0)
	var last: int = (sets[2]["spells"] as Array).size() - 1
	window.select(last)
	var chosen: Dictionary = window.selected_spell()
	_require(not bool(chosen["castable"]), "the top Level IV is castable on empty bars")
	var phase_before: String = scene._phase
	scene._cast_selected()
	_require(scene._phase == phase_before and scene._sub_open,
		"a non-castable spell was cast on accept")
	# Esc restores the main menu.
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	scene._command_input(cancel)
	_require(not scene._sub_open and not window.visible and menu.visible,
		"Esc does not restore the main menu")
	menu.close()


## The ledger beside the list: on screen, joined to the list's right border, one
## window height on every tab, and every row of every fighter's kit fits its
## lines (a description may be cut with "...", which is printed, not failed).
func _check_ledger(scene: Node, window, screen: Rect2i) -> void:
	var list: Rect2i = window.window_rect()
	var ledger: Rect2i = window.ledger_rect()
	_require(screen.encloses(ledger), "the ledger breaks the screen margin")
	_require(ledger.position.x == list.end.x - MenuScript.FRAME_BORDER and ledger.position.y == list.position.y
		and ledger.size.y == list.size.y, "the ledger is not joined to the list: %s beside %s" % [ledger, list])
	_require(ledger.size.x >= window.LEDGER_MIN_W, "the ledger is %d wide" % ledger.size.x)
	var start: int = window.selected_set()
	var heights := {}
	for k in 6:
		window.move_set(k - window.selected_set())
		heights[window.window_rect().size.y] = true
	window.move_set(start - window.selected_set())
	_require(heights.size() == 1, "the window changes height across tabs: %s" % [heights.keys()])
	var inner: int = ledger.size.x - (MenuScript.FRAME_BORDER + window.LEDGER_PAD) * 2
	var cut: Array[String] = []
	for id in scene.rules.fighters.size():
		var kit: Array = [scene.rules.basic_set(id)]
		kit.append_array(scene.rules.spell_sets(id))
		for set: Dictionary in kit:
			for row: Dictionary in set["spells"]:
				var level := int(row["level"])
				var head: int = window.LEDGER_NAME_X + window.name_width(str(row["name"])) + window.LEDGER_LEVEL_GAP \
					+ (window.name_width(window.LEVEL_WORDS[level]) if level > 0 else 0)
				_require(head <= inner, "%s's name line overflows the ledger (%d > %d)" % [row["name"], head, inner])
				var reach: int = 10 + window.name_width(window.ledger_reach(row))
				_require(reach <= inner, "%s's reach line overflows the ledger (%d > %d)" % [row["name"], reach, inner])
				var text: Dictionary = window.ledger_text(row)
				for line: String in text["lines"]:
					_require(window.name_width(line) <= inner, "%s's description overflows: %s" % [row["name"], line])
				if bool(text["cut"]):
					cut.append(str(row["name"]))
	print("ARC_PROTOTYPE ledger: descriptions cut to %d lines: %s" % [window.LEDGER_DESC_LINES, cut])


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print(MARKER_OK)
		quit(0)
		return
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(1)


## Cards not involved rest tucked: only `PEEK` pixels on screen. Targeting
## brings out every candidate, the mouse brings out its column, Tab all.
func _check_tucking(scene: Node, cards, hud_width: float) -> void:
	cards.set_candidates([])
	cards.set_target(-1)
	cards.set_active(-1)
	cards.set_pointer(Vector2(hud_width * 0.5, 100.0))
	await create_timer(CardsScript.NEWS_TIME + CardsScript.IN_TIME + 0.1).timeout
	for id in scene._units:
		var rect: Rect2i = cards._card_rect(int(id))
		var shown := mini(rect.end.x, int(hud_width)) - maxi(rect.position.x, 0)
		_require(shown == CardsScript.PEEK, "fighter %d's card is not tucked (%d px showing)" % [int(id), shown])
	var foes: Array = scene.rules.living(RulesScript.TEAM_B)
	cards.set_candidates(foes)
	await create_timer(CardsScript.OUT_TIME + 0.05).timeout
	for id in foes:
		var rect: Rect2i = cards._card_rect(int(id))
		_require(rect.end.x == int(hud_width) - CardsScript.MARGIN, "a target candidate's card did not come out")
	cards.set_candidates([])
	cards.set_pointer(Vector2(4.0, 100.0))
	await create_timer(CardsScript.OUT_TIME + 0.05).timeout
	var ally: int = scene.rules.living(RulesScript.TEAM_A)[0]
	_require(cards._card_rect(ally).position.x == CardsScript.MARGIN, "the mouse near a column does not bring it out")
	_require(not cards.is_out(int(foes[0])), "the mouse near one column brings out the other")
	cards.set_pointer(Vector2(hud_width * 0.5, 100.0))
	cards.set_peek_all(true)
	_require(cards.is_out(int(foes[0])) and cards.is_out(ally), "Tab does not bring every card out")
	cards.set_peek_all(false)
