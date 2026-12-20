## FormationStage - the arena of the formation battle: the sky, a thin 4:3 slab with one
## 3x5 grid per team, the marks on their tiles, and the moving camera.
##
## It takes plain teams and tiles and knows nothing about rules, fighters or menus. A tile is
## `Vector2i(depth, lane)` on one team's own grid: depth 0 is the front row, next to the
## enemy; lane N of one team faces lane N of the other. Lane 0 is the far edge of the board
## and lane 4 the near one.
##
## The look, the orbit and the lean are copied from the arc prototype
## (`battle/arc_prototype/ArcBattlePrototype.gd`), which stays as it is.
##
## Fighters are the scene's: stand them on `tile_position`, sprite up from y = 0. Marks lie
## under y = 0.01, where the arc prototype puts its shadows, and draw before them.

extends Node3D

const NoggThemeScript = preload("res://ui/NoggTheme.gd")
const SKY_SHADER = preload("res://assets/textures/retro_sky_2d.gdshader")

const TEAM_A := 0
const TEAM_B := 1
const DEPTH := 3
const LANES := 5

## One tile is one world unit, about one 32 px sprite at 0.03 units a pixel. Across: a rim,
## three rows, the gap, three rows, a rim (8). Along the lanes: rim, five lanes, rim (6).
const GAP := 1.0
const RIM := 0.5
const BOARD_SIZE := Vector2(DEPTH * 2 + GAP + RIM * 2.0, LANES + RIM * 2.0)
const BOARD_THICKNESS := 0.22
const BOARD_TOP_COLOR := Color(0.30, 0.35, 0.23)
const BOARD_SIDE_COLOR := Color(0.24, 0.20, 0.15)
## Neighbouring tiles alternate between two greens, so rows and lanes can be counted.
const TILE_COLORS := [Color(0.43, 0.50, 0.33), Color(0.375, 0.435, 0.285)]
## Every tile stops this far short of its edge; the darker slab shows through as the seam.
const TILE_INSET := 0.03

## How far the board is turned about the vertical axis: 0 puts the teams straight left and
## right; 45 on the diagonal, team A at the bottom left and team B at the top right.
const BOARD_TURN_DEGREES := 40.0
## The camera's rest pose: how steeply it looks down, how far it stands from its look point,
## and that point on the ground. The point sits well toward the camera from the board's
## centre, which lifts the board clear of the menu at the bottom of the screen.
const CAMERA_PITCH_DEGREES := 36.0
const CAMERA_DISTANCE := 21.5
const CAMERA_TARGET := Vector3(0.0, 0.0, 2.0)
const CAMERA_FOV := 23.0

## The orbit: yaw around CAMERA_TARGET and height, on two layers.
##   - an entrance per battle: a damped spring from ORBIT_ENTRANCE_YAW down to rest, which
##     swings past rest once before settling;
##   - an idle sway that never resolves: noise at two unrelated rates, its amplitude ramping
##     up on the same decay that kills the entrance.
const ORBIT_ENTRANCE_YAW := 38.0
const ORBIT_ENTRANCE_PERIOD := 5.2
const ORBIT_ENTRANCE_DECAY := 0.75
const ORBIT_IDLE_YAW := 14.0
const ORBIT_IDLE_RISE := 0.45
const ORBIT_RATE_SLOW := 0.037
const ORBIT_RATE_FAST := 0.093
const ORBIT_NOISE_SEED := 7

## The lean toward the focus: the look point pans LEAN_PAN of the way to it sideways and
## LEAN_PAN_DEPTH of the way in depth, and the yaw swings up to LEAN_YAW degrees to its side,
## full at LEAN_REACH units off centre. All of it follows on a soft spring that swings a
## touch past and settles.
const LEAN_PAN := 0.3
const LEAN_PAN_DEPTH := 0.12
const LEAN_YAW := 5.0
const LEAN_REACH := 3.0
const LEAN_PERIOD := 1.25
const LEAN_DAMPING := 0.68

