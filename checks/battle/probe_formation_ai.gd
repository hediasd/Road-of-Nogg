## The formation battle's AI, headless: built positions, then seeded battles.
##
## 1. TURRET. It fires down its lane or waits, through the same entry point.
## 2. ORDERS. Weakest and strongest decide whom a one-foe action hits, and which
##    of two equal shapes is taken.
## 3. SENSE. It heals who needs it and nobody else, catches several foes with a
##    shape, climbs to its Level IV and spends it, summons, finishes a foe it can.
## 4. STEPS. Strikers step forward, casters out of the front and behind cover,
##    and a unit in a good place stays.
## 5. BATTLES. AI against AI, with and without summons: every choice is legal and
##    changes nothing, orders hold, a seed replays, nobody huddles or dithers.
## 6. RANDOM. It beats random legal play from either side.
## 7. SHARING. A unit climbs for its team, a ready Level IV is spent, and two who
##    share Wood get to it sooner than one alone. Teams with one, two and four fighters
##    sharing it are measured against the plan's enemies and against their own copy.
## 8. TIME. No decision takes longer than LIMIT_MS.
##
## The battles take minutes one after another, so the probe runs itself once for each
## of JOBS, WORKERS at a time, and reads what each printed. To run one job alone, add
## `-- --job <name>`.

extends SceneTree

const Paths = preload("res://battle/BattleOutputPaths.gd")
const AI = preload("res://battle/formation/FormationAI.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")

const MARKER_OK := "FORMATION_AI_OK"
const MARKER_FAIL := "FORMATION_AI_FAILURE"
const SEEDS := 200
const ORDER_SEEDS := 100
const RANDOM_SEEDS := 100
## The whole state is compared around every choice of this many battles.
const WATCHED := 15
const ROUND_LIMIT := 60
const LIMIT_MS := 50.0
const SHARE_SEEDS := 100
## Of the turns that open with a Level IV ready, the share that has to cast it.
const SPENT_PERCENT := 80

const JOB := "--job"
const JOB_DONE := "FORMATION_AI_JOB_DONE"
const WORKERS := 4
## Seconds all the jobs may take; the manifest allows a little more.
const JOBS_LIMIT := 225
## Longest first. A name is one entry of SET_UPS or of SHARED, or a method.
const JOBS := ["with summons", "fighters only", "four", "four, whole ladder", "two", "one",
	"A on Strongest", "A on Weakest", "_check_random_a", "_check_random_b", "_check_built"]

const WALKER := "Walker of the Woods"
const HEALER := "Healer Mage"
const CAT := "Paper Cat"
const WIZARD := "Polar Weather Wizard"
const LILY := "Lilypad Tender"
const SNOW := "Snowzilla"
const GON := "Defaultgon"
const MEGIDOS := "Megidos"
const KRAKEN := "Kraken Summoner"
const HUMILITY := "Humility"

## Catalog spells turned into summons for this probe only.
const TURRET_SPELL := "Ice Statue"
const MONSTER_SPELL := "Pillar"
const TABLE := {
	TURRET_SPELL: {"SUMMON": {"MONSTER": HUMILITY, "BEHAVIOUR": "turret"}},
	MONSTER_SPELL: {"SUMMON": {"MONSTER": MEGIDOS, "BEHAVIOUR": "monster"}},
}

const RANDOM := "random"

const SET_UPS := {
	"fighters only": [AI.ORDER_ANY, false],
	"with summons": [AI.ORDER_ANY, true],
	"A on Weakest": [AI.ORDER_WEAKEST, true],
	"A on Strongest": [AI.ORDER_STRONGEST, true],
}

const FINALE := "Roses at Summers End"
const LOW_WOOD := ["Barricade", "Thornlash"]
const ALL_WOOD := ["Gather", "Thornlash", "Bramble Crown", FINALE]
## Fighters sharing Wood -> the extra spells of the front one, the Wizard and the Cat.
## The Walker has the whole ladder in each. "one" has a front fighter without Wood.
## In "four" only the Walker knows Levels III and IV; in the last one everybody does,
## which is the fastest a team can climb.
const SHARED := {
	"one": [HUMILITY, [], [], []],
	"two": [LILY, LOW_WOOD, [], []],
	"four": [LILY, LOW_WOOD, LOW_WOOD, LOW_WOOD],
	"four, whole ladder": [LILY, ALL_WOOD, ALL_WOOD, ALL_WOOD],
}

