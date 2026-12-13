## The flat-top hex battle lattice: odd-column offset cells, six neighbours.
##
## Neighbours, distance and discs delegate to `HexGrid`, which stays the hex
## authority shared with the world map and the map editor. Everything else here
## is the hex geometry that used to live inline in `ShapeCaster` and
## `LineOfSight`, moved without changing a value, an order or a tie-break, so a
## hex battle resolves byte for byte as it did before the lattice existed.

extends "res://simulation/GridLattice.gd"

const HexGridScript = preload("res://simulation/HexGrid.gd")

const SQRT_THREE := 1.7320508075688772
const APOTHEM := SQRT_THREE * 0.5
## Outward edge normals of a flat-top hex whose centres sit at
## `(1.5 q, sqrt(3) (r + q / 2))`.
const NORMALS: Array[Vector2] = [
	Vector2(0.0, 1.0),
	Vector2(SQRT_THREE * 0.5, 0.5),
	Vector2(SQRT_THREE * 0.5, -0.5),
	Vector2(0.0, -1.0),
	Vector2(-SQRT_THREE * 0.5, -0.5),
	Vector2(-SQRT_THREE * 0.5, 0.5),
]


func kind() -> String:
	return KIND_HEX


func neighbours(cell: Vector2i) -> Array[Vector2i]:
	return HexGridScript.neighbours(cell)


func distance(a: Vector2i, b: Vector2i) -> int:
	return HexGridScript.distance(a, b)


func disc(center: Vector2i, radius: int) -> Array[Vector2i]:
	return HexGridScript.disc(center, radius)


## Axial interpolation with cube rounding, nudged off exact ties so rounding
## never flips between two neighbours. The same walk the battle's ground-bound
## trail effects sample.
func lineCells(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var steps := HexGridScript.distance(from, to)
	var fromAxial := HexGridScript.offsetToAxial(from)
	var toAxial := HexGridScript.offsetToAxial(to)
	for index in range(steps + 1):
		var t := float(index) / float(maxi(steps, 1))
		var q := lerpf(float(fromAxial.x) + 1e-6, float(toAxial.x) + 1e-6, t)
		var r := lerpf(float(fromAxial.y) + 2e-6, float(toAxial.y) + 2e-6, t)
		result.append(HexGridScript.axialToOffset(_roundAxial(q, r)))
	return result


func isAdjacent(a: Vector2i, b: Vector2i) -> bool:
	return HexGridScript.distance(a, b) == 1


func directionCount() -> int:
	return HexGridScript.AXIAL_NEIGHBOURS.size()


func step(cell: Vector2i, direction: int, steps: int) -> Vector2i:
	return HexGridScript.axialToOffset(
		HexGridScript.offsetToAxial(cell) + HexGridScript.AXIAL_NEIGHBOURS[direction] * steps)


## The first direction, in neighbour order, whose neighbour is hex-closest to
## the target.
func directionToward(origin: Vector2i, target: Vector2i) -> int:
	var best := 0
	var bestDistance := 2147483647
	var axialOrigin := HexGridScript.offsetToAxial(origin)
	for index in range(HexGridScript.AXIAL_NEIGHBOURS.size()):
		var neighbor := HexGridScript.axialToOffset(
			axialOrigin + HexGridScript.AXIAL_NEIGHBOURS[index])
		var candidate := HexGridScript.distance(neighbor, target)
		if candidate < bestDistance:
			bestDistance = candidate
			best = index
	return best


func cellCenter(cell: Vector2i) -> Vector2:
	var axial := HexGridScript.offsetToAxial(cell)
	return Vector2(1.5 * float(axial.x), SQRT_THREE * (float(axial.y) + float(axial.x) * 0.5))


func cellNormals() -> Array[Vector2]:
	return NORMALS


func cellApothem() -> float:
	return APOTHEM


## Cell centres are an affine image of axial coordinates, so a ray's touched
## cells depend only on its axial displacement and on the source column's
## parity -- parity alone decides how an axial offset lands in storage rows.
func rayTemplateKey(from: Vector2i, to: Vector2i) -> Vector3i:
	var fromAxial := HexGridScript.offsetToAxial(from)
	var toAxial := HexGridScript.offsetToAxial(to)
	return Vector3i(toAxial.x - fromAxial.x, toAxial.y - fromAxial.y, from.x & 1)


func rayTemplateEnds(key: Vector3i) -> Array[Vector2i]:
	var origin := Vector2i(key.z, 0)
	var target := HexGridScript.axialToOffset(
		HexGridScript.offsetToAxial(origin) + Vector2i(key.x, key.y))
	return [origin, target]


static func _roundAxial(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))
