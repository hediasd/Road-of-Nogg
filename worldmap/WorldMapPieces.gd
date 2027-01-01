## The world map's own objects, drawn from the biome sheet on top of the ground: the dotted path as
## flat tiles, the level buttons and the town's buildings as solids standing on it, and plants and
## mountains as cards.
##
## What goes where comes from the map's layout file, as the `pieces` of a layout region
## (`docs/WORLDMAP_DESIGN.md` section 14). Pixels, and so every colour, come from the sheet.
##
## A BUTTON and a BUILDING are their drawing on the sheet, stood up by `WorldMapBuildings`. Seen from
## the art's own tilt they look as painted.
##
## A CARD is one sheet with nothing behind it, so it turns with the camera (`faceCamera`) about the
## middle of its foot, its painted shadow with it. From every side it looks as painted.
##
## Presentation only: no input, no state, no selection. `button()` finds a button by its layout ID.

extends Node3D

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const Buildings = preload("res://worldmap/WorldMapBuildings.gd")
const ShadowPartners = preload("res://worldmap/WorldMapShadowPartners.gd")
const PIECE_SHADER = preload("res://assets/shaders/worldmap_piece.gdshader")

## One map pixel in world units, the tile law's constant.
const PIXEL := 1.0 / Uniforms.TILE_PIXELS
## How far every piece is lifted off the ground, in world units: 0.16 of a map pixel. Enough that
## flat pixels and the foot of a wall never fight the ground for depth, and far too little to see.
const LIFT := 0.01
## Cards a little higher, so a mountain's shadow turning over the path never fights it for depth.
const CARD_LIFT := 0.015
## Keeps a UV this many sheet pixels inside its frame, so rounding cannot reach the next piece.
const UV_INSET := 1.0 / 64.0

const U_SHEET := "sheet"
const U_FOG_AHEAD := "fog_ahead"
const U_CURVE_ROUND := "curve_round"
## What the ground was last told about distance and daylight. Read from its material, so the pieces
## cannot disagree with it.
const SHARED_WITH_GROUND := [
	Uniforms.U_FOG_START, Uniforms.U_FOG_END, Uniforms.U_FOG_CURVE, Uniforms.U_FOG_COLOR,
	Uniforms.U_LIGHT_TINT, Uniforms.U_CURVATURE_K, U_FOG_AHEAD, U_CURVE_ROUND,
	Uniforms.U_CLOUD_MASK, Uniforms.U_CLOUD_SHADOW_STRENGTH, Uniforms.U_REGION_ORIGIN, Uniforms.U_REGION_SIZE,
]

var _material: ShaderMaterial
var _sheetSize := Vector2.ONE
var _path: Array[MeshInstance3D] = []
var _buttons := {}
var _buildings: Array[MeshInstance3D] = []
var _cards: Array[MeshInstance3D] = []


## Builds everything anew from a region's `pieces`. Call `matchGround` afterwards.
func build(pieces: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_path.clear()
	_buttons.clear()
	_buildings.clear()
	_cards.clear()
	var sheet: Image = pieces["sheet"]
	_sheetSize = Vector2(sheet.get_size())
	_material = ShaderMaterial.new()
	_material.shader = PIECE_SHADER
	var texture := ImageTexture.create_from_image(sheet)
	_material.set_shader_parameter(U_SHEET, texture)
	_material.set_shader_parameter(Uniforms.U_SHADOW_PARTNER, ShadowPartners.bake(texture))

	for index in (pieces["path"] as Array).size():
		var tile: Dictionary = pieces["path"][index]
		var rect: Rect2i = tile["rect"]
		var node := _add("path_%d" % index, _pathMesh(tile["frame"]), Vector2(rect.position))
		_path.append(node)
	for button: Dictionary in pieces["buttons"]:
		var frame: Rect2i = button["frame"]
		_buttons[button["id"]] = _add(button["id"],
			Buildings.solid(sheet, frame, button["fold"], Vector2(frame.size) * 0.5), button["centre"])
	for index in (pieces["buildings"] as Array).size():
		var building: Dictionary = pieces["buildings"][index]
		var rect: Rect2i = building["rect"]
		if building["fold"][0]["shape"] == "card":
			var foot := Vector2(rect.size.x * 0.5, rect.size.y)
			var card := _add("card_%d" % index,
				Buildings.solid(sheet, building["frame"], building["fold"], foot), Vector2(rect.position) + foot)
			card.position.y = CARD_LIFT
			_cards.append(card)
			continue
		_buildings.append(_add("building_%d" % index,
			Buildings.solid(sheet, building["frame"], building["fold"]), Vector2(rect.position)))


## Takes over the ground's fog, daylight, curve and cloud shadows. Call after every change to the ground's framing
## or lighting.
func matchGround(ground: WorldMapGround) -> void:
	shareGround(ground, _material, get_children())


## Gives a material of something that lies on the ground, and the nodes drawn with it, what the
## ground was last told.
static func shareGround(ground: WorldMapGround, material: ShaderMaterial, nodes: Array) -> void:
	var source := ground.material_override as ShaderMaterial
	for uniform in SHARED_WITH_GROUND:
		var value: Variant = source.get_shader_parameter(uniform)
		# Null is a uniform the ground was never given: both then keep the same default.
		if value != null:
			material.set_shader_parameter(uniform, value)
	# The shader lowers a piece by the curve, which Godot's culling does not know about.
	var curve := float(source.get_shader_parameter(Uniforms.U_CURVATURE_K))
	var reach := float(source.get_shader_parameter(Uniforms.U_FOG_END)) * 2.0
	for node: MeshInstance3D in nodes:
		node.extra_cull_margin = minf(curve * reach * reach, 16384.0)


## Turns every card to a camera that is turned by `yaw` radians.
func faceCamera(yaw: float) -> void:
	for card in _cards:
		card.rotation.y = yaw


## The button with this layout ID, or null. Its origin is the button's centre on the ground.
func button(id: String) -> MeshInstance3D:
	return _buttons.get(id)


func buttonIDs() -> Array:
	return _buttons.keys()


## The path's tiles in layout order. A tile's origin is its top-left corner on the map.
func pathTiles() -> Array[MeshInstance3D]:
	return _path


## The buildings in the order the layout lists them. A building's origin is the top-left corner of
## its drawing on the map.
func buildings() -> Array[MeshInstance3D]:
	return _buildings


## Plants and mountains in the order the layout lists them. A card's origin is the middle of its foot.
func cards() -> Array[MeshInstance3D]:
	return _cards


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
