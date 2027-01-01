## The world map screen opens with every path tile and level button of the layout in its place,
## all drawn from the desert sheet.
##
##  1. SCREEN. The scene loads and shows only the map: no panel or other window.
##  2. PATH. One flat tile per PATH entry of the layout file, at its position, just above the
##     ground and lower than the buttons, and textured with its own frame of the sheet.
##  3. BUTTONS. The layout's four, each found by its ID, standing on the ground at its CENTRE. Seen
##     from the tilt the art is painted for, each shows its drawing on the sheet, every painted
##     pixel in its place and nothing else.
##  4. BUILDINGS. One per prop of the layout whose drawing has a FOLD, in its place, none cutting into
##     another. Seen from that tilt a house shows its drawing just like a button. A round tower bends
##     it, so there every painted pixel must show, in its column and in the painted order, and
##     nothing the drawing does not hold. Every drawing with a FOLD is checked, placed or not.
##  5. CARDS. One per plant and mountain of the layout, in its place, at least 5 of them. Turned with
##     the camera it reaches no building. Each is checked against its drawing like a house.
##  6. SHEET. All use the one texture, whose pixels are those of desert.png on disk.
##  8. COAST. The waves lie along every edge between land and sea except the river's, each map pixel
##     once, turned but never mirrored. Their rows of land lie on land and their rows of sea on the
##     sea, corners included, where neighbouring pixels are never more than one row apart. Every
##     frame shows equally long, every column of seafront.png on disk is in one, and in each the
##     foam of the right column starts at most one row from that of the left, on both sides.
##     Beyond the waves, still water covers just the sea that is near enough to land, on the map and past it.
##  9. BATTLES. A click on a button with a PLANE opens a battle on that ground and hides the map, a
##     drag that starts on it does not, and a button without one does nothing. Going back, from the
##     team selection or from a battle that is over, shows the map from where it was left. There is
##     one button per plane of the battle.
## 10. ROUND EARTH. `view.json` fits `WorldMapView`, and the map opens with it. Seen low the ground is
##     bent, a ground point is found again under the place it is drawn at, and above the horizon there is
##     none. Dragging by the sky moves nothing. From above the map is flat again, with the camera where
##     the flat view has always had it, and the same at any tilt when the view is never round.

extends SceneTree

const PlaneScript = preload("res://battle/formation/FormationPlane.gd")
const SheetLayout = preload("res://worldmap/WorldMapSheetLayout.gd")
const Buildings = preload("res://worldmap/WorldMapBuildings.gd")
const SCENE := "res://scenes/WorldMapScreen.tscn"
const ViewScript = preload("res://worldmap/WorldMapView.gd")
const LAYOUT := "res://data/worldmap/maps/world_map.json"
const DESCRIPTOR := "res://data/worldmap/biomes/desert.json"
const SHEET := "res://assets/worldmap/biomes/desert.png"
const PIXEL := 1.0 / 16.0
## The river, whose banks have no waves, in map pixels.
const RIVER := Rect2i(128, 0, 8, 152)
const SEA_COLOUR := "37aeae"
const BARE := "user://world_map_screen_probe.json"
## How tall a wall stands per painted row, in map pixels: tan(60 degrees), the art's own tilt.
const RISE := 1.7320508

var _failures := 0
var _entries := {}
var _sheet: Image


func _initialize() -> void:
	_run()


func _run() -> void:
	for entry in _json(DESCRIPTOR)["ENTRIES"]:
		_entries[entry["ID"]] = entry
	_sheet = SheetLayout.loadSheet(SHEET)
	var screen: Node = load(SCENE).instantiate()
	root.add_child(screen)
	await process_frame
	if _require(screen.pieces != null, "the world map did not load"):
		_require(screen.find_children("*", "CanvasLayer", true, false).is_empty(), "something is drawn over the map")
		var shown := screen.find_children("*", "Control", true, false)
		_require(shown.size() == 1 and shown[0].name == "Display", "the screen holds more than the map: %s" % [shown])
		var layout := _json(LAYOUT)
		_checkPath(screen.pieces, layout["PATH"])
		_checkButtons(screen.pieces, layout["BUTTONS"])
		_checkBuildings(screen.pieces, layout["PROPS"])
		_checkSheet(screen.pieces)
		_checkCoast(screen, layout["COAST"])
		await _checkBattles(screen, layout["BUTTONS"])
		await _checkMouse(screen)
		await _checkRoundEarth(screen)
	print("")
	print("probe_world_map_screen: %s" % ("PASS" if _failures == 0 else "%d FAILURE(S)" % _failures))
	if _failures == 0:
		print("WORLD MAP SCREEN OK")
	quit(1 if _failures > 0 else 0)


