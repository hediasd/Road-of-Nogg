## FormationStage - the arena of the formation battle: the sky, a thin 4:3 slab with one
## 3x5 grid per team, the marks on their tiles, and the moving camera.
##
## It takes plain teams and tiles and knows nothing about rules, fighters or menus. A tile is
## `Vector2i(depth, lane)` on one team's own grid: depth 0 is the front row, next to the
## enemy; lane N of one team faces lane N of the other. Lane 0 is the far edge of the board
## and lane 4 the near one.
##
## The look, the orbit and the lean are copied from the arc prototype
## (`battle/arc_prototype/ArcBattlePrototype.gd`), which stays as it is. The camera is this
## stage's own: it keeps what the scene names in view and comes close (see `set_frame`).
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
## The camera looks down CAMERA_PITCH_DEGREES through a CAMERA_FOV lens. It does not stand
## still: the scene names the tiles that matter now and the screen box they must fit in (see
## `set_frame`), and the camera comes as close as that box allows, but never closer than
## `closest` units from its look point. A 32 px sprite is then about 1700 / distance pixels
## wide at 1280x720. Look point and distance follow on a spring, nearly critically damped so
## a zoom never swings past the box. The fit is redone every frame at the camera's yaw, so the
## orbit and the lean can turn it without losing a tile.
const CAMERA_PITCH_DEGREES := 36.0
const CAMERA_FOV := 23.0
const CAMERA_CLOSEST := 13.5
const FRAME_PERIOD := 1.0
const FRAME_DAMPING := 0.9
## How far above a framed tile its fighter's head, and the number over it, must stay in view.
## A taller fighter's framed tile says so, in `head`: its height and NUMBER_ROOM.
const HEAD_ROOM := 1.2
const NUMBER_ROOM := 0.24
## The fit keeps this fraction of the screen's height clear inside the box, so the camera's
## lag behind the turning orbit and lean never carries a framed point out of it.
const FRAME_SLACK := 0.01

## With `orthogonal`, nothing gets smaller with distance, and the camera's distance only says
## how much it shows. It then comes no closer than ORTHOGONAL_HEIGHT units from the top of the
## screen to the bottom, and shows a sprite's pixel, ART_PIXEL units large, as a whole number
## of screen pixels: 4 at 1280x720 from the closest. The number falls when the framed points
## need the room, and rises only for a new framing, so the orbit never makes it flicker.
const ORTHOGONAL_HEIGHT := 5.4
const ART_PIXEL := 0.03
## How far back the camera stands then, so nothing on the board is behind it.
const ORTHOGONAL_BACK := 30.0

## The orbit: yaw around the look point and a slight tilt, on two layers.
##   - an entrance per battle: a damped spring from ORBIT_ENTRANCE_YAW down to rest, which
##     swings past rest once before settling;
##   - an idle sway that never resolves: noise at two unrelated rates, its amplitude ramping
##     up on the same decay that kills the entrance.
## The tilt, in degrees of pitch, is the arc prototype's rise of the camera, made independent
## of the distance so the framing can fit it.
const ORBIT_ENTRANCE_YAW := 38.0
const ORBIT_ENTRANCE_PERIOD := 5.2
const ORBIT_ENTRANCE_DECAY := 0.75
const ORBIT_IDLE_YAW := 14.0
const ORBIT_IDLE_TILT := 1.0
const ORBIT_RATE_SLOW := 0.037
const ORBIT_RATE_FAST := 0.093
const ORBIT_NOISE_SEED := 7

## The lean toward the focus: the yaw swings up to LEAN_YAW degrees to its side, full at
## LEAN_REACH units off centre, on a soft spring that swings a touch past and settles. The
## arc prototype's lean also pans toward the focus; here the framing does the panning.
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
## The nearest the camera comes to its look point; checks set it to render other distances.
var closest := CAMERA_CLOSEST

## Whether the camera is without perspective.
var orthogonal := false:
	set(value):
		orthogonal = value
		_art_scale = 0
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL if value else Camera3D.PROJECTION_PERSPECTIVE

var _camera: Camera3D
## Screen pixels to a sprite's pixel in the present framing, when orthogonal. 0: not chosen.
var _art_scale := 0
## The board's own frame: +x toward team B, +z toward the near lanes.
var _board: Node3D
var _marks: MeshInstance3D
var _orbit_t := 0.0
var _orbit_noise: FastNoiseLite
var _focus: Variant = null
## The lean's spring: yaw in degrees, and its velocity.
var _lean := 0.0
var _lean_velocity := 0.0
## What the camera keeps in view: points in the stage's space and a box in screen pixels (an
## empty box is the whole screen).
var _frame_points := PackedVector3Array()
var _frame_box := Rect2()
## The framing's spring: look point on the ground and distance, and their velocities. Not yet
## placed until the first frame.
var _look := Vector3.ZERO
var _look_velocity := Vector3.ZERO
var _distance := 0.0
var _distance_velocity := 0.0
var _placed := false


