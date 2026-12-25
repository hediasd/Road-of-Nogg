## The formation battle's player for anyone nobody else is steering: the enemy
## team, the player's team on Auto, and every summon.
##
## `choose` looks at every step the unit may take, every action it may use from
## there and every aim of it, scores them through the rules' own `forecast`, and
## returns the best as plain data. It carries nothing out; the caller does, with
## `move` and `act`.
##
## It changes nothing and rolls nothing from the battle's generator. Its own
## small randomness is seeded from the battle's seed, the round and the unit, so
## asking twice gives the same answer and a replay stays a replay.
##
## Everything is counted in HP. A damaged foe is worth the HP it loses; the other
## constants say what a fall, a heal, a charge or a safer tile is worth beside
## that. It looks one turn ahead at most and plans no combinations, with one
## exception: a team shares its Resonance bars, so a step up one is worth what
## everyone with the element gains from it, and how much sooner it lets somebody
## cast a Level IV, taking the turns in between as they will come.
##
## Headless and static: there is no state to keep between turns.

extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const MonsterReferencesScript = preload("res://content/MonsterReferences.gd")

## Whom one-foe actions go for: whoever scores best, the foe within reach with
## the least HP, or the one with the most.
const ORDER_ANY := "any"
const ORDER_WEAKEST := "weakest"
const ORDER_STRONGEST := "strongest"
const ORDERS := [ORDER_ANY, ORDER_WEAKEST, ORDER_STRONGEST]

# --- Attacking ---

## Damage to a foe near death counts up to this much more, so wounds are
## finished rather than spread.
const FOCUS := 0.3
## A fall is worth this, plus what the foe was about to do (see DANGER).
const FALL := 350.0
## Off the score per turn the action rests afterwards, so a light blow is used
## where it is enough.
const REST_COST := 12.0

# --- Helping ---

## What one healed HP is worth, on an unhurt ally and on one near death.
const HEAL_LOW := 0.3
const HEAL_HIGH := 1.8
## What one HP spared by Defend is worth.
const DEFEND_WORTH := 0.45
## Both count this much for the last fighter of a team: outlasting wins nothing,
## and a healer that outheals its last foe would never end the battle.
const ALONE := 0.15

# --- Resonance ---

## What a point of ATK or DEF is worth, for each unit whose highest bar a cast
## raises. Counted before rounding, so a charge that shows no point yet is still a
## step towards one. A Level IV pays the same for what it takes from them, times the
## share of the enemy's fighters still standing: a bonus is no use after the battle.
const POINT := 150.0
## What each charge adds to them (`Monster.get_resonance_bonus_percent`).
const CHARGE_BONUS := 0.1
## What the team's next Level IV is worth for every round sooner it comes. It is
## taken off a cast that puts it off, by leaving a spell of the ladder resting.
const LADDER := 160.0
## How many rounds ahead that is looked for.
const LADDER_ROUNDS := 5
## An empty bar can be climbed again, and a full one cannot.
const FINALE := 800.0

# --- Standing ---

## How much the danger to the whole team, as it would stand, counts.
const DANGER := 0.5
## What losing a fighter, or a summon, would cost in that count.
const FIGHTER_WORTH := 1000.0
const SUMMON_WORTH := 350.0
## What a strike more, or a quarter more spell power, is worth in the turns to
## come. It draws strikers and defenders forward and casters back.
const STANCE := 120.0
## A step has to gain more than this. It is what stops stepping to and fro.
const STEP_COST := 60.0

# --- Summons ---

const SUMMON := 900.0
## On top, for a tile facing a foe, and for one that covers an ally.
const SUMMON_FACING := 150.0
const SUMMON_COVER := 120.0

# --- Orders and chance ---

## The share more a shape is worth if it also catches the ordered foe. It is
## just enough to outweigh WHIM, so it settles near ties only.
const ORDER_TIE := 0.25
## For reaching the ordered foe of the whole enemy team, so it is worth a step.
const ORDER_REACH := 150.0
## Each choice's worth is spread this much either way, so battles differ.
const WHIM := 0.1


