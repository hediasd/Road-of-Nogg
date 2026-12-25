## Rules for the formation battle: two teams, each on its own grid of 3 rows by
## 5 lanes, in rounds where every unit acts once, fastest first. On its turn a
## unit may step one tile, then acts: an elementless action (Punch, Slash,
## Press), Defend, or one of its catalog spells, named exactly as in
## `data/spells.json`. Summon spells add units to the caster's side.
##
## A tile is `Vector2i(depth, lane)` on one team's own grid: depth 0 is the front
## row, and lane N faces the enemy's lane N.
##
## Headless: a RefCounted with no nodes. The scene reads it and plays back the
## events it returns. There is no AI here; `actions_for`, `legal_moves`,
## `legal_aims`, `affected` and `forecast` are what one needs to choose.
##
## EXPERIMENT, NOT THE CANONICAL RUNTIME. Like the arc prototype's rules, from
## which this is copied, it does not go through `BattleSimulator` /
## `BattleState`. If the mode is kept, these rules move into the simulation
## layer and this file goes.
##
## What is canonical and what is this battle's own:
## - Each unit is a catalog monster built at its roster Level through
##   `MonsterFactory`. The `Monster` is kept privately, and its own `can_cast`,
##   `record_cast`, `tick_cooldowns`, `get_resonance`,
##   `lose_one_resonance_bar`, `get_effective_atk/def` and
##   `get_critical_chance` decide charge, the Level IV gate, cooldowns, the bar
##   bonus, crit chance and bar decay.
## - The damage shape is the canonical one: ATK + damage - DEF, floor 1, times
##   the target race's multiplier per element, times 1.25 on a crit. A weak hit
##   or a crit costs a charge. Spells never miss.
## - This battle's own: a Resonance bar belongs to the team, one per element. Every
##   unit with the element raises it, spends it and has its bonus, summons too, and it
##   stays when they fall. An action costs a team one charge at most, taken after it.
## - This battle's own: the grid, rows, reach, shapes, shares, the step, the
##   push, summons, the elementless actions, `HP_SCALE`, `DAMAGE_SCALE` and
##   `VARIANCE`. Catalog RADIUS, AREA_SHAPE, MIN_RANGE, height and line of sight
##   are ignored; RANGE only says melee (0 or 1) or ranged (2 or more); the
##   shapes come from `data/formation_spells.json`.
## - Not modelled: statuses, timed buffs and passives. A spell whose only effect
##   is one of those casts, charges, cools down and reports `EVENT_EFFECT`.
##
## Ids: a unit's id is its index in `fighters`. Summons are appended, and a unit
## that fell or left keeps its entry with 0 HP, so an id is never reused.
##
## All rolls go through one seeded generator, and only `act` rolls. The same seed
## and the same choices replay the same battle, however often a player looked at
## aims and forecasts or took a step back.

extends RefCounted

const Grid = preload("res://battle/formation/FormationGrid.gd")
const MonsterFactoryScript = preload("res://content/MonsterFactory.gd")
const MonsterReferencesScript = preload("res://content/MonsterReferences.gd")
const SpellFactoryScript = preload("res://content/SpellFactory.gd")
const SpellReferencesScript = preload("res://content/SpellReferences.gd")
const RaceReferencesScript = preload("res://content/RaceReferences.gd")
const ElementReferencesScript = preload("res://content/ElementReferences.gd")

const TEAM_A := 0
const TEAM_B := 1

## Passed as `from` to mean "where the unit stands". Any other tile asks "what
## if it stood there", and changes nothing.
const HERE := Vector2i(-1, -1)

# --- Actions ---

const ACTION_PUNCH := "Punch"
const ACTION_SLASH := "Slash"
const ACTION_PRESS := "Press"
const ACTION_DEFEND := "defend"
## A turret's turn when its lane holds no foe. Nobody else can wait.
const ACTION_WAIT := "wait"
const ACTION_LABELS := {ACTION_DEFEND: "Defend", ACTION_WAIT: "Wait"}
## The elementless actions every fighter knows, as in the arc prototype. `damage`
## is added to ATK; `rest` is a catalog-style cooldown (Slash sits out one turn,
## Press two).
const BASIC_ACTIONS := [
	{"name": ACTION_PUNCH, "level": 1, "damage": 0, "rest": 0},
	{"name": ACTION_SLASH, "level": 2, "damage": 2, "rest": 2},
	{"name": ACTION_PRESS, "level": 3, "damage": 4, "rest": 3},
]

# --- What an action lands on (`target_kind`) ---

## One foe within reach.
const TARGET_FOE := "foe"
## One ally anywhere, the caster included.
const TARGET_ALLY := "ally"
## A shape on the enemy's side.
const TARGET_FOES := "foes"
## A shape on the caster's side.
const TARGET_ALLIES := "allies"
const TARGET_SELF := "self"
## An empty tile of the caster's side.
const TARGET_SUMMON := "summon"

# --- What the player points at (`aim_kind`) ---

const AIM_NONE := "none"
## The aim is a unit id (int).
const AIM_UNIT := "unit"
## The aim is a tile (Vector2i) on `aim_team`'s side.
const AIM_TILE := "tile"

# --- Events ---

const EVENT_HIT := "hit"
const EVENT_MISS := "miss"
const EVENT_HEAL := "heal"
const EVENT_DEFEND := "defend"
const EVENT_DOWN := "down"
## A spell landed on this unit but changed no HP. Every unit it touches reports.
const EVENT_EFFECT := "effect"
## A unit stepped `from` -> `to`, on its own turn or taking the step back.
const EVENT_MOVE := "move"
## A crit pushed `target` back, `from` -> `to`.
const EVENT_PUSH := "push"
## `target` is the id of the unit that appeared on `to`.
const EVENT_SUMMON := "summon"
## A summon went because its summoner fell. One that is defeated is `EVENT_DOWN`.
const EVENT_LEAVE := "leave"
## A shape that caught nobody. `target` is -1.
const EVENT_EMPTY := "empty"
## A turret held its fire. `target` is -1.
const EVENT_WAIT := "wait"
const EVENT_KINDS := [EVENT_HIT, EVENT_MISS, EVENT_HEAL, EVENT_DEFEND, EVENT_DOWN, EVENT_EFFECT,
	EVENT_MOVE, EVENT_PUSH, EVENT_SUMMON, EVENT_LEAVE, EVENT_EMPTY, EVENT_WAIT]

# --- Rows ---