var failures: Array[String] = []
var slowest := 0.0
var times: Array[float] = []
var team_a: Array = []


func _init() -> void:
	var pool := Pool.new()
	_require(pool.load_file(), "the pool does not load")
	team_a = pool.roster(pool.default_team)
	var args := OS.get_cmdline_user_args()
	if args.has(JOB):
		_run_job(args[args.find(JOB) + 1])
	else:
		_run_jobs()


# --- Jobs ---


func _run_jobs() -> void:
	var waiting := JOBS.duplicate()
	var running := {}
	var told := {}
	var started := Time.get_ticks_msec()
	while not waiting.is_empty() or not running.is_empty():
		while running.size() < WORKERS and not waiting.is_empty():
			var job: String = waiting.pop_front()
			var log_path := ProjectSettings.globalize_path(Paths.pathFor(Paths.LAB,
				"formation_ai_%d_%d.log" % [OS.get_process_id(), JOBS.find(job)]))
			Paths.ensureParent(log_path)
			running[job] = [OS.create_process(OS.get_executable_path(), ["--headless", "--path",
				ProjectSettings.globalize_path("res://"), "--log-file", log_path, "--script",
				"res://checks/battle/probe_formation_ai.gd", "--", JOB, job]), log_path]
		OS.delay_msec(50)
		var late := Time.get_ticks_msec() - started > JOBS_LIMIT * 1000
		for job: String in running.keys():
			var pid: int = running[job][0]
			if pid > 0 and OS.is_process_running(pid):
				if not late:
					continue
				OS.kill(pid)
			told[job] = FileAccess.get_file_as_string(running[job][1])
			DirAccess.remove_absolute(running[job][1])
			running.erase(job)
		if late:
			for job: String in waiting:
				told[job] = ""
			waiting.clear()
	for job: String in JOBS:
		_require(told[job].contains(JOB_DONE), "the job '%s' did not get to its end" % job)
		for line: String in told[job].split("\n"):
			if line.begins_with(MARKER_FAIL):
				_require(false, line.trim_prefix(MARKER_FAIL + ": ").strip_edges())
			elif line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
				_require(false, "'%s' printed %s" % [job, line.strip_edges()])
			elif line.begins_with("FORMATION_AI "):
				print(line.strip_edges())
	_finish()


func _run_job(job: String) -> void:
	if SET_UPS.has(job):
		_check_battles(job)
	elif SHARED.has(job):
		_check_shared_team(job)
	elif JOBS.has(job):
		call(job)
	else:
		_require(false, "there is no job '%s'" % job)
	if not times.is_empty():
		times.sort()
		print("FORMATION_AI time, %s: %d decisions, median %.1f ms, 99%% %.1f ms, slowest %.1f ms" % [job.trim_prefix("_check_"),
			times.size(), times[times.size() / 2], times[times.size() * 99 / 100], slowest])
	_require(slowest <= LIMIT_MS, "a decision took %.1f ms" % slowest)
	for failure in failures:
		print("%s: %s" % [MARKER_FAIL, failure])
	print(JOB_DONE)
	quit(0 if failures.is_empty() else 1)


func _check_built() -> void:
	_check_turret()
	_check_orders()
	_check_sense()
	_check_steps()
	_check_sharing()


# --- Helpers ---


func _unit(team: int, monster: String, depth: int, lane: int, more: Dictionary = {}) -> Dictionary:
	var entry := {"label": "%d%s" % [team, monster.left(1)], "team": team, "monster": monster,
		"tile": Vector2i(depth, lane)}
	entry.merge(more, true)
	return entry


func _fresh(roster: Array, table: Dictionary = {}, seed_value: int = 7) -> Rules:
	var rules := Rules.new()
	_require(rules.setup(roster, seed_value, table), "setup refused %s" % [roster])
	return rules


## What `id` chooses on a turn handed to it outside the round order.
func _ask(rules: Rules, id: int, order: String = AI.ORDER_ANY) -> Dictionary:
	rules._open_turn(id)
	return AI.choose(rules, id, order)


func _state(rules: Rules) -> String:
	var kept := []
	for id in rules.fighters.size():
		kept.append([rules.charges(id), rules._basic_cooldowns[id], rules._monsters[id].spell_cooldowns])
	return var_to_str([rules.fighters, kept, rules.rng.state, rules.current_id, rules.round_number,
		rules._queue, rules._acted, rules._stepped_from])


