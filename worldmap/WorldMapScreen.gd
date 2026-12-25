## The world map screen, the scene the game opens on: the map and nothing else.
##
## Loads the `world_map` region, sets the shared map scene up with it, and stands the path and the
## level buttons on top. Set up once: nothing here moves yet, and nothing takes input.
##
## Clouds are off, so their nodes stay unconfigured, which draws none and casts no shadow.

extends Node

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const FramingCatalog = preload("res://worldmap/WorldMapFramingCatalog.gd")
const RegionCatalog = preload("res://worldmap/WorldMapRegionCatalog.gd")
const PiecesScript = preload("res://worldmap/WorldMapPieces.gd")

const REGION := "world_map"
## The framing that fits a small region whole, seen from higher up so that all of this one shows,
## with the fog pushed back to match.
const FRAMING_PRESET := FramingCatalog.FIT
const FRAMING_OVERRIDES := {
	Uniforms.K_HEIGHT: 30.0,
	Uniforms.K_FOG_START: 9.0,
	Uniforms.K_FOG_END: 52.0,
	Uniforms.K_CLOUDS: Uniforms.CLOUDS_OFF,
}

## Set before entering the tree to compare other heights.
var buttonHeightPx: int = PiecesScript.BUTTON_HEIGHT_PX

## The path and the level buttons. Null when the region could not be loaded.
var pieces: PiecesScript

@onready var _viewport: SubViewport = $World
@onready var _display: TextureRect = $Display
@onready var _ground: WorldMapGround = $World/WorldMap/Ground
@onready var _props: WorldMapProps = $World/WorldMap/Props
@onready var _camera: WorldMapCameraRig = $World/WorldMap/Camera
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
	_ground.configure(region["tiles"], props["ground"], framing, region["fog_color"], region["void_color"])
	pieces = PiecesScript.new()
	pieces.name = "Pieces"
	$World/WorldMap.add_child(pieces)
	pieces.build(region["pieces"], buttonHeightPx)
	setFraming(framing, _ground.regionRect().get_center())
	get_viewport().size_changed.connect(_fitBuffer)


func defaultFraming() -> Dictionary:
	var framing := Uniforms.completeForRegion(FramingCatalog.framingFor(FRAMING_PRESET),
		RegionCatalog.fogColorFor(REGION), RegionCatalog.voidColorFor(REGION))
	framing.merge(FRAMING_OVERRIDES, true)
	return framing


## Shows the map in this framing with `focus`, a point on the ground in walk tiles, at the centre.
func setFraming(framing: Dictionary, focus: Vector2) -> void:
	_ground.applyFraming(framing)
	_camera.applyFraming(framing)
	_sky.applyFraming(framing, _camera, get_viewport().get_visible_rect().size)
	_camera.panTo(focus)
	# The props hand the ground its daylight, so the pieces can only match it after them.
	_props.applyFraming(framing)
	pieces.matchGround(_ground)
	_fitBuffer()


## The map is drawn small and enlarged to the window, at the framing's render scale.
func _fitBuffer() -> void:
	var readout := _camera.framingReadout(Vector2i(get_viewport().get_visible_rect().size))
	_viewport.size = Vector2i(readout["buffer_size"]).maxi(2)
