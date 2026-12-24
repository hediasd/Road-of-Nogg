## Reactions - what an action does to the fighters it lands on, in the formation battle.
##
## One fighter of the pool stands in front with the usual team beside it, against up to four
## others of the pool. Two ways to play:
##   by hand      any event of the rules on any units, whether or not a rule would allow it
##   real action  the fighter uses any action or spell of the catalog on any legal aim, with
##                its cooldowns cleared and its bars full
##
## Where everyone stands, whom an action reaches and what it deals come from the pool and the
## rules, and all that is seen from the battle. What is written here is only the list of
## events played by hand.

extends "res://tools/lab/LabStation.gd"

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Grid = preload("res://battle/formation/FormationGrid.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Spells = preload("res://content/SpellReferences.gd")

const BY_HAND := "hand"
const REAL := "action"
const LEFT := "left"
const RIGHT := "right"
const NO_AIM := "none"
const ROWS := ["Front", "Middle", "Back"]
## The fighter's id: it is the first of the roster.
const FIGHTER := 0

## Events that name nobody, and those that come several in a row on one unit.
const ON_NOBODY := [Rules.EVENT_DEFEND, Rules.EVENT_WAIT, Rules.EVENT_EMPTY]
const IN_A_ROW := [Rules.EVENT_HIT, Rules.EVENT_MISS, Rules.EVENT_HEAL, Rules.EVENT_EFFECT]
const WITH_AMOUNT := [Rules.EVENT_HIT, Rules.EVENT_HEAL]
## The action an event played by hand goes with unless another is chosen; none for the rest.
const USUAL_ACTION := {
	Rules.EVENT_HIT: Rules.ACTION_PUNCH, Rules.EVENT_MISS: Rules.ACTION_PUNCH,
	Rules.EVENT_DOWN: Rules.ACTION_PUNCH, Rules.EVENT_PUSH: Rules.ACTION_PUNCH,
	Rules.EVENT_LEAVE: Rules.ACTION_PUNCH, Rules.EVENT_DEFEND: Rules.ACTION_DEFEND,
	Rules.EVENT_WAIT: Rules.ACTION_WAIT,
}

## Seconds until the fighter's board has faded in and nothing moves any more.
const SETTLE := 0.25

var _pool := Pool.new()
var _battle
## Rules that hold this setup's roster, only asked who is there and what is possible.
var _asked := Rules.new()
var _asked_roster := ""


func _init() -> void:
	_pool.load_file()


func id() -> String:
	return "reactions"


func title() -> String:
	return "Reactions"


# --- Fields ------------------------------------------------------------------

func fields() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"key": "way", "label": "Play", "kind": "choice", "default": BY_HAND, "options": [
			{"value": BY_HAND, "label": "By hand"}, {"value": REAL, "label": "A real action"}]}]
	if _pool.size() == 0 or not setup.has("way"):
		return out
	var monsters := range(_pool.size()).map(func(slot: int) -> Dictionary:
		return {"value": slot, "label": _monster(slot)})
	out.append({"key": "fighter", "label": "Fighter", "kind": "choice", "options": monsters, "default": 0})
	out.append({"key": "side", "label": "Stands at the", "kind": "choice", "options": [LEFT, RIGHT], "default": LEFT})
	out.append({"key": "foes", "label": "Against", "kind": "choice", "options": monsters, "default": _usual_foes()})
	if setup["way"] == BY_HAND:
		_add_hand_fields(out)
	else:
		_add_action_fields(out)
	return out


func _add_hand_fields(out: Array[Dictionary]) -> void:
	out.append({"key": "event", "label": "Event", "kind": "choice", "options": Rules.EVENT_KINDS,
		"default": Rules.EVENT_HIT})
	var event: String = setup.get("event", Rules.EVENT_HIT)
	if not event in ON_NOBODY + [Rules.EVENT_SUMMON]:
		var units := _ask().fighters.map(func(unit: Dictionary) -> Dictionary:
			return {"value": unit["label"], "label": "%s %s" % [unit["label"], unit["monster"]]})
		var foe: Dictionary = _ask().fighters[_ask().living(_ask().enemy_team(_team()))[0]]
		out.append({"key": "targets", "label": "On", "kind": "choice", "options": units, "default": [foe["label"]]})
	if event in WITH_AMOUNT:
		out.append({"key": "amount", "label": "Amount", "kind": "number", "options": [1, 9999], "default": 150})
	if event == Rules.EVENT_HIT:
		out.append({"key": "critical", "label": "Critical", "kind": "toggle", "default": false})
	if event in IN_A_ROW:
		out.append({"key": "strikes", "label": "Times in a row", "kind": "number", "options": [1, 9], "default": 1})
	if event == Rules.EVENT_HIT:
		out.append({"key": "missed", "label": "Misses (0: none)", "kind": "number", "options": [0, 9], "default": 0})
	out.append({"key": "action", "label": "With", "kind": "choice", "default": USUAL_ACTION.get(event, ""),
		"options": [{"value": "", "label": "Nothing before it"}] + _actions()
			+ [{"value": Rules.ACTION_WAIT, "label": "Wait"}]})


