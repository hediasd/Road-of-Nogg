## The formation battle's units and numbers move as they did when
## `checks/fixtures/formation_motion.json` was recorded.
##
## Eleven plays by hand on the same board, each sampled for 80 frames: the actor, the foe
## (the first living unit of side B) and a summoned unit, as [frame, offset from where the
## unit started (x, y, z), the sprite's modulate (r, g, b, a), visible]; and the oldest
## number on screen, as [frame, how far each glyph has moved from where it was first seen].
## A row is written only when it differs from the one before.
##
## `-- --record` writes the recording instead of comparing with it. Do that only after a
## deliberate change of how things move or look, never to silence a failure.
##
## Every frame has to last the same, so this script runs itself a second time with
## `--fixed-fps` and `--inner`, and reads what that run printed. An error printed there is a
## failure too.

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Grid = preload("res://battle/formation/FormationGrid.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")

const SCENE := "res://scenes/FormationBattle.tscn"
const FIXTURE := "res://checks/fixtures/formation_motion.json"
## Loaded only if it is there, since it came after this recording was first made.
const CURVES := "res://battle/formation/FormationCurves.gd"
const MARKER_OK := "FORMATION_MOTION_OK"
const MARKER_FAIL := "FORMATION_MOTION_FAILURE"
const INNER := "--inner"
const RECORD := "--record"
const INNER_DONE := "FORMATION_MOTION_INNER_DONE"
## Seconds the inner run may take; the manifest allows a little more.
const INNER_LIMIT := 100
const FPS := 60
const FRAMES := 80
const SETTLE := 0.3
const ACTOR := 0
const PLAYS := ["hit", "critical", "strikes", "miss", "heal", "effect", "down", "push", "move", "summon", "leave"]

var failures: Array[String] = []
var _scene
var _curves: Script


func _init() -> void:
	process_frame.connect(_run_inner if OS.get_cmdline_user_args().has(INNER) else _run_outer, CONNECT_ONE_SHOT)


func _run_outer() -> void:
	var log_path := ProjectSettings.globalize_path(Paths.pathFor(Paths.LAB, "probe_motion_%d.log" % OS.get_process_id()))
	Paths.ensureParent(log_path)
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", str(FPS),
		"--log-file", log_path, "--script", "res://checks/battle/probe_formation_motion.gd", "--", INNER]
	if OS.get_cmdline_user_args().has(RECORD):
		args.append(RECORD)
	var pid := OS.create_process(OS.get_executable_path(), args)
	var waited := 0
	while OS.is_process_running(pid) and waited < INNER_LIMIT * 10:
		waited += 1
		OS.delay_msec(100)
	if OS.is_process_running(pid):
		OS.kill(pid)
		failures.append("the inner run took more than %d s" % INNER_LIMIT)
	var told := FileAccess.get_file_as_string(log_path)
	DirAccess.remove_absolute(log_path)
	if not told.contains(INNER_DONE):
		failures.append("the inner run did not get to its end")
	for line in told.split("\n"):
		if line.begins_with(MARKER_FAIL):
			failures.append(line.trim_prefix(MARKER_FAIL + ": ").strip_edges())
		elif line.contains("ERROR:"):
			failures.append("it printed %s" % line.strip_edges())
		elif line.begins_with("FORMATION_MOTION "):
			print(line.strip_edges())
	if failures.is_empty():
		print(MARKER_OK)
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(0 if failures.is_empty() else 1)


func _run_inner() -> void:
	if ResourceLoader.exists(CURVES):
		_curves = load(CURVES)
		_curves.call("clear")
	root.size = Vector2i(1280, 720)
	_scene = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_scene)
	await process_frame
	await process_frame
	var seen := {}
	for play_name: String in PLAYS:
		seen[play_name] = await _record(play_name)
	_finish(seen)
	for failure in failures:
		print("%s: %s" % [MARKER_FAIL, failure])
	print(INNER_DONE)
	quit()


# --- Recording ---------------------------------------------------------------

## The roster of `probe_formation_effects.gd`, for the pool's first monster.
func _roster() -> Array:
	var own := [0]
	for other: int in _scene.pool.default_team:
		if other != 0 and own.size() < _scene.pool.team_size:
			own.append(other)
	var out: Array = _scene.pool.roster(own) + Battle.ENEMIES.duplicate(true)
	for index in out.size():
		out[index]["team"] = Rules.TEAM_A if index < own.size() else Rules.TEAM_B
	return out


