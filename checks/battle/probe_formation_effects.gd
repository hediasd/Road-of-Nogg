## The effects of spells on the formation battle's board.
##
## 1. SPELLS. Every spell the pool's monsters know, cast from either side at the aim that
##    catches most. It has the effect the catalog gives it, on the caster's spot. The effect
##    is told of exactly the tiles the rules say it lands on, the empty ones too, and at the
##    impact its cubes are over those tiles. The first event begins within one frame of the
##    impact. The Lab has a case of it with pictures before, on and after that.
## 2. NONE. Punch, Defend and Wait have no effect, nor has a name that is not a spell.
## 3. TIME. An effect stands still while time does.
## 4. LEAVING. A battle left in the middle of a cast keeps nothing of it, and nothing more
##    happens.
## 5. CROWD. No more of one effect play at once than its catalog row allows, all are taken
##    down when they are over, and a battle on Auto keeps to that.
##
## It prints the seconds from the cast to the first event of every spell.

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Grid = preload("res://battle/formation/FormationGrid.gd")
const Catalog = preload("res://effects/SpellVfxCatalog.gd")
const Spells = preload("res://content/SpellReferences.gd")
const LabCase = preload("res://tools/lab/LabCase.gd")

const SCENE := "res://scenes/FormationBattle.tscn"
const MARKER_OK := "FORMATION_EFFECTS_OK"
const MARKER_FAIL := "FORMATION_EFFECTS_FAILURE"
const SPEED := 8.0
## The spell's caster: the first of the roster.
const CASTER := 0
## How far off the tiles a cube may be at the impact, in tiles. The impact of a volley is its
## first cube's, with the others still on the way.
const OVERSHOOT := 0.4
## Its cubes are on their way back to the caster at the impact.
const COMES_BACK := ["cube_siphon"]
## Cubes smaller than this, in tiles, are dust.
const DUST := 0.08
## One of every kind of effect: cubes, a ritual and the sparkles.
const KINDS := ["Pyre Blast", "Roses at Summers End", "Shine"]
const AUTO_ACTIONS := 14
## Longer than any effect, in seconds.
const LONG := 3.0

var failures: Array[String] = []
var _scene
var _effects


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	Engine.time_scale = SPEED
	_scene = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_scene)
	_effects = _scene.playback.effects
	await _frames(3)
	await _check_spells()
	await _check_none()
	await _check_time()
	await _check_leaving()
	await _check_crowd()
	await _check_auto()
	if failures.is_empty():
		print(MARKER_OK)
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(0 if failures.is_empty() else 1)


# --- 1 ---


func _check_spells() -> void:
	var cases := {}
	for path in LabCase.kept():
		var case := LabCase.read(path)
		if case["station"] == "reactions" and case["setup"].get("way") == "action":
			cases[case["setup"]["action"]] = case
	var done := {}
	for slot: int in _scene.pool.size():
		_scene.stand(_roster(slot), CASTER)
		var known: Array = []
		for spell_set: Dictionary in _scene.rules.spell_sets(CASTER):
			known += (spell_set["spells"] as Array).map(func(spell: Dictionary) -> String: return spell["name"])
		for spell: String in known:
			if done.has(spell):
				continue
			done[spell] = await _check_spell(slot, spell, Rules.TEAM_A)
			await _check_spell(slot, spell, Rules.TEAM_B)
			_check_case(spell, cases.get(spell, {}), done[spell])
			print("FORMATION_EFFECTS %-24s %.2f s" % [spell, done[spell]])
	_require(not done.is_empty(), "the pool's monsters know no spell")


## Returns the seconds until the impact.
func _check_spell(slot: int, spell: String, team: int) -> float:
	var who := "%s from side %s" % [spell, "A" if team == Rules.TEAM_A else "B"]
	_scene.stand(_roster(slot, team), CASTER)
	_scene.rules.stand_ready(CASTER)
	var aim: Variant = _best_aim(spell)
	var landing: Dictionary = _scene.rules.affected(CASTER, spell, aim)
	var stands: Vector3 = _scene._arena.global_transform * _scene.playback.units[CASTER]["rest"]
	# Of the first event: how long the effect had played, how far off its cubes were, and how
	# long that frame was.
	var first: Array[float] = []
	var note := func(_event: Dictionary, _seconds: float) -> void:
		if first.is_empty() and _effects.playing().size() == 1:
			var now: Dictionary = _effects.playing()[0]
			first.append(now["effect"].get_elapsed_time())
			first.append(_overshoot(now, landing))
			first.append(root.get_process_delta_time())
	_scene.playback.started.connect(note)
	_scene.act(CASTER, spell, aim)
	var hold := 0.0
	if _effects.playing().size() != 1:
		_require(false, "%s: %d effects play" % [who, _effects.playing().size()])
	else:
		var live: Dictionary = _effects.playing()[0]
		hold = live["hold"]
		var spec = Catalog.specForSpell(Spells.getReference(spell))
		_require(live["spell"] == spell and live["profile"] == spec.profileID(),
			"%s has the effect %s" % [who, live["profile"]])
		_require(live["effect"].global_position.distance_to(stands) < 0.001, "%s: the effect is not on the caster" % who)
		_check_footprint(who, live, landing)
		while first.is_empty() and not _effects.playing().is_empty():
			await process_frame
		_require(not first.is_empty(), "%s: nothing happens while the effect plays" % who)
		if not first.is_empty():
			_require(first[0] >= hold - 0.001 and first[0] <= hold + first[2] + 0.001,
				"%s: the first event begins at %.3f s, the impact is at %.3f" % [who, first[0], hold])
			_require(live["profile"] in COMES_BACK or first[1] <= OVERSHOOT,
				"%s: a cube is %.2f tiles off the tiles at the impact" % [who, first[1]])
	_scene.playback.started.disconnect(note)
	return hold