func _hp(rules: Rules, id: int, share: float) -> void:
	rules.fighter(id)["hp"] = int(rules.fighter(id)["max_hp"] * share)


# --- Built positions ---


func _check_turret() -> void:
	var rules := _fresh([_unit(0, WALKER, 2, 0, {"extra_spells": [TURRET_SPELL]}), _unit(1, LILY, 1, 3)], TABLE)
	rules._open_turn(0)
	rules.act(0, TURRET_SPELL, Vector2i(1, 3))
	_require(_ask(rules, 2) == {"move": Rules.HERE, "action": Rules.ACTION_PUNCH, "aim": 1},
		"a turret facing a foe chose %s" % _ask(rules, 2))
	rules.fighter(1)["tile"] = Vector2i(1, 2)
	_require(_ask(rules, 2) == {"move": Rules.HERE, "action": Rules.ACTION_WAIT, "aim": null},
		"a turret facing nobody chose %s" % _ask(rules, 2))


func _check_orders() -> void:
	# Three equal foes across the Cat, told apart by HP alone.
	for hps: Array in [[0.9, 0.6, 0.75], [0.6, 0.75, 0.9], [0.75, 0.9, 0.6]]:
		for seed_value in range(1, 11):
			var rules := _fresh([_unit(0, CAT, 0, 2), _unit(1, HUMILITY, 0, 1), _unit(1, HUMILITY, 0, 2),
				_unit(1, HUMILITY, 0, 3)], {}, seed_value)
			for index in 3:
				_hp(rules, index + 1, hps[index])
			var weakest := _ask(rules, 0, AI.ORDER_WEAKEST)
			var strongest := _ask(rules, 0, AI.ORDER_STRONGEST)
			_require(weakest["aim"] == hps.find(0.6) + 1, "Weakest with %s hit %s" % [hps, weakest])
			_require(strongest["aim"] == hps.find(0.9) + 1, "Strongest with %s hit %s" % [hps, strongest])
	# The weakest stands two lanes off: worth a step.
	var rules := _fresh([_unit(0, CAT, 0, 1), _unit(1, HUMILITY, 0, 1), _unit(1, HUMILITY, 0, 3)])
	_hp(rules, 2, 0.7)
	var choice := _ask(rules, 0, AI.ORDER_WEAKEST)
	_require(choice["aim"] == 2 and choice["move"] == Vector2i(0, 2), "Weakest out of reach: %s" % choice)
	# Two lanes with the same foes; the order picks the lane of the marked one.
	for seed_value in range(1, 11):
		rules = _fresh([_unit(0, WIZARD, 2, 2), _unit(1, HUMILITY, 0, 1), _unit(1, HUMILITY, 1, 1),
			_unit(1, HUMILITY, 0, 3), _unit(1, HUMILITY, 1, 3)], {}, seed_value)
		_hp(rules, 3, 0.97)
		_hp(rules, 1, 0.98)
		_hp(rules, 2, 0.98)
		choice = _ask(rules, 0, AI.ORDER_WEAKEST)
		if choice["action"] == "Ice Plow":
			_require(choice["aim"].y == 3, "Weakest took the lane at %s" % choice["aim"])


