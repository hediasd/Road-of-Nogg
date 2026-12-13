## Spell footprints land on the battle's own cells, square or hex.
##
## A footprint is built from the resolved cells and the layout the board is drawn with. This probe
## builds footprints for the same cells (a far-column disc, a cross, a line, one cell, none) on the
## `hexmap_player_cpu` map and checks:
##
## - hex, with no layout, with an explicit `HexBattleLayout` and through the bridge, equals a frozen
##   copy of the footprint code as it was before square boards existed: centres, bounds, cell
##   metrics, `densityRadiusHint`, `worldDiameter`, and `containsWorldPoint` over a sample grid;
## - square centres equal `SquareBattleLayout.cellCenter`, bounds are the squares' union, the cell
##   metrics are the square side, `containsWorldPoint` answers exactly for the affected squares, and
##   `densityRadiusHint` reads a Manhattan diamond's radius back;
## - end to end through `HexBattleVisualAdapter`: a "Dark Nova" cast (cube_expanding_shockwave, an
##   impact composition that reads the footprint) on a square battle plays with a square footprint
##   on the adapter's cell centres, and on a hex battle with the frozen hex footprint.
##
## Prints SQUARE_FOOTPRINT_OK on success.

extends SceneTree

const FootprintScript = preload("res://effects/HexVfxFootprint.gd")
const BridgeScript = preload("res://effects/HexBattleVfxBridge.gd")
const HexLayoutScript = preload("res://battle/HexBattleLayout.gd")
const SquareLayoutScript = preload("res://battle/SquareBattleLayout.gd")
const AdapterScript = preload("res://battle/HexBattleVisualAdapter.gd")
const BattleSetupConfigScript = preload("res://simulation/BattleSetupConfig.gd")
const BattleSetupFactoryScript = preload("res://simulation/BattleSetupFactory.gd")
const BattleScenarioFactoryScript = preload("res://content/BattleScenarioFactory.gd")
const BattleSimulatorScript = preload("res://simulation/BattleSimulator.gd")

const SCENARIO := "res://data/scenarios/hexmap_player_cpu.json"
const SEED := 42
const SPELL := "Dark Nova"
const PROFILE := "cube_expanding_shockwave"
const CAST_TIMEOUT_MS := 10000

var failures: Array[String] = []
var _map: BattleMapDefinition
var _evidence: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var loaded := BattleScenarioFactoryScript.loadFromPath(SCENARIO)
	if not loaded["success"]:
		failures.append("scenario load failed")
		return _finish()
	_map = loaded["scenario"].battleMap

	_require(FootprintScript.CELL_SHAPE_SQUARE == GridLattice.KIND_SQUARE
		and SquareLayoutScript.new(_map).gridKind() == FootprintScript.CELL_SHAPE_SQUARE,
		"the footprint's square shape name no longer matches the square layout's grid kind")
	var cases := _cases()
	_require(cases.size() == 5, "expected five footprint cases, got %d" % cases.size())
	for name: String in cases.keys():
		_checkHexUnchanged(name, cases[name])
		_checkSquare(name, cases[name])
	_checkSquareRadiusHint()
	_checkMisplacementFixed(cases["far_disc"])
	await _checkCast("square")
	await _checkCast("hex_flat")
	_finish()


# --- cases --------------------------------------------------------------------

## The same stored cells for every case, on both lattices. All valid map cells.
func _cases() -> Dictionary:
	var cells := _map.validCells()
	var farthest := cells[0]
	for cell: Vector2i in cells:
		var square := GridLattice.forKind(GridLattice.KIND_SQUARE).disc(cell, 2)
		var hex := GridLattice.forKind(GridLattice.KIND_HEX).disc(cell, 2)
		if cell.x > farthest.x and _allValid(square) and _allValid(hex):
			farthest = cell
	var centre := Vector2i(7, 5) if _map.containsCell(Vector2i(7, 5)) else farthest
	var cross: Array = [centre]
	for direction: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step: int in [1, 2]:
			var arm := centre + direction * step
			if _map.containsCell(arm):
				cross.append(arm)
	var line: Array = []
	for step: int in range(1, 6):
		var cell := centre + Vector2i(step, 0)
		if _map.containsCell(cell):
			line.append(cell)
	return {
		"far_disc": _validOnly(GridLattice.forKind(GridLattice.KIND_SQUARE).disc(farthest, 2)),
		"cross": cross,
		"line": line,
		"single": [farthest],
		"empty": [],
	}


func _allValid(cells: Array) -> bool:
	for cell: Vector2i in cells:
		if not _map.containsCell(cell):
			return false
	return true


func _validOnly(cells: Array) -> Array:
	var kept: Array = []
	for cell: Vector2i in cells:
		if _map.containsCell(cell):
			kept.append(cell)
	return kept