func _init() -> void:
	_orbit_noise = FastNoiseLite.new()
	_orbit_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_orbit_noise.seed = ORBIT_NOISE_SEED
	_orbit_noise.frequency = 1.0
	_build_sky()
	_build_board()
	set_frame([], Rect2())
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = CAMERA_FOV
	_camera.near = 1.0
	_camera.current = true
	add_child(_camera)


func _ready() -> void:
	_process(0.0)


func _process(delta: float) -> void:
	_orbit_t += delta
	_step_lean(delta)
	var pose := orbit_pose(_orbit_t) if orbit_enabled else Vector2.ZERO
	var goal := frame_goal(pose.x + _lean, CAMERA_PITCH_DEGREES + pose.y)
	_step_frame(delta, goal)
	place_camera(pose.x + _lean, CAMERA_PITCH_DEGREES + pose.y, _look, _distance)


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


## What the camera keeps in view: tiles as {"team", "tile"} (an empty array is the whole
## board), each with its fighter's head above it (HEAD_ROOM, or the tile's own "head"), inside `box` in screen pixels (an empty box
## is the whole screen). The camera glides to the new framing.
func set_frame(tiles: Array, box: Rect2) -> void:
	var framed := tiles
	if framed.is_empty():
		framed = []
		for team in [TEAM_A, TEAM_B]:
			for depth in DEPTH:
				for lane in LANES:
					framed.append({"team": team, "tile": Vector2i(depth, lane)})
	var points := PackedVector3Array()
	for entry: Dictionary in framed:
		var team := int(entry["team"])
		var rect := _tile_rect(team, entry["tile"])
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)]:
			points.append(_board.transform * Vector3(corner.x, 0.0, corner.y))
		points.append(tile_position(team, entry["tile"]) + Vector3.UP * float(entry.get("head", HEAD_ROOM)))
	if points != _frame_points or box != _frame_box:
		_art_scale = 0
	_frame_points = points
	_frame_box = box


## Jumps the camera to its framing and lean at once, as if they had long settled.
func snap() -> void:
	_lean = lean_goal(_focus)
	_lean_velocity = 0.0
	_placed = false
	_process(0.0)


## Plays the entrance again, for a new battle.
func restart_orbit() -> void:
	_orbit_t = 0.0


# --- Camera ------------------------------------------------------------------

## The orbit at clock `t` seconds: x is the yaw in degrees, y the tilt in degrees of pitch.
func orbit_pose(t: float) -> Vector2:
	var fade := exp(-ORBIT_ENTRANCE_DECAY * t)
	var entrance := ORBIT_ENTRANCE_YAW * fade * cos(TAU / ORBIT_ENTRANCE_PERIOD * t)
	var idle_ramp := 1.0 - fade
	var slow := _orbit_noise.get_noise_1d(t * ORBIT_RATE_SLOW)
	var fast := _orbit_noise.get_noise_1d(1000.0 + t * ORBIT_RATE_FAST)
	var sway := (slow * 1.35 + fast * 0.65) * 0.5
	var tilt_noise := _orbit_noise.get_noise_1d(5000.0 + t * ORBIT_RATE_SLOW)
	return Vector2(entrance + ORBIT_IDLE_YAW * idle_ramp * sway,
		ORBIT_IDLE_TILT * idle_ramp * tilt_noise)


## The lean's resting yaw, in degrees, for a focus point.
static func lean_goal(focus: Variant) -> float:
	if focus == null:
		return 0.0
	# Measured from the board's centre, so the middle of the board is the neutral focus.
	return LEAN_YAW * clampf((focus as Vector3).x / LEAN_REACH, -1.0, 1.0)


## Puts the camera `distance` units from `look`, turned `yaw` degrees and looking down
## `pitch` degrees. `_process` calls it every frame; with processing off, a check can hold
## any pose.
func place_camera(yaw: float, pitch: float, look: Vector3, distance: float) -> void:
	var basis := view_basis(yaw, pitch)
	_camera.transform = Transform3D(basis, look + basis.z * (ORTHOGONAL_BACK if orthogonal else distance))
	if orthogonal:
		_camera.size = distance * 2.0 * tan(deg_to_rad(CAMERA_FOV) * 0.5)


## Holds the camera at an orbit pose and a lean yaw, settled on the framing.
func hold(pose: Vector2, lean_yaw: float) -> void:
	var goal := frame_goal(pose.x + lean_yaw, CAMERA_PITCH_DEGREES + pose.y)
	_look = goal["look"]
	_distance = goal["distance"]
	_look_velocity = Vector3.ZERO
	_distance_velocity = 0.0
	_placed = true
	place_camera(pose.x + lean_yaw, CAMERA_PITCH_DEGREES + pose.y, _look, _distance)


## The camera's axes for a yaw and a pitch: x right, y up, z back toward the camera.
static func view_basis(yaw: float, pitch: float) -> Basis:
	var p := deg_to_rad(pitch)
	var back := Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	return Basis.looking_at(-back, Vector3.UP)


