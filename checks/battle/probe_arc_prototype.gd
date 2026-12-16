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

extends SceneTree

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const HopNumberScript = preload("res://effects/HopDamageNumber.gd")
const PrototypeScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const StatusScript = preload("res://battle/arc_prototype/hud/ArcStatusPanels.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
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
			_require(str(event["kind"]) in [RulesScript.EVENT_HIT, RulesScript.EVENT_MISS,
				RulesScript.EVENT_HEAL, RulesScript.EVENT_DEFEND, RulesScript.EVENT_DOWN],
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
	scene.queue_free()
	await process_frame


## The row tremble shakes, decays and stops.
func _check_hud_math() -> void:
	_require(StatusScript.tremble_offset(0.0) == 0, "a tremble should start centred")
	var moved := false
	var biggest := 0
	var t := 0.0
	while t < StatusScript.TREMBLE_TIME:
		var x: int = StatusScript.tremble_offset(t)
		moved = moved or x != 0
		biggest = maxi(biggest, absi(x))
		t += 1.0 / 60.0
	_require(moved, "a tremble never moves the row")
	_require(biggest <= int(StatusScript.TREMBLE_PIXELS), "a tremble shakes past its amplitude")
	_require(StatusScript.tremble_offset(StatusScript.TREMBLE_TIME) == 0, "a tremble does not stop")


## In the running scene: team A's roster sits in the bottom-left quarter and
## team B's in the top-right, both clear of the screen edge by the margin and
## clear of the header and the action menu; every row answers a click; the
## header shows the actor and, once set, the target; a hit trembles the row
## and its number counts down; the action menu moves by cells and never lands
## on an empty one.
func _check_hud(scene: Node) -> void:
	var status = scene._status
	var canvas := Vector2i((status as Control).size)
	var screen := Rect2i(Vector2i.ZERO, canvas).grow(-StatusScript.MARGIN)
	var roster_a: Rect2i = status.roster_rect(RulesScript.TEAM_A)
	var roster_b: Rect2i = status.roster_rect(RulesScript.TEAM_B)
	_require(screen.encloses(roster_a) and screen.encloses(roster_b), "a roster breaks the screen margin")
	_require(roster_a.get_center().x < canvas.x * 0.5 and roster_a.get_center().y > canvas.y * 0.5,
		"team A's roster is not bottom-left")
	_require(roster_b.get_center().x > canvas.x * 0.5 and roster_b.get_center().y < canvas.y * 0.5,
		"team B's roster is not top-right")
	_require(roster_b.position.y >= status.header_bottom(), "team B's roster overlaps the header")
	for id in scene._units:
		var row: Rect2i = status.row_rect(int(id))
		_require(status.unit_at(Vector2(row.get_center())) == int(id), "a roster row does not answer a click")
	var hp_room: int = status.roster_width() - StatusScript.FRAME * 2 - StatusScript.PAD * 2 \
		- StatusScript.MARKER_SPACE - StatusScript.LABEL_SPACE
	_require(status.text_width("9999/9999") <= hp_room, "a roster row is too narrow for its HP line")
	var victim: int = scene.rules.living(RulesScript.TEAM_B)[0]
	status.set_target(victim)
	_require(status.unit_at(Vector2(status.header_rect(1).get_center())) == victim,
		"the target panel does not show the target")
	var before: int = status.shown_hp(victim)
	status.hit(victim, 300)
	_require(status.is_trembling(victim), "a hit does not tremble its row")
	await create_timer(StatusScript.COUNT_TIME + 0.1).timeout
	_require(status.shown_hp(victim) == maxi(0, before - 300), "the HP did not count down to the new value")
	_require(not status.is_trembling(victim), "a row keeps trembling")
	status.set_target(-1)
	var menu = scene._menu
	var labels: Array[String] = ["a", "b", "c", "d", "e"]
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
	scene._show_commands()
	var window: Rect2i = menu.window_rect()
	_require(screen.encloses(window), "the action menu breaks the screen margin")
	_require(not window.intersects(roster_a) and not window.intersects(roster_b),
		"the action menu overlaps a roster")
	menu.close()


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