# --- hex: unchanged -----------------------------------------------------------

func _checkHexUnchanged(name: String, cells: Array) -> void:
	var frozen := _frozenFromCells(cells, _map)
	var built: Dictionary = {
		"default": FootprintScript.fromCells(cells, _map),
		"explicit hex layout": FootprintScript.fromCells(cells, _map, HexLayoutScript.new(_map)),
		"bridge default": BridgeScript.footprintFor(cells, _map),
		"bridge hex layout": BridgeScript.footprintFor(cells, _map, HexLayoutScript.new(_map)),
	}
	for label: String in built.keys():
		var footprint: HexVfxFootprint = built[label]
		var where := "%s hex (%s)" % [name, label]
		_requireFrozen(where, footprint, frozen)


func _requireFrozen(where: String, footprint: HexVfxFootprint, frozen: Dictionary) -> void:
	_require(footprint.cell_shape == FootprintScript.CELL_SHAPE_HEX, "%s: not hex-shaped" % where)
	_require(footprint.cells == frozen["cells"], "%s: cells changed" % where)
	_require(footprint.world_positions == frozen["positions"], "%s: centres changed" % where)
	_require(footprint.bounds == frozen["bounds"], "%s: bounds changed" % where)
	_require(footprint.cell_width == frozen["width"] and footprint.cell_height == frozen["height"],
		"%s: cell metrics changed" % where)
	_require(footprint.worldDiameter() == maxf(frozen["bounds"].size.x, frozen["bounds"].size.z),
		"%s: worldDiameter changed" % where)
	_require(footprint.center() == _frozenCenter(frozen), "%s: center changed" % where)
	_require(footprint.densityRadiusHint() == _frozenRadiusHint(frozen["cells"].size()),
		"%s: densityRadiusHint changed" % where)
	for point: Vector3 in _samplePoints(frozen["bounds"], 2.0):
		if footprint.containsWorldPoint(point) != _frozenContains(frozen, point):
			_require(false, "%s: containsWorldPoint changed at %s" % [where, point])
			return


## The footprint code before square boards existed, copied value for value.
static func _frozenFromCells(resolvedCells: Array, map: BattleMapDefinition) -> Dictionary:
	var frozenCells: Array[Vector2i] = []
	var frozenPositions: Array[Vector3] = []
	var result := {
		"cells": frozenCells, "positions": frozenPositions, "bounds": AABB(),
		"width": map.cellWidth, "height": map.cellHeight,
	}
	if resolvedCells.is_empty():
		return result
	var grown := false
	for value in resolvedCells:
		var cell: Vector2i = value
		result["cells"].append(cell)
		var width := map.cellWidth
		var height := map.cellHeight
		var oddColumnDrop := height * 0.5 if (cell.x & 1) == 1 else 0.0
		var centre := Vector3(
			0.75 * width * float(cell.x) + width * 0.5,
			float(map.heightAt(cell)) * map.heightStep,
			height * float(cell.y) + oddColumnDrop + height * 0.5)
		result["positions"].append(centre)
		var offsets: Array[Vector2] = [
			Vector2(width * 0.5, 0.0),
			Vector2(width * 0.25, height * 0.5),
			Vector2(-width * 0.25, height * 0.5),
			Vector2(-width * 0.5, 0.0),
			Vector2(-width * 0.25, -height * 0.5),
			Vector2(width * 0.25, -height * 0.5),
		]
		for offset: Vector2 in offsets:
			var corner := centre + Vector3(offset.x, 0.0, offset.y)
			if not grown:
				result["bounds"] = AABB(corner, Vector3.ZERO)
				grown = true
			else:
				result["bounds"] = (result["bounds"] as AABB).expand(corner)
	return result


static func _frozenCenter(frozen: Dictionary) -> Vector3:
	if (frozen["cells"] as Array).is_empty():
		return Vector3.ZERO
	var bounds: AABB = frozen["bounds"]
	return bounds.position + bounds.size * 0.5


static func _frozenRadiusHint(cellCount: int) -> int:
	var count := float(cellCount)
	if count <= 1.0:
		return 1
	var radius := (-3.0 + sqrt(maxf(12.0 * count - 3.0, 0.0))) / 6.0
	return maxi(int(round(radius)), 1)


static func _frozenContains(frozen: Dictionary, point: Vector3) -> bool:
	var halfWidth: float = frozen["width"] * 0.5
	var halfHeight: float = frozen["height"] * 0.5
	for centre: Vector3 in frozen["positions"]:
		var x := absf(point.x - centre.x) / halfWidth
		var z := absf(point.z - centre.z) / halfHeight
		if z <= 1.0 and 2.0 * x + z <= 2.0:
			return true
	return false