## Where the camera stands to show the framed points inside the framed box at a yaw and a
## pitch: {"look": Vector3 on the ground, "distance": float}.
##
## With the camera's turn fixed, a point stays inside the box's columns exactly when the
## camera's sideways offset lies in an interval whose ends both move linearly as the camera
## steps forward, at the same rate for every point; the same holds for rows and the upward
## offset. So all points fit exactly while the narrowest interval is still open, which gives
## the closest step in closed form, and the camera takes each interval's middle, which centres
## the points in the box. The distance to the look point is linear in the step too, so
## `closest` is kept by stepping back the exact amount.
func frame_goal(yaw: float, pitch: float) -> Dictionary:
	var basis := view_basis(yaw, pitch)
	var view := _view_size()
	var box := (_frame_box if _frame_box.has_area() else Rect2(Vector2.ZERO, view)).grow(
		-FRAME_SLACK * view.y)
	var tan_v := tan(deg_to_rad(CAMERA_FOV) * 0.5)
	var tan_h := tan_v * view.x / view.y
	# The box as bounds on x / depth and y / depth.
	var x0 := (box.position.x / view.x * 2.0 - 1.0) * tan_h
	var x1 := (box.end.x / view.x * 2.0 - 1.0) * tan_h
	var y0 := (1.0 - box.end.y / view.y * 2.0) * tan_v
	var y1 := (1.0 - box.position.y / view.y * 2.0) * tan_v
	if orthogonal:
		return _orthogonal_goal(basis, view, Vector2(x0, x1), Vector2(y0, y1))
	# For a camera at the stage's origin, stepped `s` forward: the sideways offset must lie in
	# [low_x + x1 s, high_x + x0 s], the upward one in [low_y + y1 s, high_y + y0 s].
	var to_view := basis.transposed()
	var low_x := -INF
	var high_x := INF
	var low_y := -INF
	var high_y := INF
	var nearest := INF
	for point in _frame_points:
		var q := to_view * point
		var depth := -q.z
		low_x = maxf(low_x, q.x - x1 * depth)
		high_x = minf(high_x, q.x - x0 * depth)
		low_y = maxf(low_y, q.y - y1 * depth)
		high_y = minf(high_y, q.y - y0 * depth)
		nearest = minf(nearest, depth)
	var step := minf(nearest - _camera.near - 0.5,
		minf((high_x - low_x) / (x1 - x0), (high_y - low_y) / (y1 - y0)))
	var at_step := func(s: float) -> Vector3:
		return basis * Vector3((low_x + high_x + (x1 + x0) * s) * 0.5,
			(low_y + high_y + (y1 + y0) * s) * 0.5, -s)
	var forward := -basis.z
	var camera_at: Vector3 = at_step.call(step)
	var distance := -camera_at.y / forward.y
	if distance < closest:
		var back: Vector3 = at_step.call(step - 1.0)
		step -= (closest - distance) / (-back.y / forward.y - distance)
		camera_at = at_step.call(step)
		distance = -camera_at.y / forward.y
	return {"look": camera_at + forward * distance, "distance": distance}


## `frame_goal` without perspective. The camera shows at every depth what the lens would show
## `distance` units away, so `across` and `up`, the box's bounds at one unit, grow with it.
func _orthogonal_goal(basis: Basis, view: Vector2, across: Vector2, up: Vector2) -> Dictionary:
	var to_view := basis.transposed()
	var low := Vector2(INF, INF)
	var high := -low
	for point in _frame_points:
		var q := to_view * point
		low = low.min(Vector2(q.x, q.y))
		high = high.max(Vector2(q.x, q.y))
	var tall := 2.0 * tan(deg_to_rad(CAMERA_FOV) * 0.5)
	var needed := maxf((high.x - low.x) / (across.y - across.x), (high.y - low.y) / (up.y - up.x)) * tall
	var fits := maxi(1, floori(view.y * ART_PIXEL / maxf(needed, ORTHOGONAL_HEIGHT) + 0.001))
	_art_scale = fits if _art_scale == 0 else mini(_art_scale, fits)
	var distance := view.y * ART_PIXEL / _art_scale / tall
	var middle := (low + high - Vector2(across.x + across.y, up.x + up.y) * distance) * 0.5
	var camera_at := basis * Vector3(middle.x, middle.y, 0.0)
	return {"look": camera_at + basis.z * (-camera_at.y / basis.z.y), "distance": distance}


func _view_size() -> Vector2:
	if not is_inside_tree():
		return Vector2(1280.0, 720.0)
	return get_viewport().get_visible_rect().size


func _step_frame(delta: float, goal: Dictionary) -> void:
	if not _placed:
		_look = goal["look"]
		_distance = goal["distance"]
		_placed = true
		return
	var stiffness := pow(TAU / FRAME_PERIOD, 2.0)
	var friction := 2.0 * FRAME_DAMPING * sqrt(stiffness)
	var steps := maxi(1, ceili(delta / 0.01))
	var h := delta / float(steps)
	for i in steps:
		_look_velocity += ((goal["look"] as Vector3 - _look) * stiffness - _look_velocity * friction) * h
		_look += _look_velocity * h
		_distance_velocity += ((float(goal["distance"]) - _distance) * stiffness
			- _distance_velocity * friction) * h
		_distance += _distance_velocity * h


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
