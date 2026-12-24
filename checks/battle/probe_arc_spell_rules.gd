## The arc prototype's rules play catalog monsters and spells by the canonical
## Resonance, cooldown and matchup rules, headless.
##
## 1. BUILD. A fighter built from a catalog monster carries its race, elements
##    and spell sets in catalog order, with scaled HP; presentation keys pass
##    through. The spell view reports each set's home element, code and charge.
## 2. CLIMB. Walker of the Woods climbs wood 0 -> 1 -> 2 -> 3 through Gather,
##    Thornlash and Bramble Crown; Stroll charges wind and reports an effect.
## 3. LEVEL IV. Roses at Summers End is refused below 3 charge and empties the
##    bar when cast at 3.
## 4. OUT OF ORDER. A Level III cast at charge 0 does not charge; one cast at
##    charge 1 does not reset the bar.
## 5. COOLDOWN. A spell on cooldown is not castable and counts down in the
##    caster's own turns only.
## 6. MATCHUPS. A weak target takes 120%, a resisting one 80%, a neutral 100%.
## 7. ELEMENTLESS. Punch, Slash and Press hit one foe for ATK plus 0, 2 and
##    4, charge no bar, and rest 0, 1 and 2 of the user's turns.
## 8. BATTLES. The default roster's AI battles all finish, keep HP in bounds,
##    name known event kinds, cast real spells, and one seed replays the same
##    log twice. The round counts are printed.

extends SceneTree

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const MonsterReferencesScript = preload("res://content/MonsterReferences.gd")
const SpellReferencesScript = preload("res://content/SpellReferences.gd")

const MARKER_OK := "ARC_SPELL_RULES_OK"
const MARKER_FAIL := "ARC_SPELL_RULES_FAILURE"
const SEEDS := 60
const TURN_LIMIT := 600

## The cycle's default roster, without the presentation keys.
const DEFAULT_ROSTER := [
	{"label": "A1", "team": 0, "monster": "Walker of the Woods"},
	{"label": "A2", "team": 0, "monster": "Healer Mage"},
	{"label": "A3", "team": 0, "monster": "Polar Weather Wizard"},
	{"label": "A4", "team": 0, "monster": "Paper Cat"},
	{"label": "B1", "team": 1, "monster": "Lilypad Tender"},
	{"label": "B2", "team": 1, "monster": "Snowzilla"},
	{"label": "B3", "team": 1, "monster": "Megidos"},
	{"label": "B4", "team": 1, "monster": "Kraken Summoner"},
]

## Walker of the Woods (luck 0, so it never crits) against a wood-weak
## Terrorugon, a wood-resisting Shadogus and a neutral Sephilim.
const MATCHUP_ROSTER := [
	{"label": "W", "team": 0, "monster": "Walker of the Woods", "texture": "kept"},
	{"label": "WEAK", "team": 1, "monster": "Wing of Sanctum"},
	{"label": "RESIST", "team": 1, "monster": "Kraken Summoner"},
	{"label": "NEUTRAL", "team": 1, "monster": "Healer Mage"},
]
const WALKER := 0
const WEAK := 1
const RESIST := 2
const NEUTRAL := 3

var failures: Array[String] = []


func _init() -> void:
	_check_build()
	_check_climb()
	_check_ascension()
	_check_out_of_order()
	_check_cooldown()
	_check_matchups()
	_check_elementless()
	_check_battles()
	_finish()


func _fresh(roster: Array = MATCHUP_ROSTER, seed_value: int = 7):
	var rules = RulesScript.new()
	rules.setup(roster, seed_value)
	return rules


## Hands the turn to `id` without running the round order, so a check can
## script one fighter's casts.
func _cast(rules, id: int, action: String, target: int = -1) -> Array[Dictionary]:
	rules.current_id = id
	return rules.act(id, action, target)


func _wood(rules) -> int:
	return int(rules.spell_sets(WALKER)[1]["charge"])


