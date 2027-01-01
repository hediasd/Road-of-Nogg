## The world map screen, the scene the game opens on: the map and nothing else.
##
## Loads the `world_map` region, sets the shared map scene up with it, and stands the path, the level
## buttons, the buildings, the plants and the mountains on top. Waves run up its coast. Clouds drift over it and
## their shadows fall on it.
##
## THE ROUND EARTH. It opens low over the map, looking at a round horizon with a sky above it. As the
## camera tilts up the ground flattens, until from above it is the plain flat map. Every number of that
## is in `data/worldmap/view.json` (`WorldMapView`), and the Lab can change each one while you look.
##
## MOUSE. Hold the left button to drag the ground along with the pointer. Hold the right one to turn
## (sideways) and tilt (up and down). The wheel zooms. The camera looks at a point of the map, which
## never leaves it, so the map cannot be lost.
##
## BATTLES. A click on a level button whose layout entry has a PLANE opens a formation battle on that
## ground. The battle lies over the map, which rests unseen and is as it was when the player comes back.

extends Node

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const FramingCatalog = preload("res://worldmap/WorldMapFramingCatalog.gd")
const RegionCatalog = preload("res://worldmap/WorldMapRegionCatalog.gd")
const PiecesScript = preload("res://worldmap/WorldMapPieces.gd")
const CoastScript = preload("res://worldmap/WorldMapCoast.gd")
const View = preload("res://worldmap/WorldMapView.gd")
const Bend = preload("res://worldmap/WorldMapBend.gd")
const RoundSkyScript = preload("res://worldmap/WorldMapRoundSky.gd")
const BLUR_SHADER = preload("res://assets/shaders/worldmap_blur.gdshader")
const BATTLE := "res://scenes/FormationBattle.tscn"

const REGION := "world_map"
## The framing that fits a small region whole, seen from higher up so that all of this one shows,
## with the fog pushed back to match.
const FRAMING_PRESET := FramingCatalog.FIT
const FRAMING_OVERRIDES := {
	Uniforms.K_HEIGHT: 30.0,
	Uniforms.K_FOG_START: 9.0,
	Uniforms.K_FOG_END: 52.0,
}
## How far the camera may be from the point it looks at, in walk tiles, with the flat view's lens.
const DISTANCE_RANGE := Vector2(9.0, 48.0)
const ZOOM_STEP := 0.88
const TURN_PER_PIXEL := 0.006
const TILT_PER_PIXEL := 0.25
## Zooming in goes through the clouds: they thin out between these camera heights, the lower one
## still above them, and only their shadows are left.
const CLOUDS_FADE := Vector2(7.5, 14.0)
## The ground reaches this far past the map. On the round earth its edge comes first; on a flat one
## looked at from very low, the sky's haze takes over there.
const GROUND_REACH := 200.0

## A press that moves further than this many window pixels before it ends is a drag, not a click.
const CLICK_SLACK := 6.0
## How far from its centre a level button can be clicked, in walk tiles: the disc's 4 map pixels and
## one more all around.
const BUTTON_REACH := 5.0 / 16.0
## The flat view's haze draws nearer as the camera tilts up, but no further than at this tilt.
const HAZE_UNTIL := 80.0
## The window height a view's blur is told for.
const BLUR_WINDOW := 720.0

## The mouse moved the camera. The Lab's controls follow it.
signal looked

## How the map is looked at, a `WorldMapView`. Change it through `setView`.
var view := {}
## The path, the level buttons and the buildings. Null when the region could not be loaded.
var pieces: PiecesScript
## The waves. Null with it.
var coast: CoastScript

## The framing the view started from, and what the mouse has made of it.
var _framing := {}
var _focus := Vector2.ZERO
var _yaw := 0.0
var _pitch := 60.0
var _distance := 30.0
## How far along the camera is from the flat map, 0, to the round earth, 1.
var _roundness := 0.0
## The distance again, for the lens the tilt has given the camera.
var _reach := 30.0
## Where the camera is, and how the ground bends away from it.
var _bend := Bend.new()
var _roundSky: RoundSkyScript
var _blur := ShaderMaterial.new()
## The ground point the left button holds.
var _held := Vector2.ZERO
## Whether the left button went down on the map and is still held, where in the window, and whether
## it has dragged the map since. A press that ended a battle is not the map's.
var _holding := false
var _pressedAt := Vector2.ZERO
var _dragged := false
## The ground of the battle each level button opens, by its layout ID; one that opens none is absent.
var _planes := {}
## The battle lying over the map, or null.
var _battle: Node

