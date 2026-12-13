## The square board, end to end through the real controller, and the hex board beside it.
##
## Starts `hexmap_player_cpu` with `startBattle(scenario, seed, "square")` and checks that the board
## is drawn, picked and walked on square cells: every valid cell's centre and four corners, one pick
## surface per cell with its own coordinate, the map's hex scenery left out, units, cursor, hover,
## selection, reach and preview markers on square cells, a screen-pick and a physics-pick round trip
## for every valid cell at the native look and the harshest retro preset, four distinct cursor
## steps from the arrow keys (also after a quarter-turn orbit), the ground trail's orthogonal walk,
## the camera's framing and detent, and that a restart keeps the grid.
##
## Then starts the same scenario with two arguments and checks the hex board is what it was: the
## hex layout's own centres and six corners (the X/Z `probe_board_view` ties to the editor), the
## exported terrain loaded, no square skin, six cursor neighbours, the sixty-degree detent, the hex
## marker, and the hex ground trail walk equal to the original cube-rounding walk.
##
## Prints SQUARE_BOARD_OK on success.

extends SceneTree

const HexBattleControllerScript = preload("res://battle/HexBattleController.gd")
const BoardViewScript = preload("res://battle/HexBattleBoardView.gd")
const StageScript = preload("res://battle/HexBattleStage.gd")
const HexLayoutScript = preload("res://battle/HexBattleLayout.gd")
const SquareLayoutScript = preload("res://battle/SquareBattleLayout.gd")
const SquareSkinScript = preload("res://battle/SquareBattleBoardSkin.gd")
const WorldMapHexGridScript = preload("res://map_editor/WorldMapHexGrid.gd")
const HexGridScript = preload("res://simulation/HexGrid.gd")

const SCENARIO := "res://data/scenarios/hexmap_player_cpu.json"
const SEED := 42
const EPSILON := 0.0001
const SCREEN := Vector2i(1280, 720)
## Screen-space input vectors, as `HexBattleController._directionFor` produces them.
const ARROWS: Array[Vector2] = [
	Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(1.0, 0.0),
]
## Pairs for the ground-trail walk: straight, diagonal, steep and shallow.
const TRAIL_PAIRS: Array = [
	[Vector2i(2, 3), Vector2i(9, 3)], [Vector2i(3, 2), Vector2i(3, 8)],
	[Vector2i(2, 2), Vector2i(7, 7)], [Vector2i(4, 1), Vector2i(6, 9)],
	[Vector2i(1, 4), Vector2i(12, 6)], [Vector2i(10, 8), Vector2i(3, 5)],
]

