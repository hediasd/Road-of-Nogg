## A speed curve gives the same numbers as the formulas the battle moves by today,
## mistakes are refused, and curves come back from a file as they were.
##
## The formulas are written out here, as they were in the code before the battle moved by
## curves, so the usual curves are compared with something other than themselves.
extends SceneTree

const MotionCurve = preload("res://effects/MotionCurve.gd")
const Curves = preload("res://battle/formation/FormationCurves.gd")
const MARKER_OK := "FORMATION_CURVES_OK"
const MARKER_FAIL := "FORMATION_CURVES_FAILURE"
const ELSEWHERE := "user://probe_formation_curves.json"
const TIMES := 1001

## The miss before there were curves: out, a stay, and back, in seconds, and how far and how
## high it went, in world units.
const DODGE_OUT := 0.14
const DODGE_HOLD := 0.12
const DODGE_BACK := 0.18
const DODGE_DISTANCE := 0.35
const DODGE_HEIGHT := 0.18

var failures: Array[String] = []


func _init() -> void:
	_check_shapes()
	_check_battle_formulas()
	_check_sums()
	_check_refusals()
	_check_round_trip()
	_check_file()
	_finish()


func _check_shapes() -> void:
	var formulas := {
		MotionCurve.Shape.LINEAR: func(q: float) -> float: return q,
		MotionCurve.Shape.SMOOTH: func(q: float) -> float: return q * q * (3.0 - 2.0 * q),
		MotionCurve.Shape.SQUARE: func(q: float) -> float: return q * q,
		MotionCurve.Shape.CUBE: func(q: float) -> float: return q * q * q,
	}
	for shape: int in formulas:
		var curve := MotionCurve.from_rows(MotionCurve.usual(shape))
		for i in TIMES:
			var q := i / float(TIMES - 1)
			var height: float = formulas[shape].call(q)
			if absf(curve.at(q) - height) > 1e-9:
				failures.append("shape %d is off its formula at %f" % [shape, q])
				break
			if absf(MotionCurve.undo_shape(shape, height) - q) > 1e-6:
				failures.append("shape %d cannot be undone at %f" % [shape, q])
				break


func _usual_of(movement: String) -> RefCounted:
	return MotionCurve.from_rows(Curves.MOVEMENTS[movement]["rows"])


func _check_battle_formulas() -> void:
	var lunge := _usual_of("lunge")
	var dodge := _usual_of("dodge")
	var hop := _usual_of("dodge_hop")
	var total := DODGE_OUT + DODGE_HOLD + DODGE_BACK
	for i in TIMES:
		var q := i / float(TIMES - 1)
		var offset := _dodge_offset(q * total, Vector3.RIGHT)
		_require(absf(lunge.at(q) - (1.0 - absf(2.0 * q - 1.0))) <= 1e-6, "lunge is off at %f" % q)
		_require(absf(dodge.at(q) - offset.x / DODGE_DISTANCE) <= 1e-6, "dodge is off at %f" % q)
		_require(absf(hop.at(q) - offset.y / DODGE_HEIGHT) <= 1e-6, "dodge_hop is off at %f" % q)
		if not failures.is_empty():
			return


## The formula as it was, line for line.
func _dodge_offset(t: float, away: Vector3) -> Vector3:
	if t <= 0.0:
		return Vector3.ZERO
	if t < DODGE_OUT:
		var p := t / DODGE_OUT
		return away * DODGE_DISTANCE * p + Vector3.UP * 4.0 * DODGE_HEIGHT * p * (1.0 - p)
	if t < DODGE_OUT + DODGE_HOLD:
		return away * DODGE_DISTANCE
	var q := clampf((t - DODGE_OUT - DODGE_HOLD) / DODGE_BACK, 0.0, 1.0)
	return away * DODGE_DISTANCE * (1.0 - q) + Vector3.UP * 2.0 * DODGE_HEIGHT * q * (1.0 - q)


func _check_sums() -> void:
	var bent := MotionCurve.from_rows([[0, 0, 0.5, 2], [0.4, 1.2, -1, 0.3], [1, 1, 0, 0]])
	var step := 1e-6
	for i in range(1, 100):
		var t := i / 100.0
		if i == 40:
			continue  # The speed jumps on that dot.
		var measured: float = (bent.at(t + step) - bent.at(t - step)) / (2.0 * step)
		_require(absf(bent.slope(t) - measured) <= 1e-3, "slope is off at %f" % t)
	var line := MotionCurve.from_rows(MotionCurve.usual(MotionCurve.Shape.LINEAR))
	_require(absf(line.slope(0.3) - 1.0) <= 1e-9, "a straight line's slope is not 1")
	for height: float in [0.0, 0.001, 0.25, 0.5, 0.9, 1.0]:
		_require(absf(line.first_reaching(height) - height) <= 1e-5, "first_reaching(%f) on a line" % height)
	_require(line.first_reaching(1.2) == 1.0, "a height never reached does not give 1.0")
	_require(absf(_usual_of("lunge").first_reaching(1.0) - 0.5) <= 1e-3, "lunge is not out at 0.5")
	# Its peak is between two of the equal steps that `first_reaching` looks at.
	var sharp := MotionCurve.from_rows([[0, 0, 1.25, 1.25], [0.8, 1, 1.25, -5], [1, 0, -5, -5]])
	_require(absf(sharp.first_reaching(1.0) - 0.8) <= 1e-6, "a sharp peak at 0.8 is reached at %f" % sharp.first_reaching(1.0))
	_require(absf(sharp.first_reaching(0.5) - 0.4) <= 1e-5, "half of a sharp peak is reached at %f" % sharp.first_reaching(0.5))
	_require(sharp.first_reaching(-0.1) == 0.0, "a height below the start is not reached at 0")


