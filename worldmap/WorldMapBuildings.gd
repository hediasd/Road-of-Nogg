## Stands a drawing of the biome sheet up: the town's buildings and the level buttons as solids,
## plants and mountains as cards.
##
## Seen from the tilt the art is painted for, a solid looks like its drawing. How it folds is data,
## the FOLD of its descriptor entry (`docs/WORLDMAP_DESIGN.md` section 14): the shapes here know
## nothing about any one building.
##
## NO ART IS MADE. Every face is one painted pixel of the drawing in its own colour, so none can be
## cut, mixed or invented. What the drawing does not show repeats pixels it has: the sides and back
## of a box, the far half of a round tower, the floor inside one. A transparent pixel makes no face,
## so what lies behind it shows through.
##
## Shapes only. `WorldMapPieces` places them and owns their material.

extends RefCounted

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")

## One map pixel in world units, the tile law's constant.
const PIXEL := 1.0 / Uniforms.TILE_PIXELS
## The camera tilt the art is painted for, the default framing's.
const ART_PITCH_DEGREES := 60.0
## A round tower's outline as corners from its middle to its right edge, in radii: X across, Y towards
## the camera. Mirrored both ways it has 12 sides.
const ROUND_CORNERS: Array[Vector2] = [
	Vector2(0.0, 1.0), Vector2(0.5, 0.8660254), Vector2(0.8660254, 0.5), Vector2(1.0, 0.0),
]
## How far the floor of an open tower lies below its ring, in map pixels.
const FLOOR_DEPTH_PX := 2.0

var _tool := SurfaceTool.new()
var _sheet: Image
## Where the drawing starts on the sheet.
var _drawing: Vector2i
## The point of the drawing that is the mesh's origin.
var _pivot: Vector2


## The drawing in `frame` of the sheet, stood up by `fold` as the layout reader returns it. `pivot`,
## in the drawing's pixels, becomes the mesh's origin.
static func solid(sheet: Image, frame: Rect2i, fold: Array, pivot := Vector2.ZERO) -> ArrayMesh:
	return new()._build(sheet, frame, fold, pivot)


func _build(sheet: Image, frame: Rect2i, fold: Array, pivot: Vector2) -> ArrayMesh:
	_sheet = sheet
	_drawing = frame.position
	_pivot = pivot
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Dictionary in fold:
		match part["shape"]:
			"box":
				_box(part["rect"], part["roof"])
			"round":
				_round(part["rect"], part["roof"], part["floor"])
			"flat":
				_flat(part["rect"], 0.0, 0)
			"card":
				_card(part["rect"], part["lean"], part["shadow"])
	return _tool.commit()


## How tall one painted row of a wall stands, so that it looks one pixel high from the art's tilt.
static func _rise() -> float:
	return tan(deg_to_rad(ART_PITCH_DEGREES)) * PIXEL


## The rect's lowest row stands at the front. Its `roof` upper rows are the top, as deep as they are
## painted, and the rows below them the wall. Sides and back repeat the wall next to the outline.
func _box(rect: Rect2i, roof: int) -> void:
	var rows := rect.size.y - roof
	var rise := _rise()
	var x0 := (rect.position.x - _pivot.x) * PIXEL
	var x1 := (rect.end.x - _pivot.x) * PIXEL
	var front := (rect.end.y - _pivot.y) * PIXEL
	var back := front - roof * PIXEL
	var top := Rect2i(rect.position, Vector2i(rect.size.x, roof))
	_flat(top, rows * rise, rows)
	for row in rows:
		var y := rect.position.y + roof + row
		var high := (rows - row) * rise
		var low := (rows - row - 1) * rise
		for x in range(rect.position.x, rect.end.x):
			var left := (x - _pivot.x) * PIXEL
			_face(Vector2i(x, y), Vector3(left, high, front), Vector3(left + PIXEL, high, front),
				Vector3(left + PIXEL, low, front), Vector3(left, low, front))
		var west := _sidePixel(rect, y, false)
		var east := _sidePixel(rect, y, true)
		_face(west, Vector3(x0, high, back), Vector3(x0, high, front),
			Vector3(x0, low, front), Vector3(x0, low, back))
		_face(east, Vector3(x1, high, front), Vector3(x1, high, back),
			Vector3(x1, low, back), Vector3(x1, low, front))
		# Only from behind: from the front, a window in the roof shows the ground, as painted.
		_face(west, Vector3(x1, high, back), Vector3(x0, high, back),
			Vector3(x0, low, back), Vector3(x1, low, back), true)


