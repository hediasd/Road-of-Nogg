## Rules for the arc battle prototype: two teams on facing arcs, classic JRPG
## rounds. Each round every living fighter acts once, fastest first; an action
## is one of the elementless actions (Punch, Slash, Press), Defend, or one of
## the fighter's catalog spells, named exactly as in `data/spells.json`.
##
## Headless: a RefCounted with no nodes, so the presentation in
## `ArcBattlePrototype.gd` only reads it and plays back the events it returns.
##
## PROTOTYPE, NOT THE CANONICAL RUNTIME. This deliberately does not go through
## `BattleSimulator` / `BattleState`: the point of the prototype is to judge the
## look of the arena, the hit feedback and the spell window, and the rules here
## are the smallest gridless round that plays the catalog's monsters and spells.
## If the mode is kept, its rules move into the simulation layer and this file
## goes.
##
## What is canonical and what is the prototype's own:
## - Each fighter is a catalog monster (`data/monsters.json`) built at Level 1
##   through `MonsterFactory`, so it carries the catalog's race, elements, spell
##   sets and stats. The `Monster` instance is kept privately and its own
##   `can_cast`, `record_cast`, `tick_cooldowns`, `get_resonance`,
##   `lose_one_resonance_bar`, `get_effective_atk/def` and
##   `get_critical_chance` decide Resonance charge, the Level IV gate,
##   cooldowns, the bar bonus, crit chance and bar decay. Nothing of that is
##   restated here.
## - The damage shape is the canonical one (`SpellEffectResolver`):
##   ATK + spell damage - DEF, floor 1, times the target race's multiplier per
##   element (`RaceReferences.getDamageMultiplier`), times 1.25 on a crit. A
##   weak hit or a crit costs the target one bar. Spells never miss.
## - The prototype's own defaults: HP and damage are scaled by `HP_SCALE` and
##   `DAMAGE_SCALE` so the numbers read in thousands; rolls vary by `VARIANCE`; a
##   whole-side spell deals `SIDE_FACTOR` to each fighter; Defend halves damage.
##   The elementless actions (`BASIC_ACTIONS`) are the prototype's own, not
##   catalog spells: every fighter knows all three, they hit one foe, can miss,
##   charge no bar and need none, and rest on their own cooldowns.
##   Catalog targeting (range, radius, shape, height, line of sight) is folded
##   into the five target kinds below. Statuses and timed buffs are not
##   modelled: a spell whose only effect is one of those still casts, still
##   charges and still cools down, and reports `EVENT_EFFECT`.
##
## Randomness goes through one seeded `RandomNumberGenerator`, so a seed replays
## the same battle.

extends RefCounted

const MonsterFactoryScript = preload("res://content/MonsterFactory.gd")
const SpellReferencesScript = preload("res://content/SpellReferences.gd")
const RaceReferencesScript = preload("res://content/RaceReferences.gd")
const ElementReferencesScript = preload("res://content/ElementReferences.gd")

const TEAM_A := 0
const TEAM_B := 1

## The actions that are not catalog spells: the three elementless actions and
## Defend. Any other action string is a spell name from the acting fighter's
## catalog kit.
const ACTION_PUNCH := "Punch"
const ACTION_SLASH := "Slash"
const ACTION_PRESS := "Press"
const ACTION_DEFEND := "defend"
const ACTIONS := [ACTION_PUNCH, ACTION_SLASH, ACTION_PRESS, ACTION_DEFEND]
const ACTION_LABELS := {
	ACTION_DEFEND: "Defend",
}
## The elementless actions every fighter knows, the old Attack split into a
## Level I-III ladder (prototype defaults, set 2026-12-19). `damage` is added to
## ATK like a spell's damage line (Punch is the old Attack); `rest` is a
## catalog-style cooldown (Slash sits out one turn, Press two). All three hit one foe and can miss.
const BASIC_ACTIONS := [
	{"name": ACTION_PUNCH, "level": 1, "damage": 0, "rest": 0},
	{"name": ACTION_SLASH, "level": 2, "damage": 2, "rest": 2},
	{"name": ACTION_PRESS, "level": 3, "damage": 4, "rest": 3},
]