## Strikes per elementless action and spell power, by catalog archetype, from
## the front row to the back.
const ROW_STRIKES := {
	"striker": [3, 2, 1],
	"defender": [2, 1, 1],
	"controller": [1, 1, 1],
	"leader": [1, 1, 1],
}
const ROW_POWER := {
	"striker": [1.0, 1.0, 1.0],
	"defender": [1.0, 1.0, 1.0],
	"controller": [0.75, 1.0, 1.25],
	"leader": [0.75, 1.0, 1.25],
}

# --- Summons ---

const BEHAVIOUR_TURRET := "turret"
const BEHAVIOUR_MONSTER := "monster"
const BEHAVIOURS := [BEHAVIOUR_TURRET, BEHAVIOUR_MONSTER]
const SUMMON_DEFAULT := 1
const TEAM_SUMMON_CAP := 2

# --- Numbers ---

## HP_SCALE sets the size of the numbers; DAMAGE_SCALE is set against it, and
## with it the length of a battle. It is tuned on `FormationAI` playing both
## sides (median about 8 rounds, first fall about round 2); random play lasts
## longer. Heals have their own scale: at the damage scale a healer in the back
## row undoes two attackers' work every turn, and at this one about one
## attacker's.
const HP_SCALE := 50
const DAMAGE_SCALE := 75
const HEAL_SCALE := 35
## What one strike of an elementless action deals, out of a full hit. With the
## hit chance, a striker's three from the front row come to about one full hit.
const STRIKE_SHARE := 0.4
const STRIKE_HIT_CHANCE := 0.8
const CRIT_MULTIPLIER := 1.25
const DEFEND_FACTOR := 0.5
const VARIANCE := 0.15
## What a shape deals to each unit in it, in place of `Grid.SHARES`. A row pays
## more than a lane or a square because a front line fills one row: it nearly
## always catches three or four units, where the others catch one or two.
const SHAPE_SHARES := {"lane": 0.8, "row": 0.7, "cross": 0.75, "square2": 0.8, "square3": 0.65,
	"big_cross": 0.65, "row_pair": 0.6, "all": 0.5}

## The window's words for what an action reaches.
const SHAPE_WORDS := {"lane": "Lane", "row": "Row", "cross": "Cross", "square2": "2 x 2",
	"square3": "3 x 3", "big_cross": "Big cross", "row_pair": "Two rows", "all": "Whole side"}
const REACH_MELEE := "Front foe"
const REACH_RANGED := "Rear foe"
const REACH_SUMMON := "Summon"
## The windows picture every action as aimed here, the middle of a side.
const SAMPLE_AIM := Vector2i(1, 2)

## Every unit that has been in the battle, by id. Read only.
var fighters: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var round_number := 0
## Whose turn it is, or -1.
var current_id := -1
## every command this battle has taken, in order. Read only.
var history: Array[Dictionary] = []
## The spread of every rolled number. A probe may set it to 0 to read exact
## figures.
var variance := VARIANCE

var _queue: Array[int] = []
## id -> Monster.
var _monsters: Array = []
## Each team's Resonance: element -> charge 0-3. Every unit's own bars are a copy, kept
## by `_set_bar`, so the catalog `Monster` can go on answering `can_cast` and its bonus.
var _bars: Array[Dictionary] = [{}, {}]
## id -> {action name: turns left} for the elementless actions, which the
## catalog `Monster` does not know.
var _basic_cooldowns: Array[Dictionary] = []
## Spell name -> its entry in the spell table.
var _table: Dictionary = {}
## Action name -> `_plan`.
var _plans: Dictionary = {}
## Where the acting unit stood before its step, or HERE if it has not stepped.
var _stepped_from := HERE
var _acted := false
var _summoned := [0, 0]
## What `setup` was last given: `{roster, seed, table}`, for `moment`.
var _start := {}


## Starts a battle. Roster entries carry `label`, `team`, `monster` (a catalog
## name) and `tile`, and optionally `level` (1), `summon` (how many summons it
## may have out, 1) and `extra_spells` (catalog spells on top of the monster's
## kit). Any other key, such as `texture`, is carried along for the scene.
##
## `spell_table` is laid over `data/formation_spells.json`, entry by entry, in
## the same format; a probe injects summons with it.
##
## Returns false, with an error and no units, when the roster or the table
## cannot be played.
##
## Each unit in `fighters` has its roster keys plus `id`, `race`, `archetype`,
## `elements`, `hp`, `max_hp`, `atk`, `def`, `spd`, `luck`, `defending`,
## `summoner` (-1 for a fighter) and `behaviour` ("" for a fighter).
func setup(roster: Array, seed_value: int, spell_table: Dictionary = {}) -> bool:
	fighters.clear()
	_monsters.clear()
	_bars = [{}, {}]
	_basic_cooldowns.clear()
	_queue.clear()
	_plans.clear()
	_summoned = [0, 0]
	round_number = 0
	current_id = -1
	_stepped_from = HERE
	_acted = false
	history.clear()
	_start = {"roster": roster.duplicate(true), "seed": seed_value, "table": spell_table.duplicate(true)}
	rng.seed = seed_value
	_table = Grid.load_spells().duplicate()
	_table.merge(spell_table, true)
	var problem := _table_problem()
	if problem == "":
		problem = _roster_problem(roster)
	if problem != "":
		push_error("FormationRules: %s" % problem)
		return false
	for entry: Dictionary in roster:
		var unit := entry.duplicate()
		unit["summon"] = int(entry.get("summon", SUMMON_DEFAULT))
		unit["summoner"] = -1
		unit["behaviour"] = ""
		_add_unit(unit)
	return true


func _table_problem() -> String:
	for spell_name in _table:
		if not SpellReferencesScript.hasReference(str(spell_name)):
			return "the table names an unknown spell '%s'" % spell_name
		var entry: Dictionary = _table[spell_name]
		if entry.has("SUMMON"):
			var summon: Dictionary = entry["SUMMON"]
			if not MonsterReferencesScript.hasReference(str(summon.get("MONSTER", ""))):
				return "'%s' summons an unknown monster '%s'" % [spell_name, summon.get("MONSTER", "")]
			if not BEHAVIOURS.has(summon.get("BEHAVIOUR")):
				return "'%s' summons with an unknown behaviour '%s'" % [spell_name, summon.get("BEHAVIOUR")]
		elif not Grid.SHAPES.has(entry.get("SHAPE")):
			return "'%s' has an unknown shape '%s'" % [spell_name, entry.get("SHAPE")]
	return ""