func _check_sense() -> void:
	# The Healer: nobody hurt, then the Walker near death.
	var roster := [_unit(0, HEALER, 2, 1), _unit(0, WALKER, 2, 2), _unit(0, HUMILITY, 0, 2),
		_unit(1, MEGIDOS, 0, 2), _unit(1, KRAKEN, 2, 4)]
	var rules := _fresh(roster)
	_require(_ask(rules, 0)["action"] != "Mending", "the Healer mends nobody's wounds")
	_hp(rules, 1, 0.2)
	var choice := _ask(rules, 0)
	_require(choice["action"] == "Mending" and choice["aim"] == 1, "with the Walker at 20%% the Healer chose %s" % choice)

	# Three foes in one lane.
	rules = _fresh([_unit(0, WIZARD, 2, 2), _unit(1, LILY, 0, 3), _unit(1, LILY, 1, 3), _unit(1, LILY, 2, 3),
		_unit(1, LILY, 0, 2)])
	choice = _ask(rules, 0)
	_require(choice["action"] == "Ice Plow" and rules.affected(0, "Ice Plow", choice["aim"])["targets"].size() == 3,
		"against a full lane the Wizard chose %s" % choice)

	# A foe that one blow fells, beside a fresh one.
	rules = _fresh([_unit(0, CAT, 0, 2), _unit(1, LILY, 0, 2), _unit(1, LILY, 0, 3)])
	_hp(rules, 2, 0.1)
	_require(_ask(rules, 0)["aim"] == 2, "the Cat left a dying foe: %s" % _ask(rules, 0))

	# The Walker against one foe: straight up the ladder, then the Level IV. Against
	# several it may take the Level III's damage first, which is a fair choice.
	rules = _fresh([_unit(0, WALKER, 2, 2), _unit(0, HUMILITY, 0, 2), _unit(1, HUMILITY, 0, 2)])
	var cast := []
	for turn in 4:
		choice = _ask(rules, 0)
		if choice["move"] != Rules.HERE:
			rules.move(0, choice["move"])
		rules.act(0, choice["action"], choice["aim"])
		cast.append(choice["action"])
	_require(cast == ["Gather", "Thornlash", "Bramble Crown", "Roses at Summers End"],
		"the Walker cast %s" % [cast])

	# Summons, one at a time, onto a free tile.
	for spell: String in TABLE:
		rules = _fresh([_unit(0, HEALER, 2, 2, {"extra_spells": [spell]}), _unit(1, LILY, 0, 2), _unit(1, MEGIDOS, 0, 1)], TABLE)
		choice = _ask(rules, 0)
		_require(choice["action"] == spell, "the Healer with %s chose %s" % [spell, choice])
		_require(not rules.legal_aims(0, spell, choice["move"]).is_empty() and choice["aim"].y in [1, 2],
			"%s was put on %s, facing nobody" % [spell, choice["aim"]])


func _check_steps() -> void:
	# A striker at the back of an open field steps forward.
	var rules := _fresh([_unit(0, CAT, 2, 2), _unit(0, HUMILITY, 0, 1), _unit(1, LILY, 0, 2)])
	_require(_ask(rules, 0)["move"] == Vector2i(1, 2), "the Cat at the back chose %s" % _ask(rules, 0))
	# A caster in the front row steps back.
	rules = _fresh([_unit(0, WIZARD, 0, 2), _unit(0, HUMILITY, 0, 1), _unit(1, MEGIDOS, 0, 2), _unit(1, SNOW, 0, 3)])
	_require(_ask(rules, 0)["move"] == Vector2i(1, 2), "the Wizard in front chose %s" % _ask(rules, 0))
	# A caster in an open lane steps behind its defender. Against lighter hitters
	# it may rather step aside, out of one foe's reach.
	rules = _fresh([_unit(0, HEALER, 2, 1), _unit(0, HUMILITY, 0, 2), _unit(1, GON, 0, 1), _unit(1, GON, 0, 2)])
	_hp(rules, 0, 0.6)
	_require(_ask(rules, 0)["move"] == Vector2i(2, 2), "the uncovered Healer chose %s" % _ask(rules, 0))
	# One that has its row, its cover and its targets stays.
	rules = _fresh([_unit(0, WIZARD, 2, 2), _unit(0, HUMILITY, 0, 2), _unit(1, LILY, 0, 2), _unit(1, MEGIDOS, 0, 3)])
	_require(_ask(rules, 0)["move"] == Rules.HERE, "the covered Wizard chose %s" % _ask(rules, 0))
	# After its step it is asked again, and plans none.
	rules._open_turn(0)
	rules.move(0, Vector2i(2, 1))
	_require(AI.choose(rules, 0)["move"] == Rules.HERE, "a second step was planned")


## Rounds until the Walker's team casts its Level IV at a foe that only defends, so
## that nothing costs it a charge.
func _rounds_to_finale(front: String, extra: Array) -> int:
	var rules := _fresh([_unit(0, front, 0, 2, {"extra_spells": extra}), _unit(0, WALKER, 2, 2),
		_unit(1, HUMILITY, 0, 2)])
	while rules.round_number <= 10:
		var id := rules.begin_turn()
		if id == -1:
			break
		if rules.fighter(id)["team"] == 1:
			rules.act(id, Rules.ACTION_DEFEND, null)
			continue
		var choice := AI.choose(rules, id)
		if choice["move"] != Rules.HERE:
			rules.move(id, choice["move"])
		if choice["action"] == FINALE:
			return rules.round_number
		rules.act(id, choice["action"], choice["aim"])
	return 99


