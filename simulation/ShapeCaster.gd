## Stable spell footprints on the battle lattice, in storage coordinates.
##
## Every shape is built from the lattice's own discs, directions and steps: a
## hex battle gets hex footprints and a square battle square ones, and neither
## grid's geometry is written here. A shape the lattice cannot express has no
## silent fallback; add it to the lattice first.

class_name ShapeCaster

const GridLatticeScript = preload("res://simulation/GridLattice.gd")


static func getCircle(center: Vector2i, radius: int, lattice: GridLattice = null) -> Array[Vector2i]:
	return _latticeOrHex(lattice).disc(center, radius)


## The centre plus one ray of `radius` cells along every lattice direction.
static func getCross(center: Vector2i, radius: int, lattice: GridLattice = null) -> Array[Vector2i]:
	if radius < 0:
		return []
	var grid := _latticeOrHex(lattice)
	var result: Array[Vector2i] = [center]
	for direction in range(grid.directionCount()):
		for distance in range(1, radius + 1):
			result.append(grid.step(center, direction, distance))
	result.sort_custom(_rowMajorLess)
	return result


static func getLine(
		origin: Vector2i,
		target: Vector2i,
		length: int,
		lattice: GridLattice = null) -> Array[Vector2i]:
	## Projects along the lattice direction that best points at the target and
	## excludes the caster.
	if origin == target or length <= 0:
		return []
	var grid := _latticeOrHex(lattice)
	var direction := grid.directionToward(origin, target)
	var result: Array[Vector2i] = []
	for distance in range(1, length + 1):
		result.append(grid.step(origin, direction, distance))
	return result


static func _latticeOrHex(lattice: GridLattice) -> GridLattice:
	## Battle code always passes its state's lattice. Called without one, the
	## answer is hex, the default grid, so headless fixtures and the VFX debug
	## world keep their meaning.
	return lattice if lattice != null else GridLatticeScript.forKind(GridLatticeScript.KIND_HEX)


static func _rowMajorLess(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)
