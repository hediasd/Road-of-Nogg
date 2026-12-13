## Unit-level proof of the battle lattices: the square lattice's neighbours,
## distance, disc, shapes, line walk and line of sight, and that the hex lattice
## still answers exactly what `HexGrid` and the pre-lattice hex code did.
extends SceneTree

const GridLatticeScript = preload("res://simulation/GridLattice.gd")
const HexGridScript = preload("res://simulation/HexGrid.gd")
const ShapeCasterScript = preload("res://simulation/ShapeCaster.gd")
const LineOfSightScript = preload("res://simulation/LineOfSight.gd")
const BattleStateScript = preload("res://simulation/BattleState.gd")
const BattleEventsScript = preload("res://simulation/BattleEvents.gd")
const BattleSetupConfigScript = preload("res://simulation/BattleSetupConfig.gd")
const BattleSetupFactoryScript = preload("res://simulation/BattleSetupFactory.gd")
const CombatResolverScript = preload("res://simulation/CombatResolver.gd")
const MovementResolverScript = preload("res://simulation/MovementResolver.gd")

const SCENARIO_PATH := "res://data/scenarios/technical_hxb_contract_player_cpu.json"

var failures: Array[String] = []
var hex: GridLattice
var square: GridLattice


func _init() -> void:
	hex = GridLatticeScript.forKind("hex_flat")
	square = GridLatticeScript.forKind("square")
	_checkSelection()
	_checkHexUnchanged()
	_checkSquareBasics()
	_checkSquareShapes()
	_checkLineWalks()
	_checkSquareLineOfSight()
	_checkStateDrivenResolvers()
	if not failures.is_empty():
		for failure: String in failures:
			printerr("GRID_LATTICE_FAILURE: %s" % failure)
		quit(1)
		return
	print("GRID_LATTICE_OK")
	quit(0)


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _sampleCells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(-3, 4):
		for x in range(-3, 4):
			cells.append(Vector2i(x, y))
	cells.append(Vector2i(11, 7))
	cells.append(Vector2i(-6, 9))
	return cells


func _checkSelection() -> void:
	_require(hex != null and hex.kind() == "hex_flat", "forKind(hex_flat) did not give the hex lattice")
	_require(square != null and square.kind() == "square", "forKind(square) did not give the square lattice")
	_require(GridLatticeScript.forKind("hex_flat") == hex, "the hex lattice is not shared")
	_require(GridLatticeScript.forKind("square") == square, "the square lattice is not shared")

	var state: BattleState = BattleStateScript.new(3)
	_require(state.gridKind == "" and state.lattice() == hex,
		"an unassigned grid kind did not read as hex")
	state.gridKind = "square"
	_require(state.lattice() == square, "assigning square did not switch the lattice")
	state.gridKind = "hex_flat"
	_require(state.lattice() == hex, "assigning hex_flat back did not switch the lattice")
	state.gridKind = "square"
	_require(state.lattice().kind() == state.gridKind, "lattice and gridKind disagree")


func _checkHexUnchanged() -> void:
	## Golden values computed by hand from the odd-column offset convention, so a
	## change to HexGrid itself would show here as well as in the spatial probe.
	var golden: Array[Vector2i] = [
		Vector2i(3, 2), Vector2i(3, 1), Vector2i(2, 1),
		Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 3),
	]
	_require(hex.neighbours(Vector2i(2, 2)) == golden, "hex neighbour order moved")
	_require(hex.distance(Vector2i(0, 0), Vector2i(3, 4)) == 6, "hex distance moved")
	for cell: Vector2i in _sampleCells():
		_require(hex.neighbours(cell) == HexGridScript.neighbours(cell),
			"hex neighbours differ from HexGrid at %s" % cell)
		for radius in range(-1, 4):
			_require(hex.disc(cell, radius) == HexGridScript.disc(cell, radius),
				"hex disc differs from HexGrid at %s radius %d" % [cell, radius])
		for other: Vector2i in _sampleCells():
			var expected := HexGridScript.distance(cell, other)
			_require(hex.distance(cell, other) == expected, "hex distance differs at %s %s" % [cell, other])
			_require(hex.isAdjacent(cell, other) == HexGridScript.neighbours(cell).has(other),
				"hex adjacency differs from the neighbour list at %s %s" % [cell, other])

	## The shapes as the pre-lattice ShapeCaster produced them: cross is the
	## centre plus six axial rays, a line follows the closest axial direction.
	var center := Vector2i(4, 4)
	_require(ShapeCasterScript.getCircle(center, 2, hex) == HexGridScript.disc(center, 2),
		"hex circle is no longer the HexGrid disc")
	_require(ShapeCasterScript.getCircle(center, 2) == ShapeCasterScript.getCircle(center, 2, hex),
		"ShapeCaster without a lattice is no longer hex")
	var cross := ShapeCasterScript.getCross(center, 2, hex)
	_require(cross.size() == 13, "hex cross radius two did not have 13 cells")
	_require(cross == _legacyHexCross(center, 2), "hex cross moved")
	for target: Vector2i in HexGridScript.disc(center, 3):
		if target == center:
			continue
		_require(ShapeCasterScript.getLine(center, target, 3, hex) == _legacyHexLine(center, target, 3),
			"hex line toward %s moved" % target)

	for from: Vector2i in [Vector2i(0, 0), Vector2i(1, 3), Vector2i(4, 2)]:
		for to: Vector2i in HexGridScript.disc(from, 4):
			_require(LineOfSightScript.supercoverCells(from, to, hex) ==
				LineOfSightScript.supercoverCells(from, to),
				"hex supercover with an explicit lattice differs at %s -> %s" % [from, to])


