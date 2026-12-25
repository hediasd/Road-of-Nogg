## The world map screen opens with every path tile and level button of the layout in its place,
## all drawn from the desert sheet.
##
##  1. SCREEN. The scene loads and shows only the map: no panel or other window.
##  2. PATH. One flat tile per PATH entry of the layout file, at its position, just above the
##     ground and lower than the buttons, and textured with its own frame of the sheet.
##  3. BUTTONS. The layout's four, each found by its ID, standing on the ground at its CENTRE, two
##     map pixels high and one frame wide. Lid and side stay inside their frames, and the lid
##     covers no transparent pixel.
##  4. SHEET. All use the one texture, whose pixels are those of desert.png on disk.

extends SceneTree

const SheetLayout = preload("res://worldmap/WorldMapSheetLayout.gd")
const SCENE := "res://scenes/WorldMapScreen.tscn"
const LAYOUT := "res://data/worldmap/maps/world_map.json"
const DESCRIPTOR := "res://data/worldmap/biomes/desert.json"
const SHEET := "res://assets/worldmap/biomes/desert.png"
const PIXEL := 1.0 / 16.0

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
		_checkSheet(screen.pieces)
	print("")
	print("probe_world_map_screen: %s" % ("PASS" if _failures == 0 else "%d FAILURE(S)" % _failures))
	if _failures == 0:
		print("WORLD MAP SCREEN OK")
	quit(1 if _failures > 0 else 0)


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
		_require(is_zero_approx(box.size.y) and box.position.y > 0.0 and box.position.y < PIXEL * 0.5,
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
		var top := _frame(wanted["TOP"])
		var side := _frame(wanted["SIDE"])
		var centre := Vector2(wanted["CENTRE"][0], wanted["CENTRE"][1]) * PIXEL
		_require(_near(Vector2(node.global_position.x, node.global_position.z), centre)
			and is_zero_approx(node.global_position.y), "%s stands at %s" % [id, node.global_position])
		var box := node.global_transform * node.mesh.get_aabb()
		_require(_near(Vector2(box.get_center().x, box.get_center().z), centre)
				and _near(Vector2(box.size.x, box.size.z), Vector2(top.size) * PIXEL)
				and is_zero_approx(box.position.y) and is_equal_approx(box.size.y, 2.0 * PIXEL),
			"%s covers %s" % [id, box])
		# Per side: three vertices of lid, then six of wall.
		var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if not _require(points.size() == 12 * 9, "%s is not a 12-sided solid with a lid" % id):
			continue
		for face in 12:
			var lid := _uvBox(node, face * 9, 3)
			var wall := _uvBox(node, face * 9 + 3, 6)
			_require(Rect2(top).encloses(lid), "%s: lid reaches %s, outside %s" % [id, lid, top])
			_require(Rect2(side).encloses(wall), "%s: side reaches %s, outside %s" % [id, wall, side])
		_checkLidIsWhole(id, node, top)


## Every sheet pixel the lid shows any of must be painted. Walks each pixel's own small grid, since
## a corner of the lid can cut across one.
func _checkLidIsWhole(id: String, node: MeshInstance3D, top: Rect2i) -> void:
	var outline := PackedVector2Array()
	for face in 12:
		outline.append(_uvs(node, face * 9 + 1, 1)[0])
	var holes := {}
	for y in top.size.y * 16:
		for x in top.size.x * 16:
			var at := Vector2(top.position) + (Vector2(x, y) + Vector2(0.5, 0.5)) / 16.0
			if Geometry2D.is_point_in_polygon(at, outline) and _sheet.get_pixelv(Vector2i(at)).a < 0.5:
				holes[Vector2i(at)] = true
	_require(holes.is_empty(), "%s: the lid has holes, the sheet is transparent at %s" % [id, holes.keys()])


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


func _near(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) < 0.001


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		print("  FAIL  %s" % message)
	return condition