func _check_build() -> void:
	var rules = _fresh()
	var walker: Dictionary = rules.fighter(WALKER)
	var reference: Dictionary = MonsterReferencesScript.getReference("Walker of the Woods")
	_require(str(walker["race"]) == "Nymph", "Walker race is %s" % walker["race"])
	_require(Array(walker["elements"]) == ["wood", "wind"], "Walker elements are %s" % [walker["elements"]])
	_require(int(walker["max_hp"]) == int(reference["STATS"]["HP"]) * RulesScript.HP_SCALE
		and int(walker["hp"]) == int(walker["max_hp"]), "Walker HP is %s of %s" % [walker["hp"], walker["max_hp"]])
	_require(int(walker["spd"]) == int(reference["STATS"]["SPD"]), "Walker SPD is %s" % walker["spd"])
	_require(str(walker["texture"]) == "kept" and str(walker["label"]) == "W",
		"presentation keys did not pass through")
	var sets: Array = rules.spell_sets(WALKER)
	_require(sets.size() == 2, "Walker has %d sets" % sets.size())
	if sets.size() != 2:
		return
	var names: Array = []
	for spell in sets[0]["spells"]:
		names.append(spell["name"])
	_require(names == ["Stroll", "Flourish", "Insatiable Famine"], "Walker set 1 is %s" % [names])
	_require(str(sets[0]["element"]) == "wind" and str(sets[0]["code"]) == "WI",
		"Walker set 1 home is %s/%s, not wind/WI" % [sets[0]["element"], sets[0]["code"]])
	_require(str(sets[1]["element"]) == "wood" and str(sets[1]["code"]) == "WO",
		"Walker set 2 home is %s/%s, not wood/WO" % [sets[1]["element"], sets[1]["code"]])
	var levels: Array = []
	for spell in sets[1]["spells"]:
		levels.append(int(spell["level"]))
		for key in ["name", "elements", "level", "cooldown", "castable", "target"]:
			_require(spell.has(key), "spell view row lacks %s" % key)
	_require(levels == [1, 2, 3, 4], "wood ladder levels are %s" % [levels])
	_require(int(sets[0]["spells"][1]["level"]) == 0, "Flourish should have no Level")
	var kinds := {}
	for spell_set in sets:
		for spell in spell_set["spells"]:
			kinds[spell["name"]] = spell["target"]
	var expected_kinds := {
		"Stroll": RulesScript.TARGET_SELF, "Flourish": RulesScript.TARGET_ALLY,
		"Insatiable Famine": RulesScript.TARGET_FOE, "Gather": RulesScript.TARGET_ALLIES,
		"Thornlash": RulesScript.TARGET_FOE, "Bramble Crown": RulesScript.TARGET_FOES,
		"Roses at Summers End": RulesScript.TARGET_FOES,
	}
	for spell_name in expected_kinds:
		_require(kinds.get(spell_name, "") == expected_kinds[spell_name],
			"%s target is %s, not %s" % [spell_name, kinds.get(spell_name, ""), expected_kinds[spell_name]])
	_require(rules.needs_target("Thornlash") and rules.needs_target("Flourish")
		and not rules.needs_target("Gather") and not rules.needs_target("Stroll"),
		"needs_target disagrees with the target kinds")
	_require(rules.targets_for("Flourish", WALKER) == [WALKER], "Flourish should aim at Walker's side")
	# Ledger fields: power, bar change at charge 0, matchups, the catalog text.
	var wood: Array = sets[1]["spells"]
	_require(int(wood[0]["charge_before"]) == 0 and int(wood[0]["charge_after"]) == 1
		and str(wood[0]["bar"]) == "wood", "Gather at charge 0 should climb wood 0 -> 1: %s" % [wood[0]])
	_require(int(wood[1]["charge_after"]) == 0 and int(wood[1]["power"]) == 4 and not bool(wood[1]["heals"]),
		"Thornlash at charge 0 should not climb and hit ATK+4: %s" % [wood[1]])
	# Whatever the catalog says, which is nothing for a spell still to be described.
	for spell_set: Dictionary in sets:
		for row: Dictionary in spell_set["spells"]:
			var entry: Dictionary = SpellReferencesScript.getReference(row["name"])
			_require(str(row["desc"]) == str(entry.get("DESC", "")), "%s: '%s' is not its catalog description" % [
				row["name"], row["desc"]])
	var resists: Array = []
	for m: Dictionary in wood[1]["matchups"]:
		resists.append("%s x%s" % [m["label"], m["mult"]])
	_require(resists == ["WEAK x1.2", "RESIST x0.8"], "Thornlash matchups are %s" % [resists])
	_require(int(sets[0]["spells"][1]["power"]) == 4 and bool(sets[0]["spells"][1]["power_flat"])
		and str(sets[0]["spells"][1]["bar"]) == "", "Flourish should heal a flat 4 with no bar: %s" % [sets[0]["spells"][1]])
	# The view is a copy.
	sets[1]["charge"] = 3
	_require(_wood(rules) == 0, "editing the spell view changed the rules")