## The effect's cells are the tiles, where they are on the board, and nothing else on it.
func _check_footprint(who: String, live: Dictionary, landing: Dictionary) -> void:
	var footprint = live["footprint"]
	_require(footprint.cells == landing["tiles"], "%s: it is told of the tiles %s, not %s"
		% [who, footprint.cells, landing["tiles"]])
	for team in [Rules.TEAM_A, Rules.TEAM_B]:
		for tile: Vector2i in Grid.all_tiles():
			var hit: bool = team == landing["team"] and landing["tiles"].has(tile)
			for corner in [Vector2.ZERO, Vector2(0.45, 0.45), Vector2(-0.45, 0.45), Vector2(0.45, -0.45), Vector2(-0.45, -0.45)]:
				var place: Vector3 = _scene._stage.tile_position(team, tile) + _ahead() * corner.x + _aside() * corner.y
				_require(footprint.containsWorldPoint(live["told"] * place) == hit,
					"%s: tile %s of side %d is %s its area" % [who, tile, team, "outside" if hit else "in"])


## How far beyond the tiles the farthest cube is, in tiles; 0 for an effect without cubes on
## the tiles.
func _overshoot(live: Dictionary, landing: Dictionary) -> float:
	if not live["effect"].has_method("get_pose_buffer"):
		return 0.0
	var poses = live["effect"].get_pose_buffer()
	var back: Transform3D = (live["told"] as Transform3D).affine_inverse()
	var out := 0.0
	for index: int in poses.count:
		if poses.sizes[index] * _effects.size < DUST:
			continue
		var nearest := INF
		for tile: Vector2i in landing["tiles"]:
			var off: Vector3 = back * poses.positions[index] - _scene._stage.tile_position(landing["team"], tile)
			nearest = minf(nearest, maxf(absf(off.dot(_ahead())), absf(off.dot(_aside()))) - 0.5)
		out = maxf(out, nearest)
	return out


func _check_case(spell: String, case: Dictionary, hold: float) -> void:
	_require(not case.is_empty(), "the Lab has no case of %s" % spell)
	if case.is_empty():
		return
	var shots: Array = case["shots"]
	_require(shots.any(func(shot: float) -> bool: return shot > 0.1 and shot < hold - 0.1)
		and shots.any(func(shot: float) -> bool: return absf(shot - hold) < 0.04)
		and shots.any(func(shot: float) -> bool: return shot > hold + 0.1),
		"%s lands at %.2f s; its case takes no pictures before, on and after that, but at %s"
		% [case["name"], hold, shots])


# --- 2 ---


func _check_none() -> void:
	for action: String in [Rules.ACTION_PUNCH, Rules.ACTION_DEFEND, Rules.ACTION_WAIT]:
		_scene.stand(_roster(0), CASTER)
		_scene.rules.stand_ready(CASTER)
		var over := []
		var play := func() -> void:
			# The rules let nobody wait who can do anything else.
			if action == Rules.ACTION_WAIT:
				await _scene.play(CASTER, action, [{"kind": Rules.EVENT_WAIT, "target": -1}])
			else:
				await _scene.act(CASTER, action, _best_aim(action))
			over.append(true)
		play.call()
		while over.is_empty():
			_require(_effects.playing().is_empty(), "%s has an effect" % action)
			await process_frame
	_require(_effects.cast("No Such Spell", CASTER, _scene.playback.units, {}) == 0.0 and _effects.playing().is_empty(),
		"a name that is not a spell has an effect")


# --- 3 ---


func _check_time() -> void:
	for spell: String in KINDS:
		var live := _cast(spell)
		await _wait(0.4)
		Engine.time_scale = 0.0
		await _frames(2)
		var stopped: float = live["effect"].get_elapsed_time()
		await _frames(20)
		_require(stopped > 0.3 and live["effect"].get_elapsed_time() == stopped, "%s goes on while time stands still" % spell)
		Engine.time_scale = SPEED
		await _frames(2)
		_require(live["effect"].get_elapsed_time() > stopped, "%s does not go on with time" % spell)