func _check_sharing() -> void:
	var alone := _rounds_to_finale(HUMILITY, [])
	var shared := _rounds_to_finale(LILY, LOW_WOOD)
	print("FORMATION_AI a clear climb: Level IV in round %d alone, in round %d with a teammate" % [alone, shared])
	_require(shared < alone, "two sharing Wood need %d rounds to a Level IV, one alone %d" % [shared, alone])

	# Barricade changes nobody's HP. The Tender, who knows no Level IV, casts it when
	# three more gain from the charge, and hits when only it would. Nobody here knows
	# a Level IV.
	for mates: Array in [[LOW_WOOD, true], [[], false]]:
		var more := {"extra_spells": mates[0]}
		var rules := _fresh([_unit(0, LILY, 0, 2, {"extra_spells": ["Barricade"]}), _unit(0, CAT, 0, 1, more),
			_unit(0, WIZARD, 2, 1, more), _unit(0, SNOW, 0, 3, more), _unit(1, LILY, 0, 1),
			_unit(1, LILY, 0, 2), _unit(1, LILY, 0, 3), _unit(1, LILY, 2, 2)])
		var action: String = _ask(rules, 0)["action"]
		_require((action == "Barricade") == mates[1], "with %s sharing Wood the Tender chose %s" % [
			"three" if mates[1] else "nobody", action])


# --- Battles ---


## The pool's default team against the plan's enemies.
func _roster(with_summons: bool) -> Array:
	var out := team_a.duplicate(true)
	var monster_kit := {}
	if with_summons:
		out[0]["extra_spells"] = [MONSTER_SPELL]
		out[2]["extra_spells"] = [TURRET_SPELL]
		monster_kit = {"extra_spells": [MONSTER_SPELL]}
	out.append_array([_unit(1, LILY, 0, 2), _unit(1, SNOW, 0, 1), _unit(1, MEGIDOS, 0, 3, monster_kit), _unit(1, KRAKEN, 2, 2)])
	return out


## One battle. `sides` holds an order, or RANDOM, for each team.
func _play(seed_value: int, sides: Array, with_summons: bool, watch: bool = false, roster: Array = []) -> Dictionary:
	var rules := _fresh(roster.duplicate(true) if not roster.is_empty() else _roster(with_summons), TABLE if with_summons else {}, seed_value)
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_value + 1000
	var out := {"rules": rules, "log": [], "used": {}, "fell": 0, "turns": 0, "steps": 0, "returns": 0,
		"rows": {}, "finale": [0, 0], "casts": [0, 0], "ready": [0, 0]}
	var left := {}
	while rules.round_number <= ROUND_LIMIT:
		var id := rules.begin_turn()
		if id == -1:
			break
		var team: int = rules.fighter(id)["team"]
		var side: String = sides[team]
		out["ready"][team] += 1 if rules.can_use(id, FINALE) else 0
		var choice := _random_choice(rules, id, pick)
		if side != RANDOM:
			var before := _state(rules) if watch else ""
			var started := Time.get_ticks_usec()
			choice = AI.choose(rules, id, side)
			var took := (Time.get_ticks_usec() - started) / 1000.0
			for again in 3:
				if took <= LIMIT_MS:
					break
				# The computer may have been busy with something else.
				started = Time.get_ticks_usec()
				AI.choose(rules, id, side)
				took = minf(took, (Time.get_ticks_usec() - started) / 1000.0)
			times.append(took)
			slowest = maxf(slowest, times[-1])
			if watch:
				_require(_state(rules) == before, "seed %d: choosing changed the battle" % seed_value)
				_require(AI.choose(rules, id, side) == choice, "seed %d: asking twice gave two answers" % seed_value)
		var tile: Vector2i = rules.fighter(id)["tile"]
		if choice["move"] != Rules.HERE:
			_require(rules.legal_moves(id).has(choice["move"]), "seed %d: illegal step %s" % [seed_value, choice])
			out["log"].append(rules.move(id, choice["move"]))
			if side != RANDOM:
				out["steps"] += 1
				out["returns"] += 1 if left.get(id) == choice["move"] else 0
			left[id] = tile
		else:
			left.erase(id)
		_require(rules.actions_for(id).has(choice["action"]), "seed %d: illegal action %s" % [seed_value, choice])
		var aims := rules.legal_aims(id, choice["action"])
		_require(aims.has(choice["aim"]), "seed %d: illegal aim %s" % [seed_value, choice])
		if side != RANDOM:
			_tally(out, rules, id)
			if rules.target_kind(choice["action"]) == Rules.TARGET_FOE and side != AI.ORDER_ANY and not rules.is_turret(id):
				var hps := aims.map(func(foe: int) -> int: return int(rules.fighter(foe)["hp"]))
				_require(int(rules.fighter(choice["aim"])["hp"]) == (hps.min() if side == AI.ORDER_WEAKEST else hps.max()),
					"seed %d: the order %s was not followed" % [seed_value, side])
		if choice["action"] == FINALE:
			out["casts"][team] += 1
			if out["finale"][team] == 0:
				out["finale"][team] = rules.round_number
		var events := rules.act(id, choice["action"], choice["aim"])
		_require(not events.is_empty(), "seed %d: %s was refused" % [seed_value, choice])
		out["log"].append(events)
		for event in events:
			out["used"][event["kind"]] = true
			if event["kind"] == Rules.EVENT_DOWN and out["fell"] == 0 and not rules.is_summon(event["target"]):
				out["fell"] = rules.round_number
	return out