## The rect's painted pixels on one sheet hinged at their bottom edge, `lean` degrees off the ground: 90
## is upright, less leans back. Its length is what looks as long as the drawing from the art's tilt.
## With `shadow`, the pixels right of the mountain's body are the shadow it is painted with, and stay
## on the ground where they are painted.
func _card(rect: Rect2i, lean: float, shadow: bool) -> void:
	var tilt := deg_to_rad(ART_PITCH_DEGREES)
	var angle := deg_to_rad(lean)
	var perRow := sin(tilt) / sin(angle + tilt) * PIXEL
	var up := Vector3(0.0, sin(angle), -cos(angle)) * perRow
	var foot := (rect.end.y - _pivot.y) * PIXEL
	# Twice the middle of the summit, the top painted row. No row is painted above it.
	var summit := -1
	for y in range(rect.position.y, rect.end.y):
		var row := range(rect.position.x, rect.end.x).filter(func(x): return _isPainted(Vector2i(x, y)))
		if row.is_empty():
			continue
		if summit < 0:
			summit = row[0] + row[-1]
		# The body is a cone: it reaches as far right of the summit as it does left.
		var bodyEnd: int = summit - row[0] if shadow else row[-1]
		var low := Vector3(0.0, 0.0, foot) + up * (rect.end.y - y - 1)
		for x: int in row:
			if x > bodyEnd:
				_flat(Rect2i(x, y, 1, 1), 0.0, 0)
				continue
			var left := Vector3((x - _pivot.x) * PIXEL, 0.0, 0.0) + low
			var right := left + Vector3(PIXEL, 0.0, 0.0)
			_face(Vector2i(x, y), left + up, right + up, right, left)


## The pixel a box's side repeats in this row: the wall just inside the outline, or the outline
## itself where that one is transparent.
func _sidePixel(rect: Rect2i, y: int, east: bool) -> Vector2i:
	var edge := rect.end.x - 1 if east else rect.position.x
	var inner := clampi(edge + (-1 if east else 1), rect.position.x, rect.end.x - 1)
	return Vector2i(inner if _isPainted(Vector2i(inner, y)) else edge, y)


## A tower as wide as the rect. Its wall keeps every painted column where it is and only bends it
## round; the far half repeats the near one. Its top shows the ring: each column of the ring runs
## from rim to rim, so none of its pixels is cut off by the round shape. Through the open middle a
## floor shows, in the colour of the drawing's pixel `floorPx`.
func _round(rect: Rect2i, roof: int, floorPx: Vector2i) -> void:
	var rows := rect.size.y - roof
	var rise := _rise()
	var radius := rect.size.x * 0.5
	var middle := Vector2(rect.position.x + radius, rect.end.y - radius) - _pivot
	var top := rows * rise
	var cuts := _roundCuts(rect.size.x)
	for index in cuts.size() - 1:
		var column := rect.position.x + floori((cuts[index] + cuts[index + 1]) * 0.5 + radius)
		# The left and right end of the strip, X across and Y how far it reaches to the front and back.
		var left := Vector2(cuts[index], _roundReach(cuts[index], radius))
		var right := Vector2(cuts[index + 1], _roundReach(cuts[index + 1], radius))
		for row in rows:
			var pixel := Vector2i(column, rect.position.y + roof + row)
			var high := (rows - row) * rise
			var low := (rows - row - 1) * rise
			for side: float in [1.0, -1.0]:
				_face(pixel, _at(middle, left, side, high), _at(middle, right, side, high),
					_at(middle, right, side, low), _at(middle, left, side, low))
		var ring := _paintedRun(column, rect.position.y, roof)
		for row in ring.y:
			var from := 2.0 * row / ring.y - 1.0
			var to := 2.0 * (row + 1) / ring.y - 1.0
			_face(Vector2i(column, ring.x + row), _at(middle, left, from, top), _at(middle, right, from, top),
				_at(middle, right, to, top), _at(middle, left, to, top))
		var bottom := top - FLOOR_DEPTH_PX * PIXEL
		_face(floorPx, _at(middle, left, -1.0, bottom), _at(middle, right, -1.0, bottom),
			_at(middle, right, 1.0, bottom), _at(middle, left, 1.0, bottom))