## Marks, each told apart by shape as well as colour:
##   reach   a light wash inside a thin frame: can be chosen;
##   aim     a strong fill inside a thick frame: will be hit;
##   active  four corner brackets: the acting fighter's tile.
const MARK_REACH := "reach"
const MARK_AIM := "aim"
const MARK_ACTIVE := "active"
const REACH_COLOR := NoggThemeScript.TEXT_FORECAST
const REACH_FILL_ALPHA := 0.28
const REACH_EDGE := 0.05
const AIM_COLOR := NoggThemeScript.CURSOR
const AIM_FILL_ALPHA := 0.62
const AIM_EDGE := 0.09
const ACTIVE_COLOR := NoggThemeScript.TEXT_PRIMARY
const ACTIVE_EDGE := 0.09
const ACTIVE_ARM := 0.3

## Heights of the flat layers over the slab's top face at y = 0.
const TILE_Y := 0.003
const MARK_Y := 0.006

var orbit_enabled := true

var _camera: Camera3D
## The board's own frame: +x toward team B, +z toward the near lanes.
var _board: Node3D
var _marks: MeshInstance3D
var _orbit_t := 0.0
var _orbit_noise: FastNoiseLite
var _focus: Variant = null
## The lean's spring state: x pan, yaw in degrees, z pan; and its velocities.
var _lean := Vector3.ZERO
var _lean_velocity := Vector3.ZERO


func _init() -> void:
	_orbit_noise = FastNoiseLite.new()
	_orbit_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_orbit_noise.seed = ORBIT_NOISE_SEED
	_orbit_noise.frequency = 1.0
	_build_sky()
	_build_board()
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = CAMERA_FOV
	_camera.near = 1.0
	_camera.current = true
	add_child(_camera)


func _ready() -> void:
	_place_camera()


func _process(delta: float) -> void:
	_orbit_t += delta
	_step_lean(delta)
	_place_camera()


# --- Interface ---------------------------------------------------------------

## The centre of a tile, on the ground, in the stage's space.
func tile_position(team: int, tile: Vector2i) -> Vector3:
	return _board.transform * _tile_centre(team, tile)


## Unit vector from a team's side straight at the other side, along the lanes.
func toward_enemy(team: int) -> Vector3:
	return _board.transform.basis * (Vector3.RIGHT if team == TEAM_A else Vector3.LEFT)


## The tile whose ground is under a screen point: {"team", "tile"}, or {} on the gap, the rim
## or the sky. It looks through sprites: a point on a fighter's body is usually over the tile
## behind it, so test the fighters first where that matters.
func tile_at(screen: Vector2) -> Dictionary:
	var to_board := _board.global_transform.affine_inverse()
	var from := to_board * _camera.project_ray_origin(screen)
	var ray := to_board.basis * _camera.project_ray_normal(screen)
	if ray.y >= -0.0001:
		return {}
	var point := from - ray * (from.y / ray.y)
	var depth := floori(absf(point.x) - GAP * 0.5)
	var lane := floori(point.z + LANES * 0.5)
	if depth < 0 or depth >= DEPTH or lane < 0 or lane >= LANES:
		return {}
	return {"team": TEAM_A if point.x < 0.0 else TEAM_B, "tile": Vector2i(depth, lane)}


## Replaces every mark. Each is {"team", "tile", "kind"}; a tile may carry several kinds, and
## an aimed tile hides its reach mark. An empty array clears them.
func set_marks(marks: Array) -> void:
	var aimed := {}
	for mark: Dictionary in marks:
		if str(mark["kind"]) == MARK_AIM:
			aimed[[int(mark["team"]), mark["tile"]]] = true
	var tool := _begin_flat()
	var drawn := false
	for kind: String in [MARK_REACH, MARK_AIM, MARK_ACTIVE]:
		for mark: Dictionary in marks:
			if str(mark["kind"]) != kind:
				continue
			if kind == MARK_REACH and aimed.has([int(mark["team"]), mark["tile"]]):
				continue
			_add_mark(tool, _tile_rect(int(mark["team"]), mark["tile"]), kind)
			drawn = true
	for mark: Dictionary in marks:
		if not str(mark["kind"]) in [MARK_REACH, MARK_AIM, MARK_ACTIVE]:
			push_error("FormationStage: unknown mark kind '%s'" % mark["kind"])
	_marks.mesh = tool.commit() if drawn else null


