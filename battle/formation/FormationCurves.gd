## FormationCurves - the speed curves of the formation battle, as saved.
##
## A curve belongs to an owner, `battle` or an effect's profile id, and is named for
## the movement it bends. A movement that has none plays as usual. The file is read
## at the first question, and what is loaded is shared by everything that runs.

extends RefCounted

const MotionCurveScript = preload("res://effects/MotionCurve.gd")

const PATH := "res://data/formation_curves.json"
const BATTLE := "battle"
const PACE := "pace"

const SHORTEST := 0.1
const LONGEST := 10.0

# A dodge's time goes out until _A, stays, and comes back from _B.
const _A := 0.14 / 0.44
const _B := 0.26 / 0.44
const _S := 1.0 / _A
const _R := 1.0 / (1.0 - _B)

const _LINEAR := [[0.0, 0.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0]]
const _THERE_AND_BACK := [[0.0, 0.0, 2.0, 2.0], [0.5, 1.0, 2.0, -2.0], [1.0, 0.0, -2.0, -2.0]]

## The battle's own movements: name -> {"label", "seconds", "rows", "free"}.
const MOVEMENTS := {
	"walk": {"label": "Walks to a tile", "seconds": 0.22, "rows": _LINEAR, "free": false},
	"lunge": {"label": "Lunges", "seconds": 0.20, "rows": _THERE_AND_BACK, "free": false},
	"flash": {"label": "Flashes", "seconds": 0.32, "rows": _THERE_AND_BACK, "free": false},
	"knock": {"label": "Knocked back", "seconds": 0.16,
		"rows": [[0.0, 1.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]], "free": true},
	"dodge": {"label": "Dodges: how far", "seconds": 0.44,
		"rows": [[0.0, 0.0, _S, _S], [_A, 1.0, _S, 0.0], [_B, 1.0, 0.0, -_R], [1.0, 0.0, -_R, -_R]],
		"free": false},
	"dodge_hop": {"label": "Dodges: how high", "seconds": 0.44,
		"rows": [[0.0, 0.0, 4.0 * _S, 4.0 * _S], [_A, 0.0, -4.0 * _S, 0.0], [_B, 0.0, 0.0, 2.0 * _R],
			[1.0, 0.0, -2.0 * _R, -2.0 * _R]], "free": false},
	"push": {"label": "Pushed to a tile", "seconds": 0.16, "rows": _LINEAR, "free": false},
	"fall": {"label": "Fades out", "seconds": 0.45, "rows": _LINEAR, "free": false},
	"appear": {"label": "Fades in", "seconds": 0.24, "rows": _LINEAR, "free": false},
	"appear_glow": {"label": "Its glow fades", "seconds": 0.16, "rows": _LINEAR, "free": false},
	"hop": {"label": "Number hops", "seconds": 0.20,
		"rows": [[0.0, 0.0, 4.0, 4.0], [1.0, 0.0, -4.0, -4.0]], "free": false},
}

## owner -> movement -> {"curve": MotionCurve, "length": float}
static var _all: Dictionary = {}
static var _loaded := false


## The movement's MotionCurve, or null.
static func curve(owner: String, movement: String) -> RefCounted:
	_ensure()
	return _all.get(owner, {}).get(movement, {}).get("curve")


## How many times as long as usual, 1.0 when there is no curve.
static func length(owner: String, movement: String) -> float:
	_ensure()
	return _all.get(owner, {}).get(movement, {}).get("length", 1.0)


## name -> MotionCurve, of all the owner has.
static func of(owner: String) -> Dictionary:
	_ensure()
	var result := {}
	var movements: Dictionary = _all.get(owner, {})
	for movement: String in movements:
		result[movement] = movements[movement]["curve"]
	return result


## A mistake is reported and changes nothing.
static func put(owner: String, movement: String, rows: Array, length: float) -> void:
	_ensure()
	var wrong := _problem({owner: {movement: {"LENGTH": length, "DOTS": rows}}})
	if wrong != "":
		push_error("FormationCurves: %s" % wrong)
		return
	if not _all.has(owner):
		_all[owner] = {}
	_all[owner][movement] = {"curve": MotionCurveScript.from_rows(rows), "length": length}