@onready var _viewport: SubViewport = $World
@onready var _display: TextureRect = $Display
@onready var _ground: WorldMapGround = $World/WorldMap/Ground
@onready var _props: WorldMapProps = $World/WorldMap/Props
@onready var _camera: WorldMapCameraRig = $World/WorldMap/Camera
@onready var _clouds: WorldMapClouds = $World/WorldMap/Clouds
@onready var _sky: WorldMapSky = $World/WorldMap/Camera/Sky


func _ready() -> void:
	_display.texture = _viewport.get_texture()
	_camera.current = true
	_blur.shader = BLUR_SHADER
	view = View.game()
	if view.is_empty():
		push_error("The world map cannot be shown: %s has a mistake." % View.FILE)
		return
	var region := RegionCatalog.loadRegion(REGION)
	if region.is_empty():
		push_error("The world map cannot be shown: region '%s' did not load." % REGION)
		return
	var framing := defaultFraming()
	var props := _props.rebuild(region["texture"], REGION, str(framing[Uniforms.K_BILLBOARD]))
	_ground.configure(region["tiles"], props["ground"], framing, region["fog_color"], region["void_color"],
		Bend.groundMesh(region["tiles"], GROUND_REACH))
	# The shader lowers the ground, which Godot's culling does not know about.
	_ground.extra_cull_margin = GROUND_REACH * GROUND_REACH
	_clouds.configure(region["map_px"], framing)
	_ground.configureCloudShadows(region["map_px"], str(framing[Uniforms.K_CLOUDS]))
	pieces = PiecesScript.new()
	pieces.name = "Pieces"
	$World/WorldMap.add_child(pieces)
	pieces.build(region["pieces"])
	for button: Dictionary in region["pieces"]["buttons"]:
		if button["plane"] != "":
			_planes[button["id"]] = button["plane"]
	coast = CoastScript.new()
	coast.name = "Coast"
	$World/WorldMap.add_child(coast)
	coast.build(region["pieces"]["coast"])
	_roundSky = RoundSkyScript.new()
	_camera.add_child(_roundSky)
	setView(view)
	get_viewport().size_changed.connect(_applyView)


func defaultFraming() -> Dictionary:
	var framing := Uniforms.completeForRegion(FramingCatalog.framingFor(FRAMING_PRESET),
		RegionCatalog.fogColorFor(REGION), RegionCatalog.voidColorFor(REGION))
	framing.merge(FRAMING_OVERRIDES, true)
	return framing


## Shows the map the way a whole `WorldMapView` says, its camera included.
func setView(settings: Dictionary) -> void:
	view = settings
	_framing = defaultFraming()
	_framing.merge({
		Uniforms.K_FOV: float(view["flat_lens"]),
		Uniforms.K_RENDER_SCALE: float(view["render_scale"]),
		Uniforms.K_FOG_START: float(view["flat_haze_start"]),
		Uniforms.K_FOG_END: float(view["flat_haze_end"]),
		Uniforms.K_TIME_OF_DAY: float(view["time"]),
		Uniforms.K_LIGHT_TINT: float(view["light"]),
		Uniforms.K_CLOUD_OPACITY: float(view["map_clouds"]),
		Uniforms.K_CLOUD_SHADOW: float(view["cloud_shadows"]),
	}, true)
	_focus = Vector2(view["focus_x"], view["focus_y"])
	_yaw = deg_to_rad(view["turn"])
	_pitch = float(view["tilt"])
	_distance = float(view["distance"])
	_applyView()


## Where the camera is now, in a view's own settings.
func cameraSettings() -> Dictionary:
	return {"tilt": _pitch, "turn": rad_to_deg(_yaw), "distance": _distance, "focus_x": _focus.x, "focus_y": _focus.y}


## How the ground bends away from the camera now.
func bend() -> Bend:
	return _bend


## Shows the map in this framing with `focus`, a point on the ground in walk tiles, at the centre,
## and the camera facing north. Light and haze are the framing's; how round the earth is at its tilt
## is still the view's.
func setFraming(framing: Dictionary, focus: Vector2) -> void:
	_framing = framing
	_focus = focus
	_yaw = 0.0
	_pitch = float(framing[Uniforms.K_PITCH])
	_distance = float(framing[Uniforms.K_HEIGHT]) / sin(deg_to_rad(_pitch))
	_applyView()


## The ground point, in walk tiles, under a point of the window, or `Vector2.INF` where the sky is.
func groundAt(point: Vector2) -> Vector2:
	var shown := _display.get_global_rect()
	var buffer := Vector2(_viewport.size)
	var scale := minf(shown.size.x / buffer.x, shown.size.y / buffer.y)
	var inside := (point - shown.get_center()) / scale + buffer * 0.5
	return _bend.hit(_camera.project_ray_normal(inside))


