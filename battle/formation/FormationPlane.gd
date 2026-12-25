## FormationPlane - the ground of the formation battle: a slab with a tiled top, tiled sides
## and small things standing on its rim. `data/formation_planes.json` says how each looks.
##
## The file names one SHEET and, by name, the PLANES. A plane has:
##   TILES   what each character stands for: [x, y, width, height] on the sheet. One smaller
##           than a 16 px cell is repeated to fill it, for ground the sheet has only a patch of.
##   GROUND  the top as text, 12 rows of 16 characters, a character per cell. The first row is
##           the far edge, the first column the player's end. A battle tile is 2x2 cells: the
##           player's three rows are columns 1 to 6, the enemy's 9 to 14, the lanes rows 1 to 10.
##   SIDE    the characters repeated along the slab's sides, one cell tall
##   LINES   optional: thin lines around the battle tiles, in the colour of the sheet's PIXEL,
##           see-through by ALPHA. A plane whose tiles alternate needs none.
##   PROPS   optional: a TILE, or a STACK, standing up, the middle of its foot AT [x, y] ground
##           pixels
##
## STACKS, beside the planes, are things of several pieces that stand as one sprite, a tree say.
## A stack has a SHEET of its own and LAYERS, the farthest back first: each a FRAME on that sheet
## and AT [x, y], where the frame's bottom left corner goes, in the sprite's own pixels, right of
## the middle of its foot and up from the ground.
##
## Everything drawn is the sheet itself, whole, with each part reading its own place on it. It is
## a texture of the plane's own: the editor imports a picture anew, compressed and with other
## colours, once a 3D material uses the imported one.

extends Node3D

const FILE := "res://data/formation_planes.json"
const DEFAULT := "grass"

## The slab: 8x6 battle tiles of 32 ground pixels, one world unit each, and a cell thick.
const CELL := 16
const CELLS := Vector2i(16, 12)
const PIXEL := 1.0 / 32.0
const SIZE := Vector2(CELLS * CELL) * PIXEL
const THICKNESS := CELL * PIXEL
## A prop is as large as a fighter drawn with as many pixels.
const PROP_PIXEL := 0.03
## How much nearer to the camera each layer of a stack is than the one behind it, in world
## units: enough to never fight it for depth, too little to see.
const LAYER_STEP := 0.004
## Where the battle tiles begin on the ground, in pixels: each side's three rows by five lanes.
const TILE := 32
const FIELDS: Array[Vector2i] = [Vector2i(16, 16), Vector2i(144, 16)]
const FIELD_TILES := Vector2i(3, 5)
const LINE_Y := 0.003
## Keeps a tile's edge from showing the neighbour's pixels on the sheet.
const UV_INSET := 1.0 / 64.0

static var _file := {}

var _sheet: Texture2D


## The names of all planes in the file.
static func names() -> Array:
	return (_read().get("PLANES", {}) as Dictionary).keys()


static func _read() -> Dictionary:
	if _file.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if data is Dictionary:
			_file = data
		else:
			push_error("FormationPlane: %s is not readable" % FILE)
	return _file


## What is wrong with a plane, one line each; empty when it can be built.
static func problems(plane: Dictionary, sheet_size: Vector2i) -> PackedStringArray:
	var out := PackedStringArray()
	var tiles: Dictionary = plane.get("TILES", {})
	for key: String in tiles:
		var frame := _rect(tiles[key])
		if not frame.has_area() or not Rect2i(Vector2i.ZERO, sheet_size).encloses(frame) \
				or CELL % frame.size.x != 0 or CELL % frame.size.y != 0:
			out.append("tile '%s' is %s: not on the sheet, or does not fill a cell" % [key, tiles[key]])
	var rows: Array = plane.get("GROUND", [])
	if rows.size() != CELLS.y:
		out.append("GROUND has %d rows, not %d" % [rows.size(), CELLS.y])
	for index in rows.size():
		if str(rows[index]).length() != CELLS.x:
			out.append("GROUND row %d has %d cells, not %d" % [index, str(rows[index]).length(), CELLS.x])
	var used: String = "".join(rows) + str(plane.get("SIDE", ""))
	for prop: Dictionary in plane.get("PROPS", []):
		if not prop.has("STACK"):
			used += str(prop["TILE"])
		elif not stacks().has(prop["STACK"]):
			out.append("there is no stack '%s'" % prop["STACK"])
	for key in used:
		if not tiles.has(key):
			out.append("'%s' is used but is not in TILES" % key)
	if str(plane.get("SIDE", "")).is_empty():
		out.append("SIDE is missing")
	return out