## Who a spell lands on in a gridless round.
## - `TARGET_FOE`: one chosen enemy (catalog single, not healing).
## - `TARGET_ALLY`: one chosen ally, the caster included (catalog single, HEALS).
## - `TARGET_FOES`: every living enemy (catalog area; self with SELF_RADIUS and
##   AOE_TARGETS enemies).
## - `TARGET_ALLIES`: every living ally, the caster included (catalog area with
##   HEALS; self with SELF_RADIUS and AOE_TARGETS allies).
## - `TARGET_SELF`: the caster alone (catalog self with no SELF_RADIUS).
const TARGET_FOE := "foe"
const TARGET_ALLY := "ally"
const TARGET_FOES := "foes"
const TARGET_ALLIES := "allies"
const TARGET_SELF := "self"

const EVENT_HIT := "hit"
const EVENT_MISS := "miss"
const EVENT_HEAL := "heal"
const EVENT_DEFEND := "defend"
const EVENT_DOWN := "down"
## A spell landed on this fighter but changed no HP: its effect is a status or
## a buff the prototype does not model (Stroll, Empower, Ooze Shield).
const EVENT_EFFECT := "effect"
const EVENT_KINDS := [EVENT_HIT, EVENT_MISS, EVENT_HEAL, EVENT_DEFEND, EVENT_DOWN, EVENT_EFFECT]

## Catalog HP is tens and damage single digits; the prototype shows HP in
## thousands. HP_SCALE sets the size of the numbers; DAMAGE_SCALE (damage and
## heals) is set against it so a battle lasts about as many rounds as before.
const HP_SCALE := 50
const DAMAGE_SCALE := 100
## Catalog SPD is 2-5 and ties are common; the round order breaks ties by id.
## Chance that an elementless action lands.
const ATTACK_HIT_CHANCE := 0.8
const CRIT_MULTIPLIER := 1.25
const DEFEND_FACTOR := 0.5
const VARIANCE := 0.15
## On the grid an area spell catches part of a side, not all of it. Here it
## reaches the whole side, so each fighter takes this share.
const SIDE_FACTOR := 0.6
const HEAL_BELOW := 0.5

## How much the AI favours each kind of choice, out of the ones open to it.
## AI_WEIGHT_ATTACK is per ready elementless action.
const AI_WEIGHT_ATTACK := 1
const AI_WEIGHT_DEFEND := 1
const AI_WEIGHT_SPELL := 3
## Added when the spell would advance one of the caster's bars.
const AI_WEIGHT_CLIMB := 4
## A castable Level IV is a full bar: spend it.
const AI_WEIGHT_ASCENSION := 12
## A spell with no HP effect.
const AI_WEIGHT_EFFECT := 1
## A heal or ally spell when someone is below `HEAL_BELOW`.
const AI_WEIGHT_HEAL := 4

var fighters: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var round_number := 0
var current_id := -1
## The spread of every rolled number. A probe may set it to 0 to read exact
## figures; the prototype leaves it at `VARIANCE`.
var variance := VARIANCE
var _queue: Array[int] = []
## id -> Monster. The canonical charge, cooldown and crit state lives here;
## `fighters` holds the scaled numbers the presentation reads.
var _monsters: Array = []
## id -> {action name: turns left} for the elementless actions, which the
## catalog `Monster` does not know.
var _basic_cooldowns: Array[Dictionary] = []