func _roster_problem(roster: Array) -> String:
	var taken := {}
	var teams := [0, 0]
	for index in roster.size():
		var entry: Dictionary = roster[index]
		var monster_name := str(entry.get("monster", ""))
		if not MonsterReferencesScript.hasReference(monster_name):
			return "roster entry %d has an unknown monster '%s'" % [index, monster_name]
		var team := int(entry.get("team", -1))
		if team != TEAM_A and team != TEAM_B:
			return "roster entry %d has no team" % index
		teams[team] += 1
		var tile: Variant = entry.get("tile")
		if not tile is Vector2i or not Grid.contains(tile):
			return "roster entry %d stands on no tile: %s" % [index, tile]
		if taken.has([team, tile]):
			return "two units of team %d stand on %s" % [team, tile]
		taken[[team, tile]] = true
		for spell_name in entry.get("extra_spells", []):
			if not SpellReferencesScript.hasReference(str(spell_name)):
				return "roster entry %d carries an unknown spell '%s'" % [index, spell_name]
	if teams[TEAM_A] == 0 or teams[TEAM_B] == 0:
		return "a team has nobody in it"
	return ""


## Appends one unit, built from its catalog monster, and returns its id.
func _add_unit(unit: Dictionary) -> int:
	var id := fighters.size()
	var level := int(unit.get("level", 1))
	var monster = MonsterFactoryScript.createMonster(str(unit["monster"]), id, level)
	unit["id"] = id
	unit["level"] = level
	unit["race"] = monster.race
	unit["archetype"] = str(MonsterReferencesScript.getReference(unit["monster"]).get("ARCHETYPE", ""))
	if not ROW_STRIKES.has(unit["archetype"]):
		push_error("FormationRules: %s has archetype '%s', which has no row table"
			% [unit["monster"], unit["archetype"]])
	unit["elements"] = monster.elements.duplicate()
	unit["max_hp"] = monster.max_hitpoints * HP_SCALE
	unit["hp"] = unit["max_hp"]
	unit["atk"] = monster.atk
	unit["def"] = monster.def
	unit["spd"] = monster.speed
	unit["luck"] = monster.luck
	unit["defending"] = false
	for spell_name in unit.get("extra_spells", []):
		_add_extra_spell(monster, str(spell_name))
	for element: String in monster.resonance_bars:
		monster.resonance_bars[element] = int(_bars[int(unit["team"])].get(element, 0))
	_monsters.append(monster)
	_basic_cooldowns.append({})
	fighters.append(unit)
	return id


## A team's charge, told to every unit of it that has the element, the fallen too.
func _set_bar(team: int, element: String, charge: int) -> void:
	_bars[team][element] = clampi(charge, 0, 3)
	for id in fighters.size():
		if int(fighters[id]["team"]) == team and _monsters[id].resonance_bars.has(element):
			_monsters[id].resonance_bars[element] = _bars[team][element]


## The one charge an action costs the team of its targets: from the highest bar of the
## first of them that has any.
func _dent(targets: Array[int]) -> void:
	for target in targets:
		var lost: Dictionary = _monsters[target].lose_one_resonance_bar()
		if not lost.is_empty():
			_set_bar(int(fighters[target]["team"]), lost["element"], lost["new_charge"])
			return


## An extra spell joins the first set of its own element or opens a new one, as
## the selection screen lists it. One the monster already knows is not added
## twice. `Monster.can_cast` refuses elements the monster does not have, so the
## spell's are opened to it; the unit's shown `elements` stay the catalog's.
static func _add_extra_spell(monster, spell_name: String) -> void:
	for spell_set in monster.spellSets:
		for known in spell_set:
			if known.name == spell_name:
				return
	var spell = SpellFactoryScript.createSpell(spell_name)
	var elements: Array[String] = spell.getElements()
	for element in elements:
		if not monster.elements.has(element):
			monster.elements.append(element)
			monster.resonance_bars[element] = 0
	for spell_set in monster.spellSets:
		var home := _home_element(spell_set)
		if elements.has(home) or (elements.is_empty() and home == "none"):
			spell_set.append(spell)
			return
	monster.spellSets.append([spell])


# --- Reading the board ---


func fighter(id: int) -> Dictionary:
	return fighters[id]


func is_alive(id: int) -> bool:
	return int(fighters[id]["hp"]) > 0


func is_summon(id: int) -> bool:
	return int(fighters[id]["summoner"]) != -1


func is_turret(id: int) -> bool:
	return str(fighters[id]["behaviour"]) == BEHAVIOUR_TURRET


## Every unit of the team still standing, summons included.
func living(team: int) -> Array[int]:
	var ids: Array[int] = []
	for entry in fighters:
		if int(entry["team"]) == team and int(entry["hp"]) > 0:
			ids.append(int(entry["id"]))
	return ids


## The same without summons: the ones that decide the battle.
func living_fighters(team: int) -> Array[int]:
	return living(team).filter(func(id: int) -> bool: return not is_summon(id))


## The living summons of one summoner.
func summons_of(id: int) -> Array[int]:
	return living(int(fighters[id]["team"])).filter(
		func(other: int) -> bool: return int(fighters[other]["summoner"]) == id)


## The living unit on a tile, or -1.
func unit_at(team: int, tile: Vector2i) -> int:
	return int(_occupants(team).get(tile, -1))


func enemy_team(team: int) -> int:
	return TEAM_B if team == TEAM_A else TEAM_A


## Tile -> id of the living units of a team, with `mover` standing on `from`
## instead of its own tile when one is given.
func _occupants(team: int, mover: int = -1, from: Vector2i = HERE) -> Dictionary:
	var out := {}
	for entry in fighters:
		if int(entry["team"]) == team and int(entry["hp"]) > 0:
			var tile: Vector2i = entry["tile"]
			if from != HERE and int(entry["id"]) == mover:
				tile = from
			out[tile] = int(entry["id"])
	return out


func _tile_of(id: int, from: Vector2i) -> Vector2i:
	return fighters[id]["tile"] if from == HERE else from


## Strikes of the unit's elementless actions in the row it stands in.
func strikes(id: int, from: Vector2i = HERE) -> int:
	return int(ROW_STRIKES.get(fighters[id]["archetype"], [1, 1, 1])[_tile_of(id, from).x])


## The factor on the unit's spell damage and healing in the row it stands in.
func spell_power(id: int, from: Vector2i = HERE) -> float:
	return float(ROW_POWER.get(fighters[id]["archetype"], [1.0, 1.0, 1.0])[_tile_of(id, from).x])


