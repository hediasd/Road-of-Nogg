## The square battle lattice: the map's stored cells read as a four-neighbour
## square grid. Column `x`, row `y`, exactly as `Matrix` stores them, so a
## hex-authored map plays on square without any conversion.
##
## The rules are the cycle's square defaults: Manhattan distance, the Manhattan
## diamond as the disc, orthogonal adjacency only, and conservative supercover
## line of sight over unit squares. The neighbour order mirrors the frozen square
## reference's flood fill (west, east, north, south); where that reference
## differs from the defaults -- diagonal spell lines, its corner rule for line of
## sight -- the defaults win.

extends "res://simulation/GridLattice.gd"

## West, east, north, south. Direction indices follow this order.
const ORTHOGONAL_STEPS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
const WEST := 0
const EAST := 1
const NORTH := 2
const SOUTH := 3

const APOTHEM := 0.5
const NORMALS: Array[Vector2] = [
	Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0),
]


func kind() -> String:
	return KIND_SQUARE


func neighbours(cell: Vector2i) -> Array[Vector2i]:
	return [
		cell + ORTHOGONAL_STEPS[WEST], cell + ORTHOGONAL_STEPS[EAST],
		cell + ORTHOGONAL_STEPS[NORTH], cell + ORTHOGONAL_STEPS[SOUTH],
	]


func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## The Manhattan diamond, generated directly in storage row-major order.
func disc(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if radius < 0:
		return result
	for dy in range(-radius, radius + 1):
		var halfWidth := radius - absi(dy)
		for dx in range(-halfWidth, halfWidth + 1):
			result.append(center + Vector2i(dx, dy))
	return result


## A four-connected walk that stays on the cells the segment crosses: each step
## takes whichever axis the segment crosses a cell boundary on first. Where it
## crosses a corner exactly, the horizontal step goes first.
func lineCells(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = [from]
	var dx := absi(to.x - from.x)
	var dy := absi(to.y - from.y)
	var stepX := Vector2i(signi(to.x - from.x), 0)
	var stepY := Vector2i(0, signi(to.y - from.y))
	var takenX := 0
	var takenY := 0
	var cell := from
	while takenX < dx or takenY < dy:
		var horizontal: bool
		if takenX == dx:
			horizontal = false
		elif takenY == dy:
			horizontal = true
		else:
			## The segment leaves the current cell's column at parameter
			## (2 takenX + 1) / (2 dx) and its row at (2 takenY + 1) / (2 dy).
			horizontal = (2 * takenX + 1) * dy <= (2 * takenY + 1) * dx
		if horizontal:
			cell += stepX
			takenX += 1
		else:
			cell += stepY
			takenY += 1
		result.append(cell)
	return result


func isAdjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


func directionCount() -> int:
	return ORTHOGONAL_STEPS.size()


func step(cell: Vector2i, direction: int, steps: int) -> Vector2i:
	return cell + ORTHOGONAL_STEPS[direction] * steps


## The dominant axis toward the target. An exact diagonal has no dominant axis;
## it resolves to the horizontal direction so the answer stays deterministic.
func directionToward(origin: Vector2i, target: Vector2i) -> int:
	var delta := target - origin
	if absi(delta.y) > absi(delta.x):
		return SOUTH if delta.y > 0 else NORTH
	return EAST if delta.x >= 0 else WEST


func cellCenter(cell: Vector2i) -> Vector2:
	return Vector2(float(cell.x), float(cell.y))


func cellNormals() -> Array[Vector2]:
	return NORMALS


func cellApothem() -> float:
	return APOTHEM


## A square ray's touched cells depend only on its displacement.
func rayTemplateKey(from: Vector2i, to: Vector2i) -> Vector3i:
	var delta := to - from
	return Vector3i(delta.x, delta.y, 0)


func rayTemplateEnds(key: Vector3i) -> Array[Vector2i]:
	return [Vector2i.ZERO, Vector2i(key.x, key.y)]