## `roster` entries carry `label`, `team` and `monster` (a catalog monster
## name); any other key, such as `texture` or `frame`, is carried along
## untouched for the presentation. Each fighter gains `id`, `monster`, `race`,
## `elements`, `hp`, `max_hp`, `atk`, `def`, `spd`, `luck` and `defending`.
func setup(roster: Array, seed_value: int) -> void:
	fighters.clear()
	_monsters.clear()
	_basic_cooldowns.clear()
	for index in range(roster.size()):
		var entry: Dictionary = roster[index].duplicate()
		assert(entry.has("monster"), "ArcBattleRules: roster entry %d has no monster" % index)
		var monster_name := str(entry["monster"])
		var monster = MonsterFactoryScript.createMonster(monster_name, index, 1)
		assert(monster != null, "ArcBattleRules: unknown monster '%s'" % monster_name)
		_monsters.append(monster)
		_basic_cooldowns.append({})
		entry["id"] = index
		entry["race"] = monster.race
		entry["elements"] = monster.elements.duplicate()
		entry["max_hp"] = monster.max_hitpoints * HP_SCALE
		entry["hp"] = entry["max_hp"]
		entry["atk"] = monster.atk
		entry["def"] = monster.def
		entry["spd"] = monster.speed
		entry["luck"] = monster.luck
		entry["defending"] = false
		fighters.append(entry)
	rng.seed = seed_value
	round_number = 0
	current_id = -1
	_queue.clear()


func fighter(id: int) -> Dictionary:
	return fighters[id]


func is_alive(id: int) -> bool:
	return int(fighters[id]["hp"]) > 0


func living(team: int) -> Array[int]:
	var ids: Array[int] = []
	for entry in fighters:
		if int(entry["team"]) == team and int(entry["hp"]) > 0:
			ids.append(int(entry["id"]))
	return ids


## The team left standing, or -1 while both still have someone.
func winner() -> int:
	var a_alive := not living(TEAM_A).is_empty()
	var b_alive := not living(TEAM_B).is_empty()
	if a_alive and not b_alive:
		return TEAM_A
	if b_alive and not a_alive:
		return TEAM_B
	return -1


## Hands the turn to the next living fighter, opening a new round when the
## current one is spent. Returns the fighter's id, or -1 once the battle is over.
func begin_turn() -> int:
	if winner() != -1:
		current_id = -1
		return -1
	while true:
		if _queue.is_empty():
			_open_round()
		var next: int = _queue.pop_front()
		if is_alive(next):
			current_id = next
			# Defend lasts until the defender's own next turn.
			fighters[next]["defending"] = false
			return next
	return -1


func _open_round() -> void:
	round_number += 1
	var order: Array[int] = []
	for entry in fighters:
		if int(entry["hp"]) > 0:
			order.append(int(entry["id"]))
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(fighters[a]["spd"])
		var sb := int(fighters[b]["spd"])
		return sa > sb if sa != sb else a < b
	)
	_queue = order


func enemy_team(team: int) -> int:
	return TEAM_B if team == TEAM_A else TEAM_A


# --- Spell view (read-only, for the presentation) ---


## The fighter's spell sets in catalog order, in the shape the spell window
## draws. Each set is
## `{"element": String, "code": String, "charge": int, "spells": Array}`:
## `element` is the set's home element (the one every spell in it shares, else
## the first element of its first spell), `code` its catalog code and `charge`
## that bar's charge, 0-3. Each spell is
## `{"name": String, "elements": Array[String], "level": int, "cooldown": int,
## "castable": bool, "target": String, "status": String, "negative": bool, "rest": int}`
## plus the detail the window's ledger reads (see `_ledger_fields`): `level` is the catalog
## SEQUENCE_LEVEL (0 = no Level), `cooldown` the caster's turns left before it
## is ready, `castable` whether `act` would accept it now, and `target` one of
## the TARGET_* kinds. `status` is the status the spell inflicts, else its first
## timed effect's name, else ""; `negative` says whether that effect harms;
## `rest` is the catalog cooldown, the turns it rests after a cast. The result is
## a fresh copy; editing it changes nothing.
func spell_sets(id: int) -> Array:
	var monster = _monsters[id]
	var sets: Array = []
	for spell_set in monster.spellSets:
		var home := _home_element(spell_set)
		var spells: Array = []
		for spell in spell_set:
			spells.append(_spell_entry(id, spell))
		sets.append({
			"element": home,
			"code": ElementReferencesScript.code(home),
			"charge": monster.get_resonance(home),
			"spells": spells,
		})
	return sets