# --- Turns ---


## The team left standing, or -1 while both still have a fighter. Summons do not
## count.
func winner() -> int:
	var a_alive := not living_fighters(TEAM_A).is_empty()
	var b_alive := not living_fighters(TEAM_B).is_empty()
	if a_alive and not b_alive:
		return TEAM_A
	if b_alive and not a_alive:
		return TEAM_B
	return -1


## Hands the turn to the next living unit, opening a new round when the current
## one is spent. Returns its id, or -1 once the battle is over.
func begin_turn() -> int:
	if fighters.is_empty() or winner() != -1:
		current_id = -1
		return -1
	while true:
		if _queue.is_empty():
			_open_round()
		var next: int = _queue.pop_front()
		if is_alive(next):
			_open_turn(next)
			history.append({"do": "turn"})
			return next
	return -1


func _open_turn(id: int) -> void:
	current_id = id
	_stepped_from = HERE
	_acted = false
	# Defend lasts until the defender's own next turn.
	fighters[id]["defending"] = false


## SPD, then the row nearer the front, then id. The order is settled when the
## round opens, so a summon first acts in the round after it appeared.
func _open_round() -> void:
	round_number += 1
	var order: Array[int] = []
	for entry in fighters:
		if int(entry["hp"]) > 0:
			order.append(int(entry["id"]))
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(fighters[a]["spd"])
		var sb := int(fighters[b]["spd"])
		if sa != sb:
			return sa > sb
		var ra: int = fighters[a]["tile"].x
		var rb: int = fighters[b]["tile"].x
		return ra < rb if ra != rb else a < b
	)
	_queue = order


# --- Moving ---