func _tally(out: Dictionary, rules: Rules, id: int) -> void:
	if rules.is_summon(id):
		return
	var unit := rules.fighter(id)
	var rows: Dictionary = out["rows"]
	if not rows.has(unit["archetype"]):
		rows[unit["archetype"]] = [0, 0, 0]
	rows[unit["archetype"]][unit["tile"].x] += 1
	out["turns"] += 1


func _random_choice(rules: Rules, id: int, pick: RandomNumberGenerator) -> Dictionary:
	var moves := rules.legal_moves(id)
	var move := Rules.HERE
	if not moves.is_empty() and pick.randf() < 0.5:
		move = moves[pick.randi() % moves.size()]
	var actions := rules.actions_for(id)
	var action := actions[pick.randi() % actions.size()]
	var aims := rules.legal_aims(id, action, move)
	return {"move": move, "action": action, "aim": aims[pick.randi() % aims.size()]}


func _check_battles(set_up: String) -> void:
	var order: String = SET_UPS[set_up][0]
	var with_summons: bool = SET_UPS[set_up][1]
	var seeds := SEEDS if order == AI.ORDER_ANY else ORDER_SEEDS
	var rounds: Array[int] = []
	var falls: Array[int] = []
	var wins := [0, 0, 0]
	var used := {}
	var sums := {"turns": 0, "steps": 0, "returns": 0}
	var rows := {}
	for seed_value in range(1, seeds + 1):
		var played := _play(seed_value, [order, AI.ORDER_ANY], with_summons, seed_value <= WATCHED)
		rounds.append(played["rules"].round_number)
		falls.append(played["fell"])
		wins[played["rules"].winner()] += 1
		used.merge(played["used"])
		for key: String in sums:
			sums[key] += played[key]
		for archetype: String in played["rows"]:
			if not rows.has(archetype):
				rows[archetype] = [0, 0, 0]
			for row in 3:
				rows[archetype][row] += played["rows"][archetype][row]
	rounds.sort()
	falls.sort()
	print("FORMATION_AI %s: %d seeds, rounds 5%% %d, median %d, 95%% %d, longest %d; first fall median %d, in round 1 %d; wins A %d, B %d, none %d; %d steps in %d turns, %d straight back; rows %s" % [
		set_up, seeds, rounds[seeds / 20], rounds[seeds / 2], rounds[seeds * 19 / 20], rounds[-1],
		falls[seeds / 2], falls.count(1), wins[0], wins[1], wins[2], sums["steps"], sums["turns"],
		sums["returns"], rows])
	_require(wins[2] == 0, "%s: %d battles did not end" % [set_up, wins[2]])
	_require(sums["returns"] * 50 <= sums["turns"], "%s: units step to and fro" % set_up)
	_require(rows["striker"][0] * 2 > rows["striker"][0] + rows["striker"][1] + rows["striker"][2],
		"%s: strikers hide" % set_up)
	if not with_summons:
		var inside := rounds.filter(func(count: int) -> bool: return count >= 4 and count <= 10).size()
		_require(inside * 100 > seeds * 60, "%s: battles do not mostly last 4 to 10 rounds" % set_up)
		_require(falls.count(1) * 2 < seeds, "%s: somebody usually falls in round 1" % set_up)
	if with_summons:
		_require(used.has(Rules.EVENT_SUMMON), "%s: nobody summoned" % set_up)
	if set_up != "with summons":
		return
	_require(var_to_str(_play(11, [AI.ORDER_ANY, AI.ORDER_ANY], true)["log"])
		== var_to_str(_play(11, [AI.ORDER_ANY, AI.ORDER_ANY], true)["log"]), "seed 11 did not replay")
	_require(var_to_str(_play(11, [AI.ORDER_ANY, AI.ORDER_ANY], true)["log"])
		!= var_to_str(_play(12, [AI.ORDER_ANY, AI.ORDER_ANY], true)["log"]), "two seeds gave one battle")