## The level button under a point of the window that opens a battle, by its layout ID, or "".
func battleButtonAt(point: Vector2) -> String:
	var ground := groundAt(point)
	for id: String in _planes:
		var at: Vector3 = pieces.button(id).position
		if ground.distance_to(Vector2(at.x, at.z)) <= BUTTON_REACH:
			return id
	return ""


## Opens the battle of a level button over the map.
func openBattle(id: String) -> void:
	if _battle != null or not _planes.has(id):
		return
	_battle = (load(BATTLE) as PackedScene).instantiate()
	_battle.plane = _planes[id]
	_battle.embedded = true
	_battle.left.connect(_closeBattle)
	_showMap(false)
	add_child(_battle)


func _closeBattle() -> void:
	_battle.queue_free()
	_battle = null
	_showMap(true)


## The map is not drawn while a battle covers it.
func _showMap(shown: bool) -> void:
	_display.visible = shown
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(_delta: float) -> void:
	if pieces == null or _battle != null:
		return
	# The wind moves the clouds every frame, and their shadows with them.
	_ground.setCloudField(_clouds.field())


func _unhandled_input(event: InputEvent) -> void:
	if pieces == null or _battle != null:
		return
	var button := event as InputEventMouseButton
	if button != null and not button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		var id := battleButtonAt(button.position) if _holding and not _dragged else ""
		_holding = false
		if id != "" and id == battleButtonAt(_pressedAt):
			get_viewport().set_input_as_handled()
			openBattle(id)
		return
	if button != null and button.pressed:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_held = groundAt(button.position)
				_pressedAt = button.position
				_holding = true
				_dragged = false
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(1.0 / ZOOM_STEP)
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	if motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw = wrapf(_yaw - motion.relative.x * TURN_PER_PIXEL, -PI, PI)
		var lowest := float(view["lowest_tilt"])
		_pitch = clampf(_pitch + motion.relative.y * -TILT_PER_PIXEL, lowest, maxf(lowest, float(view["highest_tilt"])))
		_applyView()
		_held = groundAt(motion.position)
		looked.emit()
	elif motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if not _holding:
			return
		# A hand that shakes while it clicks must not move the map.
		_dragged = _dragged or motion.position.distance_to(_pressedAt) > CLICK_SLACK
		if not _dragged:
			return
		var under := groundAt(motion.position)
		if not _held.is_finite():
			_held = under
		# The sky cannot be pulled. The ground is taken up again when the pointer is back on it.
		if not under.is_finite():
			return
		var map := _ground.regionRect()
		_focus = (_focus + _held - under).clamp(map.position, map.end)
		_placeCamera()
		looked.emit()
	else:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if battleButtonAt(motion.position) != ""
			else Input.CURSOR_ARROW)


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, DISTANCE_RANGE.x, DISTANCE_RANGE.y)
	_applyView()
	looked.emit()


## Makes the framing of the present tilt and distance, and shows it.
func _applyView() -> void:
	var framing := _framing.duplicate()
	var pitch := deg_to_rad(_pitch)
	_roundness = View.roundness(view, _pitch)
	var flatLens := float(_framing[Uniforms.K_FOV])
	var lens := lerpf(flatLens, float(view["lens"]), _roundness)
	# A wider lens comes as much closer, so the map keeps its size in the picture.
	_reach = _distance * tan(deg_to_rad(flatLens) * 0.5) / tan(deg_to_rad(lens) * 0.5)
	var height := _reach * sin(pitch)
	framing[Uniforms.K_FOV] = lens
	framing[Uniforms.K_PITCH] = _pitch
	framing[Uniforms.K_HEIGHT] = height
	_bend.k = lerpf(float(_framing[Uniforms.K_CURVATURE]), float(view["bend"]) * View.BEND_UNIT, _roundness)
	_bend.arc = float(view["arc"]) * _roundness
	framing[Uniforms.K_CURVATURE] = _bend.k
	_bendFromCamera()
	# The haze keeps its place in the picture: it grows and shrinks with the distance along the ground.
	# From nearly straight above there is next to no distance ahead, and it would cover half the map.
	var ahead := height / tan(minf(pitch, deg_to_rad(HAZE_UNTIL)))
	var aheadAtStart := float(_framing[Uniforms.K_HEIGHT]) / tan(deg_to_rad(float(_framing[Uniforms.K_PITCH])))
	for key: String in [Uniforms.K_FOG_START, Uniforms.K_FOG_END]:
		framing[key] = float(_framing[key]) * ahead / aheadAtStart
	# On the round earth it goes by how far the horizon is instead.
	if _roundness > 0.0:
		var edge := minf(_bend.edgeDistance(), GROUND_REACH)
		framing[Uniforms.K_FOG_START] = lerpf(framing[Uniforms.K_FOG_START], float(view["haze_start"]) * edge, _roundness)
		framing[Uniforms.K_FOG_END] = lerpf(framing[Uniforms.K_FOG_END], float(view["haze_end"]) * edge, _roundness)
		framing[Uniforms.K_FOG_CURVE] = lerpf(framing[Uniforms.K_FOG_CURVE], float(view["haze_curve"]), _roundness)
		framing[Uniforms.K_FOG_COLOR] = (framing[Uniforms.K_FOG_COLOR] as Color).lerp(Color(view["haze_color"]), _roundness)
	framing[Uniforms.K_CLOUD_OPACITY] = lerpf(float(_framing[Uniforms.K_CLOUD_OPACITY]), float(view["map_clouds_round"]), _roundness) \
		* clampf(inverse_lerp(CLOUDS_FADE.x, CLOUDS_FADE.y, _bend.eye.y), 0.0, 1.0)
	_ground.applyFraming(framing)
	_camera.applyFraming(framing)
	_sky.applyFraming(framing, _camera, get_viewport().get_visible_rect().size)
	_clouds.applyFraming(framing)
	# The props hand the ground its daylight, so the pieces can only match it after them.
	_props.applyFraming(framing)
	_placeCamera()
	_fitBuffer()
	var tint: Vector3 = (_ground.material_override as ShaderMaterial).get_shader_parameter(Uniforms.U_LIGHT_TINT)
	var haze := (framing[Uniforms.K_FOG_COLOR] as Color).srgb_to_linear()
	_roundSky.showView(view, _bend, Color(haze.r * tint.x, haze.g * tint.y, haze.b * tint.z).linear_to_srgb())


