## The waves along the world map's coast: one animated tile, repeated along the line where the land
## meets the sea and lying flat on the ground.
##
## The tile is painted with land at the top and sea at the bottom, and the coastline runs through its
## middle. It is only ever turned, never mirrored. The sheet is cut into columns of 8 px tiles; a frame names the two
## that stand side by side, so frames can share one. Every frame lasts equally long: the pace of the
## waves is in the painting, never in the code or the data.
##
## SWAY. With `sway_frames` above 0 the shore is not all at the same frame. Along a line the tiles fall
## one frame behind for every `sway_px` pixels, up to that many frames, then catch up again. Neighbours
## are never more than one frame apart, and both sides of a corner show the same one. The delay must come
## back: one that only grows sends the wave round and round the island, which is tiring to look at.
##
## CORNERS. Two sides meet in a square of one tile around the corner. Where the land sticks out, each
## pixel there takes the side that has it further out at sea. Where the sea cuts in, the side that has
## it further up the land. The foam then turns the corner in one line, on whole pixels.
##
## Which line, sheet and frame times come from the layout file (`docs/WORLDMAP_DESIGN.md` section 14).
## Presentation only.

extends MeshInstance3D

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const PiecesScript = preload("res://worldmap/WorldMapPieces.gd")
const ShadowPartners = preload("res://worldmap/WorldMapShadowPartners.gd")
const COAST_SHADER = preload("res://assets/shaders/worldmap_coast.gdshader")

const TILE := Uniforms.TILE_PIXELS
## From the coastline to either edge of the tile.
const HALF := TILE / 2
const U_FRAME := "frame"
## As many as the shader has room for.
const MOST_FRAMES := 32

var _material: ShaderMaterial
## The two columns each frame shows.
var _frames: Array[Vector2i] = []
var _frameSeconds := 0.0
var _seconds := 0.0


## Builds the coast from the `coast` of a layout region's `pieces`. Call `matchGround` afterwards.
func build(coast: Dictionary) -> void:
	_frames = coast["frames"]
	_frameSeconds = coast["frame_ms"] / 1000.0
	_material = ShaderMaterial.new()
	_material.shader = COAST_SHADER
	var columns := PackedVector2Array()
	for pair in _frames:
		columns.append(Vector2(pair))
	columns.resize(MOST_FRAMES)
	_material.set_shader_parameter("frames", columns)
	_material.set_shader_parameter("frame_count", _frames.size())
	var texture := ImageTexture.create_from_image(coast["sheet"])
	_material.set_shader_parameter(PiecesScript.U_SHEET, texture)
	_material.set_shader_parameter(Uniforms.U_SHADOW_PARTNER, ShadowPartners.bake(texture))
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	position.y = PiecesScript.LIFT
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for run in runs(coast["lines"]):
		_addRun(tool, run, pingpong(int(run["walked"]) / int(coast["sway_px"]), coast["sway_frames"]))
	mesh = tool.commit()
	showAt(0.0)


## Takes over the ground's fog, daylight, curve and cloud shadows, like the map's other pieces.
func matchGround(ground: WorldMapGround) -> void:
	PiecesScript.shareGround(ground, _material, [self])


func _process(delta: float) -> void:
	if _material != null:
		showAt(_seconds + delta)


## Shows the waves as they are this long after they began.
func showAt(seconds: float) -> void:
	_seconds = fposmod(seconds, _frameSeconds * _frames.size())
	_material.set_shader_parameter(U_FRAME, frameAt(_seconds))


## Which frame shows at a time within the loop.
func frameAt(seconds: float) -> int:
	return mini(int(seconds / _frameSeconds), _frames.size() - 1)