func _add_action_fields(out: Array[Dictionary]) -> void:
	out.append({"key": "action", "label": "Action", "kind": "choice", "options": _actions(),
		"default": Rules.ACTION_PUNCH})
	var aims := _ask().legal_aims(FIGHTER, setup.get("action", Rules.ACTION_PUNCH))
	var options: Array = []
	var best := ""
	var most := -1
	for aim: Variant in aims:
		var caught: Array = _ask().affected(FIGHTER, setup.get("action", Rules.ACTION_PUNCH), aim)["targets"]
		options.append({"value": _aim_name(aim), "label": _aim_label(aim, caught)})
		if caught.size() > most:
			most = caught.size()
			best = _aim_name(aim)
	out.append({"key": "aim", "label": "Aimed at", "kind": "choice", "options": options, "default": best})
	out.append({"key": "seed", "label": "Seed of the dice", "kind": "number", "options": [1, 999], "default": 1})


## The elementless actions, Defend, the fighter's own spells, then all the others.
func _actions() -> Array:
	var out: Array = Rules.BASIC_ACTIONS.map(func(basic: Dictionary) -> Dictionary:
		return {"value": basic["name"], "label": basic["name"]})
	out.append({"value": Rules.ACTION_DEFEND, "label": "Defend"})
	var names: Array = []
	for spell_set: Dictionary in _ask().spell_sets(FIGHTER):
		for spell: Dictionary in spell_set["spells"]:
			names.append(spell["name"])
	for spell_name in Spells.getNames():
		if not names.has(spell_name):
			names.append(spell_name)
	return out + names.map(func(spell_name: String) -> Dictionary: return {"value": spell_name, "label": spell_name})


## An aim as a case holds it: a unit's label, "depth,lane", or NO_AIM.
func _aim_name(aim: Variant) -> String:
	if aim is int:
		return _ask().fighter(aim)["label"]
	return "%d,%d" % [aim.x, aim.y] if aim is Vector2i else NO_AIM


func _aim_label(aim: Variant, caught: Array) -> String:
	if aim is int:
		return "%s %s" % [_ask().fighter(aim)["label"], _ask().fighter(aim)["monster"]]
	var names := ", ".join(caught.map(func(unit: int) -> String: return _ask().fighter(unit)["label"]))
	return "%s: %s" % ["%s, lane %d" % [ROWS[aim.x], aim.y + 1] if aim is Vector2i else "Not aimed",
		"nobody" if names == "" else names]


# --- Who is there ------------------------------------------------------------

func _monster(slot: int) -> String:
	return _pool.roster([slot])[0]["monster"]


## The slots of the battle's own enemies.
func _usual_foes() -> Array:
	var out: Array = []
	for enemy: Dictionary in Battle.ENEMIES:
		for slot in _pool.size():
			if _monster(slot) == enemy["monster"] and not out.has(slot):
				out.append(slot)
				break
	return out if not out.is_empty() else [0]


func _team() -> int:
	return Rules.TEAM_A if setup.get("side", LEFT) == LEFT else Rules.TEAM_B


## The fighter first, the default team's others beside it, and those against them, each side
## standing as the pool places a team.
func _roster() -> Array:
	var fighter: int = setup.get("fighter", 0)
	var own := [fighter]
	for slot in _pool.default_team:
		if slot != fighter and own.size() < _pool.team_size:
			own.append(slot)
	var foes: Array = setup.get("foes", [])
	if Pool.team_problem(foes, _pool.size(), _pool.team_size) != "":
		foes = _usual_foes().slice(0, _pool.team_size)
	return _side(own, _team()) + _side(foes, _asked.enemy_team(_team()))


func _side(slots: Array, team: int) -> Array:
	var out: Array = _pool.roster(slots)
	for index in out.size():
		out[index]["team"] = team
		out[index]["label"] = "%s%d" % ["A" if team == Rules.TEAM_A else "B", index + 1]
	return out