# --- 4 ---


func _check_leaving() -> void:
	_scene.open_selection()
	await _frames(3)
	var nodes := _nodes()
	var events := []
	var note := func(event: Dictionary, _seconds: float) -> void: events.append(event)
	_scene.playback.started.connect(note)
	for spell: String in KINDS:
		var live := _cast(spell)
		await _wait(float(live["hold"]) * 0.5)
		_require(not _effects.playing().is_empty() and events.is_empty(), "%s is over too soon" % spell)
		_scene.open_selection()
		_require(_effects.playing().is_empty(), "%s goes on after the battle was left" % spell)
		await _frames(3)
		_require(_nodes() == nodes, "%s leaves %d nodes when the battle is left" % [spell, _nodes() - nodes])
		await _wait(LONG)
		_require(events.is_empty() and _effects.playing().is_empty(), "%s still lands after the battle was left" % spell)
	_scene.playback.started.disconnect(note)


# --- 5 ---


func _check_crowd() -> void:
	for spell: String in KINDS:
		_scene.stand(_roster(0), CASTER)
		await _frames(3)
		var nodes := _nodes()
		var landing := {"team": Rules.TEAM_B, "tiles": Grid.all_tiles(), "targets": _scene.rules.living(Rules.TEAM_B)}
		var most: int = Catalog.maxLive(Catalog.specForSpell(Spells.getReference(spell)).profileID())
		_effects.cast(spell, CASTER, _scene.playback.units, landing)
		var oldest = _effects.playing()[0]["effect"]
		for more in most:
			_effects.cast(spell, CASTER, _scene.playback.units, landing)
		_require(_effects.playing().size() == most and _effects.playing().all(func(live: Dictionary) -> bool:
			return not is_same(live["effect"], oldest)), "%d of %s play, not the last %d" % [_effects.playing().size(), spell, most])
		await _wait(LONG)
		_require(_effects.playing().is_empty() and _nodes() == nodes, "%s, over, leaves %d effects and %d nodes"
			% [spell, _effects.playing().size(), _nodes() - nodes])


func _check_auto() -> void:
	var cast := {"actions": 0, "spells": 0}
	_scene.acted.connect(func(_actor: int, action: String, _aim: Variant, _events: Array) -> void:
		cast["actions"] += 1
		cast["spells"] += int(Spells.hasReference(action)))
	_scene.start_battle(_scene.pool.roster(_scene.pool.default_team) + Battle.ENEMIES)
	_scene.set_auto(true)
	while cast["actions"] < AUTO_ACTIONS and _scene._phase != Battle.PHASE_OVER:
		await process_frame
		var alive := {}
		for live: Dictionary in _effects.playing():
			alive[live["profile"]] = alive.get(live["profile"], 0) + 1
		for profile: String in alive:
			_require(alive[profile] <= Catalog.maxLive(profile), "%d of %s play at once on Auto" % [alive[profile], profile])
	_require(cast["spells"] >= 3, "only %d spells in %d actions on Auto" % [cast["spells"], cast["actions"]])
	_scene.open_selection()
	await _wait(LONG)
	_require(_effects.playing().is_empty(), "effects of a battle on Auto go on after it")


# --- Helpers ---


## The monster of a slot first, the default team's others beside it, against the battle's own
## enemies: as the Lab's reactions stand.
func _roster(slot: int, team: int = Rules.TEAM_A) -> Array:
	var own := [slot]
	for other: int in _scene.pool.default_team:
		if other != slot and own.size() < _scene.pool.team_size:
			own.append(other)
	var out: Array = _scene.pool.roster(own) + Battle.ENEMIES.duplicate(true)
	for index in out.size():
		out[index]["team"] = team if index < own.size() else 1 - team
	return out


## The aim that catches most, and the first of several.
func _best_aim(action: String) -> Variant:
	var best: Variant = null
	var most := -1
	for aim: Variant in _scene.rules.legal_aims(CASTER, action):
		var caught: int = _scene.rules.affected(CASTER, action, aim)["targets"].size()
		if caught > most:
			most = caught
			best = aim
	return best


## Has the first of the pool cast any spell at the start of a battle, and returns its effect.
func _cast(spell: String) -> Dictionary:
	var roster := _roster(0)
	roster[CASTER]["extra_spells"] = [spell]
	_scene.stand(roster, CASTER)
	_scene.rules.stand_ready(CASTER)
	_scene.act(CASTER, spell, _best_aim(spell))
	return _effects.playing()[0]


func _ahead() -> Vector3:
	return _scene._stage.toward_enemy(Rules.TEAM_A)


func _aside() -> Vector3:
	return _ahead().cross(Vector3.UP)


func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		+ Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _require(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)
