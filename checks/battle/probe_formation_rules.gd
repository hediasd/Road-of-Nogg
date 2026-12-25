## The formation battle's rules, headless: every rule on a built position, the
## edge cases, and seeded battles of random legal choices.
##
## 1. SETUP. A roster is built at its Level; a bad roster or table is refused.
##    Extra spells are grouped as `FormationPool` groups them, and can be cast.
## 2. ROWS. Strikes and spell power follow archetype and row.
## 3. REACH. Own and neighbouring lanes, then the nearest with a foe; melee takes
##    the foremost, ranged the rearmost.
## 4. SHAPES. Any tile can be aimed at, also an empty one; shares; no friendly
##    fire; heals and effects are not shared down; caster-placed shapes.
## 5. STEP. Once, before acting, onto an empty neighbour, and undoable.
## 6. ORDER. SPD, then row, then id.
## 7. PUSH. Back one tile if it exists and is empty; never a turret; also onto a
##    tile freed earlier, or in the same action.
## 8. SUMMONS. Limits, first turn, turret and monster, leaving, ids, winner.
## 9. CATALOG. Climb, Level IV, cooldowns, matchups and Defend still hold.
##    SHARED BARS. A team has one bar per element: everyone with it climbs it, spends it
##    and has its bonus; an action costs it one charge at most.
## 10. FORECAST. It rolls nothing, changes nothing and matches what happens.
## 11. VIEW. The rows carry what the action window draws.
## 12. BATTLES. Seeded random battles hold the invariants, end and replay.
## 13. REPLAY. A moment replays to the same battle; a unit stood ready can cast
##    everything it knows.

extends SceneTree