# --- square -------------------------------------------------------------------

func _checkSquare(name: String, cells: Array) -> void:
	var layout = SquareLayoutScript.new(_map)
	var side: float = layout.cellSide()
	var footprint: HexVfxFootprint = FootprintScript.fromCells(cells, _map, layout)
	var bridged: HexVfxFootprint = BridgeScript.footprintFor(cells, _map, layout)
	var where := "%s square" % name
	_require(footprint.cell_shape == FootprintScript.CELL_SHAPE_SQUARE, "%s: not square-shaped" % where)
	_require(footprint.cell_width == side and footprint.cell_height == side,
		"%s: cell metrics %s x %s, side %s" % [where, footprint.cell_width, footprint.cell_height, side])
	_require(bridged.world_positions == footprint.world_positions and bridged.bounds == footprint.bounds
		and bridged.cell_shape == footprint.cell_shape, "%s: bridge differs from fromCells" % where)
	_require(footprint.cellCount() == cells.size(), "%s: cell count" % where)
	var expectedBounds := AABB()
	var grown := false
	for index: int in range(cells.size()):
		var cell: Vector2i = cells[index]
		_require(footprint.cells[index] == cell, "%s: cell order changed at %d" % [where, index])
		_require(footprint.world_positions[index] == layout.cellCenter(cell),
			"%s: centre of %s is %s, square cell centre %s" % [
				where, cell, footprint.world_positions[index], layout.cellCenter(cell)])
		for corner: Vector3 in layout.cellPolygon(cell):
			expectedBounds = expectedBounds.expand(corner) if grown else AABB(corner, Vector3.ZERO)
			grown = true
	_require(footprint.bounds == expectedBounds, "%s: bounds %s, squares' union %s" % [
		where, footprint.bounds, expectedBounds])
	_require(footprint.worldDiameter() == maxf(expectedBounds.size.x, expectedBounds.size.z),
		"%s: worldDiameter" % where)
	if cells.is_empty():
		_require(footprint.isEmpty() and footprint.worldDiameter() == 0.0, "%s: empty footprint" % where)
		return
	# Containment, against the square cell each sample point falls in. Sample points sit a tenth
	# of a side off every edge, so no point is on a boundary.
	var lookup := {}
	for cell: Vector2i in cells:
		lookup[cell] = true
	var inside := 0
	var samples := _samplePoints(footprint.bounds, side)
	for point: Vector3 in samples:
		var cell := Vector2i(floori(point.x / side), floori(point.z / side))
		var expected := lookup.has(cell)
		if expected:
			inside += 1
		if footprint.containsWorldPoint(point) != expected:
			_require(false, "%s: containsWorldPoint(%s) is %s, square cell %s %s" % [
				where, point, not expected, cell, "affected" if expected else "not affected"])
			return
	_require(inside == cells.size() * 25, "%s: %d inside samples, expected %d" % [
		where, inside, cells.size() * 25])
	for centre: Vector3 in footprint.world_positions:
		_require(footprint.containsWorldPoint(centre), "%s: a cell centre is outside" % where)
	_evidence.append("%s cells=%d inside=%d/%d diameter=%.2f" % [
		where, cells.size(), inside, samples.size(), footprint.worldDiameter()])