## The coast as rectangles that each lie within one tile: `rect` (Rect2i in map pixels; half of the
## outer coast lies past the map's edge), `out` (Vector2i, the way to the sea), `line` (a point of
## the coastline this rectangle belongs to) and `walked` (float, how far along its line it lies). No two
## overlap.
static func runs(lines: Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for line: Array in lines:
		var walked := 0.0
		for index in line.size() - 1:
			var from: Vector2i = line[index]
			var to: Vector2i = line[index + 1]
			var along := (to - from).sign()
			var start := Vector2(from)
			var length := Vector2(to - from).length()
			var first := found.size()
			var out := seaward(along)
			var turns := index < line.size() - 2
			# The squares at the corners are laid on their own.
			if index > 0:
				from += along * HALF
			if turns:
				to -= along * HALF
			var sides := out.abs() * HALF
			_cut(Rect2i(from, Vector2i.ZERO).expand(to).grow_individual(sides.x, sides.y, sides.x, sides.y),
				out, from, found)
			for run in found.slice(first):
				run["walked"] = walked + (Rect2(run["rect"]).get_center() - start).dot(Vector2(along))
			walked += length
			first = found.size()
			if turns:
				var corner: Vector2i = line[index + 1]
				_corner(corner, out, seaward((line[index + 2] - corner).sign()), found)
				for run in found.slice(first):
					run["walked"] = walked
	return found


## The way to the sea for a coast followed in this direction with the land on its right.
static func seaward(along: Vector2i) -> Vector2i:
	return Vector2i(along.y, -along.x)


## Where a point of the map lies on the tile, in the tile's pixels, for a coast that faces `out` and
## passes through `line`. x runs on past 16 from tile to tile; y is 8 on the coastline.
static func onTile(at: Vector2, out: Vector2i, line: Vector2i) -> Vector2:
	return Vector2(at.dot(Vector2(out.y, -out.x)), HALF + (at - Vector2(line)).dot(Vector2(out)))


static func _corner(at: Vector2i, first: Vector2i, second: Vector2i, found: Array[Dictionary]) -> void:
	# Following the coast with the land on the right, a right turn goes round land that sticks out.
	var landSticksOut := second == Vector2i(-first.y, first.x)
	for y in range(at.y - HALF, at.y + HALF):
		var start := at.x - HALF
		var showing := Vector2i.ZERO
		for x in range(at.x - HALF, at.x + HALF):
			var middle := Vector2(x + 0.5, y + 0.5)
			var further := onTile(middle, first, at).y - onTile(middle, second, at).y
			var out := first if is_zero_approx(further) or (further > 0.0) == landSticksOut else second
			if out != showing and x > start:
				_cut(Rect2i(start, y, x - start, 1), showing, at, found)
				start = x
			showing = out
		_cut(Rect2i(start, y, at.x + HALF - start, 1), showing, at, found)


## Adds a rectangle, split where one tile ends and the next begins.
static func _cut(rect: Rect2i, out: Vector2i, line: Vector2i, found: Array[Dictionary]) -> void:
	var axis := 0 if out.x == 0 else 1
	var at := rect.position
	while at[axis] < rect.end[axis]:
		var end := rect.end
		end[axis] = mini(end[axis], at[axis] + TILE - posmod(at[axis], TILE))
		found.append({"rect": Rect2i(at, end - at), "out": out, "line": line})
		at[axis] = end[axis]


static func _addRun(tool: SurfaceTool, run: Dictionary, behind: int) -> void:
	var rect := Rect2(run["rect"])
	var a := onTile(rect.position, run["out"], run["line"])
	var c := onTile(rect.end, run["out"], run["line"])
	var tileStart := Vector2(floorf((a.x + c.x) * 0.5 / TILE) * TILE, 0.0)
	# Just inside the rectangle's own pixels, so rounding cannot reach the next ones.
	var inside := Rect2(a.min(c), (c - a).abs()).grow(-PiecesScript.UV_INSET)
	for share: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := rect.position + rect.size * share
		tool.set_uv(onTile(at, run["out"], run["line"]).clamp(inside.position, inside.end) - tileStart)
		tool.set_uv2(Vector2(behind, 0.0))
		tool.add_vertex(Vector3(at.x, 0.0, at.y) * PiecesScript.PIXEL)
