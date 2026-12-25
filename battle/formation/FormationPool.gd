## The monsters the player owns, for the formation battle's team selection.
##
## Headless: a RefCounted that loads `data/formation_pool.json`, describes one
## owned monster as plain data (`info`) and turns a chosen list of slots into
## roster entries placed on team A's grid (`roster`). A slot is an index into
## the file's OWNED list.
##
## A tile is `Vector2i(depth, lane)`: depth 0 is the front row, lanes run 0-4.
##
## How an owned monster is drawn: TEXTURE is its sheet, and FRAME [x, y, width, height]
## its picture there, or the whole sheet when left out. OWN_SIZE keeps a sprite larger
## than the usual box at the size it was drawn. IDLE, a list of [picture, milliseconds],
## is its loop on the board: picture 0 is FRAME, and the others stand to its right.
##
## The pool is a fixed list for now. It is not the road's saved company.

extends RefCounted

const ArcRules = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const RulesScript = preload("res://battle/formation/FormationRules.gd")
const MonsterFactoryScript = preload("res://content/MonsterFactory.gd")
const MonsterReferencesScript = preload("res://content/MonsterReferences.gd")
const SpellReferencesScript = preload("res://content/SpellReferences.gd")
const IdleScript = preload("res://battle/formation/FormationIdle.gd")

const PATH := "res://data/formation_pool.json"
const TEAM := 0
const LABEL_PREFIX := "A"
## Shown for a catalog value that is missing or not decided yet.
const TBD := "TBD"

## Where the team stands, in the order chosen: strikers and defenders fill the
## front row, leaders and controllers the back row.
const FRONT_TILES: Array[Vector2i] = [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 4)]
const BACK_TILES: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 3), Vector2i(2, 0)]
const FRONT_ARCHETYPES := ["striker", "defender"]
const BACK_ARCHETYPES := ["leader", "controller"]
## A row has tiles for this many, so a team cannot be larger.
const MAX_TEAM_SIZE := 4
## What the selection screen's spell window shows of a spell, taken from the
## rules' own window row so the two windows say the same thing.
const DETAIL_KEYS := ["target", "tiles", "reach", "power", "power_lines", "power_flat", "heals", "rest",
	"status", "negative", "desc"]

var team_size := 0
var default_team: Array[int] = []
var _owned: Array = []


## Loads the pool. On a bad file it reports why, leaves the pool empty and
## returns false.
func load_file(path: String = PATH) -> bool:
	team_size = 0
	default_team = []
	_owned = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := validate(data)
	if problem != "":
		push_error("FormationPool: %s: %s" % [path, problem])
		return false
	team_size = int(data["TEAM_SIZE"])
	_owned = data["OWNED"]
	for slot in data["DEFAULT_TEAM"]:
		default_team.append(int(slot))
	return true


## What is wrong with parsed pool data, or "" when it is good.
static func validate(data: Variant) -> String:
	if not data is Dictionary:
		return "not a JSON object"
	for key in ["TEAM_SIZE", "DEFAULT_TEAM", "OWNED"]:
		if not data.has(key):
			return "no %s" % key
	if not _is_whole(data["TEAM_SIZE"]) or int(data["TEAM_SIZE"]) < 1 or int(data["TEAM_SIZE"]) > MAX_TEAM_SIZE:
		return "TEAM_SIZE must be 1 to %d" % MAX_TEAM_SIZE
	if not data["OWNED"] is Array or (data["OWNED"] as Array).is_empty():
		return "OWNED must be a list with at least one monster"
	for slot in (data["OWNED"] as Array).size():
		var problem := _entry_problem(data["OWNED"][slot])
		if problem != "":
			return "OWNED slot %d: %s" % [slot, problem]
	if not data["DEFAULT_TEAM"] is Array:
		return "DEFAULT_TEAM must be a list"
	var team_error := team_problem(data["DEFAULT_TEAM"], (data["OWNED"] as Array).size(), int(data["TEAM_SIZE"]))
	return "" if team_error == "" else "DEFAULT_TEAM: %s" % team_error


## What is wrong with a chosen list of slots, or "" when it can fight.
static func team_problem(slots: Array, owned: int, size: int) -> String:
	if slots.is_empty() or slots.size() > size:
		return "a team is 1 to %d monsters, not %d" % [size, slots.size()]
	var seen := {}
	for slot in slots:
		if not _is_whole(slot) or int(slot) < 0 or int(slot) >= owned:
			return "no slot %s" % str(slot)
		if seen.has(int(slot)):
			return "slot %d is chosen twice" % int(slot)
		seen[int(slot)] = true
	return ""