## 7. MOUSE. Dragging with the left button keeps the grabbed ground under the pointer, however the
##    camera is turned; the right button turns and tilts, and the cards turn along; the wheel zooms, within its limits.
func _checkMouse(screen: Node) -> void:
	print("-- mouse and clouds --")
	# Headless opens a tiny window, where a short drag would already cross the map.
	root.size = Vector2i(1280, 720)
	await process_frame
	var camera: Camera3D = screen.get_node("World/WorldMap/Camera")
	var from := root.get_visible_rect().size * 0.5
	for turn: float in [0.0, 260.0, 300.0]:
		_drag(from, Vector2(turn, 40.0 if turn > 0.0 else 0.0), MOUSE_BUTTON_RIGHT)
		await process_frame
		var held: Vector2 = screen.groundAt(from)
		var to := from + Vector2(37.0, -21.0)
		_drag(from, to - from, MOUSE_BUTTON_LEFT)
		await process_frame
		_require(held.distance_to(screen.groundAt(to)) < 0.05, "the ground slid %.3f tiles off the pointer" % held.distance_to(screen.groundAt(to)))
	_require(absf(camera.rotation.y) > 0.5, "the right button did not turn the camera")
	for card: MeshInstance3D in screen.pieces.cards():
		_require(is_equal_approx(card.rotation.y, camera.rotation.y), "%s does not face the camera" % card.name)
	_require(is_equal_approx(camera.rotation_degrees.x, -screen.view["lowest_tilt"]), "the right button did not tilt the camera down to its limit")
	for notch: int in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var height := camera.position.y
		_press(from, notch)
		await process_frame
		_require((camera.position.y < height) == (notch == MOUSE_BUTTON_WHEEL_UP), "the wheel zooms the wrong way")
		for again in 40:
			_press(from, notch)
		await process_frame
		_require(camera.position.y > 1.0 and camera.position.y < 80.0, "the zoom has no limit: %s" % camera.position.y)
	_drag(from, Vector2(9000.0, 9000.0), MOUSE_BUTTON_LEFT)
	await process_frame
	var middle: Vector2 = screen.groundAt(from)
	_require(Rect2(-0.1, -0.1, 16.2, 11.2).has_point(middle), "the map can be dragged out of sight: %s" % middle)
	_require(screen.get_node("World/WorldMap/Clouds").visibleCount() > 0, "there are no clouds")