func camera() -> Camera3D:
	return _camera


## The point the camera leans toward, as a Vector3 in the stage's space, or null for none.
func set_focus(point: Variant) -> void:
	_focus = point


## Plays the entrance again, for a new battle.
func restart_orbit() -> void:
	_orbit_t = 0.0


# --- Camera ------------------------------------------------------------------

## The orbit at clock `t` seconds: x is the yaw in degrees, y the rise in world units.
func orbit_pose(t: float) -> Vector2:
	var fade := exp(-ORBIT_ENTRANCE_DECAY * t)
	var entrance := ORBIT_ENTRANCE_YAW * fade * cos(TAU / ORBIT_ENTRANCE_PERIOD * t)
	var idle_ramp := 1.0 - fade
	var slow := _orbit_noise.get_noise_1d(t * ORBIT_RATE_SLOW)
	var fast := _orbit_noise.get_noise_1d(1000.0 + t * ORBIT_RATE_FAST)
	var sway := (slow * 1.35 + fast * 0.65) * 0.5
	var rise_noise := _orbit_noise.get_noise_1d(5000.0 + t * ORBIT_RATE_SLOW)
	return Vector2(entrance + ORBIT_IDLE_YAW * idle_ramp * sway,
		ORBIT_IDLE_RISE * idle_ramp * rise_noise)


## The lean's resting value for a focus point: x pan, yaw in degrees, z pan.
static func lean_goal(focus: Variant) -> Vector3:
	if focus == null:
		return Vector3.ZERO
	# Measured from the board's centre, not the look point, so the middle of the board is
	# the neutral focus.
	var point := focus as Vector3
	return Vector3(point.x * LEAN_PAN, LEAN_YAW * clampf(point.x / LEAN_REACH, -1.0, 1.0),
		point.z * LEAN_PAN_DEPTH)


func _place_camera() -> void:
	pose_camera(orbit_pose(_orbit_t) if orbit_enabled else Vector2.ZERO, _lean)


## Puts the camera at an orbit pose and a lean. `_process` calls it every frame; with
## processing off, a check can hold any pose.
func pose_camera(pose: Vector2, lean: Vector3) -> void:
	var pitch := deg_to_rad(CAMERA_PITCH_DEGREES)
	var look := CAMERA_TARGET + Vector3(lean.x, 0.0, lean.z)
	var offset := (Vector3(0.0, sin(pitch), cos(pitch)) * CAMERA_DISTANCE).rotated(
		Vector3.UP, deg_to_rad(pose.x + lean.y))
	offset.y += pose.y
	_camera.transform = Transform3D(Basis(), look + offset).looking_at(look, Vector3.UP)


func _step_lean(delta: float) -> void:
	var stiffness := pow(TAU / LEAN_PERIOD, 2.0)
	var friction := 2.0 * LEAN_DAMPING * sqrt(stiffness)
	var goal := lean_goal(_focus)
	# Semi-implicit Euler in small steps, so a long frame cannot blow the spring up.
	var steps := maxi(1, ceili(delta / 0.01))
	var h := delta / float(steps)
	for i in steps:
		_lean_velocity += ((goal - _lean) * stiffness - _lean_velocity * friction) * h
		_lean += _lean_velocity * h


# --- Building ----------------------------------------------------------------

func _build_sky() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Sky"
	layer.layer = -1
	add_child(layer)
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	sky.material = material
	layer.add_child(sky)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.name = "Environment"
	world_environment.environment = environment
	add_child(world_environment)