## The tiles the unit may step to now: empty neighbours on its own side, once a
## turn, before acting. Turrets never move.
func legal_moves(id: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if id != current_id or _acted or _stepped_from != HERE or is_turret(id) or not is_alive(id):
		return out
	var taken := _occupants(int(fighters[id]["team"]))
	for tile in Grid.neighbours(fighters[id]["tile"]):
		if not taken.has(tile):
			out.append(tile)
	return out


## Steps the acting unit and returns its `EVENT_MOVE`, or nothing, with an
## error, for an illegal step. The turn goes on.
func move(id: int, tile: Vector2i) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not legal_moves(id).has(tile):
		push_error("FormationRules: unit %d cannot step to %s" % [id, tile])
		return events
	history.append({"do": "move", "id": id, "tile": tile})
	_stepped_from = fighters[id]["tile"]
	fighters[id]["tile"] = tile
	events.append(_move_event(EVENT_MOVE, id, id, _stepped_from, tile))
	return events


func can_undo_move(id: int) -> bool:
	return id == current_id and not _acted and _stepped_from != HERE


## Takes the step back; the unit may then step again.
func undo_move(id: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not can_undo_move(id):
		push_error("FormationRules: unit %d has no step to take back" % id)
		return events
	history.append({"do": "undo", "id": id})
	var left: Vector2i = fighters[id]["tile"]
	fighters[id]["tile"] = _stepped_from
	events.append(_move_event(EVENT_MOVE, id, id, left, _stepped_from))
	_stepped_from = HERE
	return events


# --- Saving and replaying ---


## The battle so far as text: what it was set up with and every command since.
func moment() -> String:
	return var_to_str({"roster": _start.get("roster", []), "seed": _start.get("seed", 0),
		"table": _start.get("table", {}), "history": history})


## Sets the battle up as `moment` told it and runs the first `count` commands,
## or all of them for -1. Each goes through the public function, so it is
## checked again. Returns false, with an error, when `text` is no moment or a
## command is refused.
func replay(text: String, count: int = -1) -> bool:
	var data: Variant = str_to_var(text)
	if not (data is Dictionary and data.get("roster") is Array and data.get("seed") is int
			and data.get("table") is Dictionary and data.get("history") is Array):
		push_error("FormationRules: replay was given no moment")
		return false
	if not setup(data["roster"], data["seed"], data["table"]):
		push_error("FormationRules: replay could not set the battle up")
		return false
	var commands: Array = data["history"]
	var total := commands.size() if count < 0 else mini(count, commands.size())
	for index in total:
		if not _replay_command(commands[index]):
			push_error("FormationRules: replay refused command %d: %s" % [index, commands[index]])
			return false
	return true


## Whether the command was taken: an accepted one is the only kind `history`
## grows by.
func _replay_command(command: Variant) -> bool:
	if not command is Dictionary:
		return false
	var taken := history.size()
	var id: Variant = command.get("id")
	match command.get("do"):
		"turn":
			begin_turn()
		"move":
			if id is int and command.get("tile") is Vector2i:
				move(id, command["tile"])
		"undo":
			if id is int:
				undo_move(id)
		"act":
			if id is int and command.get("action") is String and command.has("aim"):
				act(id, command["action"], command["aim"])
	return history.size() > taken


## Opens the unit's turn with everything it knows castable. For checks and the
## Lab; not part of `history`.
func stand_ready(id: int) -> void:
	_open_turn(id)
	var monster = _monsters[id]
	monster.spell_cooldowns.clear()
	_basic_cooldowns[id].clear()
	for spell_set in monster.spellSets:
		for spell in spell_set:
			for element in spell.getElements():
				if not monster.elements.has(element):
					monster.elements.append(element)
			for element in spell.getResonanceElements():
				monster.resonance_bars[element] = 0
				_set_bar(int(fighters[id]["team"]), element, 3)


# --- What an action does ---


static func is_basic(action: String) -> bool:
	return not _basic(action).is_empty()


static func _basic(action: String) -> Dictionary:
	for basic: Dictionary in BASIC_ACTIONS:
		if basic["name"] == action:
			return basic
	return {}


func action_label(action: String) -> String:
	return str(ACTION_LABELS.get(action, action))


## The TARGET_* kind of an action.
func target_kind(action: String) -> String:
	return str(_plan(action)["kind"])


## What has to be pointed at before acting: AIM_UNIT, AIM_TILE or AIM_NONE.
func aim_kind(action: String) -> String:
	return str(_plan(action)["aim"])


## What a spell summons, as its `SUMMON` entry in the spell table, or {} when it
## summons nothing. A copy.
func summon_entry(action: String) -> Dictionary:
	return (_table.get(action, {}).get("SUMMON", {}) as Dictionary).duplicate(true)


## The team on whose side the action lands.
func aim_team(id: int, action: String) -> int:
	var team := int(fighters[id]["team"])
	var kind := target_kind(action)
	return enemy_team(team) if kind == TARGET_FOE or kind == TARGET_FOES else team


## How an action is aimed, from the catalog and the spell table:
## `{kind, aim, shape, placed, ranged}`.
func _plan(action: String) -> Dictionary:
	if _plans.has(action):
		return _plans[action]
	var plan := {"kind": TARGET_SELF, "aim": AIM_NONE, "shape": "", "placed": "", "ranged": false}
	if is_basic(action):
		plan["kind"] = TARGET_FOE
	elif not ACTION_LABELS.has(action):
		var reference: Dictionary = SpellReferencesScript.getReference(action)
		var entry: Dictionary = _table.get(action, {})
		plan["ranged"] = int(reference.get("RANGE", 1)) >= 2
		plan["kind"] = TARGET_SUMMON if entry.has("SUMMON") else _target_kind_of(reference)
		if plan["kind"] == TARGET_FOES or plan["kind"] == TARGET_ALLIES:
			if not entry.has("SHAPE"):
				push_error("FormationRules: the area spell '%s' has no shape" % action)
			plan["shape"] = str(entry.get("SHAPE", "cross"))
			plan["placed"] = str(entry.get("PLACED", "aim"))
	match plan["kind"]:
		TARGET_FOE, TARGET_ALLY:
			plan["aim"] = AIM_UNIT
		TARGET_SUMMON:
			plan["aim"] = AIM_TILE
		TARGET_FOES, TARGET_ALLIES:
			plan["aim"] = AIM_TILE if plan["placed"] == "aim" else AIM_NONE
	_plans[action] = plan
	return plan


## Whether `act` would take this action from this unit now, given a legal aim.
## - A turret has its first elementless action when its lane holds a foe, and
##   otherwise only Wait.
## - Everyone else has Defend, the elementless actions that are not resting, and
##   the spells `Monster.can_cast` allows. A summon spell also needs room under
##   the caster's and the team's limits, and an empty tile.
func can_use(id: int, action: String) -> bool:
	if not is_alive(id):
		return false
	if is_turret(id):
		var has_foe := not legal_aims(id, ACTION_PUNCH).is_empty()
		return (action == ACTION_PUNCH and has_foe) or (action == ACTION_WAIT and not has_foe)
	if action == ACTION_WAIT:
		return false
	if action == ACTION_DEFEND:
		return true
	if is_basic(action):
		return int(_basic_cooldowns[id].get(action, 0)) <= 0
	var spell = _find_spell(id, action)
	if spell == null or not _monsters[id].can_cast(spell):
		return false
	return target_kind(action) != TARGET_SUMMON or _has_summon_room(id)


func _has_summon_room(id: int) -> bool:
	var team := int(fighters[id]["team"])
	var out := living(team)
	if summons_of(id).size() >= int(fighters[id]["summon"]) or out.size() >= Grid.DEPTH * Grid.LANES:
		return false
	return out.size() - living_fighters(team).size() < TEAM_SUMMON_CAP


## Every action `can_use` allows now: elementless, Defend, then spells in
## catalog order.
func actions_for(id: int) -> Array[String]:
	var out: Array[String] = []
	for action: String in [ACTION_PUNCH, ACTION_SLASH, ACTION_PRESS, ACTION_DEFEND, ACTION_WAIT]:
		if can_use(id, action):
			out.append(action)
	for spell_set in _monsters[id].spellSets:
		for spell in spell_set:
			if can_use(id, spell.name):
				out.append(spell.name)
	return out


## Every aim the action may take: unit ids, tiles, or a single null when it is
## not aimed, so `for aim in legal_aims(...)` covers all three. It looks at the
## board only, not at cooldowns or limits; `can_use` does that.
func legal_aims(id: int, action: String, from: Vector2i = HERE) -> Array:
	var team := int(fighters[id]["team"])
	var plan := _plan(action)
	match plan["kind"]:
		TARGET_FOE:
			return _reach(id, bool(plan["ranged"]), _tile_of(id, from).y)
		TARGET_ALLY:
			return living(team)
		TARGET_SUMMON:
			var taken := _occupants(team, id, from)
			return Grid.all_tiles().filter(func(tile: Vector2i) -> bool: return not taken.has(tile))
	return Grid.all_tiles() if plan["aim"] == AIM_TILE else [null]


## The foes one-foe actions reach from a lane, one per lane at most: the
## foremost for melee, the rearmost for ranged. The lane itself and its
## neighbours; if they are all empty, the nearest lanes that hold a foe, both
## when they are equally near. A turret sees its own lane alone.
func _reach(id: int, ranged: bool, lane: int) -> Array[int]:
	var by_lane := {}
	for foe in living(enemy_team(int(fighters[id]["team"]))):
		var tile: Vector2i = fighters[foe]["tile"]
		if by_lane.has(tile.y):
			var other: int = fighters[by_lane[tile.y]]["tile"].x
			if (tile.x > other) != ranged:
				continue
		by_lane[tile.y] = foe
	var widest := 0 if is_turret(id) else Grid.LANES - 1
	var limit := mini(1, widest)
	while limit < widest and not by_lane.keys().any(
			func(other: int) -> bool: return absi(other - lane) <= limit):
		limit += 1
	var out: Array[int] = []
	for other in Grid.LANES:
		if by_lane.has(other) and absi(other - lane) <= limit:
			out.append(by_lane[other])
	return out


## Where an aim would land and on whom, changing nothing:
## `{"team", "tiles": Array[Vector2i], "targets": Array[int]}`, targets in tile
## order, front row first. A summon's tile has no targets.
func affected(id: int, action: String, aim: Variant = null, from: Vector2i = HERE) -> Dictionary:
	var plan := _plan(action)
	var team := aim_team(id, action)
	var standing := _tile_of(id, from)
	var tiles: Array[Vector2i] = []
	var targets: Array[int] = []
	match plan["kind"]:
		TARGET_FOE, TARGET_ALLY:
			targets.append(int(aim))
			tiles.append(_tile_of(int(aim), from if int(aim) == id else HERE))
		TARGET_SELF:
			targets.append(id)
			tiles.append(standing)
		TARGET_SUMMON:
			tiles.append(aim)
		_:
			var centre: Vector2i = standing
			if plan["placed"] == "aim":
				centre = aim
			elif plan["placed"] == "caster_lane":
				centre = Vector2i(0, standing.y)
			tiles = Grid.tiles(plan["shape"], centre)
			var occupants := _occupants(team, id, from)
			for tile in tiles:
				if occupants.has(tile):
					targets.append(occupants[tile])
	return {"team": team, "tiles": tiles, "targets": targets}


## What an action is expected to do, on average and without rolling:
## `{"team", "tiles", "effects"}`. Each effect is
## `{"id", "damage", "heal", "falls"}` for one unit `affected` names. `damage` and
## `heal` are HP really lost or gained, so never more than the unit has left to
## lose or gain; `falls` says the average blow is enough. All are zero for a
## spell that changes no HP.
func forecast(id: int, action: String, aim: Variant = null, from: Vector2i = HERE) -> Dictionary:
	var landing := affected(id, action, aim, from)
	var effects: Array[Dictionary] = []
	var crit := 1.0 + _crit_chance(id) * (CRIT_MULTIPLIER - 1.0)
	var basic := _basic(action)
	var spell = null
	if basic.is_empty() and not ACTION_LABELS.has(action):
		spell = _find_spell(id, action)
	for target: int in landing["targets"]:
		var unit := fighters[target]
		var damage := 0.0
		var heal := 0.0
		if not basic.is_empty():
			damage = _blow(id, target, int(basic["damage"]), "none", STRIKE_SHARE) \
				* strikes(id, from) * STRIKE_HIT_CHANCE * crit
		elif spell != null and spell.heals:
			heal = _mend(id, spell, from)
		elif spell != null:
			var share := _spell_share(id, action, from)
			for line in spell.damage_lines:
				if int(line.get("damage", 0)) > 0:
					damage += _blow(id, target, int(line["damage"]), str(line.get("element", "none")),
						share) * crit
		if bool(unit["defending"]):
			damage *= DEFEND_FACTOR
		var hp := float(unit["hp"])
		effects.append({
			"id": target,
			"damage": minf(damage, hp),
			"heal": minf(heal, float(unit["max_hp"]) - hp),
			"falls": damage >= hp,
		})
	return {"team": landing["team"], "tiles": landing["tiles"], "effects": effects}


# --- Acting ---


## Resolves the acting unit's action and returns what happened, in the order it
## should be shown. Every event has the same keys:
## `{kind, actor, target, amount, crit, spell, element, multiplier, strike, from, to}`.
## `spell` is the spell or action name ("" for Defend and Wait), `element` that of
## the hit or heal, `multiplier` the race matchup, `strike` which strike of an
## elementless action this is (0 up), and `from` / `to` the tiles of a move, push,
## summon (`to`) or leave (`from`), else HERE.
##
## Order: the hits, with an `EVENT_DOWN` right after the one that fells; then an
## `EVENT_LEAVE` for each summon whose summoner fell, so one caught in the same
## blast is hit first and goes down on its own account; then the push, at most
## one per action, onto a tile that may only just have come free.
##
## Strikes left over when the target falls are lost.
##
## An illegal action or aim, or a second action in one turn, returns nothing,
## with an error, and changes nothing.
func act(actor_id: int, action: String, aim: Variant = null) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var problem := ""
	if actor_id != current_id or _acted:
		problem = "it is not its turn"
	elif not can_use(actor_id, action):
		problem = "it cannot be used now"
	elif not legal_aims(actor_id, action).any(func(legal: Variant) -> bool:
			return typeof(legal) == typeof(aim) and legal == aim):
		problem = "%s is no legal aim" % [aim]
	if problem != "":
		push_error("FormationRules: unit %d, '%s': %s" % [actor_id, action, problem])
		return events
	history.append({"do": "act", "id": actor_id, "action": action, "aim": aim})
	_acted = true
	var monster = _monsters[actor_id]
	if action == ACTION_DEFEND:
		fighters[actor_id]["defending"] = true
		events.append(_event(EVENT_DEFEND, actor_id, -1))
	elif action == ACTION_WAIT:
		events.append(_event(EVENT_WAIT, actor_id, -1))
	elif is_basic(action):
		var basic := _basic(action)
		var crit := _strike(events, actor_id, int(aim), basic)
		_settle(events, actor_id, int(aim) if crit else -1)
		if int(basic["rest"]) > 0:
			# As `Monster.record_cast`: the tick below spends one at once.
			_basic_cooldowns[actor_id][action] = int(basic["rest"])
	else:
		var spell = _find_spell(actor_id, action)
		if target_kind(action) == TARGET_SUMMON:
			_summon(events, actor_id, spell, aim)
		else:
			var crit := _cast(events, actor_id, spell, aim)
			var pushes := crit and target_kind(action) == TARGET_FOE
			_settle(events, actor_id, int(aim) if pushes else -1)
		monster.record_cast(spell)
		for element: String in monster.resonance_bars:
			_set_bar(int(fighters[actor_id]["team"]), element, monster.get_resonance(element))
	# The canonical turn end: cooldowns tick once per own turn, after acting.
	monster.tick_cooldowns()
	var resting: Dictionary = _basic_cooldowns[actor_id]
	for resting_action in resting.keys():
		resting[resting_action] = maxi(0, int(resting[resting_action]) - 1)
	return events


## An elementless action: as many strikes as the row gives, each with its own
## hit and crit. Returns whether any of them was a crit.
func _strike(events: Array[Dictionary], actor_id: int, target_id: int, basic: Dictionary) -> bool:
	var action := str(basic["name"])
	var any_crit := false
	for index in strikes(actor_id):
		if not is_alive(target_id):
			break
		if rng.randf() >= STRIKE_HIT_CHANCE:
			events.append(_event(EVENT_MISS, actor_id, target_id, 0, false, action, "none", 1.0, index))
			continue
		var crit := _roll_crit(actor_id)
		any_crit = any_crit or crit
		_damage(events, actor_id, target_id,
			_blow(actor_id, target_id, int(basic["damage"]), "none", STRIKE_SHARE),
			crit, action, "none", index)
	if any_crit:
		_dent([target_id])
	return any_crit


## Returns whether any target took a crit.
func _cast(events: Array[Dictionary], actor_id: int, spell, aim: Variant) -> bool:
	var targets: Array[int] = affected(actor_id, spell.name, aim)["targets"]
	if targets.is_empty():
		events.append(_event(EVENT_EMPTY, actor_id, -1, 0, false, spell.name, _first_element(spell)))
		return false
	var any_crit := false
	var dented: Array[int] = []
	var share := _spell_share(actor_id, spell.name, HERE)
	for target in targets:
		if spell.heals:
			_heal(events, actor_id, target, spell)
		elif _has_damage(spell):
			# One crit roll per target, shared by its damage lines (canonical).
			var crit := _roll_crit(actor_id)
			var decay := crit
			any_crit = any_crit or crit
			for line in spell.damage_lines:
				if int(line.get("damage", 0)) <= 0 or not is_alive(target):
					continue
				var element := str(line.get("element", "none"))
				_damage(events, actor_id, target,
					_blow(actor_id, target, int(line["damage"]), element, share), crit, spell.name, element)
				decay = decay or _matchup(target, element) > 1.0
			if decay:
				dented.append(target)
		else:
			events.append(_event(EVENT_EFFECT, actor_id, target, 0, false, spell.name,
				_first_element(spell)))
	_dent(dented)
	return any_crit


## After the hits: summons of the fallen leave, then the push, if any.
func _settle(events: Array[Dictionary], actor_id: int, pushed_id: int) -> void:
	for entry in fighters:
		var summoner := int(entry["summoner"])
		if summoner != -1 and int(entry["hp"]) > 0 and not is_alive(summoner):
			entry["hp"] = 0
			events.append(_move_event(EVENT_LEAVE, actor_id, int(entry["id"]), entry["tile"], HERE))
	if pushed_id == -1 or not is_alive(pushed_id) or is_turret(pushed_id):
		return
	var unit := fighters[pushed_id]
	var from: Vector2i = unit["tile"]
	var to := from + Vector2i(1, 0)
	if Grid.contains(to) and unit_at(int(unit["team"]), to) == -1:
		unit["tile"] = to
		events.append(_move_event(EVENT_PUSH, actor_id, pushed_id, from, to))


## The new unit has its summoner's Level, cannot summon, and carries `texture`
## and `frame` from the table for the scene.
func _summon(events: Array[Dictionary], actor_id: int, spell, tile: Vector2i) -> void:
	var summon: Dictionary = _table[spell.name]["SUMMON"]
	var team := int(fighters[actor_id]["team"])
	_summoned[team] += 1
	var unit := {
		"label": "%sS%d" % ["A" if team == TEAM_A else "B", _summoned[team]],
		"team": team,
		"monster": str(summon["MONSTER"]),
		"level": int(fighters[actor_id]["level"]),
		"tile": tile,
		"summon": 0,
		"summoner": actor_id,
		"behaviour": str(summon["BEHAVIOUR"]),
	}
	if summon.has("TEXTURE"):
		unit["texture"] = str(summon["TEXTURE"])
	if summon.has("FRAME"):
		var f: Array = summon["FRAME"]
		unit["frame"] = Rect2i(int(f[0]), int(f[1]), int(f[2]), int(f[3]))
	var id := _add_unit(unit)
	var event := _move_event(EVENT_SUMMON, actor_id, id, HERE, tile)
	event["spell"] = spell.name
	event["element"] = _first_element(spell)
	events.append(event)


# --- Amounts. `act` rolls around these; `forecast` reads them as they are ---


## One blow before its roll, crit and Defend.
func _blow(actor_id: int, target_id: int, damage: int, element: String, share: float) -> float:
	var raw := maxi(1, _monsters[actor_id].get_effective_atk() + damage
		- _monsters[target_id].get_effective_def())
	return float(raw * DAMAGE_SCALE) * _matchup(target_id, element) * share


## Canonical heal: the spell's HEAL_AMOUNT, else caster ATK plus its first
## damage line; here also times the caster's row.
func _mend(actor_id: int, spell, from: Vector2i) -> float:
	var base: int = spell.heal_amount
	if base <= 0:
		var first := 0
		if not spell.damage_lines.is_empty():
			first = int(spell.damage_lines[0].get("damage", 0))
		base = maxi(1, _monsters[actor_id].get_effective_atk() + first)
	return float(base * HEAL_SCALE) * spell_power(actor_id, from)


## The caster's row times, for a shape, what each unit in it takes.
func _spell_share(actor_id: int, action: String, from: Vector2i) -> float:
	return spell_power(actor_id, from) * float(SHAPE_SHARES.get(_plan(action)["shape"], 1.0))


func _matchup(target_id: int, element: String) -> float:
	return RaceReferencesScript.getDamageMultiplier(str(fighters[target_id]["race"]), element)


## The event shows what was rolled, not what fit, so a heal on a nearly full
## ally still reads as the spell's strength.
func _heal(events: Array[Dictionary], actor_id: int, target_id: int, spell) -> void:
	var amount := _roll(_mend(actor_id, spell, HERE))
	var target := fighters[target_id]
	target["hp"] = mini(int(target["max_hp"]), int(target["hp"]) + amount)
	events.append(_event(EVENT_HEAL, actor_id, target_id, amount, false, spell.name,
		_first_element(spell)))


func _damage(events: Array[Dictionary], actor_id: int, target_id: int, blow: float, crit: bool,
		action: String, element: String, strike: int = 0) -> void:
	var amount := _roll(blow * (CRIT_MULTIPLIER if crit else 1.0))
	var target := fighters[target_id]
	if bool(target["defending"]):
		amount = maxi(1, int(round(float(amount) * DEFEND_FACTOR)))
	target["hp"] = maxi(0, int(target["hp"]) - amount)
	var matchup := _matchup(target_id, element)
	events.append(_event(EVENT_HIT, actor_id, target_id, amount, crit, action, element, matchup, strike))
	if int(target["hp"]) == 0:
		events.append(_event(EVENT_DOWN, actor_id, target_id, 0, false, action, element, 1.0, strike))


func _crit_chance(id: int) -> float:
	return _monsters[id].get_critical_chance()


func _roll_crit(actor_id: int) -> bool:
	var chance := _crit_chance(actor_id)
	return chance > 0.0 and rng.randf() < chance


func _roll(power: float) -> int:
	if variance <= 0.0:
		return maxi(1, int(round(power)))
	return maxi(1, int(round(power * rng.randf_range(1.0 - variance, 1.0 + variance))))


func _event(kind: String, actor: int, target: int, amount: int = 0, crit: bool = false,
		action: String = "", element: String = "none", multiplier: float = 1.0,
		strike: int = 0) -> Dictionary:
	return {"kind": kind, "actor": actor, "target": target, "amount": amount, "crit": crit,
		"spell": action, "element": element, "multiplier": multiplier, "strike": strike,
		"from": HERE, "to": HERE}


func _move_event(kind: String, actor: int, target: int, from: Vector2i, to: Vector2i) -> Dictionary:
	var event := _event(kind, actor, target)
	event["from"] = from
	event["to"] = to
	return event


# --- Catalog folding ---


## Catalog targeting folded onto the grid: TARGET_TYPE self, single and area
## become the caster, one unit and a shape; HEALS turns the spell towards
## allies; SELF_RADIUS > 0 widens a self spell to a shape on the side AOE_TARGETS
## names (allies unless it says enemies).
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
## of the set's first spell.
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


# --- Spell view, for the action window ---


## Every Resonance bar the team has, element -> charge 0-3: one for each element a living
## unit of it has, in the order the units joined.
func team_charges(team: int) -> Dictionary:
	var out := {}
	for id in fighters.size():
		if int(fighters[id]["team"]) == team and is_alive(id):
			out.merge(charges(id))
	return out


## Every Resonance bar the unit has, element -> charge 0-3.
func charges(id: int) -> Dictionary:
	var out := {}
	for element in _monsters[id].elements:
		out[str(element)] = _monsters[id].get_resonance(str(element))
	return out


## The unit's spell sets in catalog order, as `FormationSpellWindow` draws them:
## `{"element", "code", "charge", "spells"}`, each spell with the keys of
## `_spell_entry`. A fresh copy; editing it changes nothing.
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


## The elementless actions as one more set, for the window's first tab. It has
## no bar, which `"charged": false` says.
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


## One action of the unit's kit as a window row, or {} when it does not know it.
func spell_info(id: int, action: String) -> Dictionary:
	if is_basic(action):
		return _basic_entry(id, _basic(action))
	var spell = _find_spell(id, action)
	return {} if spell == null else _spell_entry(id, spell)


## `power_lines` is the number of strikes the unit's row gives it.
func _basic_entry(id: int, basic: Dictionary) -> Dictionary:
	var action := str(basic["name"])
	return {
		"name": action,
		"elements": ["none"],
		"level": int(basic["level"]),
		"cooldown": int(_basic_cooldowns[id].get(action, 0)),
		"castable": can_use(id, action),
		"target": TARGET_FOE,
		"tiles": [SAMPLE_AIM] as Array[Vector2i],
		"reach": REACH_MELEE,
		"status": "",
		"negative": false,
		"rest": int(basic["rest"]),
		# The elementless actions have no catalog text yet: the user writes it.
		"desc": "",
		"power": int(basic["damage"]),
		"power_lines": strikes(id),
		"power_flat": false,
		"heals": false,
		"bar": "",
		"charge_before": 0,
		"charge_after": 0,
		"matchups": [],
	}


## The arc window's row, plus the two keys `FormationSpellWindow` adds:
## - `tiles`: the tiles it would hit aimed at SAMPLE_AIM, whoever casts it and
##   from wherever; that tile alone for a spell without a shape.
## - `reach`: the words for it, "" where the window's own word fits.
func _spell_entry(id: int, spell) -> Dictionary:
	var plan := _plan(spell.name)
	var summons: bool = plan["kind"] == TARGET_SUMMON
	var tiles: Array[Vector2i] = [SAMPLE_AIM]
	var reach := ""
	if plan["shape"] != "":
		reach = SHAPE_WORDS[plan["shape"]]
		tiles = Grid.tiles(plan["shape"], SAMPLE_AIM)
	elif summons:
		reach = REACH_SUMMON
	elif plan["kind"] == TARGET_FOE:
		reach = REACH_RANGED if plan["ranged"] else REACH_MELEE
	var entry := {
		"name": spell.name,
		"elements": spell.getElements(),
		"level": spell.sequence_level,
		"cooldown": int(_monsters[id].spell_cooldowns.get(spell.name, 0)),
		"castable": can_use(id, spell.name),
		"target": plan["kind"],
		"tiles": tiles,
		"reach": reach,
		# On a spell that summons, the summon replaces the catalog effect.
		"status": "" if summons else _status_of(spell),
		"negative": false if summons else _status_negative(spell),
		"rest": int(spell.cooldown),
	}
	entry.merge(_ledger_fields(id, spell, plan["kind"]))
	return entry


## What the window's ledger shows beside the row:
## - `desc`: the catalog DESC, "" when it has none.
## - `power`: the largest damage line's damage, added to ATK, or a heal's
##   HEAL_AMOUNT when it has one (`power_flat`: not added to ATK); -1 when the
##   spell neither hits nor heals. `power_lines` counts the damage lines.
## - `bar`: the Resonance bar the spell climbs or spends, "" for unlevelled
##   spells; `charge_before` and `charge_after` are that bar before and after
##   a cast now.
## - `matchups`: for a damaging spell aimed at foes, `{"label", "mult"}` for each
##   living foe whose race takes its first damage line's element at other than
##   x1, in id order.
func _ledger_fields(id: int, spell, target: String) -> Dictionary:
	var monster = _monsters[id]
	var reference: Dictionary = SpellReferencesScript.getReference(spell.name)
	var power := -1
	var lines := 0
	var first_hit := ""
	if target != TARGET_SUMMON:
		for line in spell.damage_lines:
			var damage := int(line.get("damage", 0))
			if damage > 0:
				power = maxi(power, damage)
				lines += 1
				if first_hit == "":
					first_hit = str(line.get("element", "none"))
	var heals: bool = spell.heals and target != TARGET_SUMMON
	var flat: bool = heals and int(spell.heal_amount) > 0
	if heals:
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
	if not heals and first_hit != "" and (target == TARGET_FOE or target == TARGET_FOES):
		for foe in living(enemy_team(int(fighters[id]["team"]))):
			var mult := _matchup(foe, first_hit)
			if not is_equal_approx(mult, 1.0):
				matchups.append({"label": str(fighters[foe]["label"]), "mult": mult})
	return {
		"desc": str(reference["DESC"]) if reference.get("DESC") != null else "",
		"power": power,
		"power_lines": maxi(1, lines),
		"power_flat": flat,
		"heals": heals,
		"bar": bar,
		"charge_before": before,
		"charge_after": after,
		"matchups": matchups,
	}


static func _status_of(spell) -> String:
	if str(spell.inflicts_status) != "":
		return str(spell.inflicts_status)
	if int(spell.buffs_atk) > 0:
		return "atk_buff"
	for effect in spell.effects:
		if effect is Dictionary and effect.has("NAME"):
			return str(effect["NAME"])
	return ""


static func _status_negative(spell) -> bool:
	if str(spell.inflicts_status) != "":
		return true
	for effect in spell.effects:
		if effect is Dictionary and effect.has("NAME"):
			return bool(effect.get("NEGATIVE", false))
	return false
