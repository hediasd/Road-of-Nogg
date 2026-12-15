## Rules for the arc battle prototype: two teams on facing arcs, classic JRPG
## rounds. Each round every living fighter acts once, fastest first; an action
## is Attack, one of three spells, or Defend.
##
## Headless: a RefCounted with no nodes, so the presentation in
## `ArcBattlePrototype.gd` only reads it and plays back the events it returns.
##
## PROTOTYPE, NOT THE CANONICAL RUNTIME. This deliberately does not go through
## `BattleSimulator` / `BattleState`: the point of the prototype is to judge the
## look of the arena and the hit feedback, and the rules here are the smallest
## turn loop that produces hits, misses, heals and knock-outs to look at. If the
## mode is kept, its rules move into the simulation layer and this file goes.
##
## Every number below is a default I chose for the prototype, not a confirmed
## rule. Randomness goes through one seeded `RandomNumberGenerator`, so a seed
## replays the same battle.

extends RefCounted

const TEAM_A := 0
const TEAM_B := 1

const ACTION_ATTACK := "attack"
const ACTION_SPELL_ONE := "spell_one"
const ACTION_SPELL_ALL := "spell_all"
const ACTION_HEAL := "heal"
const ACTION_DEFEND := "defend"

## Menu order. The labels are placeholders that describe what the action does;
## spell names are Henri's to choose.
const ACTIONS := [ACTION_ATTACK, ACTION_SPELL_ONE, ACTION_SPELL_ALL, ACTION_HEAL, ACTION_DEFEND]
const ACTION_LABELS := {
	ACTION_ATTACK: "Attack",
	ACTION_SPELL_ONE: "Spell: one foe",
	ACTION_SPELL_ALL: "Spell: all foes",
	ACTION_HEAL: "Spell: heal ally",
	ACTION_DEFEND: "Defend",
}

const EVENT_HIT := "hit"
const EVENT_MISS := "miss"
const EVENT_HEAL := "heal"
const EVENT_DEFEND := "defend"
const EVENT_DOWN := "down"

const ATTACK_HIT_CHANCE := 0.8
const SPELL_ALL_HIT_CHANCE := 0.85
const CRIT_CHANCE := 0.12
const CRIT_MULTIPLIER := 2.0
const DEFEND_FACTOR := 0.5
const VARIANCE := 0.15
const SPELL_ONE_FACTOR := 2.0
const SPELL_ALL_FACTOR := 0.8
const HEAL_FACTOR := 1.5

## How often the AI picks each action, out of the actions it can use.
const AI_WEIGHTS := {
	ACTION_ATTACK: 5,
	ACTION_SPELL_ONE: 2,
	ACTION_SPELL_ALL: 2,
	ACTION_HEAL: 1,
	ACTION_DEFEND: 1,
}

var fighters: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var round_number := 0
var current_id := -1
var _queue: Array[int] = []


## `roster` entries carry `label`, `team`, `hp`, `atk`, `mag` and `spd`; any
## other key is carried along untouched for the presentation.
func setup(roster: Array, seed_value: int) -> void:
	fighters.clear()
	for index in range(roster.size()):
		var entry: Dictionary = roster[index].duplicate()
		entry["id"] = index
		entry["max_hp"] = int(entry["hp"])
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


## Who the action may be aimed at. Empty for actions that pick no target
## (Defend, and the all-foes spell, which hits every living enemy).
func targets_for(action: String, actor_id: int) -> Array[int]:
	var team := int(fighters[actor_id]["team"])
	match action:
		ACTION_ATTACK, ACTION_SPELL_ONE:
			return living(enemy_team(team))
		ACTION_HEAL:
			return living(team)
	return []


func needs_target(action: String) -> bool:
	return action == ACTION_ATTACK or action == ACTION_SPELL_ONE or action == ACTION_HEAL