func _ask() -> Rules:
	var roster := _roster()
	if var_to_str(roster) != _asked_roster:
		_asked_roster = var_to_str(roster)
		_asked.setup(roster, 1)
	return _asked


# --- Showing -----------------------------------------------------------------

func open(_setup: Dictionary) -> void:
	if _pool.size() == 0:
		problem = "data/formation_pool.json has a mistake"
		return
	var refused := Pool.team_problem(setup["foes"], _pool.size(), _pool.team_size)
	if refused != "":
		problem = "Against: %s" % refused
		return
	var roster := _roster()
	var real: bool = setup["way"] == REAL
	if real and Spells.hasReference(setup["action"]):
		roster[FIGHTER]["extra_spells"].append(setup["action"])
	var battle = add_battle()
	if not battle.stand(roster, FIGHTER, setup.get("seed", 1)):
		problem = "The rules refuse these fighters"
		return
	if real:
		battle.rules.stand_ready(FIGHTER)
	battle.playback.started.connect(_on_started)
	_battle = battle
	await get_tree().create_timer(SETTLE).timeout


func play() -> void:
	if _battle == null:
		return
	if setup["way"] == BY_HAND:
		var newcomer := _newcomer()
		await _battle.play(FIGHTER, setup["action"], _events(newcomer), {}, _battle.rules.fighters + [newcomer])
		return
	for aim: Variant in _battle.rules.legal_aims(FIGHTER, setup["action"]):
		if _aim_name(aim) == setup["aim"]:
			if (await _battle.act(FIGHTER, setup["action"], aim)).is_empty():
				problem = "The rules refuse %s" % setup["action"]
			return


# --- Events by hand ----------------------------------------------------------

func _events(newcomer: Dictionary) -> Array:
	var kind: String = setup["event"]
	if kind in ON_NOBODY:
		return [_event(kind, -1)]
	if kind == Rules.EVENT_SUMMON:
		return [_event(kind, newcomer["id"], {"to": newcomer["tile"]})]
	var out: Array = []
	for unit: Dictionary in _battle.rules.fighters:
		if not setup["targets"].has(unit["label"]):
			continue
		for strike: int in setup.get("strikes", 1):
			var what := {"strike": strike, "amount": setup.get("amount", 0), "crit": setup.get("critical", false)}
			match kind:
				Rules.EVENT_PUSH:
					what["to"] = _behind(unit["tile"])
				Rules.EVENT_MOVE:
					what["to"] = _beside(unit)
			var misses: bool = kind == Rules.EVENT_HIT and setup["missed"] == strike + 1
			out.append(_event(Rules.EVENT_MISS if misses else kind, unit["id"], what))
	return out


## An event as `FormationRules` writes it.
func _event(kind: String, target: int, more: Dictionary = {}) -> Dictionary:
	var event := {"kind": kind, "actor": FIGHTER, "target": target, "amount": 0, "crit": false,
		"spell": setup["action"], "element": "none", "multiplier": 1.0, "strike": 0,
		"from": Rules.HERE, "to": Rules.HERE}
	event.merge(more, true)
	return event


## A summon of the fighter's own kind on a free tile next to it.
func _newcomer() -> Dictionary:
	var out: Dictionary = _battle.rules.fighter(FIGHTER).duplicate()
	out["id"] = _battle.rules.fighters.size()
	out["label"] = "%sS1" % ["A" if _team() == Rules.TEAM_A else "B"]
	out["tile"] = _beside(out)
	return out


func _behind(tile: Vector2i) -> Vector2i:
	var back := tile + Vector2i(1, 0)
	return back if Grid.contains(back) else tile


func _beside(unit: Dictionary) -> Vector2i:
	for tile in Grid.neighbours(unit["tile"]):
		if _battle.rules.unit_at(unit["team"], tile) == -1:
			return tile
	return unit["tile"]


# --- The event list ----------------------------------------------------------

func _on_started(event: Dictionary, _seconds: float) -> void:
	var words: Array[String] = []
	if int(event["target"]) != -1:
		var entry: Dictionary = _battle.playback.units[int(event["target"])]["entry"]
		words.append("%s %s" % [entry["label"], entry["monster"]])
	if event["kind"] in WITH_AMOUNT:
		words.append(str(event["amount"]))
	if event["crit"]:
		words.append("critical")
	if event["to"] != Rules.HERE:
		words.append("to %s, lane %d" % [ROWS[event["to"].x].to_lower(), event["to"].y + 1])
	beat.emit(event["kind"], ", ".join(words))
