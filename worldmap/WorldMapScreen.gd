## The world map screen, the scene the game opens on: the map and nothing else.
##
## Loads the `world_map` region, sets the shared map scene up with it, and stands the path, the level
## buttons, the buildings, the plants and the mountains on top. Waves run up its coast. Clouds drift over it and
## their shadows fall on it.
##
## MOUSE. Hold the left button to drag the ground along with the pointer. Hold the right one to turn
## (sideways) and tilt (up and down). The wheel zooms. The camera looks at a point of the map, which
## never leaves it, so the map cannot be lost.

extends Node

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const FramingCatalog = preload("res://worldmap/WorldMapFramingCatalog.gd")
const RegionCatalog = preload("res://worldmap/WorldMapRegionCatalog.gd")
const PiecesScript = preload("res://worldmap/WorldMapPieces.gd")
const CoastScript = preload("res://worldmap/WorldMapCoast.gd")

const REGION := "world_map"
## The framing that fits a small region whole, seen from higher up so that all of this one shows,
## with the fog pushed back to match.
const FRAMING_PRESET := FramingCatalog.FIT
const FRAMING_OVERRIDES := {
	Uniforms.K_HEIGHT: 30.0,
	Uniforms.K_FOG_START: 9.0,
	Uniforms.K_FOG_END: 52.0,
}
## How far the camera may tilt, in degrees below level. Below the lower end the sky would show.
const PITCH_RANGE := Vector2(25.0, 80.0)
## How far the camera may be from the point it looks at, in walk tiles.
const DISTANCE_RANGE := Vector2(9.0, 48.0)
const ZOOM_STEP := 0.88
const TURN_PER_PIXEL := 0.006
const TILT_PER_PIXEL := 0.25
## Zooming in goes through the clouds: they thin out between these camera heights, the lower one
## still above them, and only their shadows are left.
const CLOUDS_FADE := Vector2(7.5, 14.0)
## The ground reaches this far past the map, so its end never shows at the lowest tilt.
const GROUND_REACH := 200.0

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
## The ground point the left button holds.
var _held := Vector2.ZERO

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
	var region := RegionCatalog.loadRegion(REGION)
	if region.is_empty():
		push_error("The world map cannot be shown: region '%s' did not load." % REGION)
		return
	var framing := defaultFraming()
	var props := _props.rebuild(region["texture"], REGION, str(framing[Uniforms.K_BILLBOARD]))
	var reaching := framing.duplicate()
	reaching[Uniforms.K_FOG_END] = GROUND_REACH
	_ground.configure(region["tiles"], props["ground"], reaching, region["fog_color"], region["void_color"])
	_clouds.configure(region["map_px"], framing)
	_ground.configureCloudShadows(region["map_px"], str(framing[Uniforms.K_CLOUDS]))
	pieces = PiecesScript.new()
	pieces.name = "Pieces"
	$World/WorldMap.add_child(pieces)
	pieces.build(region["pieces"])
	coast = CoastScript.new()
	coast.name = "Coast"
	$World/WorldMap.add_child(coast)
	coast.build(region["pieces"]["coast"])
	setFraming(framing, _ground.regionRect().get_center())
	get_viewport().size_changed.connect(_fitBuffer)


func defaultFraming() -> Dictionary:
	var framing := Uniforms.completeForRegion(FramingCatalog.framingFor(FRAMING_PRESET),
		RegionCatalog.fogColorFor(REGION), RegionCatalog.voidColorFor(REGION))
	framing.merge(FRAMING_OVERRIDES, true)
	return framing


## Shows the map in this framing with `focus`, a point on the ground in walk tiles, at the centre,
## and the camera facing north.
func setFraming(framing: Dictionary, focus: Vector2) -> void:
	_framing = framing
	_focus = focus
	_yaw = 0.0
	_pitch = float(framing[Uniforms.K_PITCH])
	_distance = float(framing[Uniforms.K_HEIGHT]) / sin(deg_to_rad(_pitch))
	_applyView()