## Resolves one action and returns what happened, in the order it should be
## shown. Each event is `{kind, actor, target, amount, crit}`; `target` is -1
## for Defend. A knocked-out target gets an `EVENT_DOWN` right after its hit.
func act(actor_id: int, action: String, target_id: int = -1) -> Array[Dictionary]:
	assert(actor_id == current_id, "ArcBattleRules: %d acted out of turn" % actor_id)
	var actor := fighters[actor_id]
	var events: Array[Dictionary] = []
	match action:
		ACTION_ATTACK:
			_strike(events, actor, target_id, float(actor["atk"]), ATTACK_HIT_CHANCE)
		ACTION_SPELL_ONE:
			_strike(events, actor, target_id, float(actor["mag"]) * SPELL_ONE_FACTOR, 1.0)
		ACTION_SPELL_ALL:
			for target in living(enemy_team(int(actor["team"]))):
				_strike(events, actor, target, float(actor["mag"]) * SPELL_ALL_FACTOR,
					SPELL_ALL_HIT_CHANCE)
		ACTION_HEAL:
			var target := fighters[target_id]
			var amount := _roll(float(actor["mag"]) * HEAL_FACTOR)
			var healed := mini(amount, int(target["max_hp"]) - int(target["hp"]))
			target["hp"] = int(target["hp"]) + healed
			# The shown figure is what was rolled, not what fit: a heal on a
			# nearly full ally still reads as the spell's strength.
			events.append(_event(EVENT_HEAL, actor_id, target_id, amount, false))
		ACTION_DEFEND:
			actor["defending"] = true
			events.append(_event(EVENT_DEFEND, actor_id, -1, 0, false))
		_:
			push_error("ArcBattleRules: unknown action '%s'" % action)
	return events


func _strike(events: Array[Dictionary], actor: Dictionary, target_id: int,
		power: float, hit_chance: float) -> void:
	var actor_id := int(actor["id"])
	if not is_alive(target_id):
		return
	if rng.randf() >= hit_chance:
		events.append(_event(EVENT_MISS, actor_id, target_id, 0, false))
		return
	var crit := rng.randf() < CRIT_CHANCE
	var amount := _roll(power * (CRIT_MULTIPLIER if crit else 1.0))
	var target := fighters[target_id]
	if bool(target["defending"]):
		amount = maxi(1, int(round(float(amount) * DEFEND_FACTOR)))
	target["hp"] = maxi(0, int(target["hp"]) - amount)
	events.append(_event(EVENT_HIT, actor_id, target_id, amount, crit))
	if int(target["hp"]) == 0:
		events.append(_event(EVENT_DOWN, actor_id, target_id, 0, false))


func _roll(power: float) -> int:
	return maxi(1, int(round(power * rng.randf_range(1.0 - VARIANCE, 1.0 + VARIANCE))))


func _event(kind: String, actor: int, target: int, amount: int, crit: bool) -> Dictionary:
	return {"kind": kind, "actor": actor, "target": target, "amount": amount, "crit": crit}


## A plain weighted pick; heals go to the most hurt ally and are only chosen
## when someone is below half health.
func choose_ai(actor_id: int) -> Dictionary:
	var team := int(fighters[actor_id]["team"])
	var options: Array[String] = []
	var total := 0
	for action: String in ACTIONS:
		if action == ACTION_HEAL and _most_hurt(team) == -1:
			continue
		options.append(action)
		total += int(AI_WEIGHTS[action])
	var pick := rng.randi_range(1, total)
	var chosen := ACTION_ATTACK
	for action in options:
		pick -= int(AI_WEIGHTS[action])
		if pick <= 0:
			chosen = action
			break
	var target := -1
	if chosen == ACTION_HEAL:
		target = _most_hurt(team)
	elif needs_target(chosen):
		var foes := living(enemy_team(team))
		target = foes[rng.randi_range(0, foes.size() - 1)]
	return {"action": chosen, "target": target}


func _most_hurt(team: int) -> int:
	var best := -1
	var best_ratio := 0.5
	for id in living(team):
		var ratio := float(fighters[id]["hp"]) / float(fighters[id]["max_hp"])
		if ratio < best_ratio:
			best_ratio = ratio
			best = id
	return best
