## Pure BFS flood-fill for uniform-cost movement on the battle lattice.
## Weighted battle movement uses HexReachability; this remains the deliberately
## narrow uniform-edge primitive.

class_name BFSFloodFill

const GridLatticeScript = preload("res://simulation/GridLattice.gd")


static func getReachable(
		startPos: Vector2i,
		maxRange: int,
		isPassable: Callable,
		excludeStart: bool = true,
		lattice: GridLattice = null) -> Array[Vector2i]:
	var grid := _latticeOrHex(lattice)
	var costMap: Dictionary = {startPos: 0}
	var frontier: Array[Vector2i] = [startPos]
	var reachable: Array[Vector2i] = []

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var currentCost: int = costMap[current]
		if not excludeStart or current != startPos:
			reachable.append(current)
		if currentCost >= maxRange:
			continue
		for neighbor: Vector2i in grid.neighbours(current):
			var newCost := currentCost + 1
			if not bool(isPassable.call(current, neighbor)):
				continue
			if costMap.has(neighbor) and int(costMap[neighbor]) <= newCost:
				continue
			costMap[neighbor] = newCost
			frontier.append(neighbor)
	return reachable


static func _latticeOrHex(lattice: GridLattice) -> GridLattice:
	## Battle code always passes its state's lattice. Called without one, the
	## answer is hex, the default grid, so headless fixtures keep their meaning.
	return lattice if lattice != null else GridLatticeScript.forKind(GridLatticeScript.KIND_HEX)