func _check_climb() -> void:
	var rules = _fresh()
	_require(_wood(rules) == 0, "wood starts at %d" % _wood(rules))
	var events := _cast(rules, WALKER, "Gather")
	_require(_wood(rules) == 1, "Gather left wood at %d" % _wood(rules))
	_require(events.size() == 1 and str(events[0]["kind"]) == RulesScript.EVENT_HEAL
		and int(events[0]["target"]) == WALKER and str(events[0]["spell"]) == "Gather"
		and str(events[0]["element"]) == "wood", "Gather events are %s" % [events])
	_cast(rules, WALKER, "Thornlash", NEUTRAL)
	_require(_wood(rules) == 2, "Thornlash left wood at %d" % _wood(rules))
	events = _cast(rules, WALKER, "Bramble Crown")
	_require(_wood(rules) == 3, "Bramble Crown left wood at %d" % _wood(rules))
	var hit := {}
	for event in events:
		if str(event["kind"]) == RulesScript.EVENT_HIT:
			hit[int(event["target"])] = true
	_require(hit.size() == 3, "Bramble Crown hit %d of 3 foes" % hit.size())
	events = _cast(rules, WALKER, "Stroll")
	_require(int(rules.charges(WALKER)["wind"]) == 1, "Stroll did not charge wind")
	_require(events.size() == 1 and str(events[0]["kind"]) == RulesScript.EVENT_EFFECT
		and int(events[0]["target"]) == WALKER and int(events[0]["amount"]) == 0,
		"Stroll events are %s" % [events])


func _check_ascension() -> void:
	var rules = _fresh()
	for charge in range(3):
		var foe_hp := int(rules.fighter(NEUTRAL)["hp"])
		_require(not rules.can_use(WALKER, "Roses at Summers End"),
			"Roses castable at charge %d" % _wood(rules))
		_require(not bool(rules.spell_info(WALKER, "Roses at Summers End")["castable"]),
			"the view shows Roses castable at charge %d" % _wood(rules))
		rules.current_id = WALKER
		var refused: Array[Dictionary] = rules.act(WALKER, "Roses at Summers End")
		_require(refused.is_empty() and int(rules.fighter(NEUTRAL)["hp"]) == foe_hp,
			"Roses resolved at charge %d" % _wood(rules))
		_cast(rules, WALKER, ["Gather", "Thornlash", "Bramble Crown"][charge], NEUTRAL)
	_require(_wood(rules) == 3, "wood did not reach 3")
	_require(rules.can_use(WALKER, "Roses at Summers End"), "Roses refused at charge 3")
	var events := _cast(rules, WALKER, "Roses at Summers End")
	_require(not events.is_empty(), "Roses produced no events at charge 3")
	_require(_wood(rules) == 0, "Roses left wood at %d" % _wood(rules))
	var info: Dictionary = rules.spell_info(WALKER, "Roses at Summers End")
	_require(int(info["cooldown"]) == 7 and not bool(info["castable"]),
		"Roses after casting: %s" % [info])


