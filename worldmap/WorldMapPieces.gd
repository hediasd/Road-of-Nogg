## The world map's own objects, drawn from the biome sheet on top of the ground: the dotted path as
## flat tiles just above it, and the level buttons as low round solids standing on it.
##
## What goes where comes from the map's layout file, as the `pieces` of a layout region
## (`docs/WORLDMAP_DESIGN.md` section 14). Pixels, and so every colour, come from the sheet. Only
## the shapes are made here.
##
## A BUTTON is a 12-sided cylinder: its `top` frame is the lid and its `side` frame runs around the
## wall. It is turned so that a flat side faces the camera and is exactly as wide as its frame. The
## lid then stays clear of the frame's four transparent corner pixels, which would be holes.
##
## Presentation only: no input, no state, no selection. `button()` finds a button by its layout ID.

extends Node3D

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const PIECE_SHADER = preload("res://assets/shaders/worldmap_piece.gdshader")

## One map pixel in world units, the tile law's constant.
const PIXEL := 1.0 / Uniforms.TILE_PIXELS
## Height of a button's side, in map pixels. The side frame is stretched over it, so its pixels are
## square when this equals the frame's height.
const BUTTON_HEIGHT_PX := 2
const BUTTON_SIDES := 12
## How far the path lies above the ground, in world units: 0.16 of a map pixel. Enough to never
## fight the ground for depth, far too little to see, and well under the lowest button.
const PATH_LIFT := 0.01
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
var _sheetSize := Vector2.ONE
var _path: Array[MeshInstance3D] = []
var _buttons := {}


## Builds everything anew from a region's `pieces`. Call `matchGround` afterwards.
func build(pieces: Dictionary, buttonHeightPx := BUTTON_HEIGHT_PX) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_path.clear()
	_buttons.clear()
	var sheet: Image = pieces["sheet"]
	_sheetSize = Vector2(sheet.get_size())
	_material = ShaderMaterial.new()
	_material.shader = PIECE_SHADER
	_material.set_shader_parameter(U_SHEET, ImageTexture.create_from_image(sheet))

	for index in (pieces["path"] as Array).size():
		var tile: Dictionary = pieces["path"][index]
		var rect: Rect2i = tile["rect"]
		var node := _add("path_%d" % index, _pathMesh(tile["frame"]), Vector2(rect.position), PATH_LIFT)
		_path.append(node)
	for button: Dictionary in pieces["buttons"]:
		_buttons[button["id"]] = _add(button["id"],
			_buttonMesh(button["top"], button["side"], buttonHeightPx), button["centre"], 0.0)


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


func _add(nodeName: String, mesh: Mesh, mapPx: Vector2, height: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = nodeName
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.position = Vector3(mapPx.x * PIXEL, height, mapPx.y * PIXEL)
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


func _buttonMesh(top: Rect2i, side: Rect2i, heightPx: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := TAU / BUTTON_SIDES
	# From the centre to a flat side is half the frame, so the corners reach a little further.
	var half := Vector2(top.size) * 0.5
	var corners: Array[Vector2] = []
	for index in BUTTON_SIDES + 1:
		corners.append(Vector2.from_angle((index + 0.5) * step) / cos(step * 0.5) * half)
	var lid := Vector3(0.0, heightPx * PIXEL, 0.0)
	var middle := Vector2(top.position) + half
	var inset := (half - Vector2(UV_INSET, UV_INSET)) / half
	# The side frame goes around as often as it takes to keep its pixels about a map pixel wide.
	var turns := maxi(1, roundi(PI * top.size.x / side.size.x))
	var perFace := float(side.size.x * turns) / BUTTON_SIDES
	for index in BUTTON_SIDES:
		var from := corners[index]
		var to := corners[index + 1]
		_vertex(tool, lid, middle)
		_vertex(tool, lid + _flat(from), middle + from * inset)
		_vertex(tool, lid + _flat(to), middle + to * inset)
		var strip := Rect2(side.position.x + fposmod(index * perFace, side.size.x), side.position.y,
			perFace, side.size.y)
		_quad(tool, lid + _flat(from), lid + _flat(to), _flat(to), _flat(from), strip)
	return tool.commit()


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


func _flat(mapPx: Vector2) -> Vector3:
	return Vector3(mapPx.x, 0.0, mapPx.y) * PIXEL