func _legacyHexCross(center: Vector2i, radius: int) -> Array[Vector2i]:
	var axialCenter := HexGridScript.offsetToAxial(center)
	var result: Array[Vector2i] = [center]
	for direction: Vector2i in HexGridScript.AXIAL_NEIGHBOURS:
		for distance in range(1, radius + 1):
			result.append(HexGridScript.axialToOffset(axialCenter + direction * distance))
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return result


func _legacyHexLine(origin: Vector2i, target: Vector2i, length: int) -> Array[Vector2i]:
	var bestDirection: Vector2i = HexGridScript.AXIAL_NEIGHBOURS[0]
	var bestDistance := 2147483647
	var axialOrigin := HexGridScript.offsetToAxial(origin)
	for direction: Vector2i in HexGridScript.AXIAL_NEIGHBOURS:
		var neighbor := HexGridScript.axialToOffset(axialOrigin + direction)
		var distance := HexGridScript.distance(neighbor, target)
		if distance < bestDistance:
			bestDistance = distance
			bestDirection = direction
	var result: Array[Vector2i] = []
	for distance in range(1, length + 1):
		result.append(HexGridScript.axialToOffset(axialOrigin + bestDirection * distance))
	return result


func _checkSquareBasics() -> void:
	var expected: Array[Vector2i] = [Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 1), Vector2i(2, 3)]
	_require(square.neighbours(Vector2i(2, 2)) == expected,
		"square neighbours are not west, east, north, south")
	_require(square.distance(Vector2i(0, 0), Vector2i(3, -2)) == 5, "square distance is not |dx| + |dy|")
	_require(square.distance(Vector2i(-2, 5), Vector2i(1, 1)) == 7, "square distance is not |dx| + |dy|")
	for cell: Vector2i in _sampleCells():
		for other: Vector2i in _sampleCells():
			var manhattan := absi(cell.x - other.x) + absi(cell.y - other.y)
			_require(square.distance(cell, other) == manhattan, "square distance wrong at %s %s" % [cell, other])
			_require(square.isAdjacent(cell, other) == square.neighbours(cell).has(other),
				"square adjacency differs from the neighbour list at %s %s" % [cell, other])
		for neighbour: Vector2i in square.neighbours(cell):
			_require(square.distance(cell, neighbour) == 1, "square neighbour not at distance one")

	_require(square.disc(Vector2i(5, 5), -1).is_empty(), "negative square radius has a footprint")
	var centreOnly: Array[Vector2i] = [Vector2i(5, 5)]
	_require(square.disc(Vector2i(5, 5), 0) == centreOnly, "square radius zero is not the centre alone")
	var sizes := {1: 5, 2: 13, 3: 25}
	for radius: int in sizes:
		var disc := square.disc(Vector2i(5, 5), radius)
		_require(disc.size() == int(sizes[radius]), "square disc radius %d has %d cells" % [radius, disc.size()])
		var sorted := disc.duplicate()
		sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.y < b.y or (a.y == b.y and a.x < b.x))
		_require(disc == sorted, "square disc radius %d is not row-major" % radius)
		for cell: Vector2i in disc:
			_require(square.distance(Vector2i(5, 5), cell) <= radius, "square disc leaked %s" % cell)