func _build_board() -> void:
	_board = Node3D.new()
	_board.name = "Board"
	_board.rotation.y = deg_to_rad(BOARD_TURN_DEGREES)
	add_child(_board)

	# The body, with its top face at y = 0, and a separate top so the edge reads as a slab
	# rather than a flat sheet.
	var body := MeshInstance3D.new()
	body.name = "Body"
	var box := BoxMesh.new()
	box.size = Vector3(BOARD_SIZE.x, BOARD_THICKNESS, BOARD_SIZE.y)
	body.mesh = box
	body.position.y = -BOARD_THICKNESS * 0.5
	body.material_override = _flat_material()
	(body.material_override as StandardMaterial3D).albedo_color = BOARD_SIDE_COLOR
	_board.add_child(body)

	var tool := _begin_flat()
	_add_rect(tool, Rect2(-BOARD_SIZE * 0.5, BOARD_SIZE), BOARD_TOP_COLOR, TILE_Y * 0.5)
	for team in [TEAM_A, TEAM_B]:
		for depth in DEPTH:
			for lane in LANES:
				_add_rect(tool, _tile_rect(team, Vector2i(depth, lane)),
					TILE_COLORS[(depth + lane) % 2], TILE_Y)
	var top := MeshInstance3D.new()
	top.name = "Top"
	top.mesh = tool.commit()
	top.material_override = _flat_material()
	_board.add_child(top)

	_marks = MeshInstance3D.new()
	_marks.name = "Marks"
	var material := _flat_material()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Before the fighters' shadows, which are see-through too.
	material.render_priority = -1
	_marks.material_override = material
	_board.add_child(_marks)


## A tile's centre in the board's own frame.
func _tile_centre(team: int, tile: Vector2i) -> Vector3:
	var side := -1.0 if team == TEAM_A else 1.0
	return Vector3(side * (GAP * 0.5 + 0.5 + tile.x), 0.0, tile.y - (LANES - 1) * 0.5)


## The drawn part of a tile in the board's own frame, as x and z.
func _tile_rect(team: int, tile: Vector2i) -> Rect2:
	var centre := _tile_centre(team, tile)
	return Rect2(centre.x - 0.5, centre.z - 0.5, 1.0, 1.0).grow(-TILE_INSET)


func _add_mark(tool: SurfaceTool, rect: Rect2, kind: String) -> void:
	match kind:
		MARK_REACH:
			_add_rect(tool, rect.grow(-REACH_EDGE), Color(REACH_COLOR, REACH_FILL_ALPHA), MARK_Y)
			_add_frame(tool, rect, REACH_EDGE, REACH_COLOR)
		MARK_AIM:
			_add_rect(tool, rect.grow(-AIM_EDGE), Color(AIM_COLOR, AIM_FILL_ALPHA), MARK_Y)
			_add_frame(tool, rect, AIM_EDGE, AIM_COLOR)
		MARK_ACTIVE:
			var arm := ACTIVE_ARM
			var edge := ACTIVE_EDGE
			for right in [false, true]:
				for near in [false, true]:
					var x := rect.end.x - arm if right else rect.position.x
					var z := rect.end.y - edge if near else rect.position.y
					_add_rect(tool, Rect2(x, z, arm, edge), ACTIVE_COLOR, MARK_Y + 0.001)
					x = rect.end.x - edge if right else rect.position.x
					z = rect.end.y - arm if near else rect.position.y + edge
					_add_rect(tool, Rect2(x, z, edge, arm - edge), ACTIVE_COLOR, MARK_Y + 0.001)


## Four strips along the inside of `rect` that do not overlap.
func _add_frame(tool: SurfaceTool, rect: Rect2, edge: float, color: Color) -> void:
	var inner := rect.size.y - edge * 2.0
	_add_rect(tool, Rect2(rect.position, Vector2(rect.size.x, edge)), color, MARK_Y)
	_add_rect(tool, Rect2(rect.position.x, rect.end.y - edge, rect.size.x, edge), color, MARK_Y)
	_add_rect(tool, Rect2(rect.position.x, rect.position.y + edge, edge, inner), color, MARK_Y)
	_add_rect(tool, Rect2(rect.end.x - edge, rect.position.y + edge, edge, inner), color, MARK_Y)


static func _begin_flat() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


## A flat rectangle facing up: `rect` is x and z in the board's frame.
static func _add_rect(tool: SurfaceTool, rect: Rect2, color: Color, y: float) -> void:
	var a := Vector3(rect.position.x, y, rect.position.y)
	var b := Vector3(rect.end.x, y, rect.position.y)
	var c := Vector3(rect.end.x, y, rect.end.y)
	var d := Vector3(rect.position.x, y, rect.end.y)
	for corner: Vector3 in [a, b, c, a, c, d]:
		tool.set_color(color)
		tool.add_vertex(corner)


static func _flat_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	return material
