## The arc battle prototype: its rules finish and replay, its hop number hops
## left to right and lands, its dodge comes home, and its scene loads.
##
## 1. RULES. Auto-played battles over many seeds all end with one team
##    standing, no HP goes negative or above its maximum, every event names a
##    known kind, and one seed replays the same event log twice.
## 2. HOP NUMBER. In every style each digit sits still before its hop, rises
##    during it and is back on its line after it; digit i+1 starts after digit
##    i, so the hop walks left to right; nothing moves once the flash begins.
## 3. DODGE. The miss hop leaves sideways, away from the attackers, and its
##    offset is zero again at the end of its clock.
## 4. SCENE. The scene instantiates headless, places all eight fighters on
##    their two arcs, and survives a few frames of its turn loop.

extends SceneTree

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const HopNumberScript = preload("res://effects/HopDamageNumber.gd")
const PrototypeScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const SCENE := "res://scenes/ArcBattlePrototype.tscn"

const MARKER_OK := "ARC_PROTOTYPE_OK"
const MARKER_FAIL := "ARC_PROTOTYPE_FAILURE"
const SEEDS := 40
const TURN_LIMIT := 400
const EPSILON := 0.0001

var failures: Array[String] = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_check_rules()
	_check_hop_number()
	_check_dodge()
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
		var flash: float = HopNumberScript.flash_start(style, count)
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
			_require(absf(HopNumberScript.digit_offset(style, index, flash)) < EPSILON,
				"style %d: digit %d still moving at the flash" % [style, index])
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


func _check_scene() -> void:
	var packed := load(SCENE) as PackedScene
	_require(packed != null, "scene does not load")
	if packed == null:
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	for frame in range(10):
		await process_frame
	var sprites := 0
	var left := 0
	for unit in scene._units.values():
		if (unit["sprite"] as Sprite3D).texture != null:
			sprites += 1
		if (unit["home"] as Vector3).x < 0.0:
			left += 1
	_require(sprites == PrototypeScript.ROSTER.size(),
		"scene shows %d of %d fighters" % [sprites, PrototypeScript.ROSTER.size()])
	_require(left == 4, "team A should stand on the left arc, found %d there" % left)
	scene.queue_free()
	await process_frame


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
