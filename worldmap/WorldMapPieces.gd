## The world map's own objects, drawn from the biome sheet on top of the ground: the dotted path as
## flat tiles just above it, and the level buttons as low round solids standing on it.
##
## What goes where comes from the map's layout file, as the `pieces` of a layout region
## (`docs/WORLDMAP_DESIGN.md` section 14). Pixels, and so every colour, come from the sheet. Only
## the shapes are made here.
##
## A BUTTON is its drawing on the sheet, stood up. Seen from the art's own tilt it shows exactly the
## painted pixels: those of its top lie flat, raised by the height of its side, and those of its rim
## stand at the front, tall enough to look one pixel high from there. Which are which is the FOLD of
## the drawing's descriptor entry. What the drawing does not show, the sides and the back, repeats
## the rim. Every pixel is a face of its own in one sheet pixel's colour, so none can be cut or
## mixed.
##
## Presentation only: no input, no state, no selection. `button()` finds a button by its layout ID.

extends Node3D

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const PIECE_SHADER = preload("res://assets/shaders/worldmap_piece.gdshader")

## One map pixel in world units, the tile law's constant.
const PIXEL := 1.0 / Uniforms.TILE_PIXELS
## The camera tilt the art is painted for, the default framing's.
const ART_PITCH_DEGREES := 60.0
## How far every piece is lifted off the ground, in world units: 0.16 of a map pixel. Enough that
## flat pixels and the foot of a wall never fight the ground for depth, and far too little to see.
const LIFT := 0.01
## Keeps a UV this many sheet pixels inside its frame, so rounding cannot reach the next piece.
const UV_INSET := 1.0 / 64.0

const U_SHEET := "sheet"
## What the ground was last told about distance and daylight. Read from its material, so the pieces
## cannot disagree with it.
const SHARED_WITH_GROUND := [
	Uniforms.U_FOG_START, Uniforms.U_FOG_END, Uniforms.U_FOG_CURVE, Uniforms.U_FOG_COLOR,
	Uniforms.U_LIGHT_TINT, Uniforms.U_CURVATURE_K,
]

var _material: ShaderMaterial
var _sheet: Image
var _sheetSize := Vector2.ONE
var _path: Array[MeshInstance3D] = []
var _buttons := {}