## Works out where the camera is: `_reach` tiles from the point it looks at, which the bend has
## lowered by how far it is from the camera, so the camera comes down as much.
func _bendFromCamera() -> void:
	var pitch := deg_to_rad(_pitch)
	var along := _reach * cos(pitch)
	# A camera that comes down is nearer to the point, which then sinks less. This is where it settles.
	var far := lerpf(_reach, along, _bend.arc)
	var settled := 2.0 * far / (1.0 + sqrt(1.0 + 4.0 * _bend.k * far * (1.0 - _bend.arc) * sin(pitch)))
	var sunk := _bend.k * settled * settled
	var ahead := Vector2(-sin(_yaw), -cos(_yaw))
	var at := _focus - ahead * along
	_bend.eye = Vector3(at.x, _reach * sin(pitch) - sunk, at.y)
	_bend.ahead = Vector3(ahead.x * cos(pitch), -sin(pitch), ahead.y * cos(pitch))


## The shared camera always faces north. Turning swings it around the point it looks at.
func _placeCamera() -> void:
	_bendFromCamera()
	_camera.position = _bend.eye
	_camera.rotation = Vector3(deg_to_rad(-_pitch), _yaw, deg_to_rad(view["lean"]))
	var ahead := Vector2(-sin(_yaw), -cos(_yaw))
	var materials: Array[ShaderMaterial] = [_ground.material_override]
	for cloud: MeshInstance3D in _clouds.get_children():
		materials.append(cloud.material_override)
	for material in materials:
		material.set_shader_parameter(PiecesScript.U_FOG_AHEAD, ahead)
		material.set_shader_parameter(PiecesScript.U_CURVE_ROUND, _bend.arc)
	pieces.faceCamera(_yaw)
	pieces.matchGround(_ground)
	coast.matchGround(_ground)
	_placeBlur()


## The blur works on the finished picture and has to be told how the camera stands. Without any, the
## picture is shown as it is.
func _placeBlur() -> void:
	var strength := float(view["blur"]) * _roundness
	_display.material = _blur if strength > 0.0 else null
	if strength <= 0.0:
		return
	var window := get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(_camera.fov) * 0.5)
	var edge := minf(_bend.edgeDistance(), GROUND_REACH)
	var axes := _camera.global_basis
	for entry: Array in [["side", axes.x], ["up", axes.y], ["ahead", -axes.z], ["eye_height", _bend.eye.y],
			["half_view", Vector2(half * window.x / window.y, half)], ["curvature_k", _bend.k], ["curve_round", _bend.arc],
			["from_to", Vector2(float(view["blur_start"]), float(view["blur_end"])) * edge],
			["radius", strength * window.y / BLUR_WINDOW], ["glow", float(view["blur_glow"])]]:
		_blur.set_shader_parameter(entry[0], entry[1])


## The map is drawn small and enlarged to the window, at the framing's render scale.
func _fitBuffer() -> void:
	var readout := _camera.framingReadout(Vector2i(get_viewport().get_visible_rect().size))
	_viewport.size = Vector2i(readout["buffer_size"]).maxi(2)