## Where a tower's pixel columns and corners lie across it, from its middle, in map pixels.
func _roundCuts(width: int) -> PackedFloat32Array:
	var radius := width * 0.5
	var cuts := {}
	for x in width + 1:
		cuts[x - radius] = true
	for corner in ROUND_CORNERS:
		cuts[corner.x * radius] = true
		cuts[-corner.x * radius] = true
	var sorted := PackedFloat32Array(cuts.keys())
	sorted.sort()
	return sorted


## How far the outline reaches towards the camera at `x` from the middle, in map pixels.
func _roundReach(x: float, radius: float) -> float:
	var across := minf(absf(x) / radius, 1.0)
	for index in ROUND_CORNERS.size() - 1:
		var from := ROUND_CORNERS[index]
		var to := ROUND_CORNERS[index + 1]
		if across <= to.x:
			return lerpf(from.y, to.y, (across - from.x) / (to.x - from.x)) * radius
	return 0.0


## A point of a tower: `end` is how far across and how deep it is there, `depth` where between the
## back (-1) and the front (1).
func _at(middle: Vector2, end: Vector2, depth: float, height: float) -> Vector3:
	return Vector3((middle.x + end.x) * PIXEL, height, (middle.y + end.y * depth) * PIXEL)


## The first painted row of a column and how many rows it runs to its last painted one.
func _paintedRun(x: int, from: int, rows: int) -> Vector2i:
	var painted := range(from, from + rows).filter(func(y): return _isPainted(Vector2i(x, y)))
	return Vector2i(painted[0], painted[-1] - painted[0] + 1) if not painted.is_empty() else Vector2i.ZERO


## The rect's pixels lying flat at a height, moved `shift` pixels towards the camera.
func _flat(rect: Rect2i, height: float, shift: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var a := Vector3((x - _pivot.x) * PIXEL, height, (y + shift - _pivot.y) * PIXEL)
			_face(Vector2i(x, y), a, a + Vector3(PIXEL, 0.0, 0.0),
				a + Vector3(PIXEL, 0.0, PIXEL), a + Vector3(0.0, 0.0, PIXEL))


func _isPainted(pixel: Vector2i) -> bool:
	return _sheet.get_pixelv(_drawing + pixel).a >= 0.5


## One pixel of the drawing as a face, or nothing where it is transparent. A `oneSided` face is marked
## in UV2, and the pieces' shader draws it only where a to d run clockwise.
func _face(pixel: Vector2i, a: Vector3, b: Vector3, c: Vector3, d: Vector3, oneSided := false) -> void:
	if not _isPainted(pixel):
		return
	var uv := (Vector2(_drawing + pixel) + Vector2(0.5, 0.5)) / Vector2(_sheet.get_size())
	for corner: Vector3 in [a, b, c, a, c, d]:
		_tool.set_uv(uv)
		_tool.set_uv2(Vector2(1.0 if oneSided else 0.0, 0.0))
		_tool.add_vertex(corner)