func _check_out_of_order() -> void:
	var rules = _fresh()
	_cast(rules, WALKER, "Bramble Crown")
	_require(_wood(rules) == 0, "Level III at charge 0 charged wood to %d" % _wood(rules))
	rules = _fresh()
	_cast(rules, WALKER, "Gather")
	_cast(rules, WALKER, "Bramble Crown")
	_require(_wood(rules) == 1, "Level III at charge 1 changed wood to %d" % _wood(rules))
	_cast(rules, WALKER, "Gather")
	_require(_wood(rules) == 1, "Level I at charge 1 changed wood to %d" % _wood(rules))


func _check_cooldown() -> void:
	var rules = _fresh()
	_cast(rules, WALKER, "Bramble Crown")
	var info: Dictionary = rules.spell_info(WALKER, "Bramble Crown")
	# COOLDOWN 4, set on the cast and ticked at the end of that same turn.
	_require(int(info["cooldown"]) == 3 and not bool(info["castable"]),
		"Bramble Crown after casting: %s" % [info])
	_require(not rules.can_use(WALKER, "Bramble Crown"), "can_use allows a cooling spell")
	rules.current_id = WALKER
	_require(rules.act(WALKER, "Bramble Crown").is_empty(), "a cooling spell resolved")
	# A refused cast spends no turn, and other fighters' turns do not count.
	_cast(rules, NEUTRAL, RulesScript.ACTION_DEFEND)
	_cast(rules, WEAK, RulesScript.ACTION_DEFEND)
	_require(int(rules.spell_info(WALKER, "Bramble Crown")["cooldown"]) == 3,
		"cooldown is not counted in the caster's turns")
	for turn in range(2):
		_cast(rules, WALKER, RulesScript.ACTION_DEFEND)
		_require(not rules.can_use(WALKER, "Bramble Crown"),
			"Bramble Crown ready after %d own turns" % (turn + 1))
	_cast(rules, WALKER, RulesScript.ACTION_DEFEND)
	info = rules.spell_info(WALKER, "Bramble Crown")
	_require(int(info["cooldown"]) == 0 and bool(info["castable"]),
		"Bramble Crown not ready after its cooldown: %s" % [info])


func _check_matchups() -> void:
	var rules = _fresh()
	rules.variance = 0.0
	var expected := {WEAK: 1.2, RESIST: 0.8, NEUTRAL: 1.0}
	for target in expected:
		var events := _cast(rules, WALKER, "Thornlash", target)
		_require(events.size() >= 1 and str(events[0]["kind"]) == RulesScript.EVENT_HIT,
			"Thornlash on %d: %s" % [target, events])
		if events.is_empty():
			continue
		# Thornlash is Level II; cast at charge 0 it charges nothing, so ATK
		# carries no bar bonus.
		var raw := maxi(1, int(rules.fighter(WALKER)["atk"]) + 4 - int(rules.fighter(target)["def"]))
		var want := int(round(float(raw * RulesScript.DAMAGE_SCALE) * float(expected[target])))
		_require(int(events[0]["amount"]) == want and is_equal_approx(float(events[0]["multiplier"]),
			float(expected[target])), "Thornlash on %s dealt %d (x%s), expected %d (x%s)" % [
			rules.fighter(target)["label"], events[0]["amount"], events[0]["multiplier"], want,
			expected[target]])