var failures: Array[String] = []
var _controller: HexBattleController
var _evidence: Dictionary = {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = SCREEN
	_controller = HexBattleControllerScript.new()
	root.add_child(_controller)
	await _frames(1)

	await _checkSquareBoard()
	await _checkRestartKeepsSquare()
	_checkUnknownGridRefused()
	await _checkHexBoardUnchanged()
	_report()


func _report() -> void:
	print("SQUARE_BOARD_EVIDENCE %s" % JSON.stringify(_evidence))
	if _controller != null:
		_controller.teardownBattle()
	if not failures.is_empty():
		for failure: String in failures:
			printerr("SQUARE_BOARD_FAILURE: %s" % failure)
		quit(1)
		return
	print("SQUARE_BOARD_OK")
	quit(0)


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _physicsFrames(count: int) -> void:
	for _i in range(count):
		await physics_frame


# --- square -------------------------------------------------------------------

func _checkSquareBoard() -> void:
	var started := _controller.startBattle(SCENARIO, SEED, "square")
	_require(bool(started.get("ok", false)), "the square battle did not start: %s" % str(started))
	if not bool(started.get("ok", false)):
		return
	_controller.togglePause()
	await _frames(2)
	await _physicsFrames(2)

	var state := _controller.sim.state
	var adapter := _controller.adapter
	var map := _controller.map
	_require(state.gridKind == "square", "the state plays on %s, not square" % state.gridKind)
	_require(state.lattice().kind() == "square", "the state's lattice is not square")
	_require(adapter.isSquare(), "the adapter did not choose the square layout")
	_require(adapter.layout.get_script() == SquareLayoutScript,
		"the adapter's layout is not SquareBattleLayout")
	_require(adapter.boardView.isSquare(), "the board view was not built on the square layout")

	_checkSquareTerrainHidden(started)
	_checkSquarePlacement(map, adapter.layout)
	_checkSquareBoardView(map, adapter)
	_checkSquareUnits(adapter)
	_checkSquareOverlays(map, adapter)
	_checkSquareTrail(map, adapter, state)
	_checkSquareCamera(map, adapter)
	await _checkSquarePicking(map, adapter)
	await _checkSquareCursor(map, state)


func _checkSquareTerrainHidden(started: Dictionary) -> void:
	var stage: HexBattleStage = _controller.stage
	var report: Dictionary = started.get("terrain", {})
	_evidence["square_terrain"] = report
	_require(str(report.get("status", "")) == StageScript.TERRAIN_HIDDEN_FOR_GRID,
		"the square battle reported terrain %s, not hidden_for_grid" % str(report))
	_require(not stage.hasTerrain(), "the square battle loaded the map's hex scenery")
	_require(stage.worldRoot().find_child(StageScript.TERRAIN_NODE_NAME, true, false) == null,
		"a BattleTerrain node is in the square battle's world")
	_require(_controller.terrainNotice().is_empty(),
		"the square battle shows a terrain notice: %s" % _controller.terrainNotice())


## Every valid cell: centre on the square lattice at its own height, four corners half a side away,
## orthogonal neighbours sharing exactly an edge, diagonal ones exactly a corner.
func _checkSquarePlacement(map: BattleMapDefinition, layout: HexBattleLayout) -> void:
	var side := map.cellHeight
	var half := side * 0.5
	var seen: Dictionary = {}
	for cell: Vector2i in map.validCells():
		var expected := Vector3(side * (cell.x + 0.5), map.heightAt(cell) * map.heightStep,
			side * (cell.y + 0.5))
		var centre: Vector3 = layout.cellCenter(cell)
		_require(centre.is_equal_approx(expected),
			"square cell %s sits at %s, expected %s" % [cell, centre, expected])
		var key := Vector2(snappedf(centre.x, 0.001), snappedf(centre.z, 0.001))
		_require(not seen.has(key), "square cells %s and %s share a centre" % [seen.get(key), cell])
		seen[key] = cell
		var polygon: PackedVector3Array = layout.cellPolygon(cell)
		_require(polygon.size() == 4, "square cell %s has %d corners" % [cell, polygon.size()])
		for corner: Vector3 in polygon:
			_require(is_equal_approx(absf(corner.x - centre.x), half)
				and is_equal_approx(absf(corner.z - centre.z), half)
				and is_equal_approx(corner.y, centre.y),
				"square cell %s has a corner off its square: %s" % [cell, corner])
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			_require(_sharedCorners(layout, cell, cell + step) == 2,
				"square cells %s and %s do not share an edge" % [cell, cell + step])
		_require(_sharedCorners(layout, cell, cell + Vector2i(1, 1)) == 1,
			"diagonal square cells %s and %s do not share exactly a corner" % [cell, cell + Vector2i(1, 1)])
	_evidence["square_cells"] = map.validCells().size()


func _sharedCorners(layout: HexBattleLayout, a: Vector2i, b: Vector2i) -> int:
	var count := 0
	for p: Vector3 in layout.cellPolygon(a):
		for q: Vector3 in layout.cellPolygon(b):
			if absf(p.x - q.x) < EPSILON and absf(p.z - q.z) < EPSILON:
				count += 1
	return count


## One hidden pick surface per valid cell carrying its own coordinate, a skin that counts every
## cell, a raised board around all of them, and distinct tones for blocked and raised ground.
func _checkSquareBoardView(map: BattleMapDefinition, adapter: HexBattleVisualAdapter) -> void:
	var boardView: HexBattleBoardView = adapter.boardView
	var surfaces := 0
	for cell: Vector2i in map.validCells():
		var surface := boardView.getSurface(cell)
		_require(surface != null, "square cell %s has no pick surface" % cell)
		if surface == null:
			continue
		surfaces += 1
		_require(not surface.visible, "square cell %s shows the grey fill over the skin" % cell)
		var body := surface.get_node_or_null(BoardViewScript.PICK_BODY_NAME) as StaticBody3D
		_require(body != null and body.get_meta(BoardViewScript.BATTLE_COORD_META) == cell,
			"square cell %s's pick body names another cell" % cell)
		var mesh := surface.mesh as ArrayMesh
		_require(mesh != null and mesh.surface_get_array_len(0) == 12,
			"square cell %s's surface is not a four-triangle square fan" % cell)
	_require(surfaces == map.validCells().size(), "the square board has %d surfaces for %d cells" % [
		surfaces, map.validCells().size()])
	var skin := boardView.squareSkin()
	_require(skin != null and skin.visible and skin.is_inside_tree(), "the square board has no visible skin")
	if skin != null:
		_require(int(skin.get_meta("cell_count", 0)) == map.validCells().size(),
			"the square skin covers %d cells" % int(skin.get_meta("cell_count", 0)))
	var slab := boardView.boardSlab()
	_require(slab != null, "the square board has no raised board")
	if slab != null:
		var slabBounds := slab.get_aabb()
		for cell: Vector2i in map.validCells():
			for corner: Vector3 in adapter.layout.cellPolygon(cell):
				_require(corner.x > slabBounds.position.x and corner.x < slabBounds.end.x
					and corner.z > slabBounds.position.z and corner.z < slabBounds.end.z,
					"square cell %s overhangs the raised board" % cell)
	var lowest := 99
	var highest := -1
	var blocked := 0
	for cell: Vector2i in map.validCells():
		lowest = mini(lowest, map.heightAt(cell))
		highest = maxi(highest, map.heightAt(cell))
	for cell: Vector2i in map.validCells():
		var tone := SquareSkinScript.topColor(map, cell, lowest, highest)
		if not map.isTraversable(cell):
			blocked += 1
			_require(tone == SquareSkinScript.BLOCKED_COLOR, "blocked cell %s is not drawn blocked" % cell)
		else:
			_require(tone != SquareSkinScript.BLOCKED_COLOR, "open cell %s is drawn blocked" % cell)
	_evidence["square_heights"] = [lowest, highest]
	_evidence["square_blocked_cells"] = blocked


func _checkSquareUnits(adapter: HexBattleVisualAdapter) -> void:
	var units := 0
	for value in adapter.shownModelIDs():
		var monsterID := int(value)
		var model := adapter.modelFor(monsterID)
		if model == null:
			continue
		units += 1
		var expected := adapter.worldPositionOf(adapter.displayedPosition(monsterID))
		var drawn := model.global_position
		_require(absf(drawn.x - expected.x) < EPSILON and absf(drawn.z - expected.z) < EPSILON,
			"unit %d stands at %s, not on its square cell %s" % [monsterID, drawn, expected])
	_require(units > 0, "no unit is drawn on the square board")
	_evidence["square_units"] = units


## Cursor, hover, selection, reach and preview all sit on square cells with square shapes.
func _checkSquareOverlays(map: BattleMapDefinition, adapter: HexBattleVisualAdapter) -> void:
	var cell := Vector2i(5, 5)
	var side := map.cellHeight
	adapter.show_player_cursor(cell)
	var cursorMarker := _cursorMarker(adapter)
	_require(cursorMarker != null, "the square cursor marker was not built")
	if cursorMarker != null:
		_require(cursorMarker.position.is_equal_approx(adapter.worldPositionOf(cell) + Vector3(0.0, 0.02, 0.0)),
			"the square cursor marker is not on %s" % cell)
		var box := cursorMarker.mesh as BoxMesh
		_require(box != null and is_equal_approx(box.size.x, side) and is_equal_approx(box.size.z, side),
			"the square cursor marker is not one square cell across")
		_require(cursorMarker.rotation_degrees.is_zero_approx(), "the square cursor marker is turned")
		var rim := cursorMarker.get_node_or_null("Rim") as MeshInstance3D
		_require(rim != null and rim.rotation_degrees.is_zero_approx(),
			"the square cursor rim is turned off the board's axes")
		if rim != null:
			_require(_meshXZExtent(rim.mesh).is_equal_approx(Vector2(side, side)),
				"the square cursor rim spans %s" % _meshXZExtent(rim.mesh))
	adapter.release_player_cursor()

	var boardView := adapter.boardView
	boardView.showHover(cell)
	var hover := boardView.find_child(BoardViewScript.HOVER_NODE_NAME, false, false) as MeshInstance3D
	_require(hover != null and hover.visible, "the square hover marker is not shown")
	if hover != null:
		_require(hover.position.is_equal_approx(adapter.worldPositionOf(cell) + Vector3.UP * BoardViewScript.HOVER_LIFT),
			"the square hover marker is not on %s" % cell)
		_require(_meshXZExtent(hover.mesh).is_equal_approx(Vector2(side, side)),
			"the square hover spans %s" % _meshXZExtent(hover.mesh))
	boardView.clearHover()

	var reach: Array = []
	for candidate: Vector2i in _controller.sim.state.lattice().disc(cell, 2):
		if map.containsCell(candidate):
			reach.append(candidate)
	adapter.show_movement_options(reach)
	_require(adapter.layerCellCount("reach") == reach.size(),
		"the square reach region counts %d of %d cells" % [adapter.layerCellCount("reach"), reach.size()])
	adapter.showCommandPreview(reach, [cell])
	_require(adapter.previewCellCount() == reach.size() + 1,
		"the square preview counts %d cells" % adapter.previewCellCount())
	adapter.clear_tactical_overlays()

	var unitID := -1
	for value in adapter.shownModelIDs():
		unitID = int(value)
		break
	if unitID != -1:
		adapter.setSelectedUnit(unitID)
		var ring := adapter.modelFor(unitID).find_child("SelectionRing", true, false) as MeshInstance3D
		_require(ring != null, "the square selection ring was not built")
		if ring != null:
			_require(_meshXZExtent(ring.mesh).is_equal_approx(Vector2(side, side)),
				"the square selection ring spans %s" % _meshXZExtent(ring.mesh))
		adapter.setSelectedUnit(-1)


func _cursorMarker(adapter: HexBattleVisualAdapter) -> MeshInstance3D:
	return adapter.get("_cursorMarker") as MeshInstance3D


func _meshXZExtent(mesh: Mesh) -> Vector2:
	if mesh == null:
		return Vector2.ZERO
	var box := mesh.get_aabb()
	return Vector2(snappedf(box.size.x, 0.0001), snappedf(box.size.z, 0.0001))


## The ground trail walks orthogonal steps on square, one square side each, endpoints included.
func _checkSquareTrail(map: BattleMapDefinition, adapter: HexBattleVisualAdapter, state: BattleState) -> void:
	for pair in TRAIL_PAIRS:
		var from: Vector2i = pair[0]
		var to: Vector2i = pair[1]
		if not map.containsCell(from) or not map.containsCell(to):
			continue
		var path: Array[Vector3] = adapter._surfacePath(from, to)
		var expected: Array[Vector3] = []
		for cell: Vector2i in state.lattice().lineCells(from, to):
			if map.containsCell(cell):
				expected.append(adapter.worldPositionOf(cell))
		_require(path == expected, "the square trail %s -> %s left the lattice walk" % [from, to])
		_require(not path.is_empty() and path.front().is_equal_approx(adapter.worldPositionOf(from))
			and path.back().is_equal_approx(adapter.worldPositionOf(to)),
			"the square trail %s -> %s does not run caster to impact" % [from, to])
		for index in range(1, path.size()):
			var step := Vector2(path[index].x - path[index - 1].x, path[index].z - path[index - 1].z)
			_require(is_equal_approx(step.length(), map.cellHeight),
				"the square trail %s -> %s takes a non-orthogonal step" % [from, to])


func _checkSquareCamera(map: BattleMapDefinition, adapter: HexBattleVisualAdapter) -> void:
	var battleCamera: HexBattleCamera = _controller.battleCamera
	var cells := map.validCells()
	var bounds := AABB(adapter.worldPositionOf(cells[0]), Vector3.ZERO)
	for cell: Vector2i in cells:
		bounds = bounds.expand(adapter.worldPositionOf(cell))
	var centre := bounds.position + bounds.size * 0.5
	_require(battleCamera.focus().is_equal_approx(centre),
		"the square camera frames %s, not the square board's centre %s" % [battleCamera.focus(), centre])
	_require(is_equal_approx(battleCamera.yawDetentDegrees(), 90.0),
		"the square camera's orbit detent is %f, not a quarter turn" % battleCamera.yawDetentDegrees())
	_evidence["square_camera"] = {"focus": str(battleCamera.focus()), "size": battleCamera.orthographicSize()}


## Every valid cell, at the native look and the harshest preset: the controller's own screen pick
## and a physics ray from the stage's picking ray land on that cell.
func _checkSquarePicking(map: BattleMapDefinition, adapter: HexBattleVisualAdapter) -> void:
	var stage: HexBattleStage = _controller.stage
	var battleCamera: HexBattleCamera = _controller.battleCamera
	# The default framing lets the nearest rows pass under the HUD; zoomed out, every cell is on the
	# display, which is what a round trip over every cell needs.
	battleCamera.zoom(6.0)
	var looks := [stage.renderer.PRESET_NONE, "harsh"]
	var rounds: Array = []
	for look in looks:
		_applyLook(stage.renderer, look)
		await _frames(2)
		await _physicsFrames(2)
		var screenMisses := 0
		var rayMisses := 0
		for cell: Vector2i in map.validCells():
			var point := stage.projectWorldToScreen(adapter.worldPositionOf(cell))
			if _controller._cellAtPoint(point) != cell:
				screenMisses += 1
				if screenMisses <= 3:
					failures.append("square screen pick of %s at %s picked %s" % [
						cell, look, _controller._cellAtPoint(point)])
			var ray := stage.pickingRay(point)
			var hit := Vector2i(-1, -1)
			if not ray.is_empty():
				var query := PhysicsRayQueryParameters3D.create(
					ray["origin"], ray["end"], BoardViewScript.PICK_COLLISION_LAYER)
				hit = _coordOf((ray["space"] as PhysicsDirectSpaceState3D).intersect_ray(query))
			if hit != cell:
				rayMisses += 1
				if rayMisses <= 3:
					failures.append("square physics pick of %s at %s hit %s" % [cell, look, hit])
		_require(screenMisses == 0, "%d square cells failed the screen pick at %s" % [screenMisses, look])
		_require(rayMisses == 0, "%d square cells failed the physics pick at %s" % [rayMisses, look])
		rounds.append("%s:%d" % [look, map.validCells().size()])
	_applyLook(stage.renderer, stage.renderer.PRESET_NONE)
	battleCamera.resetView()
	await _frames(20)
	_evidence["square_picks"] = rounds


## The four arrows reach four distinct orthogonal neighbours, before and after a quarter-turn orbit.
func _checkSquareCursor(map: BattleMapDefinition, state: BattleState) -> void:
	var cursor: HexBattleCursor = _controller.cursor
	var cell := Vector2i(6, 5)
	cursor.moveTo(cell, map)
	var lattice := state.lattice()
	var expected: Array = []
	for neighbour: Vector2i in lattice.neighbours(cell):
		if map.containsCell(neighbour):
			expected.append(neighbour)
	_require(expected.size() == 4, "probe cell %s does not have four valid neighbours" % cell)
	_require(cursor.reachableNeighbours(map).size() == expected.size(),
		"the square cursor offers %d neighbours, not %d" % [cursor.reachableNeighbours(map).size(), expected.size()])
	for neighbour: Vector2i in cursor.reachableNeighbours(map):
		_require(lattice.isAdjacent(cell, neighbour), "the square cursor offers non-orthogonal %s" % neighbour)
	var battleCamera: HexBattleCamera = _controller.battleCamera
	var orientations: Array = []
	for turn in range(2):
		var reached: Array = []
		for arrow: Vector2 in ARROWS:
			var target := cursor.neighbourFor(arrow, _controller._projectCell, map)
			_require(lattice.isAdjacent(cell, target),
				"arrow %s from %s went to %s, not an orthogonal neighbour" % [arrow, cell, target])
			if not reached.has(target):
				reached.append(target)
		_require(reached.size() == 4,
			"the four arrows reach %d distinct square neighbours (turn %d): %s" % [reached.size(), turn, reached])
		orientations.append(battleCamera.yaw())
		battleCamera.orbitDetent(1)
		await _frames(30)
	_evidence["square_cursor_yaws"] = orientations


func _checkRestartKeepsSquare() -> void:
	if _controller.sim == null:
		return
	var restarted := _controller.restartBattle()
	_require(bool(restarted.get("ok", false)), "the square battle did not restart: %s" % str(restarted))
	await _frames(2)
	if _controller.sim == null:
		return
	_require(_controller.sim.state.gridKind == "square",
		"a restarted square battle plays on %s" % _controller.sim.state.gridKind)
	_require(_controller.adapter.isSquare(), "a restarted square battle is drawn on hex")


func _checkUnknownGridRefused() -> void:
	var started := _controller.startBattle(SCENARIO, SEED, "octagon")
	_require(not bool(started.get("ok", true)) and str(started.get("step", "")) == "validation",
		"an unknown grid was not refused at validation: %s" % str(started))


# --- hex ---------------------------------------------------------------------------

func _checkHexBoardUnchanged() -> void:
	var started := _controller.startBattle(SCENARIO, SEED)
	_require(bool(started.get("ok", false)), "the hex battle did not start: %s" % str(started))
	if not bool(started.get("ok", false)):
		return
	_controller.togglePause()
	await _frames(2)
	await _physicsFrames(2)
	var adapter := _controller.adapter
	var map := _controller.map
	var state := _controller.sim.state
	_require(state.gridKind == "hex_flat", "a two-argument start plays on %s" % state.gridKind)
	_require(adapter.layout.get_script() == HexLayoutScript and not adapter.isSquare(),
		"a hex battle did not get the plain hex layout")
	var reference: HexBattleLayout = HexLayoutScript.new(map)
	var mismatched := 0
	for cell: Vector2i in map.validCells():
		if adapter.worldPositionOf(cell) != reference.cellCenter(cell) \
				or adapter.layout.cellPolygon(cell) != reference.cellPolygon(cell) \
				or adapter.layout.cellPolygon(cell).size() != 6:
			mismatched += 1
	_require(mismatched == 0, "%d hex cells moved off the hex layout" % mismatched)
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var editorCentre: Vector2 = WorldMapHexGridScript.cellCentre(cell)
		var battleCentre := adapter.worldPositionOf(cell)
		_require(is_equal_approx(battleCentre.x, editorCentre.x) and is_equal_approx(battleCentre.z, editorCentre.y),
			"hex cell %s diverged from the editor's centre" % cell)
	_require(str((started.get("terrain", {}) as Dictionary).get("status", "")) == StageScript.TERRAIN_LOADED,
		"the hex battle did not load its exported terrain: %s" % str(started.get("terrain", {})))
	var boardView := adapter.boardView
	_require(not boardView.isSquare() and boardView.squareSkin() == null, "the hex board built a square skin")
	var surface := boardView.getSurface(map.validCells()[0])
	_require(surface != null and surface.visible == not _controller.stage.hasTerrain(),
		"the hex fill visibility changed")
	if surface != null:
		_require((surface.mesh as ArrayMesh).surface_get_array_len(0) == 18,
			"the hex surface is not a six-triangle fan")
	_require(is_equal_approx(_controller.battleCamera.yawDetentDegrees(), 60.0),
		"the hex camera detent is %f" % _controller.battleCamera.yawDetentDegrees())

	var cursor: HexBattleCursor = _controller.cursor
	cursor.moveTo(Vector2i(6, 5), map)
	_require(cursor.reachableNeighbours(map) == HexGridScript.neighbours(Vector2i(6, 5)),
		"the hex cursor's neighbours are not HexGrid's six")

	adapter.show_player_cursor(Vector2i(5, 5))
	var marker := _cursorMarker(adapter)
	var cylinder := marker.mesh as CylinderMesh if marker != null else null
	_require(cylinder != null and cylinder.radial_segments == 6
		and is_equal_approx(marker.rotation_degrees.y, 30.0),
		"the hex cursor marker is not the six-sided fill")
	adapter.release_player_cursor()

	var trails := 0
	for pair in TRAIL_PAIRS:
		var from: Vector2i = pair[0]
		var to: Vector2i = pair[1]
		if not map.containsCell(from) or not map.containsCell(to):
			continue
		trails += 1
		_require(adapter._surfacePath(from, to) == _hexWalk(map, reference, from, to),
			"the hex trail %s -> %s changed" % [from, to])
	_evidence["hex_trails"] = trails
	_evidence["hex_cells"] = map.validCells().size()


## The hex ground-trail walk exactly as it was before the square board, kept here as the reference.
func _hexWalk(map: BattleMapDefinition, layout: HexBattleLayout, fromCell: Vector2i, toCell: Vector2i) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var steps := HexGridScript.distance(fromCell, toCell)
	var fromAxial := HexGridScript.offsetToAxial(fromCell)
	var toAxial := HexGridScript.offsetToAxial(toCell)
	for step in range(steps + 1):
		var t := float(step) / float(maxi(steps, 1))
		var q := lerpf(float(fromAxial.x) + 1e-6, float(toAxial.x) + 1e-6, t)
		var r := lerpf(float(fromAxial.y) + 2e-6, float(toAxial.y) + 2e-6, t)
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
		var cell := HexGridScript.axialToOffset(Vector2i(int(rq), int(rr)))
		if not map.containsCell(cell):
			continue
		var world := layout.cellCenter(cell)
		if result.is_empty() or not result.back().is_equal_approx(world):
			result.append(world)
	return result


# --- helpers ---------------------------------------------------------------------

func _applyLook(renderer, look: String) -> void:
	if look == "harsh":
		renderer.set_preset(renderer.PRESET_SATURATED_CRT, false)
		renderer.set_low_res(true, Vector2i(320, 240), false)
		renderer.set_features(true, true, false)
	else:
		renderer.set_preset(look, false)
		renderer.set_low_res(false, Vector2i(640, 480), false)
		renderer.set_features(false, false, false)


func _coordOf(hit: Dictionary) -> Vector2i:
	var collider = hit.get("collider")
	if collider is Node and (collider as Node).has_meta(BoardViewScript.BATTLE_COORD_META):
		return (collider as Node).get_meta(BoardViewScript.BATTLE_COORD_META)
	return Vector2i(-1, -1)