## Builds everything anew from a region's `pieces`. Call `matchGround` afterwards.
func build(pieces: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_path.clear()
	_buttons.clear()
	_sheet = pieces["sheet"]
	_sheetSize = Vector2(_sheet.get_size())
	_material = ShaderMaterial.new()
	_material.shader = PIECE_SHADER
	_material.set_shader_parameter(U_SHEET, ImageTexture.create_from_image(_sheet))

	for index in (pieces["path"] as Array).size():
		var tile: Dictionary = pieces["path"][index]
		var rect: Rect2i = tile["rect"]
		var node := _add("path_%d" % index, _pathMesh(tile["frame"]), Vector2(rect.position))
		_path.append(node)
	for button: Dictionary in pieces["buttons"]:
		var frame: Rect2i = button["frame"]
		_buttons[button["id"]] = _add(button["id"],
			_solidMesh(frame, button["fold"], Vector2(frame.size) * 0.5), button["centre"])


## Takes over the ground's fog, daylight and curve. Call after every change to the ground's framing
## or lighting.
func matchGround(ground: WorldMapGround) -> void:
	var source := ground.material_override as ShaderMaterial
	for uniform in SHARED_WITH_GROUND:
		_material.set_shader_parameter(uniform, source.get_shader_parameter(uniform))
	# The shader lowers a piece by the curve, which Godot's culling does not know about.
	var curve := float(source.get_shader_parameter(Uniforms.U_CURVATURE_K))
	var reach := float(source.get_shader_parameter(Uniforms.U_FOG_END)) * 2.0
	for node: MeshInstance3D in get_children():
		node.extra_cull_margin = minf(curve * reach * reach, 16384.0)


## The button with this layout ID, or null. Its origin is the button's centre on the ground.
func button(id: String) -> MeshInstance3D:
	return _buttons.get(id)


func buttonIDs() -> Array:
	return _buttons.keys()


## The path's tiles in layout order. A tile's origin is its top-left corner on the map.
func pathTiles() -> Array[MeshInstance3D]:
	return _path


func _add(nodeName: String, mesh: Mesh, mapPx: Vector2) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = nodeName
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.position = Vector3(mapPx.x * PIXEL, LIFT, mapPx.y * PIXEL)
	add_child(node)
	return node


## A flat tile the size of its frame, spreading right (+X) and towards the camera (+Z).
func _pathMesh(frame: Rect2i) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := Vector2(frame.size) * PIXEL
	_quad(tool, Vector3.ZERO, Vector3(size.x, 0.0, 0.0), Vector3(size.x, 0.0, size.y),
		Vector3(0.0, 0.0, size.y), Rect2(frame))
	return tool.commit()


## The drawing in `frame` stood up. `pivot`, in the drawing's pixels, is the mesh's origin.
func _solidMesh(frame: Rect2i, fold: Array, pivot: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Dictionary in fold:
		match part["shape"]:
			"box":
				_box(tool, frame.position, part["rect"], part["roof"], pivot)
			"flat":
				_flat(tool, frame.position, part["rect"], 0.0, 0, pivot)
	return tool.commit()


## The rect's lowest row stands at the front. Its `roof` upper rows are the top, as deep as they are
## painted, and the rows below them the wall. Sides and back repeat the wall next to the outline.
func _box(tool: SurfaceTool, drawing: Vector2i, rect: Rect2i, roof: int, pivot: Vector2) -> void:
	var rows := rect.size.y - roof
	var rise := tan(deg_to_rad(ART_PITCH_DEGREES)) * PIXEL
	var x0 := (rect.position.x - pivot.x) * PIXEL
	var x1 := (rect.end.x - pivot.x) * PIXEL
	var front := (rect.end.y - pivot.y) * PIXEL
	var back := front - roof * PIXEL
	_flat(tool, drawing, Rect2i(rect.position, Vector2i(rect.size.x, roof)), rows * rise, rows, pivot)
	for row in rows:
		var y := rect.position.y + roof + row
		var high := (rows - row) * rise
		var low := (rows - row - 1) * rise
		for x in range(rect.position.x, rect.end.x):
			var left := (x - pivot.x) * PIXEL
			_pixel(tool, drawing + Vector2i(x, y), Vector3(left, high, front),
				Vector3(left + PIXEL, high, front), Vector3(left + PIXEL, low, front), Vector3(left, low, front))
		var inner := mini(1, rect.size.x - 1)
		var west := drawing + Vector2i(rect.position.x + inner, y)
		var east := drawing + Vector2i(rect.end.x - 1 - inner, y)
		_pixel(tool, west, Vector3(x0, high, back), Vector3(x0, high, front),
			Vector3(x0, low, front), Vector3(x0, low, back))
		_pixel(tool, east, Vector3(x1, high, front), Vector3(x1, high, back),
			Vector3(x1, low, back), Vector3(x1, low, front))
		_pixel(tool, west, Vector3(x1, high, back), Vector3(x0, high, back),
			Vector3(x0, low, back), Vector3(x1, low, back))


## The rect's pixels lying flat at a height, moved `shift` pixels towards the camera.
func _flat(tool: SurfaceTool, drawing: Vector2i, rect: Rect2i, height: float, shift: int,
		pivot: Vector2) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var a := Vector3((x - pivot.x) * PIXEL, height, (y + shift - pivot.y) * PIXEL)
			_pixel(tool, drawing + Vector2i(x, y), a, a + Vector3(PIXEL, 0.0, 0.0),
				a + Vector3(PIXEL, 0.0, PIXEL), a + Vector3(0.0, 0.0, PIXEL))


## One sheet pixel as a face, or nothing where the sheet is transparent.
func _pixel(tool: SurfaceTool, sheetPx: Vector2i, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if _sheet.get_pixelv(sheetPx).a < 0.5:
		return
	for corner: Vector3 in [a, b, c, a, c, d]:
		_vertex(tool, corner, Vector2(sheetPx) + Vector2(0.5, 0.5))


## Two triangles showing `frame` with its top edge from `a` to `b` and its bottom from `d` to `c`.
func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, frame: Rect2) -> void:
	var box := frame.grow(-UV_INSET)
	var corners := [
		[a, box.position], [b, Vector2(box.end.x, box.position.y)], [c, box.end],
		[a, box.position], [c, box.end], [d, Vector2(box.position.x, box.end.y)],
	]
	for corner in corners:
		_vertex(tool, corner[0], corner[1])


func _vertex(tool: SurfaceTool, at: Vector3, sheetPx: Vector2) -> void:
	tool.set_uv(sheetPx / _sheetSize)
	tool.add_vertex(at)