static func _entry_problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "not an object"
	var monster := str(entry.get("MONSTER", ""))
	if not MonsterReferencesScript.hasReference(monster):
		return "unknown MONSTER '%s'" % monster
	var archetype := str(MonsterReferencesScript.getReference(monster).get("ARCHETYPE", ""))
	if not FRONT_ARCHETYPES.has(archetype) and not BACK_ARCHETYPES.has(archetype):
		return "%s has archetype '%s', which has no row to stand in" % [monster, archetype]
	if not _is_whole(entry.get("LEVEL")) or int(entry["LEVEL"]) < 1:
		return "LEVEL must be a whole number from 1"
	if not ResourceLoader.exists(str(entry.get("TEXTURE", ""))):
		return "no TEXTURE at '%s'" % str(entry.get("TEXTURE", ""))
	if entry.has("FRAME"):
		var frame: Variant = entry["FRAME"]
		if not frame is Array or (frame as Array).size() != 4 or not (frame as Array).all(_is_whole) \
				or frame[0] < 0 or frame[1] < 0 or frame[2] < 1 or frame[3] < 1:
			return "FRAME must be [x, y, width, height]"
	if not entry.get("OWN_SIZE", false) is bool:
		return "OWN_SIZE must be true or false"
	if entry.has("IDLE"):
		var idle_error := _idle_problem(entry)
		if idle_error != "":
			return idle_error
	var extra: Variant = entry.get("EXTRA_SPELLS", [])
	if not extra is Array:
		return "EXTRA_SPELLS must be a list"
	for spell_name in extra:
		if not SpellReferencesScript.hasReference(str(spell_name)):
			return "unknown spell '%s' in EXTRA_SPELLS" % str(spell_name)
	return ""


static func _idle_problem(entry: Dictionary) -> String:
	var steps: Variant = entry["IDLE"]
	if not steps is Array or (steps as Array).is_empty() or not (steps as Array).all(func(step: Variant) -> bool:
			return step is Array and step.size() == 2 and step.all(_is_whole) and step[0] >= 0 and step[1] >= 1):
		return "IDLE must be a list of [picture, milliseconds]"
	if not entry.has("FRAME") or not entry.get("OWN_SIZE", false):
		return "IDLE needs a FRAME and OWN_SIZE: shrinking would change its drawing from picture to picture"
	var frame := _frame(entry)
	var sheet := load(str(entry["TEXTURE"])) as Texture2D
	var pictures := IdleScript.count(steps)
	if frame.position.x + frame.size.x * pictures > sheet.get_width():
		return "IDLE names %d pictures, more than the sheet holds" % pictures
	return ""


static func _is_whole(value: Variant) -> bool:
	return value is int or (value is float and value == floorf(value))


func size() -> int:
	return _owned.size()


## Everything the selection screen shows about one owned monster:
## `slot`, `monster`, `level`, `hp` (as in battle, so already scaled), `atk`,
## `def`, `spd`, `luck`, `elements`, `race`, `family`, `archetype`, `sets`,
## `passives`, `texture`, `own_size` and, where the pool has them, `frame` and `idle`.
##
## A set is `{"element", "spells"}`, each spell `{"name", "level", "elements"}`
## with level 0 for none, plus the DETAIL_KEYS of the battle's spell window row
## as the monster would stand at the start of a battle. An extra spell joins
## the first set of its own element, or opens a new one.
func info(slot: int) -> Dictionary:
	if slot < 0 or slot >= _owned.size():
		push_error("FormationPool: no slot %d" % slot)
		return {}
	var entry: Dictionary = _owned[slot]
	var monster_name := str(entry["MONSTER"])
	var reference: Dictionary = MonsterReferencesScript.getReference(monster_name)
	var monster = MonsterFactoryScript.createMonster(monster_name, slot, int(entry["LEVEL"]))
	var sets: Array = []
	for names: Array in reference.get("SPELLS", []):
		var spells := names.map(_spell_info)
		sets.append({"element": _home_element(spells), "spells": spells})
	for spell_name in entry.get("EXTRA_SPELLS", []):
		_add_extra(sets, _spell_info(str(spell_name)))
	_add_details(slot, sets)
	var out := {
		"slot": slot,
		"monster": monster_name,
		"level": int(entry["LEVEL"]),
		"hp": int(monster.max_hitpoints) * ArcRules.HP_SCALE,
		"atk": int(monster.atk),
		"def": int(monster.def),
		"spd": int(monster.speed),
		"luck": int(monster.luck),
		"elements": (monster.elements as Array).duplicate(),
		"race": _known(reference.get("RACE")),
		"family": _known(reference.get("FAMILY")),
		"archetype": _known(reference.get("ARCHETYPE")),
		"sets": sets,
		"passives": (reference.get("PASSIVES", []) as Array).duplicate(),
	}
	_add_art(out, entry)
	return out


