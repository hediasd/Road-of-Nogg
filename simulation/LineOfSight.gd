## Symmetric conservative supercover line of sight over the battle lattice.
##
## The lattice describes each cell as a convex polygon (its centre, edge normals
## and apothem); this class clips the centre-to-centre segment against those
## polygons and owns nothing about any one grid's shape.

class_name LineOfSight

const GridLatticeScript = preload("res://simulation/GridLattice.gd")
const EPSILON := 0.000001


## Pure geometry, keyed by lattice kind and then by the lattice's ray template
## key. Nothing about occupancy, height or board contents may enter this
## dictionary: those are asked per query by the caller's blocker callable.
## Retention is bounded across every lattice together; the whole table is
## dropped rather than evicted one entry at a time, because every entry is
## equally cheap to rebuild.
const MAX_RAY_TEMPLATES := 4096
static var _rayTemplates: Dictionary = {}


## Diagnostics for the cost probe. Not an input to any gameplay decision.
static func rayTemplateStats() -> Dictionary:
	return {"templates": _templateCount(), "capacity": MAX_RAY_TEMPLATES}


static func clearRayTemplates() -> void:
	_rayTemplates.clear()


static func supercoverCells(
		fromPos: Vector2i,
		toPos: Vector2i,
		lattice: GridLattice = null) -> Array[Vector2i]:
	## Every cell whose closed polygon touches the centre-to-centre segment.
	## Source and target are included in this geometry query; visibility checks
	## skip them.
	var result: Array[Vector2i] = []
	for entry: Dictionary in _supercoverEntries(fromPos, toPos, lattice):
		result.append(entry["cell"])
	return result


static func hasLoS(
		fromPos: Vector2i,
		toPos: Vector2i,
		isBlocker: Callable,
		lattice: GridLattice = null) -> bool:
	for entry: Dictionary in _supercoverEntries(fromPos, toPos, lattice):
		var cell: Vector2i = entry["cell"]
		if cell == fromPos or cell == toPos:
			continue
		if bool(isBlocker.call(cell)):
			return false
	return true


static func hasHeightAwareLoS(
		fromPos: Vector2i,
		toPos: Vector2i,
		sourceEyeHeight: float,
		targetEyeHeight: float,
		getBlockerTop: Callable,
		epsilon: float = 0.001,
		lattice: GridLattice = null) -> bool:
	## A touched cell blocks when its top rises above the ray anywhere in the
	## segment interval inside that cell. Interpolation uses actual cell-centre
	## geometry and the clipped entry/exit points, not offset-vector lengths.
	for entry: Dictionary in _supercoverEntries(fromPos, toPos, lattice):
		var cell: Vector2i = entry["cell"]
		if cell == fromPos or cell == toPos:
			continue
		var enterHeight := lerpf(sourceEyeHeight, targetEyeHeight, float(entry["enter_t"]))
		var exitHeight := lerpf(sourceEyeHeight, targetEyeHeight, float(entry["exit_t"]))
		var lowestRayHeight := minf(enterHeight, exitHeight)
		if float(getBlockerTop.call(cell)) > lowestRayHeight + epsilon:
			return false
	return true


static func _supercoverEntries(
		fromPos: Vector2i,
		toPos: Vector2i,
		lattice: GridLattice) -> Array[Dictionary]:
	## Cell centres are an affine image of lattice coordinates, so the touched
	## set, its entry/exit parameters and its order depend only on what the
	## lattice's template key records (for hex: axial displacement and source
	## column parity). Building the answer once per key and translating it also
	## makes the query exactly translation-invariant, which computing centres at
	## absolute coordinates only approximated.
	if fromPos == toPos:
		return [{"cell": fromPos, "enter_t": 0.0, "exit_t": 1.0}]
	var grid := lattice if lattice != null else GridLatticeScript.forKind(GridLatticeScript.KIND_HEX)
	var key := grid.rayTemplateKey(fromPos, toPos)
	var templates: Dictionary = _rayTemplates.get(grid.kind(), {})
	var template: Array = templates.get(key, [])
	if template.is_empty():
		template = _buildRayTemplate(grid, key)
		if _templateCount() >= MAX_RAY_TEMPLATES:
			_rayTemplates.clear()
			templates = {}
		templates[key] = template
		_rayTemplates[grid.kind()] = templates
	var entries: Array[Dictionary] = []
	for entry: Dictionary in template:
		entries.append({
			"cell": fromPos + Vector2i(entry["delta"]),
			"enter_t": entry["enter_t"],
			"exit_t": entry["exit_t"],
		})
	return entries


static func _templateCount() -> int:
	var count := 0
	for templates: Dictionary in _rayTemplates.values():
		count += templates.size()
	return count


static func _buildRayTemplate(grid: GridLattice, key: Vector3i) -> Array:
	var ends := grid.rayTemplateEnds(key)
	var origin := ends[0]
	var target := ends[1]
	var start := grid.cellCenter(origin)
	var finish := grid.cellCenter(target)
	var normals := grid.cellNormals()
	var apothem := grid.cellApothem()
	var entries: Array[Dictionary] = []
	var candidateRadius := grid.distance(origin, target) + 1
	for cell: Vector2i in grid.disc(origin, candidateRadius):
		var interval := _segmentCellInterval(start, finish, grid.cellCenter(cell), normals, apothem)
		if interval.x < 0.0:
			continue
		entries.append({
			"cell": cell,
			"enter_t": interval.x,
			"exit_t": interval.y,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var delta := float(a["enter_t"]) - float(b["enter_t"])
		if absf(delta) > EPSILON:
			return delta < 0.0
		var aCell: Vector2i = a["cell"]
		var bCell: Vector2i = b["cell"]
		return aCell.y < bCell.y or (aCell.y == bCell.y and aCell.x < bCell.x)
	)
	var template: Array = []
	for entry: Dictionary in entries:
		template.append({
			"delta": Vector2i(entry["cell"]) - origin,
			"enter_t": entry["enter_t"],
			"exit_t": entry["exit_t"],
		})
	return template


## The parameter interval of the segment inside the closed convex cell centred
## on `center`, or (-1, -1) when it misses the cell.
static func _segmentCellInterval(
		start: Vector2,
		finish: Vector2,
		center: Vector2,
		normals: Array[Vector2],
		apothem: float) -> Vector2:
	var delta := finish - start
	var relativeStart := start - center
	var enter := 0.0
	var exit := 1.0
	for normal: Vector2 in normals:
		var numerator := apothem + EPSILON - normal.dot(relativeStart)
		var denominator := normal.dot(delta)
		if absf(denominator) <= EPSILON:
			if numerator < 0.0:
				return Vector2(-1.0, -1.0)
			continue
		var boundary := numerator / denominator
		if denominator > 0.0:
			exit = minf(exit, boundary)
		else:
			enter = maxf(enter, boundary)
		if enter > exit + EPSILON:
			return Vector2(-1.0, -1.0)
	if exit < -EPSILON or enter > 1.0 + EPSILON:
		return Vector2(-1.0, -1.0)
	return Vector2(clampf(enter, 0.0, 1.0), clampf(exit, 0.0, 1.0))