static func forget(owner: String, movement: String) -> void:
	_ensure()
	if not _all.has(owner):
		return
	(_all[owner] as Dictionary).erase(movement)
	if (_all[owner] as Dictionary).is_empty():
		_all.erase(owner)


## Everything, as in the file. A copy.
static func data() -> Dictionary:
	_ensure()
	var result := {}
	for owner: String in _all:
		result[owner] = {}
		for movement: String in _all[owner]:
			var entry: Dictionary = _all[owner][movement]
			result[owner][movement] = {"LENGTH": entry["length"], "DOTS": entry["curve"].rows()}
	return result


## Replaces everything, or nothing: what is wrong, or "".
static func take(data: Variant) -> String:
	var wrong := _problem(data)
	if wrong != "":
		return wrong
	var taken := {}
	for owner: String in data:
		taken[owner] = {}
		for movement: String in data[owner]:
			var entry: Dictionary = data[owner][movement]
			taken[owner][movement] = {
				"curve": MotionCurveScript.from_rows(entry["DOTS"]),
				"length": float(entry["LENGTH"]),
			}
	_all = taken
	_loaded = true
	return ""


## From PATH: what is wrong, or "". A file with a mistake counts as {}.
static func reload() -> String:
	return _read(PATH)


## To PATH: what is wrong, or "".
static func save() -> String:
	var text := _text()
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return "%s cannot be written: %s" % [PATH, error_string(FileAccess.get_open_error())]
	file.store_string(text)
	file.close()
	return ""


## As if the file were {}.
static func clear() -> void:
	_all = {}
	_loaded = true


static func _ensure() -> void:
	if not _loaded:
		reload()


static func _read(path: String) -> String:
	clear()
	var wrong := ""
	if not FileAccess.file_exists(path):
		wrong = "%s is missing" % path
	else:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) != OK:
			wrong = "%s line %d: %s" % [path, json.get_error_line(), json.get_error_message()]
		else:
			wrong = take(json.data)
	if wrong != "":
		push_error("FormationCurves: %s" % wrong)
	return wrong


## The file's text: sorted by name, numbers to 4 decimals.
static func _text() -> String:
	var all := data()
	var sorted := {}
	var owners := all.keys()
	owners.sort()
	for owner: String in owners:
		sorted[owner] = {}
		var movements: Array = all[owner].keys()
		movements.sort()
		for movement: String in movements:
			var entry: Dictionary = all[owner][movement]
			var rows: Array = []
			for row: Array in entry["DOTS"]:
				rows.append(row.map(func(value: float) -> float: return snappedf(value, 0.0001)))
			sorted[owner][movement] = {"LENGTH": snappedf(entry["LENGTH"], 0.0001), "DOTS": rows}
	return JSON.stringify(sorted, "\t") + "\n"


## What is wrong with a whole file's worth of curves, or "".
static func _problem(data: Variant) -> String:
	if not data is Dictionary:
		return "the curves are not a list of owners"
	for owner: Variant in data:
		if not owner is String or owner == "":
			return "an owner has no name"
		var movements: Variant = data[owner]
		if not movements is Dictionary or (movements as Dictionary).is_empty():
			return "%s has no movements" % owner
		for movement: Variant in movements:
			if not movement is String or movement == "":
				return "%s has a movement with no name" % owner
			var where := "%s / %s" % [owner, movement]
			if owner == BATTLE and not MOVEMENTS.has(movement):
				return "%s is not a movement of the battle" % where
			var entry: Variant = movements[movement]
			if not entry is Dictionary or (entry as Dictionary).size() != 2 \
					or not entry.has("LENGTH") or not entry.has("DOTS"):
				return "%s needs LENGTH and DOTS and nothing else" % where
			var length: Variant = entry["LENGTH"]
			if not (length is float or length is int) or not (length >= SHORTEST and length <= LONGEST):
				return "%s has a LENGTH that is not from %s to %s" % [where, SHORTEST, LONGEST]
			var wrong := MotionCurveScript.problem(entry["DOTS"])
			if wrong != "":
				return "%s: %s" % [where, wrong]
	return ""