func _check_random_a() -> void:
	_check_random(0)


func _check_random_b() -> void:
	_check_random(1)


func _check_random(side: int) -> void:
	var sides := [RANDOM, RANDOM]
	sides[side] = AI.ORDER_ANY
	var won := 0
	for seed_value in range(1, RANDOM_SEEDS + 1):
		won += 1 if _play(seed_value, sides, false)["rules"].winner() == side else 0
	print("FORMATION_AI as %s against random play: %d of %d" % ["AB"[side], won, RANDOM_SEEDS])
	_require(won * 100 >= RANDOM_SEEDS * 85, "as %s the AI won only %d" % ["AB"[side], won])


## One entry of SHARED as a team's roster.
func _shared_team(team: int, kind: String) -> Array:
	var kits: Array = SHARED[kind]
	return [_unit(team, WALKER, 2, 2), _unit(team, kits[0], 0, 2, {"extra_spells": kits[1]}),
		_unit(team, WIZARD, 2, 1, {"extra_spells": kits[2]}), _unit(team, CAT, 0, 1, {"extra_spells": kits[3]})]


## What sharing does to a battle. The numbers are for judging; what is required is that
## every battle ends and that a ready Level IV is spent.
func _check_shared_team(kind: String) -> void:
	for against: String in ["the enemies", "its copy"]:
		var roster := _shared_team(0, kind)
		if against == "its copy":
			roster.append_array(_shared_team(1, kind))
		else:
			roster.append_array(_roster(false).filter(func(unit: Dictionary) -> bool: return unit["team"] == 1))
		var rounds: Array[int] = []
		var wins := [0, 0, 0]
		var firsts: Array[int] = []
		var casts := 0
		var ready := 0
		# In a mirror match both teams are what is measured.
		var teams := [0, 1] if against == "its copy" else [0]
		for seed_value in range(1, SHARE_SEEDS + 1):
			var played := _play(seed_value, [AI.ORDER_ANY, AI.ORDER_ANY], false, false, roster)
			rounds.append(played["rules"].round_number)
			wins[played["rules"].winner()] += 1
			for team: int in teams:
				casts += played["casts"][team]
				ready += played["ready"][team]
				if played["finale"][team] > 0:
					firsts.append(played["finale"][team])
		rounds.sort()
		firsts.sort()
		var sides := SHARE_SEEDS * teams.size()
		print("FORMATION_AI sharing Wood, %s, against %s: %d battles; first Level IV median round %s, earliest %s, in round 1 %d, in round 2 %d, cast by %d of %d teams; %.2f a battle and team, on %d of %d turns with it ready; rounds median %d, 95%% %d; wins A %d, B %d, none %d" % [
			kind, against, SHARE_SEEDS, firsts[firsts.size() / 2] if firsts else "-", firsts[0] if firsts else "-",
			firsts.count(1), firsts.count(2), firsts.size(), sides, float(casts) / sides, casts, ready,
			rounds[SHARE_SEEDS / 2], rounds[SHARE_SEEDS * 19 / 20], wins[0], wins[1], wins[2]])
		_require(wins[2] == 0, "sharing, %s: %d battles did not end" % [kind, wins[2]])
		_require(casts * 100 >= ready * SPENT_PERCENT, "sharing, %s, against %s: a ready Level IV was cast on %d of %d turns" % [
			kind, against, casts, ready])


func _require(condition: bool, message: String) -> void:
	if not condition and failures.size() < 60:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print(MARKER_OK)
		quit(0)
		return
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(1)