func _checkSquareShapes() -> void:
	var center := Vector2i(5, 5)
	_require(ShapeCasterScript.getCircle(center, 2, square) == square.disc(center, 2),
		"square circle is not the Manhattan diamond")
	var cross := ShapeCasterScript.getCross(center, 2, square)
	var expectedCross: Array[Vector2i] = [
		Vector2i(5, 3), Vector2i(5, 4),
		Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5),
		Vector2i(5, 6), Vector2i(5, 7),
	]
	_require(cross == expectedCross, "square cross is not the centre plus four orthogonal rays: %s" % [cross])
	_require(ShapeCasterScript.getCross(center, -1, square).is_empty(), "negative square cross has cells")

	var cases := [
		[Vector2i(8, 6), [Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5)]],
		[Vector2i(2, 4), [Vector2i(4, 5), Vector2i(3, 5), Vector2i(2, 5)]],
		[Vector2i(6, 9), [Vector2i(5, 6), Vector2i(5, 7), Vector2i(5, 8)]],
		[Vector2i(4, 1), [Vector2i(5, 4), Vector2i(5, 3), Vector2i(5, 2)]],
		## An exact diagonal has no dominant axis and resolves horizontally.
		[Vector2i(7, 7), [Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5)]],
		[Vector2i(3, 3), [Vector2i(4, 5), Vector2i(3, 5), Vector2i(2, 5)]],
	]
	for entry: Array in cases:
		var target: Vector2i = entry[0]
		var expectedLine: Array[Vector2i] = []
		expectedLine.assign(entry[1])
		var line := ShapeCasterScript.getLine(center, target, 3, square)
		_require(line == expectedLine, "square line toward %s was %s" % [target, line])
		_require(not line.has(center), "square line included the caster")
	_require(ShapeCasterScript.getLine(center, center, 3, square).is_empty(), "square line onto the caster has cells")


func _checkLineWalks() -> void:
	for lattice: GridLattice in [hex, square]:
		for from: Vector2i in [Vector2i(0, 0), Vector2i(3, 2), Vector2i(-2, 5)]:
			for to: Vector2i in lattice.disc(from, 5):
				var walk := lattice.lineCells(from, to)
				var label := "%s line walk %s -> %s" % [lattice.kind(), from, to]
				_require(walk.size() == lattice.distance(from, to) + 1, "%s has the wrong length" % label)
				_require(not walk.is_empty() and walk.front() == from and walk.back() == to,
					"%s does not include both endpoints" % label)
				for index in range(1, walk.size()):
					_require(lattice.isAdjacent(walk[index - 1], walk[index]),
						"%s takes a non-neighbour step" % label)
	var straight: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 0), Vector2i(2, -1)]
	_require(square.lineCells(Vector2i(2, 2), Vector2i(2, -1)) == straight, "square straight walk moved")
	var shallow: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
	]
	_require(square.lineCells(Vector2i(0, 0), Vector2i(4, 1)) == shallow, "square shallow walk moved")