func _check_refusals() -> void:
	var good := [[0, 0, 1, 1], [1, 1, 1, 1]]
	var bad_rows := {
		"not a list": "dots",
		"one dot": [[0, 0, 1, 1]],
		"three numbers": [[0, 0, 1], [1, 1, 1, 1]],
		"a word": [[0, "0", 1, 1], [1, 1, 1, 1]],
		"an endless number": [[0, 0, INF, 1], [1, 1, 1, 1]],
		"a late first dot": [[0.1, 0, 1, 1], [1, 1, 1, 1]],
		"an early last dot": [[0, 0, 1, 1], [0.9, 1, 1, 1]],
		"two close dots": [[0, 0, 1, 1], [0.005, 0, 1, 1], [1, 1, 1, 1]],
		"dots out of order": [[0, 0, 1, 1], [0.6, 0, 1, 1], [0.4, 0, 1, 1], [1, 1, 1, 1]],
		"too high": [[0, 0, 1, 1], [1, 1.6, 1, 1]],
		"too low": [[0, -0.6, 1, 1], [1, 1, 1, 1]],
	}
	for mistake: String in bad_rows:
		_require(MotionCurve.problem(bad_rows[mistake]) != "", "rows with %s are not refused" % mistake)
	_require(MotionCurve.problem(good) == "", "good rows are refused")

	var entry := {"LENGTH": 1.0, "DOTS": good}
	Curves.clear()
	_require(Curves.take({"cube_arcing_pair": {"pace": entry}}) == "", "good curves are refused")
	var before := Curves.data()
	var bad_data := {
		"no owners": [],
		"a nameless owner": {"": {"pace": entry}},
		"an empty owner": {"a": {}},
		"a nameless movement": {"a": {"": entry}},
		"a short LENGTH": {"a": {"pace": {"LENGTH": 0.05, "DOTS": good}}},
		"a long LENGTH": {"a": {"pace": {"LENGTH": 11, "DOTS": good}}},
		"a worded LENGTH": {"a": {"pace": {"LENGTH": "1", "DOTS": good}}},
		"no DOTS": {"a": {"pace": {"LENGTH": 1}}},
		"bad DOTS": {"a": {"pace": {"LENGTH": 1, "DOTS": bad_rows["one dot"]}}},
		"another key": {"a": {"pace": {"LENGTH": 1, "DOTS": good, "MORE": 1}}},
		"an unknown battle movement": {"battle": {"fly": entry}},
	}
	for mistake: String in bad_data:
		_require(Curves.take(bad_data[mistake]) != "", "curves with %s are not refused" % mistake)
	_require(Curves.data() == before, "a refused take changed the curves")


func _check_round_trip() -> void:
	Curves.clear()
	_require(Curves.curve("battle", "walk") == null, "a cleared movement has a curve")
	_require(Curves.length("battle", "walk") == 1.0, "a cleared movement is not 1.0 long")
	Curves.put("cube_arcing_pair", "pace", [[0, 0, 1, 1], [0.55, 0.24, 0.5, 2], [1, 1, 1, 1]], 0.8)
	Curves.put("battle", "walk", MotionCurve.usual(MotionCurve.Shape.SMOOTH), 1.0)
	_require(Curves.length("cube_arcing_pair", "pace") == 0.8, "put lost the length")
	_require(Curves.of("battle").keys() == ["walk"], "of() does not list the walk")
	var before := Curves.data()

	Curves.clear()
	_require(Curves.take(before) == "" and Curves.data() == before, "data and take do not agree")

	var file := FileAccess.open(ELSEWHERE, FileAccess.WRITE)
	file.store_string(Curves._text())
	file.close()
	Curves.clear()
	_require(Curves._read(ELSEWHERE) == "", "the written file is refused")
	_require(Curves.data() == before, "the written file holds other curves")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ELSEWHERE))

	Curves.forget("battle", "walk")
	_require(not Curves.data().has("battle"), "forget left the owner behind")


func _check_file() -> void:
	_require(Curves.reload() == "", "%s is not valid" % Curves.PATH)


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