## Five by five points per cell-sized step over `bounds` grown by one step, offset a tenth of a
## step from every multiple of it.
static func _samplePoints(bounds: AABB, step: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var startX := floorf(bounds.position.x / step) * step - step
	var startZ := floorf(bounds.position.z / step) * step - step
	var endX := bounds.end.x + step
	var endZ := bounds.end.z + step
	var x := startX + step * 0.1
	while x < endX:
		var z := startZ + step * 0.1
		while z < endZ:
			points.append(Vector3(x, bounds.position.y, z))
			z += step * 0.2
		x += step * 0.2
	return points


func _checkSquareRadiusHint() -> void:
	var layout = SquareLayoutScript.new(_map)
	var lattice := GridLattice.forKind(GridLattice.KIND_SQUARE)
	for radius: int in range(1, 6):
		var cells := lattice.disc(Vector2i(7, 5), radius)
		_require(cells.size() == 2 * radius * (radius + 1) + 1, "square disc %d size" % radius)
		var footprint: HexVfxFootprint = FootprintScript.fromCells(cells, _map, layout)
		_require(footprint.densityRadiusHint() == radius, "square densityRadiusHint for radius %d is %d"
			% [radius, footprint.densityRadiusHint()])
	var single: HexVfxFootprint = FootprintScript.fromCells([Vector2i(7, 5)], _map, layout)
	_require(single.densityRadiusHint() == 1, "square single-cell hint is not 1")


## The bug this probe exists for: on far columns the hex footprint is several units off the
## square cells. Recorded, and required to be large enough that the checks above mean something.
func _checkMisplacementFixed(cells: Array) -> void:
	var hex: HexVfxFootprint = FootprintScript.fromCells(cells, _map)
	var square: HexVfxFootprint = FootprintScript.fromCells(cells, _map, SquareLayoutScript.new(_map))
	var worst := 0.0
	for index: int in range(cells.size()):
		worst = maxf(worst, hex.world_positions[index].distance_to(square.world_positions[index]))
	_require(worst > 3.0, "far-column hex and square centres differ by only %.2f" % worst)
	var farColumn := 0
	for cell: Vector2i in cells:
		farColumn = maxi(farColumn, cell.x)
	_evidence.append("far_disc out to column %d: the hex footprint was %.2f units off the square cells"
		% [farColumn, worst])


# --- end to end ---------------------------------------------------------------

func _checkCast(gridKind: String) -> void:
	var world := Node3D.new()
	world.name = "ProbeWorld_%s" % gridKind
	root.add_child(world)
	var loaded := BattleScenarioFactoryScript.loadFromPath(SCENARIO)
	var scenario = loaded["scenario"]
	var config: BattleSetupConfig = BattleSetupConfigScript.new()
	config.scenarioPath = SCENARIO
	config.seed = SEED
	var stateResult := BattleSetupFactoryScript.createHexState(config)
	if not stateResult["success"]:
		failures.append("%s: state build failed" % gridKind)
		return
	var sim = BattleSimulatorScript.new(SEED)
	sim.configureHexState(stateResult["state"], scenario, {"scenarioPath": SCENARIO, "gridKind": gridKind})
	var adapter = AdapterScript.new(world, scenario.battleMap, sim.state)
	adapter.connectToEvents(sim.events)
	sim.emitInitialBoard()
	var square := gridKind == GridLattice.KIND_SQUARE
	_require(adapter.isSquare() == square, "%s: adapter layout is not %s" % [gridKind, gridKind])

	var casterID := int(sim.state.getAliveMonsterIDs()[0])
	var map: BattleMapDefinition = scenario.battleMap
	var centre := _farValidCell(map, sim.state.lattice())
	var cells: Array = []
	for cell: Vector2i in sim.state.lattice().disc(centre, 1):
		if map.containsCell(cell):
			cells.append(cell)
	sim.events.spell_cast_started.emit(casterID, centre, SPELL, "darkness", 0, 1, "circle", cells, [])

	var effect = null
	var began := Time.get_ticks_msec()
	while effect == null and Time.get_ticks_msec() - began < CAST_TIMEOUT_MS:
		await process_frame
		for ref: WeakRef in adapter._feedback._liveEffects:
			var live = ref.get_ref()
			if live != null and live.get("_footprint") != null:
				effect = live
	_require(effect != null, "%s: the %s cast never played with a footprint" % [gridKind, SPELL])
	if effect != null:
		var footprint: HexVfxFootprint = effect.get("_footprint")
		_require(adapter._feedback._liveProfiles.values().has(PROFILE),
			"%s: %s did not play %s" % [gridKind, SPELL, PROFILE])
		if square:
			_require(footprint.cell_shape == FootprintScript.CELL_SHAPE_SQUARE,
				"square: the cast's footprint is %s-shaped" % footprint.cell_shape)
			for index: int in range(cells.size()):
				_require(footprint.world_positions[index] == adapter.worldPositionOf(cells[index]),
					"square: cast footprint centre %s is not on square cell %s (%s)" % [
						footprint.world_positions[index], cells[index],
						adapter.worldPositionOf(cells[index])])
			_evidence.append("square cast at %s: %d cells on the adapter's square centres" % [
				centre, cells.size()])
		else:
			_requireFrozen("hex cast", footprint, _frozenFromCells(cells, map))
			_evidence.append("hex cast at %s: %d cells equal the frozen hex footprint" % [
				centre, cells.size()])
	adapter.dispose()
	world.queue_free()
	await process_frame
	await process_frame


func _farValidCell(map: BattleMapDefinition, lattice: GridLattice) -> Vector2i:
	var best := Vector2i(-1, -1)
	for cell: Vector2i in map.validCells():
		if cell.x > best.x and _allValid(lattice.disc(cell, 1)):
			best = cell
	return best


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	for line: String in _evidence:
		print("SQUARE_FOOTPRINT_EVIDENCE: %s" % line)
	if failures.is_empty():
		print("SQUARE_FOOTPRINT_OK")
		quit(0)
		return
	for failure in failures:
		printerr("SQUARE_FOOTPRINT_FAILURE: %s" % failure)
	quit(1)