## What the unit should do now: `{"move", "action", "aim"}`. `move` is a tile, or
## `Rules.HERE` to stay; `aim` is what `act` takes: an id, a tile or null. Ask on
## the unit's own turn, before it acts; if it has already stepped, the answer
## holds no step. `order` is one of ORDERS.
static func choose(rules: Rules, id: int, order: String = ORDER_ANY) -> Dictionary:
	if not ORDERS.has(order):
		push_error("FormationAI: unknown order '%s'" % order)
		order = ORDER_ANY
	if rules.is_turret(id):
		var only := rules.actions_for(id)[0]
		return {"move": Rules.HERE, "action": only, "aim": rules.legal_aims(id, only)[0]}

	var whim := RandomNumberGenerator.new()
	whim.seed = hash([rules.rng.seed, rules.round_number, id])
	var team := int(rules.fighter(id)["team"])
	var menace := _menace(rules, team)
	var threats := {}
	var places := _places(rules, team)
	var losses := {}
	var danger_here := _danger(rules, menace, places, threats, losses)
	var alone := not rules.is_summon(id) and rules.living_fighters(team).size() == 1
	var context := {
		"rules": rules, "id": id, "team": team, "threats": threats, "order": order,
		"wanted": _wanted(rules, rules.living(rules.enemy_team(team)), order),
		"help": ALONE if alone else 1.0,
	}
	var options := _options(context)

	var froms: Array[Vector2i] = [Rules.HERE]
	froms.append_array(rules.legal_moves(id))
	var best := {}
	var best_score := -INF
	for from in froms:
		var danger := danger_here
		var losses_there := losses
		if from != Rules.HERE:
			var moved := places.duplicate()
			moved[id] = from
			losses_there = {}
			danger = _danger(rules, menace, moved, {}, losses_there)
		var top_score := -INF
		var top := {}
		for option: Dictionary in options:
			for aim: Variant in _aims(context, option, from):
				var worth := _worth(context, option, aim, from)
				if option["action"] == Rules.ACTION_DEFEND:
					worth = float(losses_there[id]) * float(rules.fighter(id)["hp"]) * Rules.DEFEND_FACTOR \
						* DEFEND_WORTH * float(context["help"])
				var score: float = worth * _whim_of(option, aim, whim)
				if score > top_score:
					top_score = score
					top = {"move": from, "action": option["action"], "aim": aim}
		top_score += STANCE * (rules.strikes(id, from) + 4.0 * rules.spell_power(id, from)) - DANGER * danger
		if from != Rules.HERE:
			top_score -= STEP_COST
		if top_score > best_score:
			best_score = top_score
			best = top
	return best


# --- What the unit can do ---


## The unit's usable actions with what scoring them needs: `{"action", "kind",
## "attacks", "bonus", "groups", "cache", "whims"}`. `bonus` is what the action is
## worth whatever it lands on.
static func _options(context: Dictionary) -> Array[Dictionary]:
	var rules: Rules = context["rules"]
	var id: int = context["id"]
	var team: int = context["team"]
	var rows := {}
	for row: Dictionary in rules.basic_set(id)["spells"]:
		rows[row["name"]] = row
	var climbs := false
	for spell_set: Dictionary in rules.spell_sets(id):
		for row: Dictionary in spell_set["spells"]:
			rows[row["name"]] = row
			climbs = climbs or row["bar"] != ""
	var foes := rules.enemy_team(team)
	var fighters := rules.fighters.filter(func(unit: Dictionary) -> bool:
		return int(unit["team"]) == foes and int(unit["summoner"]) == -1).size()
	var left := float(rules.living_fighters(foes).size()) / fighters
	var ladder: Array[Dictionary] = []
	if climbs:
		ladder = _ladder(rules, id)

	var out: Array[Dictionary] = []
	for action in rules.actions_for(id):
		var kind := rules.target_kind(action)
		var bonus := 0.0
		if rows.has(action):
			var row: Dictionary = rows[action]
			bonus -= REST_COST * int(row["rest"])
			if row["bar"] != "":
				var change := POINT * _bonus_change(rules, team, row["bar"], int(row["charge_after"]))
				if int(row["level"]) == 4:
					bonus += FINALE + change * left
				else:
					bonus += change + LADDER * _rounds_sooner(ladder, row)
		var option := {
			"action": action, "kind": kind, "bonus": bonus, "cache": {}, "whims": {},
			"attacks": kind == Rules.TARGET_FOE or kind == Rules.TARGET_FOES,
			"groups": [],
		}
		if kind == Rules.TARGET_FOES and rules.aim_kind(action) == Rules.AIM_TILE:
			option["groups"] = _aims_that_differ(rules, id, action, Rules.HERE)
		out.append(option)
	return out