func _checkRoundEarth(screen: Node) -> void:
	print("-- round earth --")
	var camera: Camera3D = screen.get_node("World/WorldMap/Camera")
	var game := ViewScript.game()
	_require(not game.is_empty(), "%s does not fit" % ViewScript.FILE)
	var broken := game.duplicate()
	broken.erase("bend")
	broken.merge({"arc": 2.0, "sky": "none such", "extra": 1}, true)
	_require(ViewScript.problems(broken).size() == 4, "mistakes in a view go unnoticed: %s" % [ViewScript.problems(broken)])
	var opened: Node = load(SCENE).instantiate()
	root.add_child(opened)
	for key: String in opened.cameraSettings():
		_require(absf(opened.cameraSettings()[key] - game[key]) < 0.001, "the map does not open with the view's %s" % key)
	opened.queue_free()

	for changes: Dictionary in [{}, {"lean": -6.0, "turn": 35.0}, {"arc": 0.0}, {"arc": 0.5, "turn": -70.0}, {"bend": 15.0, "tilt": 25.0},
			{"tilt": 40.0}, {"when": ViewScript.WHEN_ALWAYS, "tilt": 70.0}, {"tilt": 60.0}]:
		var view := game.duplicate()
		view.merge(changes, true)
		screen.setView(view)
		await process_frame
		var bend = screen.bend()
		var focus := Vector2(view["focus_x"], view["focus_y"])
		_require(_windowPoint(screen, Vector3(focus.x, 0.0, focus.y)).distance_to(root.get_visible_rect().size * 0.5) < 0.5,
			"%s: the point looked at is not in the middle" % [changes])
		var worst := 0.0
		var compared := 0
		for y in 12:
			for x in 17:
				var ground := Vector2(x, y)
				# What lies over the horizon is hidden by what lies before it.
				if camera.is_position_behind(bend.drawn(ground)) or ground.distance_to(Vector2(bend.eye.x, bend.eye.z)) > bend.edgeDistance() * 0.95:
					continue
				compared += 1
				worst = maxf(worst, ground.distance_to(screen.groundAt(_windowPoint(screen, Vector3(x, 0.0, y)))))
		_require(compared > 40, "%s: only %d points are on this side of the horizon" % [changes, compared])
		_require(worst < 0.01, "%s: a ground point is found %.3f tiles beside where it is drawn" % [changes, worst])
		print("  %s: bend %.5f, horizon %.1f tiles away, %.1f degrees down" % [changes, bend.k, bend.edgeDistance(), rad_to_deg(bend.edgeDip())])

	screen.setView(game)
	var bent = screen.bend()
	var size := root.get_visible_rect().size
	# Straight ahead, the horizon is where the camera sees its dip.
	var level: float = deg_to_rad(float(game["tilt"])) - bent.edgeDip()
	var row := size.y * 0.5 * (1.0 - tan(level) / tan(deg_to_rad(camera.fov) * 0.5))
	_require(row > size.y * 0.1 and row < size.y * 0.35, "the horizon is at row %.0f of %.0f" % [row, size.y])
	_require(not screen.groundAt(Vector2(size.x * 0.5, row - 4.0)).is_finite(), "there is ground over the horizon")
	_require(screen.groundAt(Vector2(size.x * 0.5, row + 4.0)).is_finite(), "there is no ground under the horizon")
	_require(row < size.y * 0.5 * (1.0 - tan(level - 0.02) / tan(deg_to_rad(camera.fov) * 0.5)), "the horizon's row is not measured upwards")
	_require(screen.groundAt(Vector2(8.0, row + 4.0)).is_finite() == false, "the horizon is not an arc")
	var before := camera.global_transform
	_drag(Vector2(size.x * 0.5, 4.0), Vector2(60.0, 8.0), MOUSE_BUTTON_LEFT)
	_require(camera.global_transform.is_equal_approx(before), "dragging the sky moved the map")

	for when: String in [ViewScript.WHEN_TILTED, ViewScript.WHEN_NEVER]:
		for tilt: float in [60.0, 52.0] if when == ViewScript.WHEN_TILTED else [60.0, 30.0]:
			var flat := game.duplicate()
			flat.merge({"when": when, "tilt": tilt, "distance": 30.0}, true)
			screen.setView(flat)
			var at := Vector3(flat["focus_x"], 30.0 * sin(deg_to_rad(tilt)), flat["focus_y"] + 30.0 * cos(deg_to_rad(tilt)))
			_require(screen.bend().k == 0.0 and screen.bend().arc == 0.0, "%s, %s degrees: the ground is bent" % [when, tilt])
			_require(camera.position.distance_to(at) < 0.001 and camera.fov == float(game["flat_lens"]), "%s, %s degrees: the flat view is not as it was" % [when, tilt])
	screen.setView(game)


## Where a point of the map shows in the window, on the ground as it is bent.
func _windowPoint(screen: Node, at: Vector3) -> Vector2:
	var camera: Camera3D = screen.get_node("World/WorldMap/Camera")
	var drawn: Vector3 = screen.bend().drawn(Vector2(at.x, at.z)) + Vector3(0.0, at.y, 0.0)
	return camera.unproject_position(drawn) * (Vector2(root.size) / Vector2(screen.get_node("World").size))