func _check_elementless() -> void:
	var rules = _fresh()
	rules.variance = 0.0
	var basic: Dictionary = rules.basic_set(WALKER)
	_require(str(basic["element"]) == "none" and not bool(basic["charged"]),
		"the elementless set is %s/%s" % [basic["element"], basic["charged"]])
	var expected_rest := {"Punch": 0, "Slash": 1, "Press": 2}
	var expected_damage := {"Punch": 0, "Slash": 2, "Press": 4}
	for action in expected_rest:
		# Retry past misses; a miss still spends the action.
		var events: Array[Dictionary] = []
		for attempt in 20:
			rules = _fresh(MATCHUP_ROSTER, 7 + attempt)
			rules.variance = 0.0
			events = _cast(rules, WALKER, action, NEUTRAL)
			if not events.is_empty() and str(events[0]["kind"]) == RulesScript.EVENT_HIT:
				break
		var hit := not events.is_empty() and str(events[0]["kind"]) == RulesScript.EVENT_HIT
		_require(hit, "%s never hit in 20 tries" % action)
		if hit and not bool(events[0]["crit"]):
			var raw := maxi(1, int(rules.fighter(WALKER)["atk"]) + int(expected_damage[action])
				- int(rules.fighter(NEUTRAL)["def"]))
			_require(int(events[0]["amount"]) == raw * RulesScript.DAMAGE_SCALE
				and str(events[0]["element"]) == "none",
				"%s dealt %s %s, expected %d none" % [action, events[0]["amount"], events[0]["element"],
				raw * RulesScript.DAMAGE_SCALE])
		_require(_wood(rules) == 0, "%s charged a bar" % action)
		var waited := 0
		while not rules.can_use(WALKER, action) and waited < 5:
			_cast(rules, WALKER, RulesScript.ACTION_DEFEND)
			waited += 1
		_require(waited == int(expected_rest[action]),
			"%s rested %d turns, expected %d" % [action, waited, expected_rest[action]])


func _auto_battle(seed_value: int) -> Dictionary:
	var rules = _fresh(DEFAULT_ROSTER, seed_value)
	var log: Array = []
	var casts := {}
	for turn in range(TURN_LIMIT):
		var id: int = rules.begin_turn()
		if id == -1:
			break
		var choice: Dictionary = rules.choose_ai(id)
		var action := str(choice["action"])
		_require(rules.can_use(id, action), "seed %d: AI chose unusable %s" % [seed_value, action])
		var events: Array[Dictionary] = rules.act(id, action, int(choice["target"]))
		if not action in RulesScript.ACTIONS:
			casts[action] = int(casts.get(action, 0)) + 1
		log.append([id, action, events])
		for entry in rules.fighters:
			var hp := int(entry["hp"])
			_require(hp >= 0 and hp <= int(entry["max_hp"]),
				"seed %d: %s has hp %d of %d" % [seed_value, entry["label"], hp, entry["max_hp"]])
		for event in events:
			_require(str(event["kind"]) in RulesScript.EVENT_KINDS,
				"seed %d: unknown event %s" % [seed_value, event])
	return {"rules": rules, "log": log, "casts": casts}


func _check_battles() -> void:
	var rounds: Array[int] = []
	var casts := {}
	var wins := [0, 0]
	for seed_value in range(1, SEEDS + 1):
		var result := _auto_battle(seed_value)
		var rules = result["rules"]
		var winner: int = rules.winner()
		_require(winner != -1, "seed %d: no winner after %d turns" % [seed_value, TURN_LIMIT])
		if winner != -1:
			wins[winner] += 1
		rounds.append(int(rules.round_number))
		for spell_name in result["casts"]:
			casts[spell_name] = int(casts.get(spell_name, 0)) + int(result["casts"][spell_name])
	_require(casts.has("Roses at Summers End"), "the AI never cast a Level IV")
	_require(casts.size() >= 10, "the AI cast only %d distinct spells" % casts.size())
	var first := _auto_battle(11)
	var second := _auto_battle(11)
	_require(var_to_str(first["log"]) == var_to_str(second["log"]), "seed 11 did not replay")
	rounds.sort()
	var total := 0
	for value in rounds:
		total += value
	print("ARC_SPELL_RULES rounds: min %d, median %d, mean %.1f, max %d; wins A %d, B %d" % [
		rounds[0], rounds[rounds.size() / 2], float(total) / rounds.size(), rounds[-1],
		wins[0], wins[1]])
	print("ARC_SPELL_RULES casts: %s" % [casts])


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