## The points of ATK and DEF the team gains, before rounding, when a bar goes to
## `after`: a unit's highest bar counts, so only some of those with the element may.
static func _bonus_change(rules: Rules, team: int, bar: String, after: int) -> float:
	var points := 0.0
	for ally in rules.living(team):
		var charges := rules.charges(ally)
		if not charges.has(bar):
			continue
		var others := 0
		for element: String in charges:
			if element != bar:
				others = maxi(others, int(charges[element]))
		var unit := rules.fighter(ally)
		points += float(int(unit["atk"]) + int(unit["def"])) * CHARGE_BONUS \
			* (maxi(others, after) - maxi(others, int(charges[bar])))
	return points


## The team's levelled spells in the order its turns will come, the unit's own next
## turn last: for each unit, bar -> [{"name", "level", "wait"}], `wait` being how
## many of its turns to come the spell still rests. Spells that neither hit nor heal
## are left out: they cost their caster its turn, and one that is counted on to pay
## that seldom does, which leaves the whole team waiting.
static func _ladder(rules: Rules, id: int) -> Array[Dictionary]:
	var order := rules.living(int(rules.fighter(id)["team"])).filter(func(ally: int) -> bool:
		return not rules.is_turret(ally))
	# As the rules order a round. A step taken since it opened can only swap two
	# units of equal SPD.
	order.sort_custom(func(a: int, b: int) -> bool:
		var one := rules.fighter(a)
		var two := rules.fighter(b)
		if int(one["spd"]) != int(two["spd"]):
			return int(one["spd"]) > int(two["spd"])
		return one["tile"].x < two["tile"].x if one["tile"].x != two["tile"].x else a < b)
	var next := order.find(id) + 1
	var out: Array[Dictionary] = []
	for ally: int in order.slice(next) + order.slice(0, next):
		var bars := {}
		for spell_set: Dictionary in rules.spell_sets(ally):
			for row: Dictionary in spell_set["spells"]:
				if row["bar"] == "" or int(row["power"]) < 0:
					continue
				if not bars.has(row["bar"]):
					bars[row["bar"]] = []
				# The unit's own rests tick once more when this turn ends.
				bars[row["bar"]].append({"name": row["name"], "level": int(row["level"]),
					"wait": int(row["cooldown"]) - (1 if ally == id else 0)})
		out.append(bars)
	return out


## How many rounds sooner the team can cast a Level IV of the spell's bar if the
## unit casts the spell now, everyone climbing whenever they can. It is 0 when the
## next to act would take the same step in time anyway, and below 0 when the cast
## leaves a step resting that nobody else can take. It is never more than 1 either way.
static func _rounds_sooner(ladder: Array[Dictionary], row: Dictionary) -> float:
	var bar: String = row["bar"]
	var cast := ladder.duplicate()
	cast[-1] = ladder[-1].duplicate(true)
	for spell: Dictionary in cast[-1].get(bar, []):
		if spell["name"] == row["name"]:
			spell["wait"] = int(row["rest"]) - 1
	return clampf(float(_turns_to_finale(ladder, bar, int(row["charge_before"]))
		- _turns_to_finale(cast, bar, int(row["charge_after"]))) / ladder.size(), -1.0, 1.0)


static func _turns_to_finale(ladder: Array[Dictionary], bar: String, charge: int) -> int:
	var turns := 0
	for ahead in LADDER_ROUNDS:
		for bars in ladder:
			turns += 1
			for spell: Dictionary in bars.get(bar, []):
				if spell["level"] == charge + 1 and spell["wait"] <= ahead:
					charge += 1
					break
			if charge > 3:
				return turns
	return turns + 1


## The aims worth scoring from a tile.
static func _aims(context: Dictionary, option: Dictionary, from: Vector2i) -> Array:
	var rules: Rules = context["rules"]
	var id: int = context["id"]
	var action: String = option["action"]
	match option["kind"]:
		Rules.TARGET_FOE:
			var aims := rules.legal_aims(id, action, from)
			return aims if context["order"] == ORDER_ANY else _wanted(rules, aims, context["order"])
		Rules.TARGET_FOES:
			# Foes stand still while the unit thinks: one list serves every step.
			return option["groups"] if not option["groups"].is_empty() else [null]
		Rules.TARGET_ALLIES:
			if rules.aim_kind(action) == Rules.AIM_TILE:
				return _aims_that_differ(rules, id, action, from)
	return rules.legal_aims(id, action, from)