const Rules = preload("res://battle/formation/FormationRules.gd")
const Grid = preload("res://battle/formation/FormationGrid.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const AI = preload("res://battle/formation/FormationAI.gd")

const MARKER_OK := "FORMATION_RULES_OK"
const MARKER_FAIL := "FORMATION_RULES_FAILURE"
const SEEDS := 200
const ROUND_LIMIT := 120

const WALKER := "Walker of the Woods"
const HEALER := "Healer Mage"
const CAT := "Paper Cat"
const WIZARD := "Polar Weather Wizard"
const LILY := "Lilypad Tender"
const SNOW := "Snowzilla"
const MEGIDOS := "Megidos"
const KRAKEN := "Kraken Summoner"

## Catalog spells turned into summons for this probe only.
const TURRET_SPELL := "Ice Statue"
const MONSTER_SPELL := "Pillar"
const TABLE := {
	TURRET_SPELL: {"SUMMON": {"MONSTER": "Humility", "BEHAVIOUR": "turret",
		"TEXTURE": "res://assets/textures/Ice Golem.png", "FRAME": [0, 1, 2, 3]}},
	MONSTER_SPELL: {"SUMMON": {"MONSTER": MEGIDOS, "BEHAVIOUR": "monster"}},
}

var failures: Array[String] = []


func _init() -> void:
	_check_setup()
	_check_extra_spells()
	_check_rows()
	_check_reach()
	_check_shapes()
	_check_step()
	_check_order()
	_check_push()
	_check_summon_limits()
	_check_summon_turns()
	_check_summon_leaving()
	_check_catalog_rules()
	_check_shared_bars()
	_check_forecast()
	_check_view()
	_check_battles()
	_check_replay()
	_finish()


# --- Helpers ---


func _unit(team: int, monster: String, depth: int, lane: int, more: Dictionary = {}) -> Dictionary:
	var entry := {"label": "%d%s" % [team, monster.left(1)], "team": team, "monster": monster,
		"tile": Vector2i(depth, lane)}
	entry.merge(more, true)
	return entry


## Rules on a built position, without the spread of rolled numbers.
func _fresh(roster: Array, table: Dictionary = {}, seed_value: int = 7) -> Rules:
	var rules := Rules.new()
	_require(rules.setup(roster, seed_value, table), "setup refused %s" % [roster])
	rules.variance = 0.0
	return rules


## One act on a turn handed to `id` outside the round order.
func _act(rules: Rules, id: int, action: String, aim: Variant = null) -> Array[Dictionary]:
	rules._open_turn(id)
	return rules.act(id, action, aim)


func _kinds(events: Array[Dictionary]) -> Array:
	var out := []
	for event in events:
		out.append(event["kind"])
	return out


func _targets(events: Array[Dictionary], kind: String) -> Array:
	var out := []
	for event in events:
		if event["kind"] == kind:
			out.append(event["target"])
	return out


func _has_crit(events: Array[Dictionary]) -> bool:
	return events.any(func(event: Dictionary) -> bool: return event["crit"])


func _state(rules: Rules) -> String:
	var kept := []
	for id in rules.fighters.size():
		kept.append([rules.charges(id), rules._basic_cooldowns[id], rules._monsters[id].spell_cooldowns])
	return var_to_str([rules.fighters, kept, rules.rng.state, rules.current_id, rules.round_number,
		rules._queue, rules._acted, rules._stepped_from])


# --- Checks ---


func _check_setup() -> void:
	var rules := _fresh([_unit(0, SNOW, 0, 1, {"level": 5, "texture": "kept"}), _unit(1, SNOW, 2, 4)])
	var high := rules.fighter(0)
	var low := rules.fighter(1)
	_require(high["hp"] == high["max_hp"] and low["max_hp"] == 28 * Rules.HP_SCALE, "Level 1 HP is %s" % low["max_hp"])
	_require(high["max_hp"] > low["max_hp"] and high["atk"] > low["atk"], "Level 5 has the stats of Level 1")
	_require(high["texture"] == "kept" and high["id"] == 0 and high["summoner"] == -1 and high["summon"] == 1
		and high["archetype"] == "striker", "unit 0 is %s" % high)
	var foe := _unit(1, SNOW, 0, 0)
	var cat := _unit(0, CAT, 0, 0)
	var bad := {
		"a shared tile": [[foe, foe, cat], {}],
		"a tile off the grid": [[foe, _unit(0, CAT, 3, 0)], {}],
		"one team only": [[foe], {}],
		"an unknown monster": [[foe, _unit(0, "Nobody", 0, 0)], {}],
		"an unknown extra spell": [[foe, _unit(0, CAT, 0, 0, {"extra_spells": ["Nothing"]})], {}],
		"an unknown summon": [[foe, cat], {"Pillar": {"SUMMON": {"MONSTER": "Nobody", "BEHAVIOUR": "turret"}}}],
		"an unknown behaviour": [[foe, cat], {"Pillar": {"SUMMON": {"MONSTER": CAT, "BEHAVIOUR": "pet"}}}],
		"an unknown shape": [[foe, cat], {"Chill": {"SHAPE": "star"}}],
	}
	for what: String in bad:
		var refused := Rules.new()
		_require(not refused.setup(bad[what][0], 1, bad[what][1]) and refused.fighters.is_empty()
			and refused.begin_turn() == -1, "setup took %s" % what)


func _names(sets: Array) -> Array:
	var out := []
	for spell_set: Dictionary in sets:
		var names := []
		for spell: Dictionary in spell_set["spells"]:
			names.append(spell["name"])
		out.append(names)
	return out


func _check_extra_spells() -> void:
	var pool := Pool.new()
	_require(pool.load_file(), "the pool did not load")
	# The same grouping as the selection screen, for spells that join a set, open
	# one, and follow one that was just opened.
	for slot in pool.size():
		var entry: Dictionary = pool.roster([slot])[0]
		var shown: Array = pool.info(slot)["sets"]
		# Those the pool gives it are shown already.
		var extras: Array = entry["extra_spells"].duplicate()
		for spell_name in ["Pillar", "Ice Plume", "Wicker Man", "Earth Spike", "Empower", "Think"]:
			if not _names(shown).any(func(names: Array) -> bool: return names.has(spell_name)):
				extras.append(spell_name)
		for spell_name in extras.slice(entry["extra_spells"].size()):
			Pool._add_extra(shown, Pool._spell_info(spell_name))
		entry["extra_spells"] = extras
		var rules := _fresh([entry, _unit(1, SNOW, 0, 0)])
		_require(_names(rules.spell_sets(0)) == _names(shown), "%s has sets %s, the screen shows %s"
			% [entry["monster"], _names(rules.spell_sets(0)), _names(shown)])
		for spell_name in extras:
			_require(rules.can_use(0, spell_name), "%s cannot cast its extra %s" % [entry["monster"], spell_name])
	var cat := _fresh([_unit(0, CAT, 0, 0, {"extra_spells": ["Pillar", "Steel Blade"]}), _unit(1, SNOW, 0, 0)])
	_require(cat.fighter(0)["elements"] == ["steel", "fire"], "an extra spell changed the shown elements")
	var blades := 0
	for names: Array in _names(cat.spell_sets(0)):
		blades += names.count("Steel Blade")
	_require(blades == 1, "a spell already known was added again")
	var bar: String = cat.spell_info(0, "Pillar")["bar"]
	_act(cat, 0, "Pillar")
	_require(cat.charges(0).get(bar, -1) == 1, "an extra spell's own bar did not charge: %s" % cat.charges(0))


func _check_rows() -> void:
	var rows := {
		MEGIDOS: [[3, 2, 1], [1.0, 1.0, 1.0]],
		LILY: [[2, 1, 1], [1.0, 1.0, 1.0]],
		WIZARD: [[1, 1, 1], [0.75, 1.0, 1.25]],
		HEALER: [[1, 1, 1], [0.75, 1.0, 1.25]],
	}
	for monster: String in rows:
		for depth in 3:
			var want: int = rows[monster][0][depth]
			var rules := _fresh([_unit(0, monster, depth, 2), _unit(1, LILY, 0, 2)])
			_require(rules.strikes(0) == want and is_equal_approx(rules.spell_power(0), rows[monster][1][depth]),
				"%s in row %d: %d strikes, power %s" % [monster, depth, rules.strikes(0), rules.spell_power(0)])
			var last_index := -1
			var struck := 0
			for event in _act(rules, 0, Rules.ACTION_PUNCH, 1):
				if event["kind"] in [Rules.EVENT_HIT, Rules.EVENT_MISS]:
					struck += 1
					last_index = event["strike"]
			_require(struck == want and last_index == want - 1, "%s in row %d struck %d times" % [monster, depth, struck])
	# A controller's spell and a leader's heal, by row, as they land.
	var hits := []
	var heals := []
	for depth in 3:
		var rules := _fresh([_unit(0, WIZARD, depth, 2), _unit(0, HEALER, depth, 1), _unit(1, MEGIDOS, 0, 2)])
		rules._monsters[0].luck = 0
		hits.append(float(_act(rules, 0, "Ice Plume", 2)[0]["amount"]))
		heals.append(float(_act(rules, 1, "Mending", 0)[0]["amount"]))
	for amounts: Array in [hits, heals]:
		_require(absf(amounts[0] / amounts[1] - 0.75) < 0.01 and absf(amounts[2] / amounts[1] - 1.25) < 0.01,
			"spell power by row came to %s" % [amounts])
	# Strikes left over when the target falls are lost.
	var rules := _fresh([_unit(0, CAT, 0, 2), _unit(1, MEGIDOS, 0, 2), _unit(1, MEGIDOS, 1, 2)])
	rules.fighter(1)["hp"] = 1
	var events := _act(rules, 0, Rules.ACTION_PUNCH, 1)
	_require(_kinds(events).count(Rules.EVENT_HIT) == 1 and events.back()["kind"] == Rules.EVENT_DOWN
		and rules.fighter(2)["hp"] == rules.fighter(2)["max_hp"], "strikes went on past a fall: %s" % [_kinds(events)])


func _check_reach() -> void:
	# Wizard in lane 2; foes: lane 1 front and back, lane 2 middle, lane 4 front.
	var rules := _fresh([_unit(0, WIZARD, 2, 2), _unit(1, SNOW, 0, 1), _unit(1, SNOW, 2, 1),
		_unit(1, SNOW, 1, 2), _unit(1, SNOW, 0, 4)])
	_require(rules.legal_aims(0, Rules.ACTION_PUNCH) == [1, 3], "melee reaches %s" % [rules.legal_aims(0, Rules.ACTION_PUNCH)])
	_require(rules.legal_aims(0, "Ice Punch") == [1, 3], "a RANGE 1 spell is not melee")
	_require(rules.legal_aims(0, "Ice Plume") == [2, 3], "ranged reaches %s" % [rules.legal_aims(0, "Ice Plume")])
	var other := rules.legal_aims(0, Rules.ACTION_PUNCH, Vector2i(0, 3))
	_require(other == [3, 4], "reach from another tile is %s" % [other])
	# Far lanes: the nearest with a foe, and both when equally near.
	rules = _fresh([_unit(0, WIZARD, 2, 0), _unit(1, SNOW, 0, 3), _unit(1, SNOW, 0, 4)])
	_require(rules.legal_aims(0, Rules.ACTION_PUNCH) == [1], "over empty lanes it reaches the wrong foes")
	rules = _fresh([_unit(0, WIZARD, 2, 2), _unit(1, SNOW, 0, 0), _unit(1, SNOW, 2, 4)])
	_require(rules.legal_aims(0, Rules.ACTION_PUNCH) == [1, 2], "two lanes equally near gave the wrong foes")
	# An illegal aim changes nothing, and the fallen do not block.
	rules = _fresh([_unit(0, WIZARD, 0, 2), _unit(1, SNOW, 0, 2), _unit(1, SNOW, 2, 2)])
	rules._open_turn(0)
	var before := _state(rules)
	_require(rules.act(0, Rules.ACTION_PUNCH, 2).is_empty() and rules.act(0, Rules.ACTION_PUNCH, 0).is_empty()
		and rules.act(0, "Ice Plow", 1).is_empty() and rules.act(0, Rules.ACTION_DEFEND, 1).is_empty()
		and rules.act(1, Rules.ACTION_DEFEND).is_empty() and before == _state(rules), "an illegal aim was taken")
	rules.fighter(1)["hp"] = 0
	_require(rules.legal_aims(0, Rules.ACTION_PUNCH) == [2], "a fallen foe still blocks")
	# Heals reach any ally, the caster included.
	rules = _fresh([_unit(0, HEALER, 0, 0), _unit(0, CAT, 2, 4), _unit(1, SNOW, 0, 0)])
	_require(rules.legal_aims(0, "Mending") == [0, 1] and rules.aim_team(0, "Mending") == 0, "Mending reaches the wrong allies")


func _check_shapes() -> void:
	# Holy Cross (cross) at (1, 2): foes on the aim, before it, and outside.
	var rules := _fresh([_unit(0, HEALER, 1, 2), _unit(0, CAT, 1, 1), _unit(1, MEGIDOS, 1, 2),
		_unit(1, MEGIDOS, 0, 2), _unit(1, MEGIDOS, 2, 4)])
	_require(rules.aim_kind("Holy Cross") == Rules.AIM_TILE and rules.legal_aims(0, "Holy Cross").size() == 15
		and rules.aim_team(0, "Holy Cross") == 1, "Holy Cross cannot be aimed everywhere")
	var landing := rules.affected(0, "Holy Cross", Vector2i(1, 2))
	_require(landing["tiles"] == Grid.tiles("cross", Vector2i(1, 2)) and landing["targets"] == [3, 2], "Holy Cross lands on %s" % landing)
	var full := rules._blow(0, 2, 4, "light", 1.0)
	var events := _act(rules, 0, "Holy Cross", Vector2i(1, 2))
	_require(_targets(events, Rules.EVENT_HIT) == [3, 2]
		and events[0]["amount"] == int(round(full * Rules.SHAPE_SHARES["cross"])), "Holy Cross: %s, a full hit is %s" % [events, full])
	_require(rules.fighter(1)["hp"] == rules.fighter(1)["max_hp"], "a shape hurt an ally")
	events = _act(rules, 0, "Holy Cross", Vector2i(2, 0))
	_require(_kinds(events) == [Rules.EVENT_EMPTY] and events[0]["target"] == -1, "a shape on nobody: %s" % [events])
	for shape: String in Grid.SHAPES:
		_require(Rules.SHAPE_SHARES.has(shape) and Rules.SHAPE_WORDS.has(shape), "no share or word for %s" % shape)
	# Aimed at the caster's own side, healing whole amounts.
	var opening := "Opening of the Third Sanctuary"
	rules = _fresh([_unit(0, "Warden of the Dunes", 2, 2), _unit(0, CAT, 1, 1), _unit(1, SNOW, 1, 2)])
	events = _act(rules, 0, opening, Vector2i(1, 2))
	var whole := int(round(rules._mend(0, rules._find_spell(0, opening), Rules.HERE)))
	_require(_targets(events, Rules.EVENT_HEAL) == [1, 0] and events[0]["amount"] == whole and events[1]["amount"] == whole,
		"%s: %s" % [opening, events])
	# Around the caster: Gather heals those beside it, Ooze Shield reports each.
	rules = _fresh([_unit(0, KRAKEN, 0, 0, {"extra_spells": ["Gather", "Chill"]}), _unit(0, CAT, 1, 1),
		_unit(0, CAT, 2, 2), _unit(1, SNOW, 2, 0), _unit(1, SNOW, 0, 1)])
	_require(rules.aim_kind("Ooze Shield") == Rules.AIM_NONE and rules.legal_aims(0, "Ooze Shield") == [null], "Ooze Shield wants an aim")
	events = _act(rules, 0, "Ooze Shield")
	_require(_kinds(events) == [Rules.EVENT_EFFECT, Rules.EVENT_EFFECT] and _targets(events, Rules.EVENT_EFFECT) == [0, 1],
		"Ooze Shield: %s" % [events])
	_require(_targets(_act(rules, 0, "Gather"), Rules.EVENT_HEAL) == [0, 1], "Gather reached the wrong allies")
	# From another tile the caster brings its shape along, and is in it.
	_require(rules.affected(0, "Gather", null, Vector2i(1, 0))["targets"] == [0, 1]
		and rules.affected(0, "Gather", null, Vector2i(0, 4))["targets"] == [0], "Gather from another tile")
	# Chill takes the lane facing the caster.
	_require(_targets(_act(rules, 0, "Chill"), Rules.EVENT_HIT) == [3], "Chill left the caster's lane")


func _check_step() -> void:
	var rules := _fresh([_unit(0, CAT, 0, 0), _unit(0, CAT, 0, 1), _unit(1, SNOW, 1, 0)])
	rules._open_turn(0)
	_require(rules.legal_moves(0) == [Vector2i(1, 0)], "legal steps are %s" % [rules.legal_moves(0)])
	_require(rules.legal_moves(1).is_empty() and rules.move(1, Vector2i(1, 1)).is_empty()
		and rules.move(0, Vector2i(0, 1)).is_empty() and rules.move(0, Vector2i(2, 0)).is_empty()
		and rules.fighter(0)["tile"] == Vector2i(0, 0), "an illegal step was taken")
	_require(not rules.can_undo_move(0) and rules.undo_move(0).is_empty(), "there was nothing to undo")
	var events := rules.move(0, Vector2i(1, 0))
	_require(_kinds(events) == [Rules.EVENT_MOVE] and events[0]["from"] == Vector2i(0, 0) and events[0]["to"] == Vector2i(1, 0)
		and rules.unit_at(0, Vector2i(1, 0)) == 0 and rules.unit_at(0, Vector2i(0, 0)) == -1, "the step: %s" % [events])
	_require(rules.legal_moves(0).is_empty() and rules.current_id == 0, "a second step was allowed")
	events = rules.undo_move(0)
	_require(events[0]["to"] == Vector2i(0, 0) and rules.fighter(0)["tile"] == Vector2i(0, 0)
		and rules.legal_moves(0) == [Vector2i(1, 0)], "undo: %s" % [events])
	rules.move(0, Vector2i(1, 0))
	_require(not rules.act(0, Rules.ACTION_DEFEND).is_empty() and not rules.can_undo_move(0)
		and rules.undo_move(0).is_empty() and rules.legal_moves(0).is_empty()
		and rules.act(0, Rules.ACTION_DEFEND).is_empty(), "the turn went on after acting")


func _check_order() -> void:
	# The Cat has SPD 5; the others tie on 3.
	var rules := _fresh([_unit(0, SNOW, 2, 0), _unit(0, MEGIDOS, 1, 1), _unit(0, CAT, 2, 2),
		_unit(1, SNOW, 1, 0), _unit(1, LILY, 0, 0)])
	var order := []
	for turn in 5:
		var id := rules.begin_turn()
		order.append(id)
		rules.act(id, Rules.ACTION_DEFEND)
	_require(order == [2, 4, 1, 3, 0] and rules.round_number == 1, "the order is %s" % [order])
	_require(rules.begin_turn() == 2 and rules.round_number == 2 and not rules.fighter(2)["defending"]
		and rules.fighter(4)["defending"], "Defend did not last until the own next turn")


## Unit 0 acts on unit 1, on fresh rules with one seed after another, until it
## crits. The units in `fallen` are down from the start. Returns the last events.
func _crit(roster: Array, action: String = Rules.ACTION_PUNCH, fallen: Array = []) -> Array[Dictionary]:
	for seed_value in range(1, 400):
		var rules := _fresh(roster, {}, seed_value)
		for id: int in fallen:
			rules.fighter(id)["hp"] = 0
		var events := _act(rules, 0, action, 1)
		if _has_crit(events):
			var pushed: bool = events.back()["kind"] == Rules.EVENT_PUSH
			_require(pushed == (rules.fighter(1)["tile"] != roster[1]["tile"]), "the push and the tile disagree")
			return events
	_require(false, "no crit in 400 seeds")
	return []


func _check_push() -> void:
	var stalker := _unit(0, "Samarkand Stalker", 0, 2)
	var front := _unit(1, LILY, 0, 2)
	var behind := _unit(1, LILY, 1, 2)
	for action in [Rules.ACTION_PUNCH, "Pyre Blast"]:
		var events := _crit([stalker, front], action)
		_require(_kinds(events).count(Rules.EVENT_PUSH) == 1 and events.back()["from"] == Vector2i(0, 2)
			and events.back()["to"] == Vector2i(1, 2), "%s crit without a push: %s" % [action, events])
	_require(not _kinds(_crit([stalker, _unit(1, LILY, 2, 2)])).has(Rules.EVENT_PUSH), "pushed off the grid")
	_require(not _kinds(_crit([stalker, front, behind])).has(Rules.EVENT_PUSH), "pushed onto another unit")
	_require(_kinds(_crit([stalker, front, behind], Rules.ACTION_PUNCH, [2])).has(Rules.EVENT_PUSH), "a fallen unit still blocks the push")
	# Not without a crit, nor by a shape's crit.
	var calm := _fresh([_unit(0, HEALER, 0, 2), front])
	_require(_kinds(_act(calm, 0, Rules.ACTION_PUNCH, 1)).count(Rules.EVENT_PUSH) == 0, "pushed without a crit")
	var crits := 0
	for seed_value in range(1, 200):
		var nova := _fresh([_unit(0, "Night Hunter Panther", 0, 2), front], {}, seed_value)
		var events := _act(nova, 0, "Dark Nova", Vector2i(0, 2))
		crits += int(_has_crit(events))
		_require(not _kinds(events).has(Rules.EVENT_PUSH), "a shape's crit pushed")
	_require(crits > 0, "Dark Nova never crit")
	# A tile freed in the same action: the summon behind leaves with its
	# summoner, and only then is the push tried.
	var rules := _fresh([stalker, _unit(1, SNOW, 0, 4), front], TABLE)
	_act(rules, 1, TURRET_SPELL, Vector2i(1, 2))
	rules.fighter(1)["hp"] = 0
	var settled: Array[Dictionary] = []
	rules._settle(settled, 0, 2)
	_require(_kinds(settled) == [Rules.EVENT_LEAVE, Rules.EVENT_PUSH] and rules.fighter(2)["tile"] == Vector2i(1, 2),
		"a push onto a tile just freed: %s" % [settled])
	# Turrets hold their ground.
	rules = _fresh([stalker, _unit(1, SNOW, 0, 4)], TABLE)
	_act(rules, 1, TURRET_SPELL, Vector2i(0, 2))
	settled = []
	rules._settle(settled, 0, 2)
	_require(settled.is_empty() and rules.fighter(2)["tile"] == Vector2i(0, 2), "a turret was pushed")


func _check_summon_limits() -> void:
	var foe := _unit(1, LILY, 0, 0)
	var rules := _fresh([_unit(0, SNOW, 0, 0, {"extra_spells": [MONSTER_SPELL]}), _unit(0, SNOW, 0, 1),
		_unit(0, SNOW, 0, 2), foe], TABLE)
	var aims := rules.legal_aims(0, TURRET_SPELL)
	_require(rules.aim_kind(TURRET_SPELL) == Rules.AIM_TILE and rules.aim_team(0, TURRET_SPELL) == 0
		and aims.size() == 12 and not aims.has(Vector2i(0, 1)), "a summon may go to %s" % [aims])
	_require(rules.legal_aims(0, TURRET_SPELL, Vector2i(1, 0)).has(Vector2i(0, 0)), "from another tile the own one is free")
	rules._open_turn(0)
	_require(rules.act(0, TURRET_SPELL, Vector2i(0, 1)).is_empty(), "a summon onto a taken tile")
	var events := rules.act(0, TURRET_SPELL, Vector2i(1, 0))
	_require(_kinds(events) == [Rules.EVENT_SUMMON] and events[0]["target"] == 4 and events[0]["to"] == Vector2i(1, 0),
		"the summon's events: %s" % [events])
	var unit := rules.fighter(4)
	_require(unit["monster"] == "Humility" and unit["summoner"] == 0 and unit["team"] == 0 and rules.is_turret(4)
		and unit["frame"] == Rect2i(0, 1, 2, 3) and unit["texture"].ends_with("Ice Golem.png")
		and unit["max_hp"] == 44 * Rules.HP_SCALE, "the summon is %s" % unit)
	_require(not rules.can_use(0, TURRET_SPELL) and not rules.can_use(0, MONSTER_SPELL)
		and not rules.actions_for(0).has(TURRET_SPELL) and rules.can_use(1, TURRET_SPELL), "the summoner's own limit")
	_act(rules, 1, TURRET_SPELL, Vector2i(1, 1))
	_require(not rules.can_use(2, TURRET_SPELL), "the team's limit")
	rules.fighter(4)["hp"] = 0
	_require(rules.can_use(0, MONSTER_SPELL) and rules.can_use(2, TURRET_SPELL), "a fallen summon still counts")
	var bar: String = rules.spell_info(0, MONSTER_SPELL)["bar"]
	_act(rules, 0, MONSTER_SPELL, Vector2i(2, 0))
	_require(rules.charges(0)[bar] == 1 and rules.fighters.size() == 7 and rules.fighter(6)["label"] == "AS3",
		"a summon spell did not charge its bar, or its unit is wrong")
	# `summon` from the roster; the team's limit still holds.
	rules = _fresh([_unit(0, SNOW, 0, 0, {"summon": 3}), _unit(0, SNOW, 0, 1, {"summon": 0}), foe], TABLE)
	_require(not rules.can_use(1, TURRET_SPELL), "summon 0 may summon")
	_act(rules, 0, TURRET_SPELL, Vector2i(1, 0))
	_require(rules.can_use(0, TURRET_SPELL), "summon 3 stopped at one")
	_act(rules, 0, TURRET_SPELL, Vector2i(1, 1))
	_require(not rules.can_use(0, TURRET_SPELL) and rules.summons_of(0) == [3, 4], "more than two in a team")
	# A full side has no tile left.
	var crowd := [foe]
	for tile in Grid.all_tiles():
		crowd.append(_unit(0, SNOW, tile.x, tile.y))
	_require(not _fresh(crowd, TABLE).can_use(1, TURRET_SPELL), "a summon with no empty tile")
	# A summoned monster whose own kit holds a summon spell cannot use it, and
	# the summon spell rests like any other.
	var chain := {"Pyre Blast": {"SUMMON": {"MONSTER": MEGIDOS, "BEHAVIOUR": "monster"}},
		"Wicker Man": {"SUMMON": {"MONSTER": MEGIDOS, "BEHAVIOUR": "monster"}}}
	rules = _fresh([_unit(0, CAT, 0, 0, {"extra_spells": ["Wicker Man"]}), foe], chain)
	_act(rules, 0, "Wicker Man", Vector2i(1, 0))
	_require(rules.can_use(2, "Ember Strike") and not rules.can_use(2, "Pyre Blast"), "a summon can summon")
	_require(rules.spell_info(0, "Wicker Man")["cooldown"] == 5, "a summon spell did not start its cooldown")


func _check_summon_turns() -> void:
	# Round 1: the turret appears. Round 2: it acts, and the monster appears.
	var rules := _fresh([_unit(0, SNOW, 0, 0, {"extra_spells": [MONSTER_SPELL], "summon": 2}), _unit(1, LILY, 0, 3),
		_unit(1, LILY, 0, 4)], TABLE)
	var seen := []
	for turn in 8:
		var id := rules.begin_turn()
		seen.append([rules.round_number, id])
		if id == 0 and rules.round_number == 1:
			rules.act(0, TURRET_SPELL, Vector2i(0, 3))
		elif id == 0 and rules.round_number == 2:
			rules.act(0, MONSTER_SPELL, Vector2i(1, 1))
		elif rules.is_turret(id):
			rules.act(id, Rules.ACTION_PUNCH, 1)
		else:
			rules.act(id, Rules.ACTION_DEFEND)
	_require(seen == [[1, 0], [1, 1], [1, 2], [2, 0], [2, 1], [2, 2], [2, 3], [3, 0]], "the turns were %s" % [seen])
	# The turret: one action, its own lane, the foremost; else it waits.
	rules = _fresh([_unit(0, SNOW, 0, 0), _unit(1, LILY, 2, 3), _unit(1, LILY, 1, 3), _unit(1, LILY, 0, 2)], TABLE)
	_act(rules, 0, TURRET_SPELL, Vector2i(0, 3))
	_require(rules.actions_for(4) == [Rules.ACTION_PUNCH] and rules.legal_aims(4, Rules.ACTION_PUNCH) == [2],
		"the turret may %s at %s" % [rules.actions_for(4), rules.legal_aims(4, Rules.ACTION_PUNCH)])
	rules._open_turn(4)
	_require(rules.legal_moves(4).is_empty() and rules.act(4, Rules.ACTION_DEFEND).is_empty()
		and rules.act(4, Rules.ACTION_WAIT).is_empty(), "the turret moved, defended or waited")
	_require(not rules.act(4, Rules.ACTION_PUNCH, 2).is_empty(), "the turret did not fire")
	rules.fighter(1)["hp"] = 0
	rules.fighter(2)["hp"] = 0
	_require(rules.actions_for(4) == [Rules.ACTION_WAIT] and _kinds(_act(rules, 4, Rules.ACTION_WAIT)) == [Rules.EVENT_WAIT],
		"with no foe in its lane the turret may %s" % [rules.actions_for(4)])
	_require(not rules.can_use(0, Rules.ACTION_WAIT), "a fighter may wait")
	# The monster steps and uses its own spells.
	rules = _fresh([_unit(0, SNOW, 0, 0, {"extra_spells": [MONSTER_SPELL]}), _unit(1, LILY, 0, 3)], TABLE)
	_act(rules, 0, MONSTER_SPELL, Vector2i(1, 1))
	rules._open_turn(2)
	_require(rules.legal_moves(2).size() == 4 and rules.actions_for(2).has("Pyre Blast"), "the monster may %s" % [rules.actions_for(2)])


func _check_summon_leaving() -> void:
	# The summoner falls and its summon is caught in the same shape: it is hit,
	# then leaves; one that falls too goes down and does not leave as well.
	for summon_hp: int in [2000, 1]:
		var blast := _fresh([_unit(0, HEALER, 0, 0), _unit(1, SNOW, 1, 2), _unit(1, LILY, 2, 4)], TABLE)
		_act(blast, 1, TURRET_SPELL, Vector2i(2, 2))
		blast.fighter(1)["hp"] = 1
		blast.fighter(3)["hp"] = summon_hp
		var caught := _act(blast, 0, "Holy Cross", Vector2i(1, 2))
		var want := [Rules.EVENT_HIT, Rules.EVENT_DOWN, Rules.EVENT_HIT,
			Rules.EVENT_DOWN if summon_hp == 1 else Rules.EVENT_LEAVE]
		_require(_kinds(caught) == want and caught.back()["target"] == 3 and not blast.is_alive(3)
			and blast.unit_at(1, Vector2i(2, 2)) == -1, "summoner and summon in one blast: %s" % [caught])
	# Only the fallen one's summons leave; ids are never used again.
	var rules := _fresh([_unit(0, CAT, 0, 1), _unit(1, SNOW, 0, 1), _unit(1, SNOW, 0, 4)], TABLE)
	_act(rules, 1, TURRET_SPELL, Vector2i(1, 1))
	_act(rules, 2, TURRET_SPELL, Vector2i(1, 4))
	rules.fighter(1)["hp"] = 1
	_require(_targets(_act(rules, 0, "Steel Blade", 1), Rules.EVENT_LEAVE) == [3] and rules.is_alive(4), "the wrong summon left")
	rules.fighter(4)["hp"] = 0
	var events := _act(rules, 2, TURRET_SPELL, Vector2i(1, 4))
	_require(events[0]["target"] == 5 and rules.fighters.size() == 6, "an id was used again: %s" % [events])
	# The winner depends on fighters only.
	_require(rules.winner() == -1, "the battle ended early")
	rules.fighter(2)["hp"] = 1
	rules.fighter(2)["tile"] = Vector2i(0, 1)
	_act(rules, 0, "Pyre Blast", 2)
	_require(rules.winner() == 0 and not rules.is_alive(5) and rules.begin_turn() == -1, "summons alone held the battle open")


func _check_catalog_rules() -> void:
	# Wood-weak, wood-resisting and neutral targets.
	var rules := _fresh([_unit(0, WALKER, 1, 2), _unit(1, "Wing of Sanctum", 0, 1), _unit(1, KRAKEN, 0, 2),
		_unit(1, HEALER, 0, 3)])
	var factors := {1: 1.2, 2: 0.8, 3: 1.0}
	for target: int in factors:
		var event := _act(rules, 0, "Thornlash", target)[0]
		var raw := maxi(1, rules.fighter(0)["atk"] + 4 - rules.fighter(target)["def"])
		_require(event["amount"] == int(round(raw * Rules.DAMAGE_SCALE * factors[target]))
			and is_equal_approx(event["multiplier"], factors[target]), "Thornlash on %d: %s" % [target, event])
	_require(not rules.can_use(0, "Roses at Summers End"), "Level IV without charge")
	for step: Array in [["Gather", null, 1], ["Thornlash", 3, 2], ["Bramble Crown", Vector2i(1, 2), 3],
			["Roses at Summers End", Vector2i(0, 0), 0]]:
		for foe in [1, 2, 3]:
			rules.fighter(foe)["hp"] = rules.fighter(foe)["max_hp"]
		_require(not _act(rules, 0, step[0], step[1]).is_empty() and rules.charges(0)["wood"] == step[2],
			"%s left wood at %s" % [step[0], rules.charges(0)])
	# COOLDOWN 4 ticks on the casting turn, then on Roses.
	_require(rules.spell_info(0, "Bramble Crown")["cooldown"] == 2 and not rules.can_use(0, "Bramble Crown"), "Bramble Crown's cooldown")
	for rest: Array in [[Rules.ACTION_PUNCH, 0], [Rules.ACTION_SLASH, 1], [Rules.ACTION_PRESS, 2]]:
		_act(rules, 0, rest[0], rules.legal_aims(0, rest[0])[0])
		var waited := 0
		while not rules.can_use(0, rest[0]) and waited < 9:
			_act(rules, 0, Rules.ACTION_DEFEND)
			waited += 1
		_require(waited == rest[1], "%s rested %d turns" % [rest[0], waited])
	# Defend halves; a weak hit costs the target one bar.
	rules = _fresh([_unit(0, WALKER, 1, 2), _unit(1, "Wing of Sanctum", 0, 2)])
	var plain: int = _act(rules, 0, "Thornlash", 1)[0]["amount"]
	_act(rules, 1, Rules.ACTION_DEFEND)
	_require(_act(rules, 0, "Thornlash", 1)[0]["amount"] == int(round(plain * 0.5)), "Defend did not halve")
	rules._set_bar(1, "light", 2)
	_act(rules, 0, "Thornlash", 1)
	_require(rules.charges(1)["light"] == 1, "a weak hit left the bar at %s" % rules.charges(1))


func _check_shared_bars() -> void:
	var roster := [_unit(0, WALKER, 1, 2), _unit(0, LILY, 0, 1, {"extra_spells": ["Barricade", "Thornlash"]}),
		_unit(0, SNOW, 2, 0), _unit(1, "Wing of Sanctum", 0, 2), _unit(1, WALKER, 2, 4)]
	var rules := _fresh(roster)
	var snow: int = rules._monsters[2].get_effective_atk()
	var foe: int = rules._monsters[4].get_effective_atk()
	_act(rules, 0, "Gather")
	_require(rules.charges(0)["wood"] == 1 and rules.charges(1)["wood"] == 1, "Gather was not shared")
	_require(rules._monsters[1].get_effective_atk() == 4, "one charge already raised ATK")
	_act(rules, 1, "Thornlash", rules.legal_aims(1, "Thornlash")[0])
	_require(rules.charges(0)["wood"] == 2 and rules.charges(1)["wood"] == 2, "Thornlash was not shared")
	_require(rules._monsters[1].get_effective_atk() == 5 and rules.charges(1)["water"] == 0,
		"Lilypad has ATK %d and %s" % [rules._monsters[1].get_effective_atk(), rules.charges(1)])
	_require(rules._monsters[2].get_effective_atk() == snow and rules._monsters[4].get_effective_atk() == foe,
		"a bar helps someone who does not share it")
	_require(rules.team_charges(0)["wood"] == 2 and rules.team_charges(1)["wood"] == 0, "team_charges is wrong")
	_require_shared(rules, "a climb")
	for id in [3, 4]:
		rules.fighter(id)["hp"] = rules.fighter(id)["max_hp"]
	_act(rules, 0, "Bramble Crown", Vector2i(1, 2))
	_act(rules, 0, "Roses at Summers End", Vector2i(0, 0))
	_require(rules.charges(0)["wood"] == 0 and rules.charges(1)["wood"] == 0, "a Level IV left %s" % rules.charges(1))
	rules._set_bar(0, "wood", 2)
	_require(rules._monsters[1].get_effective_atk() == 5, "a teammate's charges give no bonus")
	rules.fighter(0)["hp"] = 0
	_require(rules.charges(1)["wood"] == 2 and not rules.team_charges(0).has("wind"),
		"the bars after a fall are %s" % rules.team_charges(0))
	# One area spell, two weak targets, one charge.
	rules = _fresh([_unit(0, WALKER, 1, 2), _unit(1, "Wing of Sanctum", 1, 2), _unit(1, "Wing of Sanctum", 1, 1)])
	rules._set_bar(1, "light", 3)
	var hit := _targets(_act(rules, 0, "Bramble Crown", Vector2i(1, 2)), Rules.EVENT_HIT)
	_require(hit.has(1) and hit.has(2) and rules.charges(1)["light"] == 2 and rules.charges(2)["light"] == 2,
		"two weak hits on %s left %s" % [hit, rules.charges(1)])
	# A summon finds its team's charge, also for an element nobody had.
	rules = _fresh([_unit(0, CAT, 0, 2, {"extra_spells": [MONSTER_SPELL]}), _unit(1, SNOW, 0, 2)], TABLE)
	rules._bars[0]["fire"] = 2
	rules._monsters[0].resonance_bars.erase("fire")
	var summoned := _act(rules, 0, MONSTER_SPELL, rules.legal_aims(0, MONSTER_SPELL)[0])
	_require(not summoned.is_empty() and rules.charges(2).get("fire") == 2, "a summon came with %s" % rules.charges(2))


## Everyone has their team's charge.
func _require_shared(rules: Rules, when: String) -> void:
	for id in rules.fighters.size():
		var bars := rules.charges(id)
		var team := rules.team_charges(int(rules.fighter(id)["team"]))
		for element: String in bars:
			if rules.is_alive(id):
				_require(team.get(element) == bars[element], "after %s unit %d has %s and its team %s" % [when, id, bars, team])


func _check_forecast() -> void:
	var roster := [_unit(0, CAT, 0, 2, {"extra_spells": ["Mending", "Dark Nova"]}), _unit(0, HEALER, 2, 2),
		_unit(1, LILY, 0, 2), _unit(1, MEGIDOS, 1, 2)]
	var rules := _fresh(roster, TABLE)
	rules.fighter(1)["hp"] = 2300
	rules._open_turn(0)
	var before := _state(rules)
	for action in rules.actions_for(0):
		for from: Vector2i in [Rules.HERE, Vector2i(2, 4)]:
			for aim in rules.legal_aims(0, action, from):
				rules.affected(0, action, aim, from)
				rules.forecast(0, action, aim, from)
	rules.spell_sets(0)
	rules.legal_moves(0)
	_require(_state(rules) == before, "looking changed the battle")
	# Against the mean of many real ones. The Cat crits and misses.
	const TRIES := 1500
	var samples := {"Press": 2, "Pyre Blast": 3, "Dark Nova": Vector2i(0, 2), "Mending": 1}
	for action: String in samples:
		var sums := {}
		for seed_value in TRIES:
			var real := Rules.new()
			real.setup(roster, seed_value + 1, TABLE)
			for event in _act(real, 0, action, samples[action]):
				sums[event["target"]] = sums.get(event["target"], 0) + event["amount"]
		for effect: Dictionary in rules.forecast(0, action, samples[action])["effects"]:
			if action == "Mending":
				_require(is_equal_approx(effect["heal"], 200.0) and effect["damage"] == 0.0, "a heal is not capped: %s" % effect)
				continue
			var mean := float(sums[effect["id"]]) / TRIES
			_require(absf(mean / effect["damage"] - 1.0) < 0.04 and not effect["falls"],
				"%s: forecast %s, mean %.0f" % [action, effect, mean])
	rules.fighter(3)["hp"] = 10
	var fatal: Dictionary = rules.forecast(0, "Pyre Blast", 3)["effects"][0]
	_require(fatal["falls"] and is_equal_approx(fatal["damage"], 10.0), "a fatal blow is forecast as %s" % fatal)
	# The row is read from `from`.
	var near: Dictionary = rules.forecast(0, Rules.ACTION_PUNCH, 2)["effects"][0]
	var far: Dictionary = rules.forecast(0, Rules.ACTION_PUNCH, 2, Vector2i(2, 2))["effects"][0]
	_require(is_equal_approx(near["damage"], far["damage"] * 3.0), "Punch from the back: %s, front %s" % [far, near])


func _check_view() -> void:
	var rules := _fresh([_unit(0, WALKER, 0, 4, {"extra_spells": [MONSTER_SPELL, "Chill"]}), _unit(0, CAT, 0, 1),
		_unit(1, KRAKEN, 0, 2)], TABLE)
	var keys := ["name", "elements", "level", "cooldown", "castable", "target", "tiles", "reach", "status", "negative",
		"rest", "desc", "power", "power_lines", "power_flat", "heals", "bar", "charge_before", "charge_after", "matchups"]
	var rows: Array = rules.basic_set(0)["spells"]
	for spell_set: Dictionary in rules.spell_sets(0):
		rows.append_array(spell_set["spells"])
	for row: Dictionary in rows:
		_require(row.has_all(keys) and row.size() == keys.size(), "the row of %s has %s" % [row["name"], row.keys()])
	var want := {
		"Bramble Crown": ["3 x 3", 9], "Roses at Summers End": ["Whole side", 15], "Thornlash": ["Rear foe", 1],
		"Punch": ["Front foe", 1], "Flourish": ["", 1], "Stroll": ["", 1], "Gather": ["3 x 3", 9],
		"Chill": ["Lane", 3], MONSTER_SPELL: ["Summon", 1],
	}
	for spell_name: String in want:
		var row := rules.spell_info(0, spell_name)
		_require(row["reach"] == want[spell_name][0] and row["tiles"].size() == want[spell_name][1],
			"%s shows '%s' and %s" % [spell_name, row["reach"], row["tiles"]])
		_require(row["tiles"].has(Vector2i(1, 2)), "%s is not shown aimed at the middle" % spell_name)
	_require(rules.spell_info(0, "Chill")["tiles"] == Grid.tiles("lane", Vector2i(1, 2)), "Chill shows another lane")
	_require(rules.spell_info(1, "Press")["power_lines"] == 3, "the Cat's strikes are not shown")
	_require(rules.spell_info(0, "Thornlash")["matchups"].size() == 1, "Thornlash shows no matchup")
	_require(rules.spell_info(0, "Nothing").is_empty(), "an unknown action has a row")


# --- Battles of random legal choices ---


func _battle_roster(with_summons: bool) -> Array:
	var monster_kit := {"extra_spells": [MONSTER_SPELL]} if with_summons else {}
	var turret_kit := {"extra_spells": [TURRET_SPELL]} if with_summons else {}
	return [
		_unit(0, WALKER, 2, 2, monster_kit), _unit(0, HEALER, 2, 1), _unit(0, WIZARD, 2, 3, turret_kit), _unit(0, CAT, 0, 2),
		_unit(1, LILY, 0, 2), _unit(1, SNOW, 0, 1), _unit(1, MEGIDOS, 0, 3, monster_kit), _unit(1, KRAKEN, 2, 2),
	]


func _play(seed_value: int, with_summons: bool) -> Dictionary:
	var rules := Rules.new()
	rules.setup(_battle_roster(with_summons), seed_value, TABLE if with_summons else {})
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_value + 1000
	var log := []
	var used := {}
	while rules.round_number <= ROUND_LIMIT:
		var id := rules.begin_turn()
		if id == -1:
			break
		var moves := rules.legal_moves(id)
		if not moves.is_empty() and pick.randf() < 0.5:
			log.append(rules.move(id, moves[pick.randi() % moves.size()]))
		var actions := rules.actions_for(id)
		_require(not actions.is_empty(), "seed %d: unit %d has no action" % [seed_value, id])
		var action := actions[pick.randi() % actions.size()]
		var aims := rules.legal_aims(id, action)
		_require(not aims.is_empty(), "seed %d: %s has no aim" % [seed_value, action])
		var aim: Variant = aims[pick.randi() % aims.size()]
		var events := rules.act(id, action, aim)
		_require(not events.is_empty(), "seed %d: legal %s at %s was refused" % [seed_value, action, aim])
		log.append(events)
		for event in events:
			used[event["kind"]] = true
			_require(event["kind"] in Rules.EVENT_KINDS, "unknown event %s" % event)
		_require_invariants(rules, seed_value)
	_require(rules.winner() != -1, "seed %d did not end in %d rounds" % [seed_value, ROUND_LIMIT])
	return {"rules": rules, "log": log, "used": used}


func _require_invariants(rules: Rules, seed_value: int) -> void:
	var taken := {}
	var summons := [0, 0]
	for id in rules.fighters.size():
		var unit := rules.fighter(id)
		_require(unit["id"] == id and unit["hp"] >= 0 and unit["hp"] <= unit["max_hp"], "seed %d: unit %s" % [seed_value, unit])
		if not rules.is_alive(id):
			continue
		var place := [unit["team"], unit["tile"]]
		_require(Grid.contains(unit["tile"]), "seed %d: unit %d is off its grid" % [seed_value, id])
		_require(not taken.has(place), "seed %d: two units on %s" % [seed_value, place])
		taken[place] = true
		_require(rules.unit_at(unit["team"], unit["tile"]) == id, "seed %d: unit_at disagrees" % seed_value)
		if rules.is_summon(id):
			var summoner: int = unit["summoner"]
			summons[unit["team"]] += 1
			_require(rules.is_alive(summoner), "seed %d: summon %d outlived its summoner" % [seed_value, id])
			_require(rules.summons_of(summoner).size() <= rules.fighter(summoner)["summon"], "seed %d: too many summons" % seed_value)
	_require(summons.max() <= Rules.TEAM_SUMMON_CAP, "seed %d: the teams have %s summons" % [seed_value, summons])
	_require_shared(rules, "a turn of seed %d" % seed_value)


func _check_battles() -> void:
	for with_summons: bool in [false, true]:
		var rounds: Array[int] = []
		var wins := [0, 0]
		var used := {}
		for seed_value in range(1, SEEDS + 1):
			var played := _play(seed_value, with_summons)
			rounds.append(played["rules"].round_number)
			wins[maxi(played["rules"].winner(), 0)] += 1
			used.merge(played["used"])
		rounds.sort()
		var inside := rounds.filter(func(count: int) -> bool: return count >= 4 and count <= 10).size() * 100 / SEEDS
		print("FORMATION_RULES %s: %d seeds, rounds min %d, 5%% %d, median %d, 95%% %d, max %d; %d%% in 4-10; wins A %d, B %d" % [
			"with summons" if with_summons else "fighters only", SEEDS, rounds[0], rounds[SEEDS / 20], rounds[SEEDS / 2],
			rounds[SEEDS * 19 / 20], rounds[-1], inside, wins[0], wins[1]])
		if with_summons:
			for kind: String in Rules.EVENT_KINDS:
				_require(used.has(kind) or kind == Rules.EVENT_MOVE, "no battle had a '%s'" % kind)
		else:
			# Random play only has to end in reasonable time; `probe_formation_ai.gd`
			# holds the length of sensible battles.
			_require(rounds[SEEDS / 2] <= 18 and rounds[SEEDS * 19 / 20] <= 35, "random battles drag on")
		_require(var_to_str(_play(11, with_summons)["log"]) == var_to_str(_play(11, with_summons)["log"]), "seed 11 did not replay")


# --- Replaying ---


func _check_replay() -> void:
	var rules := Rules.new()
	rules.setup(_battle_roster(true), 5, TABLE)
	var undone := false
	for turn in 30:
		var id := rules.begin_turn()
		if id == -1:
			break
		var moves := rules.legal_moves(id)
		if not undone and not moves.is_empty():
			rules.move(id, moves[0])
			rules.undo_move(id)
			undone = true
		var choice := AI.choose(rules, id)
		if choice["move"] != Rules.HERE:
			rules.move(id, choice["move"])
		rules.act(id, choice["action"], choice["aim"])
	var dos := rules.history.map(func(command: Dictionary) -> String: return command["do"])
	_require(undone and dos.has("move") and dos.has("undo") and dos.count("turn") == 30,
		"the history to replay holds %s" % [dos])
	var again := Rules.new()
	_require(again.replay(rules.moment()), "the moment did not replay")
	_require(var_to_str(again.fighters) == var_to_str(rules.fighters) and again.current_id == rules.current_id
		and again.round_number == rules.round_number and again.rng.state == rules.rng.state
		and var_to_str(again.history) == var_to_str(rules.history), "the replayed battle differs")
	var id := rules.begin_turn()
	_require(id != -1 and again.begin_turn() == id, "the replayed battle hands the turn elsewhere")
	if id != -1:
		var choice := AI.choose(rules, id)
		var first := rules.act(id, choice["action"], choice["aim"])
		var second := again.act(id, choice["action"], choice["aim"])
		_require(not first.is_empty() and var_to_str(first) == var_to_str(second),
			"the next action differs: %s and %s" % [first, second])
	_require(not Rules.new().replay("{}"), "replay took an empty moment")

	# A Level IV of wood: the Cat is given the element with it, not the full bar.
	var spell := "Roses at Summers End"
	var cat := _fresh([_unit(0, CAT, 0, 0, {"extra_spells": [spell]}), _unit(1, SNOW, 0, 0)])
	_require(not cat.fighter(0)["elements"].has("wood"), "the Cat is made of wood after all")
	cat._open_turn(0)
	_require(not cat.can_use(0, spell), "a Level IV could be used on an empty bar")
	cat.stand_ready(0)
	for spell_set: Dictionary in cat.spell_sets(0):
		for row: Dictionary in spell_set["spells"]:
			_require(cat.can_use(0, row["name"]), "stood ready, the Cat cannot use %s" % row["name"])
	_require(cat.history.is_empty(), "standing ready entered the history")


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