## The elementless actions as one more set, in the `spell_sets` shape, for
## the window's first tab. It is element "none" and carries `"charged": false`:
## it has no bar, so `charge` is always 0 and its rows need no charge.
func basic_set(id: int) -> Dictionary:
	var spells: Array = []
	for basic: Dictionary in BASIC_ACTIONS:
		spells.append(_basic_entry(id, basic))
	return {
		"element": "none",
		"code": ElementReferencesScript.code("none"),
		"charge": 0,
		"charged": false,
		"spells": spells,
	}


static func is_basic(action: String) -> bool:
	return not _basic(action).is_empty()


static func _basic(action: String) -> Dictionary:
	for basic: Dictionary in BASIC_ACTIONS:
		if basic["name"] == action:
			return basic
	return {}


func _basic_entry(id: int, basic: Dictionary) -> Dictionary:
	return {
		"name": basic["name"],
		"elements": ["none"],
		"level": int(basic["level"]),
		"cooldown": int(_basic_cooldowns[id].get(basic["name"], 0)),
		"castable": can_use(id, str(basic["name"])),
		"target": TARGET_FOE,
		"status": "",
		"negative": false,
		"rest": int(basic["rest"]),
		# The elementless actions have no catalog text yet: the user writes it.
		"desc": "",
		"power": int(basic["damage"]),
		"power_lines": 1,
		"power_flat": false,
		"heals": false,
		"bar": "",
		"charge_before": 0,
		"charge_after": 0,
		"matchups": [],
	}


## One action of the fighter's kit, elementless or catalog, in the same shape
## as a `spell_sets` row, or an empty Dictionary when the fighter does not know it.
func spell_info(id: int, spell_name: String) -> Dictionary:
	if is_basic(spell_name):
		return _basic_entry(id, _basic(spell_name))
	var spell = _find_spell(id, spell_name)
	if spell == null:
		return {}
	return _spell_entry(id, spell)


## Every Resonance bar the fighter has, element -> charge 0-3.
func charges(id: int) -> Dictionary:
	var monster = _monsters[id]
	var out := {}
	for element in monster.elements:
		out[str(element)] = monster.get_resonance(str(element))
	return out


## Whether `act` would accept this action from this fighter now. Defend
## always; an elementless action when it is not resting; a spell when the
## fighter knows it and the canonical `Monster.can_cast` allows it (not cooling
## down; a Level IV only on full bars).
func can_use(id: int, action: String) -> bool:
	if action == ACTION_DEFEND:
		return true
	if is_basic(action):
		return int(_basic_cooldowns[id].get(action, 0)) <= 0
	var spell = _find_spell(id, action)
	return spell != null and _monsters[id].can_cast(spell)


## What the prompt line calls an action: "Defend", or the action's or spell's
## own name.
func action_label(action: String) -> String:
	return str(ACTION_LABELS.get(action, action))


## The TARGET_* kind of an action. The elementless actions are `TARGET_FOE`;
## Defend is `TARGET_SELF`.
func target_kind(action: String) -> String:
	if is_basic(action):
		return TARGET_FOE
	if action == ACTION_DEFEND:
		return TARGET_SELF
	return _target_kind_of(SpellReferencesScript.getReference(action))


## Who the action may be aimed at: living foes or living allies for the two
## chosen kinds, empty for the kinds that pick no target.
func targets_for(action: String, actor_id: int) -> Array[int]:
	var team := int(fighters[actor_id]["team"])
	match target_kind(action):
		TARGET_FOE:
			return living(enemy_team(team))
		TARGET_ALLY:
			return living(team)
	return []


