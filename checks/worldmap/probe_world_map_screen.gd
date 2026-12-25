## The world map screen opens with every path tile and level button of the layout in its place,
## all drawn from the desert sheet.
##
##  1. SCREEN. The scene loads and shows only the map: no panel or other window.
##  2. PATH. One flat tile per PATH entry of the layout file, at its position, just above the
##     ground and lower than the buttons, and textured with its own frame of the sheet.
##  3. BUTTONS. The layout's four, each found by its ID, standing on the ground at its CENTRE. Seen
##     from the tilt the art is painted for, each shows its drawing on the sheet, every painted
##     pixel in its place and nothing else.
##  4. SHEET. All use the one texture, whose pixels are those of desert.png on disk.

extends SceneTree

const SheetLayout = preload("res://worldmap/WorldMapSheetLayout.gd")
const SCENE := "res://scenes/WorldMapScreen.tscn"
const LAYOUT := "res://data/worldmap/maps/world_map.json"
const DESCRIPTOR := "res://data/worldmap/biomes/desert.json"
const SHEET := "res://assets/worldmap/biomes/desert.png"
const PIXEL := 1.0 / 16.0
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
		_checkSolid(id, node, _frame(wanted["PIECE"]), Vector2(4.0, 4.0))


## A solid seen from the art's own tilt must be its drawing, pixel for pixel. Every face must be one
## painted pixel of the drawing. Through the middle of each cell of the drawing a line of sight must
## meet that cell's pixel first, or nothing where the drawing is transparent.
func _checkSolid(id: String, node: MeshInstance3D, frame: Rect2i, pivot: Vector2) -> void:
	var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var uvs := _uvs(node, 0, points.size())
	var seen := {}
	var nearest := {}
	for start in range(0, points.size(), 3):
		var pixel := Vector2i(uvs[start].floor())
		_require(uvs[start] == uvs[start + 1] and uvs[start] == uvs[start + 2]
			and frame.has_point(pixel) and _sheet.get_pixelv(pixel).a == 1.0,
			"%s: a face shows %s of the sheet, not one painted pixel of its drawing" % [id, uvs[start]])
		var flat := PackedVector2Array()
		var corners := points.slice(start, start + 3)
		for corner in corners:
			flat.append(Vector2(corner.x, corner.z - corner.y / RISE) / PIXEL + pivot)
		for y in frame.size.y:
			for x in frame.size.x:
				# Off the middle, which lies on the edge between a face's two triangles.
				var at := Vector2(x + 0.5, y + 0.4)
				var weights := _weights(at, flat)
				if minf(weights.x, minf(weights.y, weights.z)) < 0.0:
					continue
				var hit: Vector3 = corners[0] * weights.x + corners[1] * weights.y + corners[2] * weights.z
				var towards := hit.y * RISE + hit.z
				var cell := Vector2i(x, y)
				if towards > nearest.get(cell, -INF):
					nearest[cell] = towards
					seen[cell] = pixel - frame.position
	for y in frame.size.y:
		for x in frame.size.x:
			var cell := Vector2i(x, y)
			var painted := _sheet.get_pixelv(frame.position + cell).a > 0.0
			_require(seen.get(cell) == (cell if painted else null),
				"%s: pixel %s of the drawing shows %s" % [id, cell, seen.get(cell)])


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