## The stacks in the file, by name.
static func stacks() -> Dictionary:
	return _read().get("STACKS", {})


## What is wrong with a stack, one line each; empty when it can be built.
static func stack_problems(stack: Dictionary, sheet_size: Vector2i) -> PackedStringArray:
	var out := PackedStringArray()
	var layers: Array = stack.get("LAYERS", [])
	if layers.is_empty():
		out.append("LAYERS is missing")
	for layer: Dictionary in layers:
		var frame := _rect(layer.get("FRAME"))
		if not frame.has_area() or not Rect2i(Vector2i.ZERO, sheet_size).encloses(frame):
			out.append("layer %s is not on the sheet" % [layer.get("FRAME")])
	return out


## Builds the plane with this name in place of whatever stood here. False, with an error, when
## there is none or it does not add up.
func build(plane_name: String) -> bool:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var plane: Dictionary = _read().get("PLANES", {}).get(plane_name, {})
	if plane.is_empty():
		push_error("FormationPlane: there is no plane '%s' in %s" % [plane_name, FILE])
		return false
	_sheet = _own_texture(_read()["SHEET"])
	var wrong := problems(plane, Vector2i(_sheet.get_size()))
	if not wrong.is_empty():
		push_error("FormationPlane: '%s' cannot be built:\n%s" % [plane_name, "\n".join(wrong)])
		return false
	_add_slab(plane)
	if plane.has("LINES"):
		_add_lines(plane["LINES"])
	var stack_looks := {}
	for prop: Dictionary in plane.get("PROPS", []):
		var at := Vector2(prop["AT"][0], prop["AT"][1])
		if not prop.has("STACK"):
			_add_prop(_rect(plane["TILES"][prop["TILE"]]), at)
			continue
		var stack_name: String = prop["STACK"]
		if not stack_looks.has(stack_name):
			stack_looks[stack_name] = _stack_look(stack_name)
		if not stack_looks[stack_name].is_empty():
			_add_stack(stack_name, stack_looks[stack_name], at)
	return true


## A sheet as a texture of the plane's own.
static func _own_texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image((load(path) as Texture2D).get_image())


func _add_slab(plane: Dictionary) -> void:
	var tiles: Dictionary = plane["TILES"]
	var tool := _begin()
	var corner := Vector3(-SIZE.x * 0.5, 0.0, -SIZE.y * 0.5)
	for y in CELLS.y:
		for x in CELLS.x:
			_add_cell(tool, _rect(tiles[plane["GROUND"][y][x]]), corner + Vector3(x, 0.0, y) * CELL * PIXEL,
				Vector3.RIGHT, Vector3.BACK)
	# Each side is walked with the slab on its far side, so its tiles are never mirrored.
	var side: String = plane["SIDE"]
	for walk: Array in [[Vector3(-1, 0, 1), Vector3.RIGHT, CELLS.x], [Vector3(1, 0, 1), Vector3.FORWARD, CELLS.y],
			[Vector3(1, 0, -1), Vector3.LEFT, CELLS.x], [Vector3(-1, 0, -1), Vector3.BACK, CELLS.y]]:
		var from := (walk[0] as Vector3) * Vector3(SIZE.x, 0.0, SIZE.y) * 0.5
		for index in int(walk[2]):
			_add_cell(tool, _rect(tiles[side[index % side.length()]]),
				from + (walk[1] as Vector3) * index * CELL * PIXEL, walk[1], Vector3.DOWN)
	_add_mesh("Slab", tool, false)


## One cell, its picture's right along `right` and its bottom along `down`.
func _add_cell(tool: SurfaceTool, frame: Rect2i, at: Vector3, right: Vector3, down: Vector3) -> void:
	for y in range(0, CELL, frame.size.y):
		for x in range(0, CELL, frame.size.x):
			_add_quad(tool, Rect2(frame).grow(-UV_INSET), at + (right * x + down * y) * PIXEL,
				right * frame.size.x * PIXEL, down * frame.size.y * PIXEL)