func needs_target(action: String) -> bool:
	var kind := target_kind(action)
	return kind == TARGET_FOE or kind == TARGET_ALLY


# --- Acting ---


## Resolves one action and returns what happened, in the order it should be
## shown. Each event is
## `{kind, actor, target, amount, crit, spell, element, multiplier}`:
## `spell` is the spell or action name ("" for Defend), `element` the element
## of that hit or heal ("none" for elementless actions and Defend), and `multiplier` the race
## matchup applied (1.0 when none). `target` is -1 for Defend. A knocked-out
## target gets an `EVENT_DOWN` right after its hit. An action `act` would refuse
## (unknown, cooling down, a Level IV short of charge) returns no events and
## leaves the turn with the actor.
func act(actor_id: int, action: String, target_id: int = -1) -> Array[Dictionary]:
	assert(actor_id == current_id, "ArcBattleRules: %d acted out of turn" % actor_id)
	var actor := fighters[actor_id]
	var monster = _monsters[actor_id]
	var events: Array[Dictionary] = []
	match action:
		ACTION_PUNCH, ACTION_SLASH, ACTION_PRESS:
			if not can_use(actor_id, action):
				push_error("ArcBattleRules: %s cannot use '%s' now" % [actor["label"], action])
				return events
			var basic := _basic(action)
			_strike(events, actor_id, target_id, basic)
			if int(basic["rest"]) > 0:
				# As `Monster.record_cast`: the tick below spends one at once.
				_basic_cooldowns[actor_id][action] = int(basic["rest"])
		ACTION_DEFEND:
			actor["defending"] = true
			events.append(_event(EVENT_DEFEND, actor_id, -1, 0, false))
		_:
			var spell = _find_spell(actor_id, action)
			if spell == null:
				push_error("ArcBattleRules: %s has no spell '%s'" % [actor["label"], action])
				return events
			if not monster.can_cast(spell):
				push_error("ArcBattleRules: %s cannot cast '%s' now" % [actor["label"], action])
				return events
			_cast(events, actor_id, spell, target_id)
			monster.record_cast(spell)
	# The canonical turn end: cooldowns tick once per own turn, after acting.
	monster.tick_cooldowns()
	var resting: Dictionary = _basic_cooldowns[actor_id]
	for name in resting.keys():
		resting[name] = maxi(0, int(resting[name]) - 1)
	return events


## An elementless action: ATK plus its damage, minus DEF, no race matchup.
func _strike(events: Array[Dictionary], actor_id: int, target_id: int, basic: Dictionary) -> void:
	if not is_alive(target_id):
		return
	var action := str(basic["name"])
	if rng.randf() >= ATTACK_HIT_CHANCE:
		events.append(_event(EVENT_MISS, actor_id, target_id, 0, false, action))
		return
	var attacker = _monsters[actor_id]
	var defender = _monsters[target_id]
	var crit := _roll_crit(actor_id)
	var raw := maxi(1, attacker.get_effective_atk() + int(basic["damage"]) - defender.get_effective_def())
	_damage(events, actor_id, target_id, raw, 1.0, 1.0, crit, action, "none")