## The ground point, in walk tiles, under a point of the window.
func groundAt(point: Vector2) -> Vector2:
	var shown := _display.get_global_rect()
	var buffer := Vector2(_viewport.size)
	var scale := minf(shown.size.x / buffer.x, shown.size.y / buffer.y)
	var inside := (point - shown.get_center()) / scale + buffer * 0.5
	var from := _camera.project_ray_origin(inside)
	var ray := _camera.project_ray_normal(inside)
	var hit := from - ray * (from.y / ray.y)
	return Vector2(hit.x, hit.z)


func _process(_delta: float) -> void:
	if pieces == null:
		return
	# The wind moves the clouds every frame, and their shadows with them.
	_ground.setCloudField(_clouds.field())


func _unhandled_input(event: InputEvent) -> void:
	if pieces == null:
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_held = groundAt(button.position)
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
		_pitch = clampf(_pitch + motion.relative.y * -TILT_PER_PIXEL, PITCH_RANGE.x, PITCH_RANGE.y)
		_applyView()
		_held = groundAt(motion.position)
	elif motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var map := _ground.regionRect()
		_focus = (_focus + _held - groundAt(motion.position)).clamp(map.position, map.end)
		_placeCamera()


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, DISTANCE_RANGE.x, DISTANCE_RANGE.y)
	_applyView()


## Makes the framing of the present tilt and distance, and shows it.
func _applyView() -> void:
	var framing := _framing.duplicate()
	var pitch := deg_to_rad(_pitch)
	var height := _distance * sin(pitch)
	framing[Uniforms.K_PITCH] = _pitch
	framing[Uniforms.K_HEIGHT] = height
	# The haze keeps its place in the picture: it grows and shrinks with the distance along the ground.
	var ahead := height / tan(pitch)
	var aheadAtStart := float(_framing[Uniforms.K_HEIGHT]) / tan(deg_to_rad(float(_framing[Uniforms.K_PITCH])))
	for key: String in [Uniforms.K_FOG_START, Uniforms.K_FOG_END]:
		framing[key] = float(_framing[key]) * ahead / aheadAtStart
	framing[Uniforms.K_CLOUD_OPACITY] = float(_framing[Uniforms.K_CLOUD_OPACITY]) \
		* clampf(inverse_lerp(CLOUDS_FADE.x, CLOUDS_FADE.y, height), 0.0, 1.0)
	_ground.applyFraming(framing)
	_camera.applyFraming(framing)
	_sky.applyFraming(framing, _camera, get_viewport().get_visible_rect().size)
	_clouds.applyFraming(framing)
	# The props hand the ground its daylight, so the pieces can only match it after them.
	_props.applyFraming(framing)
	_placeCamera()
	_fitBuffer()


## The shared camera always faces north. Turning swings it around the point it looks at.
func _placeCamera() -> void:
	_camera.panTo(_focus)
	var offset := _camera.position - Vector3(_focus.x, 0.0, _focus.y)
	_camera.position = Vector3(_focus.x, 0.0, _focus.y) + offset.rotated(Vector3.UP, _yaw)
	_camera.rotation.y = _yaw
	var ahead := Vector2(-sin(_yaw), -cos(_yaw))
	(_ground.material_override as ShaderMaterial).set_shader_parameter(PiecesScript.U_FOG_AHEAD, ahead)
	for cloud: MeshInstance3D in _clouds.get_children():
		(cloud.material_override as ShaderMaterial).set_shader_parameter(PiecesScript.U_FOG_AHEAD, ahead)
	pieces.faceCamera(_yaw)
	pieces.matchGround(_ground)
	coast.matchGround(_ground)


## The map is drawn small and enlarged to the window, at the framing's render scale.
func _fitBuffer() -> void:
	var readout := _camera.framingReadout(Vector2i(get_viewport().get_visible_rect().size))
	_viewport.size = Vector2i(readout["buffer_size"]).maxi(2)