## Lines one pixel wide around every battle tile. No two overlap, or see-through ones would
## show a dot where they cross.
func _add_lines(lines: Dictionary) -> void:
	var tool := _begin()
	var pixel := Rect2(lines["PIXEL"][0] + 0.5, lines["PIXEL"][1] + 0.5, 0.0, 0.0)
	var tint := Color(1.0, 1.0, 1.0, lines["ALPHA"])
	for field in FIELDS:
		var size := FIELD_TILES * TILE
		for column in FIELD_TILES.x + 1:
			_add_line(tool, pixel, Rect2(field.x + column * TILE - 0.5, field.y - 0.5, 1.0, size.y + 1.0), tint)
		for lane in FIELD_TILES.y + 1:
			for column in FIELD_TILES.x:
				_add_line(tool, pixel,
					Rect2(field.x + column * TILE + 0.5, field.y + lane * TILE - 0.5, TILE - 1.0, 1.0), tint)
	_add_mesh("Lines", tool, true)


func _add_line(tool: SurfaceTool, pixel: Rect2, line: Rect2, tint: Color) -> void:
	_add_quad(tool, pixel, Vector3(line.position.x * PIXEL - SIZE.x * 0.5, LINE_Y, line.position.y * PIXEL - SIZE.y * 0.5),
		Vector3.RIGHT * line.size.x * PIXEL, Vector3.BACK * line.size.y * PIXEL, tint)


## Turns its face to the camera about its foot, like a fighter.
func _add_prop(frame: Rect2i, at: Vector2) -> void:
	var prop := Sprite3D.new()
	prop.texture = _sheet
	prop.region_enabled = true
	prop.region_rect = Rect2(frame)
	prop.pixel_size = PROP_PIXEL
	prop.offset.y = frame.size.y * 0.5
	prop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prop.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	prop.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	prop.position = _on_ground(at)
	add_child(prop)
	prop.name = "Prop_%d" % prop.get_index()


## The mesh and material every copy of a stack shares: {"mesh", "material"}, or {} with an error
## when it does not add up.
func _stack_look(stack_name: String) -> Dictionary:
	var stack: Dictionary = stacks()[stack_name]
	var sheet := _own_texture(stack["SHEET"])
	var wrong := stack_problems(stack, Vector2i(sheet.get_size()))
	if not wrong.is_empty():
		push_error("FormationPlane: the stack '%s' cannot be built:\n%s" % [stack_name, "\n".join(wrong)])
		return {}
	var tool := _begin()
	var layers: Array = stack["LAYERS"]
	for index in layers.size():
		var frame := _rect(layers[index]["FRAME"])
		var corner := Vector3(layers[index]["AT"][0], layers[index]["AT"][1] + frame.size.y, 0.0) * PROP_PIXEL
		_add_quad(tool, Rect2(frame).grow(-UV_INSET), corner + Vector3.BACK * index * LAYER_STEP,
			Vector3.RIGHT * frame.size.x * PROP_PIXEL, Vector3.DOWN * frame.size.y * PROP_PIXEL, Color.WHITE, sheet)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = sheet
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return {"mesh": tool.commit(), "material": material}


## Turns its face to the camera about its foot, like every prop, all its layers as one.
func _add_stack(stack_name: String, look: Dictionary, at: Vector2) -> void:
	var node := MeshInstance3D.new()
	node.mesh = look["mesh"]
	node.material_override = look["material"]
	# Culling knows the mesh only as it is before it turns.
	node.extra_cull_margin = node.mesh.get_aabb().size.length()
	node.position = _on_ground(at)
	node.set_meta("stack", stack_name)
	add_child(node)
	node.name = "Stack_%d" % node.get_index()


## A point of the ground, in ground pixels, in the plane's space.
static func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x * PIXEL - SIZE.x * 0.5, 0.0, at.y * PIXEL - SIZE.y * 0.5)


func _add_mesh(mesh_name: String, tool: SurfaceTool, see_through: bool) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _sheet
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.vertex_color_use_as_albedo = true
	if see_through:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Before the stage's marks, which are see-through too.
		material.render_priority = -2
	var node := MeshInstance3D.new()
	node.name = mesh_name
	node.mesh = tool.commit()
	node.material_override = material
	add_child(node)


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _add_quad(tool: SurfaceTool, frame: Rect2, at: Vector3, right: Vector3, down: Vector3,
		tint: Color = Color.WHITE, sheet: Texture2D = _sheet) -> void:
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		tool.set_color(tint)
		tool.set_uv((frame.position + frame.size * corner) / sheet.get_size())
		tool.add_vertex(at + right * corner.x + down * corner.y)


static func _rect(raw: Variant) -> Rect2i:
	return Rect2i(raw[0], raw[1], raw[2], raw[3]) if raw is Array and raw.size() == 4 else Rect2i()