## One aim for each different set of units a shape can catch, the one closest to
## all of them. Aims that catch nobody are left out.
static func _aims_that_differ(rules: Rules, id: int, action: String, from: Vector2i) -> Array:
	var best := {}
	for aim: Vector2i in rules.legal_aims(id, action, from):
		var targets: Array[int] = rules.affected(id, action, aim, from)["targets"]
		if targets.is_empty():
			continue
		var distance := 0
		for target in targets:
			var tile: Vector2i = rules.fighter(target)["tile"]
			if target == id and from != Rules.HERE:
				tile = from
			distance += absi(tile.x - aim.x) + absi(tile.y - aim.y)
		if not best.has(targets) or distance < best[targets][1]:
			best[targets] = [aim, distance]
	var out := []
	for targets in best:
		out.append(best[targets][0])
	return out


## The foes an order points at among `ids`: more than one only when their HP is
## equal. Nobody in particular for ORDER_ANY.
static func _wanted(rules: Rules, ids: Array, order: String) -> Array:
	if order == ORDER_ANY or ids.is_empty():
		return []
	var hps := ids.map(func(foe: int) -> int: return int(rules.fighter(foe)["hp"]))
	var mark: int = hps.max() if order == ORDER_STRONGEST else hps.min()
	return ids.filter(func(foe: int) -> bool: return int(rules.fighter(foe)["hp"]) == mark)


## The same whim for an action and aim from every tile, so that chance never
## makes a unit wander.
static func _whim_of(option: Dictionary, aim: Variant, whim: RandomNumberGenerator) -> float:
	var whims: Dictionary = option["whims"]
	if not whims.has(aim):
		whims[aim] = whim.randf_range(1.0 - WHIM, 1.0 + WHIM)
	return whims[aim]


# --- What it is worth ---


static func _worth(context: Dictionary, option: Dictionary, aim: Variant, from: Vector2i) -> float:
	var rules: Rules = context["rules"]
	var id: int = context["id"]
	var action: String = option["action"]
	if option["kind"] == Rules.TARGET_SUMMON:
		return _summon_worth(rules, id, action, aim, from) + float(option["bonus"])
	if action == Rules.ACTION_DEFEND:
		return 0.0
	# Against foes only the row matters, and the lane for a shape that the
	# caster's own lane places.
	var standing: Vector2i = rules.fighter(id)["tile"] if from == Rules.HERE else from
	var key := [aim, standing.x, standing.y if aim == null else -1]
	var cache: Dictionary = option["cache"]
	if option["attacks"] and cache.has(key):
		return cache[key]
	var worth := 0.0
	var touched := false
	var wanted_hit := false
	for effect: Dictionary in rules.forecast(id, action, aim, from)["effects"]:
		var target := int(effect["id"])
		var unit := rules.fighter(target)
		var missing := 1.0 - float(unit["hp"]) / float(unit["max_hp"])
		touched = true
		if option["attacks"]:
			worth += float(effect["damage"]) * (1.0 + FOCUS * missing)
			if effect["falls"]:
				worth += FALL + float(context["threats"].get(target, 0.0))
			wanted_hit = wanted_hit or context["wanted"].has(target)
		else:
			worth += float(effect["heal"]) * lerpf(HEAL_LOW, HEAL_HIGH, missing) * float(context["help"])
	if touched:
		worth += float(option["bonus"])
	if wanted_hit and option["kind"] == Rules.TARGET_FOE:
		worth += ORDER_REACH
	elif wanted_hit:
		worth *= 1.0 + ORDER_TIE
	cache[key] = worth
	return worth


## A summon cannot be forecast, since it does not exist yet, so it has a set
## worth, shaded by its tile: a row its archetype likes, a foe across, an ally to
## cover. It is worth less the less there is left to fight.
static func _summon_worth(rules: Rules, id: int, action: String, tile: Vector2i, from: Vector2i) -> float:
	var team := int(rules.fighter(id)["team"])
	var foes := rules.living(rules.enemy_team(team))
	var left := 0.0
	var facing := false
	for foe in foes:
		left += float(rules.fighter(foe)["hp"])
		facing = facing or rules.fighter(foe)["tile"].y == tile.y
	var worth := minf(SUMMON, left * 0.4)
	var monster := str(rules.summon_entry(action)["MONSTER"])
	var archetype := str(MonsterReferencesScript.getReference(monster).get("ARCHETYPE", ""))
	var strikes: Array = Rules.ROW_STRIKES.get(archetype, [1, 1, 1])
	var power: Array = Rules.ROW_POWER.get(archetype, [1.0, 1.0, 1.0])
	worth *= 0.5 + 0.25 * (float(strikes[tile.x]) / float(strikes.max()) + float(power[tile.x]) / float(power.max()))
	if facing:
		worth += SUMMON_FACING
	for ally in rules.living(team):
		var place: Vector2i = from if ally == id and from != Rules.HERE else rules.fighter(ally)["tile"]
		if place.y == tile.y and place.x > tile.x:
			worth += SUMMON_COVER
			break
	return worth