func _checkSquareLineOfSight() -> void:
	var straight: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	_require(LineOfSightScript.supercoverCells(Vector2i(0, 0), Vector2i(3, 0), square) == straight,
		"square straight supercover moved")
	var shallow: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
	]
	_require(LineOfSightScript.supercoverCells(Vector2i(0, 0), Vector2i(4, 1), square) == shallow,
		"square shallow supercover was %s" % [
			LineOfSightScript.supercoverCells(Vector2i(0, 0), Vector2i(4, 1), square)])

	## A ray exactly through a corner touches every cell meeting at that corner.
	var diagonal := LineOfSightScript.supercoverCells(Vector2i(0, 0), Vector2i(2, 2), square)
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]:
		_require(diagonal.has(cell), "corner ray omitted %s" % cell)
	_require(diagonal.size() == 7, "corner ray touched %d cells, not 7" % diagonal.size())
	var throughCorner := LineOfSightScript.supercoverCells(Vector2i(0, 0), Vector2i(3, 1), square)
	for cell: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]:
		_require(throughCorner.has(cell), "ray through a corner at (1.5, 0.5) omitted %s" % cell)
	_require(throughCorner.size() == 6, "ray (0,0)->(3,1) touched %d cells, not 6" % throughCorner.size())

	## Either cell flanking a corner blocks: the conservative rule, not a gap.
	_require(not LineOfSightScript.hasLoS(Vector2i(0, 0), Vector2i(2, 2),
		func(cell: Vector2i) -> bool: return cell == Vector2i(1, 0), square),
		"one flanking corner cell did not block the diagonal")
	_require(LineOfSightScript.hasLoS(Vector2i(0, 0), Vector2i(2, 2),
		func(cell: Vector2i) -> bool: return cell == Vector2i(0, 0) or cell == Vector2i(2, 2), square),
		"source or target cell blocked its own ray")
	_require(LineOfSightScript.hasLoS(Vector2i(0, 0), Vector2i(3, 0),
		func(cell: Vector2i) -> bool: return cell.y != 0, square),
		"cells off a straight ray blocked it")

	## Symmetric and translation-invariant.
	for from: Vector2i in [Vector2i(0, 0), Vector2i(3, 2)]:
		for to: Vector2i in square.disc(from, 4):
			var forward := LineOfSightScript.supercoverCells(from, to, square)
			var reverse := LineOfSightScript.supercoverCells(to, from, square)
			_require(_sameCells(forward, reverse), "square supercover is not symmetric for %s -> %s" % [from, to])
			var shifted := LineOfSightScript.supercoverCells(from + Vector2i(7, -5), to + Vector2i(7, -5), square)
			var moved: Array[Vector2i] = []
			for cell: Vector2i in forward:
				moved.append(cell + Vector2i(7, -5))
			_require(shifted == moved, "square supercover is not translation-invariant for %s -> %s" % [from, to])

	## Height-aware: a wall between two low cells blocks; a low cell does not.
	_require(not LineOfSightScript.hasHeightAwareLoS(Vector2i(0, 0), Vector2i(3, 0), 1.0, 1.0,
		func(cell: Vector2i) -> float: return 3.0 if cell == Vector2i(1, 0) else 0.0, 0.001, square),
		"a tall square cell did not block a low ray")
	_require(LineOfSightScript.hasHeightAwareLoS(Vector2i(0, 0), Vector2i(3, 0), 1.0, 1.0,
		func(_cell: Vector2i) -> float: return 0.0, 0.001, square),
		"flat square ground blocked a ray")


func _checkStateDrivenResolvers() -> void:
	var config = BattleSetupConfigScript.new()
	config.scenarioPath = SCENARIO_PATH
	var result: Dictionary = BattleSetupFactoryScript.createHexState(config)
	_require(result["success"], "could not build the fixture state: %s" % result.get("error", ""))
	if not result["success"]:
		return
	var state: BattleState = result["state"]
	var events = BattleEventsScript.new()
	var movement = MovementResolverScript.new(state, events)
	var combat = CombatResolverScript.new(state, events)
	var monsterID := 100
	var start := state.getMonsterPosition(monsterID)

	var hexReach: Dictionary = movement.getReachability(monsterID)
	state.gridKind = "square"
	var squareReach: Dictionary = movement.getReachability(monsterID)
	_require(not squareReach["positions"].is_empty(), "square reachability found nowhere to go")
	for cell: Vector2i in squareReach["positions"]:
		var path: Array[Vector2i] = [start]
		path.append_array(movement.findPath(start, cell, 100))
		_require(path.back() == cell, "square path to %s did not arrive" % cell)
		for index in range(1, path.size()):
			var delta: Vector2i = path[index] - path[index - 1]
			_require(absi(delta.x) + absi(delta.y) == 1, "square path to %s took a non-orthogonal step" % cell)
			## Zone of control: only the last cell may touch a living hostile.
			if index < path.size() - 1:
				_require(not _touchesHostile(state, monsterID, path[index]),
					"square path to %s walked on through a control zone at %s" % [cell, path[index]])
		_require(movement.validateMovePath(monsterID, path.slice(1))["success"],
			"square path to %s failed validation" % cell)
	for target in combat.getBasicAttackTargetPositionsFrom(monsterID, start):
		var delta: Vector2i = target - start
		_require(absi(delta.x) + absi(delta.y) == 1, "square melee reached %s" % target)

	state.gridKind = "hex_flat"
	var hexAgain: Dictionary = movement.getReachability(monsterID)
	_require(hexAgain["positions"] == hexReach["positions"] and hexAgain["costs"] == hexReach["costs"],
		"switching back to hex did not restore hex reachability")


func _touchesHostile(state: BattleState, monsterID: int, cell: Vector2i) -> bool:
	var team: int = state.getMonster(monsterID).team
	for offset: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var other = state.getMonsterAt(cell + offset)
		if other != null and other.is_alive() and other.team != team:
			return true
	return false


func _sameCells(a: Array, b: Array) -> bool:
	var aCopy := a.duplicate()
	var bCopy := b.duplicate()
	aCopy.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return x.y < y.y or (x.y == y.y and x.x < y.x))
	bCopy.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return x.y < y.y or (x.y == y.y and x.x < y.x))
	return aCopy == bCopy