func _cast(events: Array[Dictionary], actor_id: int, spell, target_id: int) -> void:
	var team := int(fighters[actor_id]["team"])
	var kind := _target_kind_of(SpellReferencesScript.getReference(spell.name))
	var targets: Array[int] = []
	var share := 1.0
	match kind:
		TARGET_FOE, TARGET_ALLY:
			if is_alive(target_id):
				targets.append(target_id)
		TARGET_FOES:
			targets = living(enemy_team(team))
			share = SIDE_FACTOR
		TARGET_ALLIES:
			targets = living(team)
		TARGET_SELF:
			targets.append(actor_id)
	for target in targets:
		if spell.heals:
			_heal(events, actor_id, target, spell)
		elif _has_damage(spell):
			# One crit roll per target, shared by its damage lines (canonical).
			var crit := _roll_crit(actor_id)
			var decay := false
			for line in spell.damage_lines:
				var base := int(line.get("damage", 0))
				if base <= 0 or not is_alive(target):
					continue
				var element := str(line.get("element", "none"))
				var raw := maxi(1, _monsters[actor_id].get_effective_atk() + base
					- _monsters[target].get_effective_def())
				var multiplier := RaceReferencesScript.getDamageMultiplier(
					str(fighters[target]["race"]), element)
				_damage(events, actor_id, target, raw, multiplier, share, crit, spell.name, element)
				decay = decay or crit or multiplier > 1.0
			if decay:
				_monsters[target].lose_one_resonance_bar()
		else:
			events.append(_event(EVENT_EFFECT, actor_id, target, 0, false,
				spell.name, _first_element(spell)))


## Canonical heal: the spell's HEAL_AMOUNT, else caster ATK plus its first
## damage line. Scaled and rolled like damage; the shown figure is what was
## rolled, not what fit, so a heal on a nearly full ally still reads as the
## spell's strength.
func _heal(events: Array[Dictionary], actor_id: int, target_id: int, spell) -> void:
	var base: int = spell.heal_amount
	if base <= 0:
		var first := 0
		if not spell.damage_lines.is_empty():
			first = int(spell.damage_lines[0].get("damage", 0))
		base = maxi(1, _monsters[actor_id].get_effective_atk() + first)
	var amount := _roll(float(base * DAMAGE_SCALE))
	var target := fighters[target_id]
	var healed := mini(amount, int(target["max_hp"]) - int(target["hp"]))
	target["hp"] = int(target["hp"]) + healed
	events.append(_event(EVENT_HEAL, actor_id, target_id, amount, false,
		spell.name, _first_element(spell)))


func _damage(events: Array[Dictionary], actor_id: int, target_id: int, raw: int,
		matchup: float, share: float, crit: bool, spell_name: String, element: String) -> void:
	var power := float(raw * DAMAGE_SCALE) * matchup * share * (CRIT_MULTIPLIER if crit else 1.0)
	var amount := _roll(power)
	var target := fighters[target_id]
	if bool(target["defending"]):
		amount = maxi(1, int(round(float(amount) * DEFEND_FACTOR)))
	target["hp"] = maxi(0, int(target["hp"]) - amount)
	events.append(_event(EVENT_HIT, actor_id, target_id, amount, crit, spell_name, element, matchup))
	if int(target["hp"]) == 0:
		events.append(_event(EVENT_DOWN, actor_id, target_id, 0, false, spell_name, element))


func _roll_crit(actor_id: int) -> bool:
	var chance: float = _monsters[actor_id].get_critical_chance()
	return chance > 0.0 and rng.randf() < chance


func _roll(power: float) -> int:
	if variance <= 0.0:
		return maxi(1, int(round(power)))
	return maxi(1, int(round(power * rng.randf_range(1.0 - variance, 1.0 + variance))))


func _event(kind: String, actor: int, target: int, amount: int, crit: bool,
		spell_name: String = "", element: String = "none", multiplier: float = 1.0) -> Dictionary:
	return {"kind": kind, "actor": actor, "target": target, "amount": amount, "crit": crit,
		"spell": spell_name, "element": element, "multiplier": multiplier}


# --- Catalog folding ---


## Catalog targeting folded into a gridless round: TARGET_TYPE self, single and
## area become the caster, one chosen fighter and a whole side; HEALS turns the
## spell towards allies; SELF_RADIUS > 0 widens a self spell to the side
## AOE_TARGETS names (allies unless it says enemies).
static func _target_kind_of(reference: Dictionary) -> String:
	var heals := bool(reference.get("HEALS", false))
	match str(reference.get("TARGET_TYPE", "single")):
		"self":
			if int(reference.get("SELF_RADIUS", 0)) > 0:
				return TARGET_FOES if str(reference.get("AOE_TARGETS", "allies")) == "enemies" \
					else TARGET_ALLIES
			return TARGET_SELF
		"area":
			return TARGET_ALLIES if heals else TARGET_FOES
	return TARGET_ALLY if heals else TARGET_FOE


