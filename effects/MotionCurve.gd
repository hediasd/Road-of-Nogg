## MotionCurve - the dots of one movement, and the sums on them.
##
## Left to right is the movement's time, 0 to 1. Up is how far along it is, 0 to 1.
## Between two dots runs the cubic that has both dots' heights and slopes. The dots
## are 64-bit, so the usual shapes give the same numbers as their formulas.

extends RefCounted

## How a movement goes without a curve.
enum Shape {LINEAR, SMOOTH, SQUARE, CUBE}

const LOWEST := -0.5
const HIGHEST := 1.5
const CLOSEST := 0.01

## [time, height, slope in, slope out] of each dot, by time. The first is at 0, the last at 1.
var dots: Array[PackedFloat64Array] = []


## Null when `problem(rows)` is not "".
static func from_rows(rows: Array) -> RefCounted:
	if problem(rows) != "":
		return null
	var curve := new()
	for row: Array in rows:
		curve.dots.append(PackedFloat64Array(row))
	return curve


## What is wrong with `rows`, in words, or "".
static func problem(rows: Variant) -> String:
	if not rows is Array or (rows as Array).size() < 2:
		return "a curve is a list of at least two dots"
	var last := 0.0
	for index in (rows as Array).size():
		var row: Variant = rows[index]
		var name := "dot %d" % (index + 1)
		if not row is Array or (row as Array).size() != 4:
			return "%s is not a list of four numbers" % name
		for value: Variant in row:
			if not (value is float or value is int) or not is_finite(float(value)):
				return "%s holds something that is not a finite number" % name
		var time := float(row[0])
		var height := float(row[1])
		if index == 0 and time != 0.0:
			return "%s is the first and is not at time 0" % name
		# The hair's breadth keeps dots exactly CLOSEST apart from being refused.
		if index > 0 and time - last < CLOSEST - 1e-9:
			return "%s is not at least %s after the dot before it" % [name, CLOSEST]
		if index == (rows as Array).size() - 1 and time != 1.0:
			return "%s is the last and is not at time 1" % name
		if height < LOWEST or height > HIGHEST:
			return "%s has a height outside %s to %s" % [name, LOWEST, HIGHEST]
		last = time
	return ""


## The rows of a usual shape.
static func usual(shape: Shape) -> Array:
	match shape:
		Shape.SMOOTH:
			return [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]]
		Shape.SQUARE:
			return [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 2.0, 2.0]]
		Shape.CUBE:
			return [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 3.0, 3.0]]
	return [[0.0, 0.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0]]


## At which time a usual shape is `height` high.
static func undo_shape(shape: Shape, height: float) -> float:
	match shape:
		Shape.SMOOTH:
			return 0.5 - sin(asin(1.0 - 2.0 * clampf(height, 0.0, 1.0)) / 3.0)
		Shape.SQUARE:
			return sqrt(maxf(height, 0.0))
		Shape.CUBE:
			return signf(height) * pow(absf(height), 1.0 / 3.0)
	return height


## Plain arrays of floats, for JSON.
func rows() -> Array:
	var result: Array = []
	for dot in dots:
		result.append(Array(dot))
	return result


## The height at `time`, which is held to 0..1.
func at(time: float) -> float:
	var t := clampf(time, 0.0, 1.0)
	var end := _end_of_segment(t)
	var a := dots[end - 1]
	var b := dots[end]
	var w := b[0] - a[0]
	var u := (t - a[0]) / w
	return (2.0 * u * u * u - 3.0 * u * u + 1.0) * a[1] + (u * u * u - 2.0 * u * u + u) * w * a[3] \
		+ (3.0 * u * u - 2.0 * u * u * u) * b[1] + (u * u * u - u * u) * w * b[2]


## The speed at `time`, 1.0 being the average. On a dot it is the speed going out.
func slope(time: float) -> float:
	var t := clampf(time, 0.0, 1.0)
	var end := _end_of_segment(t)
	var a := dots[end - 1]
	var b := dots[end]
	var w := b[0] - a[0]
	var u := (t - a[0]) / w
	return (6.0 * u * u - 6.0 * u) * (a[1] - b[1]) / w \
		+ (3.0 * u * u - 4.0 * u + 1.0) * a[3] + (3.0 * u * u - 2.0 * u) * b[2]


## The earliest time at which `at()` is at least `height`, or 1.0. It is looked for at the
## dots too, where a sharp peak is, and not only at equal steps.
func first_reaching(height: float) -> float:
	var times: Array[float] = []
	for step in 257:
		times.append(step / 256.0)
	for dot in dots:
		times.append(dot[0])
	times.sort()
	var low := 0.0
	for time in times:
		if at(time) < height:
			low = time
			continue
		var high := time
		for _halving in 20:
			var middle := (low + high) * 0.5
			if at(middle) >= height:
				high = middle
			else:
				low = middle
		return high
	return 1.0


## The index of the dot that ends the segment holding `t`.
func _end_of_segment(t: float) -> int:
	var end := 1
	while end < dots.size() - 1 and t >= dots[end][0]:
		end += 1
	return end