## Roster entries for the chosen slots, in the order chosen: `label` (A1 up),
## `team`, `monster`, `level`, `tile`, `extra_spells`, `texture`, `own_size` and, where
## the pool has them, `frame` and `idle`. Empty, with an error, for a team that cannot
## fight.
func roster(slots: Array) -> Array:
	var problem := team_problem(slots, _owned.size(), team_size)
	if problem != "":
		push_error("FormationPool: %s" % problem)
		return []
	var front := FRONT_TILES.duplicate()
	var back := BACK_TILES.duplicate()
	var out: Array = []
	for slot in slots:
		var entry: Dictionary = _owned[int(slot)]
		var archetype := str(MonsterReferencesScript.getReference(entry["MONSTER"])["ARCHETYPE"])
		var line: Array = front if FRONT_ARCHETYPES.has(archetype) else back
		var fighter := {
			"label": "%s%d" % [LABEL_PREFIX, out.size() + 1],
			"team": TEAM,
			"monster": str(entry["MONSTER"]),
			"level": int(entry["LEVEL"]),
			"tile": line.pop_front(),
			"extra_spells": (entry.get("EXTRA_SPELLS", []) as Array).duplicate(),
		}
		_add_art(fighter, entry)
		out.append(fighter)
	return out


## Fills in each spell's DETAIL_KEYS from a rules instance holding the monster
## alone, where it would stand as a first pick, against a copy of itself.
## `matchups` and the bar are left out: they depend on the battle.
func _add_details(slot: int, sets: Array) -> void:
	var entry: Dictionary = _owned[slot]
	var archetype := str(MonsterReferencesScript.getReference(entry["MONSTER"]).get("ARCHETYPE", ""))
	var unit := {
		"label": "%s1" % LABEL_PREFIX,
		"team": TEAM,
		"monster": str(entry["MONSTER"]),
		"level": int(entry["LEVEL"]),
		"tile": FRONT_TILES[0] if FRONT_ARCHETYPES.has(archetype) else BACK_TILES[0],
		"extra_spells": (entry.get("EXTRA_SPELLS", []) as Array).duplicate(),
	}
	var foe := unit.duplicate()
	foe["label"] = "B1"
	foe["team"] = 1 - TEAM
	foe["tile"] = FRONT_TILES[0]
	foe["extra_spells"] = []
	var rules = RulesScript.new()
	if not rules.setup([unit, foe], 0):
		return
	for spell_set: Dictionary in sets:
		for spell: Dictionary in spell_set["spells"]:
			var row: Dictionary = rules.spell_info(0, str(spell["name"]))
			for key in DETAIL_KEYS:
				if row.has(key):
					spell[key] = row[key]


## What draws the monster, for the selection screen and the board alike.
static func _add_art(out: Dictionary, entry: Dictionary) -> void:
	out["texture"] = str(entry["TEXTURE"])
	out["own_size"] = bool(entry.get("OWN_SIZE", false))
	if entry.has("FRAME"):
		out["frame"] = _frame(entry)
	if entry.has("IDLE"):
		out["idle"] = (entry["IDLE"] as Array).duplicate(true)


static func _frame(entry: Dictionary) -> Rect2i:
	var f: Array = entry["FRAME"]
	return Rect2i(int(f[0]), int(f[1]), int(f[2]), int(f[3]))


static func _known(value: Variant) -> String:
	var word := "" if value == null else str(value)
	return TBD if word == "" or word == "none" else word


static func _spell_info(spell_name: String) -> Dictionary:
	var reference: Dictionary = SpellReferencesScript.getReference(spell_name)
	var level: Variant = reference.get("SEQUENCE_LEVEL")
	return {
		"name": spell_name,
		"level": 0 if level == null else int(level),
		"elements": (reference.get("ELEMENTS", ["none"]) as Array).duplicate(),
	}


## The element every spell of the set shares, else the first spell's first: the
## rule the battle uses for a set's bar.
static func _home_element(spells: Array) -> String:
	if spells.is_empty() or (spells[0]["elements"] as Array).is_empty():
		return "none"
	for element in spells[0]["elements"]:
		if spells.all(func(spell: Dictionary) -> bool: return (spell["elements"] as Array).has(element)):
			return str(element)
	return str(spells[0]["elements"][0])


static func _add_extra(sets: Array, spell: Dictionary) -> void:
	for spell_set: Dictionary in sets:
		if (spell["elements"] as Array).has(spell_set["element"]):
			(spell_set["spells"] as Array).append(spell)
			return
	sets.append({"element": _home_element([spell]), "spells": [spell]})