static func _has_damage(spell) -> bool:
	for line in spell.damage_lines:
		if int(line.get("damage", 0)) > 0:
			return true
	return false


static func _first_element(spell) -> String:
	var elements: Array[String] = spell.getElements()
	return elements[0] if not elements.is_empty() else "none"


## The element every spell in the set shares; failing that, the first element
## of the set's first spell. The catalog means a set to share one element, but
## does not always (Walker of the Woods' first set is wind, wood, wood); this
## reports the set as it is and does not correct it.
static func _home_element(spell_set: Array) -> String:
	if spell_set.is_empty():
		return "none"
	var shared: Array[String] = spell_set[0].getElements()
	for spell in spell_set:
		var mine: Array[String] = spell.getElements()
		shared = shared.filter(func(element: String) -> bool: return mine.has(element))
	if not shared.is_empty():
		return shared[0]
	return _first_element(spell_set[0])


func _find_spell(id: int, spell_name: String):
	for spell_set in _monsters[id].spellSets:
		for spell in spell_set:
			if spell.name == spell_name:
				return spell
	return null


func _spell_entry(id: int, spell) -> Dictionary:
	var monster = _monsters[id]
	var entry := {
		"name": spell.name,
		"elements": spell.getElements(),
		"level": spell.sequence_level,
		"cooldown": int(monster.spell_cooldowns.get(spell.name, 0)),
		"castable": monster.can_cast(spell),
		"target": _target_kind_of(SpellReferencesScript.getReference(spell.name)),
		"status": _status_of(spell),
		"negative": _status_negative(spell),
		"rest": int(spell.cooldown),
	}
	entry.merge(_ledger_fields(id, spell, str(entry["target"])))
	return entry


## What the action window's ledger shows beside the row, read from the catalog
## and the caster's state; the window does not read the rules.
## - `desc`: the catalog DESC, "" when it has none.
## - `power`: the largest damage line's damage, added to ATK, or a heal's
##   HEAL_AMOUNT when it has one (`power_flat`: not added to ATK); -1 when the
##   spell neither hits nor heals. `power_lines` counts the damage lines;
##   `heals` says it heals.
## - `bar`: the Resonance bar the spell climbs or spends, "" for unlevelled
##   spells; `charge_before` and `charge_after` are that bar before and after
##   a cast now (a Level IV empties it; an out-of-order Level leaves it).
## - `matchups`: for a damaging spell aimed at foes, `{"label", "mult"}` for each
##   living foe whose race takes its first damage line's element at other than
##   x1, in roster order.
func _ledger_fields(id: int, spell, target: String) -> Dictionary:
	var monster = _monsters[id]
	var reference: Dictionary = SpellReferencesScript.getReference(spell.name)
	var power := -1
	var lines := 0
	for line in spell.damage_lines:
		var damage := int(line.get("damage", 0))
		if damage > 0:
			power = maxi(power, damage)
			lines += 1
	var flat := false
	if spell.heals:
		flat = int(spell.heal_amount) > 0
		power = int(spell.heal_amount) if flat else maxi(power, 0)
	var bar := ""
	var before := 0
	var after := 0
	if spell.sequence_level >= 1 and spell.sequence_level <= 4:
		var bars: Array[String] = spell.getResonanceElements()
		if not bars.is_empty():
			bar = bars[0]
			before = monster.get_resonance(bar)
			after = before
			if spell.sequence_level == 4:
				after = 0
			elif spell.sequence_level == before + 1:
				after = mini(3, before + 1)
	var matchups: Array = []
	if not spell.heals and _has_damage(spell) and (target == TARGET_FOE or target == TARGET_FOES):
		var element := "none"
		for line in spell.damage_lines:
			if int(line.get("damage", 0)) > 0:
				element = str(line.get("element", "none"))
				break
		for foe in living(enemy_team(int(fighters[id]["team"]))):
			var mult := RaceReferencesScript.getDamageMultiplier(str(fighters[foe]["race"]), element)
			if not is_equal_approx(mult, 1.0):
				matchups.append({"label": str(fighters[foe]["label"]), "mult": mult})
	return {
		"desc": str(reference.get("DESC", "")) if reference.get("DESC") != null else "",
		"power": power,
		"power_lines": maxi(1, lines),
		"power_flat": flat,
		"heals": bool(spell.heals),
		"bar": bar,
		"charge_before": before,
		"charge_after": after,
		"matchups": matchups,
	}