# --- Danger ---


static func _places(rules: Rules, team: int) -> Dictionary:
	var out := {}
	for ally in rules.living(team):
		out[ally] = rules.fighter(ally)["tile"]
	return out


## What each foe could do to each of the team's units if it acted now, as a share
## of the HP they have left: `{"id", "lane", "turret", "blows"}`, with `blows` an id
## -> [melee, ranged, shape]. Who can be reached is left to `_danger`.
static func _menace(rules: Rules, team: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var allies := rules.living(team)
	for foe in rules.living(rules.enemy_team(team)):
		var blows := {}
		for ally in allies:
			blows[ally] = [0.0, 0.0, 0.0]
		var actions := rules.actions_for(foe).filter(func(action: String) -> bool:
			return rules.target_kind(action) == Rules.TARGET_FOE or rules.target_kind(action) == Rules.TARGET_FOES)
		# The elementless actions come first and differ in damage alone.
		while actions.size() > 1 and Rules.is_basic(actions[1]):
			actions.pop_front()
		if rules.is_turret(foe):
			# Its lane may be empty now, and only now.
			actions = [Rules.ACTION_PUNCH]
		for action: String in actions:
			var slot := 2
			if rules.target_kind(action) == Rules.TARGET_FOE:
				slot = 1 if rules.spell_info(foe, action)["reach"] == Rules.REACH_RANGED else 0
			for ally in allies:
				var aim: Variant = ally if slot < 2 else rules.fighter(ally)["tile"]
				for effect: Dictionary in rules.forecast(foe, action, aim)["effects"]:
					if effect["id"] == ally:
						blows[ally][slot] = maxf(blows[ally][slot],
							float(effect["damage"]) / float(rules.fighter(ally)["hp"]))
		out.append({"id": foe, "lane": rules.fighter(foe)["tile"].y, "turret": rules.is_turret(foe),
			"blows": blows})
	return out


## What the team stands to lose before its next round, standing as `places` says.
## Each foe is taken to hit one unit, the likelier the more it hurts. `threats`
## gets each foe's part of it by id, and `losses` the share of its HP each unit
## may lose.
static func _danger(rules: Rules, menace: Array[Dictionary], places: Dictionary, threats: Dictionary,
		losses: Dictionary) -> float:
	var front := {}
	var rear := {}
	for ally: int in places:
		losses[ally] = 0.0
		var tile: Vector2i = places[ally]
		if not front.has(tile.y) or tile.x < places[front[tile.y]].x:
			front[tile.y] = ally
		if not rear.has(tile.y) or tile.x > places[rear[tile.y]].x:
			rear[tile.y] = ally
	var total := 0.0
	for foe: Dictionary in menace:
		# The rules' reach: its lane and the neighbours, else the nearest with a
		# unit; a turret's own lane alone.
		var limit := 0 if foe["turret"] else 1
		while limit > 0 and limit < Grid.LANES - 1 and not front.keys().any(
				func(lane: int) -> bool: return absi(lane - int(foe["lane"])) <= limit):
			limit += 1
		var hurts := {}
		var squares := 0.0
		for ally: int in places:
			var blows: Array = foe["blows"][ally]
			var lane: int = places[ally].y
			var hurt: float = blows[2]
			if absi(lane - int(foe["lane"])) <= limit:
				if front[lane] == ally:
					hurt = maxf(hurt, blows[0])
				if rear[lane] == ally:
					hurt = maxf(hurt, blows[1])
			hurts[ally] = hurt
			squares += hurt * hurt
		if squares <= 0.0:
			continue
		var part := 0.0
		for ally: int in hurts:
			var hurt: float = hurts[ally]
			var expected := hurt * hurt * hurt / squares
			part += expected * (SUMMON_WORTH if rules.is_summon(ally) else FIGHTER_WORTH)
			losses[ally] += expected
		threats[foe["id"]] = part
		total += part
	return total