func _checkBattles(screen: Node, buttons: Array) -> void:
	print("-- battles --")
	root.size = Vector2i(1280, 720)
	await process_frame
	var camera: Camera3D = screen.get_node("World/WorldMap/Camera")
	var display: Control = screen.get_node("Display")
	var opened := []
	for entry: Dictionary in buttons:
		var id: String = entry["ID"]
		var at := _windowPoint(screen, screen.pieces.button(id).global_position)
		_drag(at, Vector2(40.0, 0.0), MOUSE_BUTTON_LEFT)
		_drag(at + Vector2(40.0, 0.0), Vector2(-40.0, 0.0), MOUSE_BUTTON_LEFT)
		_require(_battleOn(screen) == null, "%s: dragging the map by it opened a battle" % id)
		var view := camera.global_transform
		at = _windowPoint(screen, screen.pieces.button(id).global_position)
		_click(at)
		await process_frame
		var battle := _battleOn(screen)
		if not entry.has("PLANE"):
			_require(battle == null, "%s opened a battle but has no PLANE" % id)
			continue
		if not _require(battle != null, "a click on %s opened no battle" % id):
			continue
		opened.append(battle._stage.plane)
		_require(battle._stage.plane == entry["PLANE"], "%s opened a battle on '%s'" % [id, battle._stage.plane])
		_require(not display.visible, "%s: the map shows behind the battle" % id)
		if opened.size() == 1:
			# Over: a click goes back, and letting go of the button there must not open the next one.
			battle.start_battle(battle.pool.roster(battle._team) + battle.ENEMIES)
			battle._generation += 1
			battle._phase = battle.PHASE_OVER
			_click(at)
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = true
			root.push_input(key, true)
		await process_frame
		await process_frame
		_require(_battleOn(screen) == null and display.visible, "%s: the player cannot go back to the map" % id)
		_require(camera.global_transform.is_equal_approx(view), "%s: the map moved during the battle" % id)
	var planes := PlaneScript.names()
	planes.sort()
	opened.sort()
	_require(opened == planes, "the buttons open battles on %s, the planes are %s" % [opened, planes])
	print("  opened: %s" % [opened])


func _battleOn(screen: Node) -> Node:
	return screen.get_node_or_null("FormationBattle")


func _click(at: Vector2) -> void:
	_press(at, MOUSE_BUTTON_LEFT)
	_press(at, MOUSE_BUTTON_LEFT, false)