func _status_of(spell) -> String:
	if str(spell.inflicts_status) != "":
		return str(spell.inflicts_status)
	if int(spell.buffs_atk) > 0:
		return "atk_buff"
	for effect in spell.effects:
		if effect is Dictionary and effect.has("NAME"):
			return str(effect["NAME"])
	return ""


func _status_negative(spell) -> bool:
	if str(spell.inflicts_status) != "":
		return true
	for effect in spell.effects:
		if effect is Dictionary and effect.has("NAME"):
			return bool(effect.get("NEGATIVE", false))
	return false


# --- AI ---


## A weighted pick among the ready elementless actions, Defend and every
## castable spell. A spell that
## would climb a bar, and a ready Level IV, weigh more; a heal only counts when
## an ally is below `HEAL_BELOW` or when it would climb a bar; spells with no HP
## effect weigh little. Returns `{"action": String, "target": int}`.
func choose_ai(actor_id: int) -> Dictionary:
	var team := int(fighters[actor_id]["team"])
	var hurt := _most_hurt(team)
	var options: Array[String] = [ACTION_DEFEND]
	var weights: Array[int] = [AI_WEIGHT_DEFEND]
	for basic: Dictionary in BASIC_ACTIONS:
		if can_use(actor_id, str(basic["name"])):
			options.append(str(basic["name"]))
			weights.append(AI_WEIGHT_ATTACK)
	var monster = _monsters[actor_id]
	for spell_set in monster.spellSets:
		for spell in spell_set:
			if not monster.can_cast(spell):
				continue
			var weight := _ai_weight(monster, spell, hurt)
			if weight <= 0:
				continue
			options.append(spell.name)
			weights.append(weight)
	var total := 0
	for weight in weights:
		total += weight
	var pick := rng.randi_range(1, total)
	var chosen := ACTION_PUNCH
	for index in range(options.size()):
		pick -= weights[index]
		if pick <= 0:
			chosen = options[index]
			break
	var target := -1
	match target_kind(chosen):
		TARGET_FOE:
			var foes := living(enemy_team(team))
			target = foes[rng.randi_range(0, foes.size() - 1)]
		TARGET_ALLY:
			target = hurt if hurt != -1 else actor_id
	return {"action": chosen, "target": target}


func _ai_weight(monster, spell, hurt: int) -> int:
	var weight := AI_WEIGHT_SPELL if _has_damage(spell) else AI_WEIGHT_EFFECT
	if spell.heals:
		weight = AI_WEIGHT_HEAL if hurt != -1 else 0
	if spell.sequence_level == 4:
		return AI_WEIGHT_ASCENSION
	if monster.would_advance_resonance(spell):
		# A ladder step is worth taking even when its heal is not needed.
		weight += AI_WEIGHT_CLIMB
	return weight


func _most_hurt(team: int) -> int:
	var best := -1
	var best_ratio := HEAL_BELOW
	for id in living(team):
		var ratio := float(fighters[id]["hp"]) / float(fighters[id]["max_hp"])
		if ratio < best_ratio:
			best_ratio = ratio
			best = id
	return best