func _record(play_name: String) -> Dictionary:
	_scene.stand(_roster(), ACTOR)
	await create_timer(SETTLE).timeout
	await process_frame

	var rules = _scene.rules
	var foe: int = rules.living(Rules.TEAM_B)[0]
	var fighters: Array = rules.fighters
	var action := "Punch"
	var events: Array = []
	var summoned := -1
	match play_name:
		"hit":
			events = [_event(Rules.EVENT_HIT, foe, action, {"amount": 150})]
		"critical":
			events = [_event(Rules.EVENT_HIT, foe, action, {"amount": 999, "crit": true})]
		"strikes":
			events = [_event(Rules.EVENT_HIT, foe, action, {"amount": 150, "strike": 0}),
				_event(Rules.EVENT_MISS, foe, action, {"strike": 1}),
				_event(Rules.EVENT_HIT, foe, action, {"amount": 150, "strike": 2})]
		"miss":
			events = [_event(Rules.EVENT_MISS, foe, action)]
		"heal":
			action = ""
			events = [_event(Rules.EVENT_HEAL, ACTOR, action, {"amount": 40})]
		"effect":
			action = ""
			events = [_event(Rules.EVENT_EFFECT, foe, action)]
		"down":
			events = [_event(Rules.EVENT_HIT, foe, action, {"amount": 150}), _event(Rules.EVENT_DOWN, foe, action)]
		"push":
			var back: Vector2i = rules.fighter(foe)["tile"] + Vector2i(1, 0)
			if not Grid.contains(back):
				failures.append("push: the foe has no tile behind it")
			events = [_event(Rules.EVENT_HIT, foe, action, {"amount": 150}),
				_event(Rules.EVENT_PUSH, foe, action, {"to": back})]
		"move":
			action = ""
			events = [_event(Rules.EVENT_MOVE, ACTOR, action, {"to": _free_beside()})]
		"summon":
			action = ""
			var newcomer: Dictionary = rules.fighter(ACTOR).duplicate()
			summoned = fighters.size()
			newcomer["id"] = summoned
			newcomer["label"] = "AS1"
			newcomer["tile"] = _free_beside()
			fighters = fighters + [newcomer]
			events = [_event(Rules.EVENT_SUMMON, summoned, action, {"to": newcomer["tile"]})]
		"leave":
			action = ""
			events = [_event(Rules.EVENT_LEAVE, foe, action)]

	var watched := {"actor": ACTOR, "foe": foe}
	if summoned != -1:
		watched["summoned"] = summoned
	var out := {"glyphs": []}
	var starts := {}
	var units: Dictionary = _scene.playback.units
	for who: String in watched:
		out[who] = []
		if units.has(watched[who]):
			starts[who] = _scene.playback.root(watched[who]).position
	var bases := {}
	var last := {}

	_scene.play(ACTOR, action, events, {}, fighters)
	for frame in FRAMES:
		for who: String in watched:
			var id: int = watched[who]
			if not units.has(id):
				continue
			var body: Node3D = _scene.playback.root(id)
			if not starts.has(who):
				starts[who] = body.position
			var moved: Vector3 = body.position - starts[who]
			var color: Color = (units[id]["sprite"] as Sprite3D).modulate
			_note(out[who], last, who, frame, [_round(moved.x), _round(moved.y), _round(moved.z),
				_round(color.r), _round(color.g), _round(color.b), _round(color.a), body.visible])
		var heights: Array = []
		if _scene._number_layer.get_child_count() > 0:
			for glyph: Control in _scene._number_layer.get_child(0).get_children():
				var key := glyph.get_instance_id()
				if not bases.has(key):
					bases[key] = glyph.position.y
				heights.append(_round(glyph.position.y - bases[key]))
		_note(out["glyphs"], last, "glyphs", frame, heights)
		await process_frame
	return out


func _note(rows: Array, last: Dictionary, who: String, frame: int, values: Array) -> void:
	if last.has(who) and last[who] == values:
		return
	last[who] = values
	rows.append([frame] + values)


func _round(value: float) -> float:
	return snappedf(value, 0.0001) + 0.0


func _free_beside() -> Vector2i:
	var unit: Dictionary = _scene.rules.fighter(ACTOR)
	for tile in Grid.neighbours(unit["tile"]):
		if _scene.rules.unit_at(unit["team"], tile) == -1:
			return tile
	failures.append("the actor has no free neighbouring tile")
	return unit["tile"]


## An event as `tools/lab/stations/ReactionsStation.gd` writes it.
func _event(kind: String, target: int, action: String, more: Dictionary = {}) -> Dictionary:
	var event := {"kind": kind, "actor": ACTOR, "target": target, "amount": 0, "crit": false,
		"spell": action, "element": "none", "multiplier": 1.0, "strike": 0,
		"from": Rules.HERE, "to": Rules.HERE}
	event.merge(more, true)
	return event


# --- Comparing ---------------------------------------------------------------

func _finish(seen: Dictionary) -> void:
	var rows := 0
	for play_name: String in seen:
		for who: String in seen[play_name]:
			rows += (seen[play_name][who] as Array).size()
	print("FORMATION_MOTION %d plays, %d rows" % [seen.size(), rows])
	if OS.get_cmdline_user_args().has(RECORD):
		var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
		if file == null:
			failures.append("cannot write %s" % FIXTURE)
			return
		file.store_string(JSON.stringify(seen) + "\n")
		print("FORMATION_MOTION recorded %s" % FIXTURE)
		return
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not recorded is Dictionary:
		failures.append("cannot read %s" % FIXTURE)
		return
	# Through JSON as the recording went, so both hold the same kinds of value.
	var now: Dictionary = JSON.parse_string(JSON.stringify(seen))
	for play_name: String in recorded:
		if not now.has(play_name):
			failures.append("%s is recorded and was not played" % play_name)
	for play_name: String in now:
		if not recorded.has(play_name):
			failures.append("%s is not in the recording" % play_name)
			continue
		_compare(play_name, now[play_name], recorded[play_name])


## Reports the first row that differs, of each thing a play watches.
func _compare(play_name: String, now: Dictionary, then: Dictionary) -> void:
	for who: String in then:
		if not now.has(who):
			failures.append("%s: %s is recorded and was not seen" % [play_name, who])
	for who: String in now:
		var rows: Array = now[who]
		var old: Array = then.get(who, [])
		for index in maxi(rows.size(), old.size()):
			var is_now: Variant = rows[index] if index < rows.size() else []
			var was: Variant = old[index] if index < old.size() else []
			if JSON.stringify(is_now) != JSON.stringify(was):
				failures.append("%s, %s: row %d is %s, it was %s" % [play_name, who, index,
					JSON.stringify(is_now), JSON.stringify(was)])
				break