func _press(at: Vector2, button: MouseButton, pressed := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _drag(from: Vector2, by: Vector2, button: MouseButton) -> void:
	_press(from, button)
	var event := InputEventMouseMotion.new()
	event.position = from + by
	event.global_position = from + by
	event.relative = by
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(event, true)
	_press(from + by, button, false)


func _checkPath(pieces: Node3D, expected: Array) -> void:
	var tiles: Array = pieces.pathTiles()
	print("-- %d path tiles --" % tiles.size())
	if not _require(tiles.size() == expected.size() and tiles.size() > 0,
			"%d path tiles, the layout has %d" % [tiles.size(), expected.size()]):
		return
	for index in tiles.size():
		var node: MeshInstance3D = tiles[index]
		var at: Array = expected[index]["AT"]
		var frame := _frame(expected[index]["PIECE"])
		var box := node.global_transform * node.mesh.get_aabb()
		_require(_near(Vector2(box.position.x, box.position.z), Vector2(at[0], at[1]) * PIXEL)
				and _near(Vector2(box.size.x, box.size.z), Vector2(frame.size) * PIXEL),
			"path tile %d covers %s" % [index, box])
		_require(is_zero_approx(box.size.y) and _onGround(box.position.y),
			"path tile %d is not flat just above the ground: %s" % [index, box])
		_require(_uvBox(node, 0, 6).grow(0.05).encloses(Rect2(frame)) and Rect2(frame).encloses(_uvBox(node, 0, 6)),
			"path tile %d shows %s of the sheet, not %s" % [index, _uvBox(node, 0, 6), frame])


func _checkButtons(pieces: Node3D, expected: Array) -> void:
	print("-- %d buttons --" % pieces.buttonIDs().size())
	_require(pieces.buttonIDs().size() == 4 and expected.size() == 4,
		"%d buttons, the layout has %d, the map four" % [pieces.buttonIDs().size(), expected.size()])
	for wanted: Dictionary in expected:
		var id: String = wanted["ID"]
		var node: MeshInstance3D = pieces.button(id)
		if not _require(node != null, "there is no button '%s'" % id):
			continue
		_require(wanted["PIECE"] == "desert.road_stop", "%s is made of %s" % [id, wanted["PIECE"]])
		var centre := Vector2(wanted["CENTRE"][0], wanted["CENTRE"][1]) * PIXEL
		_require(_near(Vector2(node.global_position.x, node.global_position.z), centre)
			and _onGround(node.global_position.y), "%s stands at %s" % [id, node.global_position])
		var box := node.global_transform * node.mesh.get_aabb()
		_require(_onGround(box.position.y) and is_equal_approx(box.size.y, RISE * PIXEL)
				and is_equal_approx(box.size.x, 8.0 * PIXEL), "%s covers %s" % [id, box])
		_checkSolid(id, node.mesh, wanted["PIECE"], Vector2(4.0, 4.0))


func _checkBuildings(pieces: Node3D, props: Array) -> void:
	var raised := props.filter(func(prop): return _entries[prop["PIECE"]].has("FOLD"))
	var standing := raised.filter(func(prop): return not _isCard(prop["PIECE"]))
	var nodes: Array = pieces.buildings()
	print("-- %d buildings --" % nodes.size())
	if not _require(nodes.size() == standing.size() and not nodes.is_empty(),
			"%d buildings, the layout has %d" % [nodes.size(), standing.size()]):
		return
	var footprints: Array[Rect2] = []
	for index in nodes.size():
		var id: String = standing[index]["PIECE"]
		var entry: Dictionary = _entries[id]
		var corner := Vector2(standing[index]["AT"][0] - entry["FOOT"][0], standing[index]["AT"][1] - entry["FOOT"][1])
		var at: Vector3 = nodes[index].global_position
		_require(_near(Vector2(at.x, at.z), corner * PIXEL) and _onGround(at.y), "%s stands at %s" % [id, at])
		for part: Dictionary in entry["FOLD"]:
			var rect := Rect2(part["RECT"][0], part["RECT"][1], part["RECT"][2], part["RECT"][3])
			var deep: float = {"box": part.get("ROOF", 0), "round": rect.size.x, "flat": rect.size.y}[part["SHAPE"]]
			var footprint := Rect2(corner + Vector2(rect.position.x, rect.end.y - deep), Vector2(rect.size.x, deep))
			for other in footprints:
				_require(not footprint.intersects(other), "%s cuts into its neighbour: %s and %s" % [id, footprint, other])
			footprints.append(footprint)
	_checkCards(pieces.cards(), raised.filter(func(prop): return _isCard(prop["PIECE"])), footprints)
	var checked := 0
	for id: String in _entries:
		if _entries[id].has("FOLD"):
			var fold: Array = SheetLayout.foldFor(DESCRIPTOR, id)
			if _require(not fold.is_empty(), "%s cannot be raised" % id):
				_checkSolid(id, Buildings.solid(_sheet, _frame(id), fold), id, Vector2.ZERO)
				checked += 1
	print("  %d drawings raised" % checked)


func _isCard(id: String) -> bool:
	return _entries[id]["FOLD"][0]["SHAPE"] == "card"


func _checkCards(nodes: Array, expected: Array, buildings: Array[Rect2]) -> void:
	print("-- %d cards --" % nodes.size())
	if not _require(nodes.size() == expected.size() and nodes.size() >= 5,
			"%d cards, the layout has %d" % [nodes.size(), expected.size()]):
		return
	for index in nodes.size():
		var id: String = expected[index]["PIECE"]
		var entry: Dictionary = _entries[id]
		var size := Vector2(_frame(id).size)
		var foot := Vector2(expected[index]["AT"][0] - entry["FOOT"][0] + size.x * 0.5,
			expected[index]["AT"][1] - entry["FOOT"][1] + size.y)
		var at: Vector3 = nodes[index].global_position
		_require(_near(Vector2(at.x, at.z), foot * PIXEL) and _onGround(at.y), "%s stands at %s" % [id, at])
		var box: AABB = nodes[index].mesh.get_aabb()
		var lean: float = deg_to_rad(entry["FOLD"][0]["LEAN"])
		var tall := size.y * PIXEL * sin(PI / 3.0) / sin(PI / 3.0 + lean) * sin(lean)
		_require(is_equal_approx(box.size.y, tall), "%s is %.3f tall, not %.3f" % [id, box.size.y, tall])
		# Where its foot can reach as it turns.
		var turning := Rect2(foot, Vector2.ZERO).grow(size.x * 0.5)
		for building in buildings:
			_require(not turning.intersects(building), "%s at %s turns into a building" % [id, foot])


## A solid seen from the art's own tilt must be its drawing. Every face must be one painted pixel of
## the drawing. Lines of sight through the drawing's cells then say which pixel shows where.
func _checkSolid(id: String, mesh: Mesh, piece: String, pivot: Vector2) -> void:
	var frame := _frame(piece)
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var backs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: Array[Dictionary] = []
	for start in range(0, points.size(), 3):
		var pixel := Vector2i((uvs[start] * Vector2(_sheet.get_size())).floor())
		_require(uvs[start] == uvs[start + 1] and uvs[start] == uvs[start + 2]
			and frame.has_point(pixel) and _sheet.get_pixelv(pixel).a == 1.0,
			"%s: a face shows %s of the sheet, not one painted pixel of its drawing" % [id, pixel])
		# A back wall is drawn only from behind.
		if backs[start].x > 0.5:
			continue
		var corners := points.slice(start, start + 3)
		var flat := PackedVector2Array()
		for corner in corners:
			flat.append(Vector2(corner.x, corner.z - corner.y / RISE) / PIXEL + pivot)
		faces.append({"pixel": pixel - frame.position, "corners": corners, "flat": flat})
	if not _entries[piece]["FOLD"].any(func(part): return part["SHAPE"] == "round"):
		for y in frame.size.y:
			for x in frame.size.x:
				# Off the middle, which lies on the edge between a face's two triangles.
				var seen: Variant = _seenAt(Vector2(x + 0.5, y + 0.4), faces)
				var painted := _sheet.get_pixelv(frame.position + Vector2i(x, y)).a > 0.0
				_require(seen == (Vector2i(x, y) if painted else null),
					"%s: pixel %s of the drawing shows %s" % [id, Vector2i(x, y), seen])
		return
	for x in frame.size.x:
		var wanted: Array[Vector2i] = []
		for y in frame.size.y:
			if _sheet.get_pixelv(frame.position + Vector2i(x, y)).a > 0.0:
				wanted.append(Vector2i(x, y))
		for step in range(-20, frame.size.y * 10 + 20):
			if wanted.is_empty():
				break
			if _seenAt(Vector2(x + 0.43, step * 0.1), faces) == wanted[0]:
				wanted.pop_front()
		_require(wanted.is_empty(), "%s: column %d does not show its pixels in order, first missing %s" % [id, x, wanted])


## The drawing's pixel a line of sight meets first, or null when it meets nothing. `at` is where it
## would meet the flat drawing.
func _seenAt(at: Vector2, faces: Array[Dictionary]) -> Variant:
	var nearest := -INF
	var seen: Variant = null
	for face in faces:
		var weights := _weights(at, face["flat"])
		if minf(weights.x, minf(weights.y, weights.z)) < 0.0:
			continue
		var hit: Vector3 = face["corners"][0] * weights.x + face["corners"][1] * weights.y + face["corners"][2] * weights.z
		if hit.y * RISE + hit.z > nearest:
			nearest = hit.y * RISE + hit.z
			seen = face["pixel"]
	return seen


## `at` as a mix of a triangle's corners; one is negative when it lies outside. A triangle seen edge
## on has no inside.
func _weights(at: Vector2, corners: PackedVector2Array) -> Vector3:
	var u := corners[1] - corners[0]
	var v := corners[2] - corners[0]
	var area := u.cross(v)
	if absf(area) < 0.0001:
		return Vector3(-1.0, -1.0, -1.0)
	var b := (at - corners[0]).cross(v) / area
	var c := u.cross(at - corners[0]) / area
	return Vector3(1.0 - b - c, b, c)


func _checkSheet(pieces: Node3D) -> void:
	print("-- the sheet --")
	var textures := {}
	for node: MeshInstance3D in pieces.get_children():
		textures[(node.material_override as ShaderMaterial).get_shader_parameter("sheet")] = true
	if not _require(textures.size() == 1, "the pieces use %d textures" % textures.size()):
		return
	var texture := textures.keys()[0] as Texture2D
	if _require(texture != null, "the pieces have no texture"):
		_require(texture.get_image().get_data() == _sheet.get_data(), "the pieces' texture is not desert.png as saved")


func _checkCoast(screen: Node, expected: Dictionary) -> void:
	var coast: MeshInstance3D = screen.coast
	var waves := _json(expected["WAVES"])
	# The ground alone tells land from sea: a ripple or the lock on the river shares its colours with both.
	var bareLayout := _json(LAYOUT)
	bareLayout["DECALS"] = []
	bareLayout["PROPS"] = []
	var shallowGround := _readGround(bareLayout)
	bareLayout["COAST"]["SHALLOW_PX"] = 0
	var ground := _readGround(bareLayout)
	var box := coast.global_transform * coast.mesh.get_aabb()
	_require(is_zero_approx(box.size.y) and _onGround(box.position.y), "the coast is not flat just above the ground: %s" % box)

	# Which row of the tile every map pixel shows, read back from the mesh.
	var arrays := coast.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var late: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var behind := {}
	var still := {}
	var stillTile := Rect2(Vector2(waves["SHALLOW"][0], waves["SHALLOW"][1]) * 8.0, Vector2(8, 8))
	var rows := {}
	for start in range(0, points.size(), 6):
		var from := Vector2(points[start].x, points[start].z) / PIXEL
		var size := Vector2(points[start + 2].x, points[start + 2].z) / PIXEL - from
		var right := (uvs[start + 1] - uvs[start]) / size.x
		var down := (uvs[start + 5] - uvs[start]) / size.y
		_require(right.cross(down) > 0.0, "the tile at %s is mirrored" % from)
		for y in roundi(size.y):
			for x in roundi(size.x):
				var pixel := Vector2i(from.round()) + Vector2i(x, y)
				if late[start].y > 0.5:
					_require(not still.has(pixel) and stillTile.has_point(uvs[start]) and stillTile.has_point(uvs[start + 2]), "the still water at %s is laid twice or shows another tile" % pixel)
					still[pixel] = true
					continue
				var shown := Vector2i((uvs[start] + right * (x + 0.5) + down * (y + 0.5)).floor())
				_require(Rect2i(0, 0, 16, 16).has_point(shown), "%s shows %s, off the tile" % [pixel, shown])
				_require(not rows.has(pixel), "%s is laid twice" % pixel)
				rows[pixel] = shown.y
				behind[pixel] = late[start].x
	print("-- a coast of %d px --" % rows.size())
	for pixel: Vector2i in rows:
		_require((rows[pixel] < 8) == _isLand(ground, pixel), "%s shows row %d of the tile on the wrong side of the shore" % [pixel, rows[pixel]])
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			_require(absi(rows[pixel] - rows.get(pixel + step, rows[pixel])) <= 1, "the waves break between %s and %s" % [pixel, pixel + step])
			_require(absf(behind[pixel] - behind.get(pixel + step, behind[pixel])) <= 1.0, "%s and %s are frames apart" % [pixel, pixel + step])
	for y in ground.get_height():
		for x in ground.get_width():
			var pixel := Vector2i(x, y)
			var changed := shallowGround.get_pixel(x, y) != ground.get_pixel(x, y)
			if rows.has(pixel):
				_require(changed == (rows[pixel] >= 8), "under the waves at %s the ground is not shallow just where the sea is" % pixel)
			elif changed:
				still[pixel] = true
	var reach: int = 8 + int(expected["SHALLOW_PX"])
	var wrong := 0
	for y in range(-reach - 4, ground.get_height() + reach + 4):
		for x in range(-reach - 4, ground.get_width() + reach + 4):
			var pixel := Vector2i(x, y)
			var mouth := x >= RIVER.position.x and x < RIVER.end.x
			var near := false
			for step: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				near = near or _isLand(ground, pixel + step * reach)
			if (near and not mouth and not rows.has(pixel) and not _isLand(ground, pixel)) != still.has(pixel):
				wrong += 1
	_require(wrong == 0 and not still.is_empty(), "%d pixels of still water are missing or out of place" % wrong)
	print("-- %d px of still water --" % still.size())
	var bare := 0
	for y in ground.get_height():
		for x in ground.get_width():
			var pixel := Vector2i(x, y)
			if not _isLand(ground, pixel) or rows.has(pixel):
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not _isLand(ground, pixel + step) and not RIVER.has_point(pixel + step):
					bare += 1
	_require(bare == 0, "%d pixels of the shore have no waves" % bare)

	var sheet := SheetLayout.loadSheet(waves["SHEET"])
	var used := {}
	var lasts: float = waves["FRAME_MS"] / 1000.0
	var loop: float = lasts * waves["FRAMES"].size()
	var at := 0.0
	for index in (waves["FRAMES"] as Array).size():
		var columns := Vector2i(waves["FRAMES"][index][0], waves["FRAMES"][index][1])
		_require(Vector2i(coast.material_override.get_shader_parameter("frames")[index]) == columns, "frame %d shows other columns" % index)
		used[columns.x] = true
		used[columns.y] = true
		_require(absi(_foamTop(sheet, columns.x) - _foamTop(sheet, columns.y)) <= 1, "the foam breaks within frame %d" % index)
		for moment: float in [at + 0.001, at + lasts - 0.001, at + lasts - 0.001 + loop]:
			coast.showAt(moment)
			_require(coast.material_override.get_shader_parameter("frame") == index, "after %.3f s frame %s shows, not %d" % [
				moment, coast.material_override.get_shader_parameter("frame"), index])
		at += lasts
	_require(used.size() == sheet.get_width() / 8, "%d of the sheet's %d columns are never shown" % [
		sheet.get_width() / 8 - used.size(), sheet.get_width() / 8])
	var texture := coast.material_override.get_shader_parameter("sheet") as Texture2D
	_require(texture.get_image().get_data() == sheet.get_data(), "the waves are not the sheet as saved")


func _readGround(layout: Dictionary) -> Image:
	var file := FileAccess.open(BARE, FileAccess.WRITE)
	file.store_string(JSON.stringify(layout))
	file.close()
	var ground: Image = SheetLayout.read(BARE)["image"]
	DirAccess.remove_absolute(BARE)
	return ground


## The first row with foam in a column of the waves' sheet.
func _foamTop(sheet: Image, column: int) -> int:
	for y in 16:
		for x in 8:
			if sheet.get_pixel(column * 8 + x, y).to_html(false) == "f6fff6":
				return y
	return -99


## Told by the ground's own colour. Past the map there is only sea.
func _isLand(ground: Image, pixel: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, ground.get_size()).has_point(pixel) and not RIVER.has_point(pixel) \
		and ground.get_pixelv(pixel).to_html(false) != SEA_COLOUR


func _frame(id: String) -> Rect2i:
	var entry: Dictionary = _entries[id]
	if entry.has("FRAME"):
		var box: Array = entry["FRAME"]
		return Rect2i(box[0], box[1], box[2], box[3])
	return Rect2i(entry["CELL"][0] * 16, entry["CELL"][1] * 16, entry["SPAN"][0] * 16, entry["SPAN"][1] * 16)


## A mesh's UVs in sheet pixels.
func _uvs(node: MeshInstance3D, from: int, count: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for uv in (node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array).slice(from, from + count):
		result.append(uv * Vector2(_sheet.get_size()))
	return result


func _uvBox(node: MeshInstance3D, from: int, count: int) -> Rect2:
	var uvs := _uvs(node, from, count)
	var box := Rect2(uvs[0], Vector2.ZERO)
	for uv in uvs:
		box = box.expand(uv)
	return box


## Lifted off the ground just enough to be drawn over it, far less than half a map pixel.
func _onGround(height: float) -> bool:
	return height > 0.0 and height < PIXEL * 0.25


func _near(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) < 0.001


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		print("  FAIL  %s" % message)
	return condition
