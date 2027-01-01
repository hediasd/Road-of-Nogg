## The sky round the world map: a picture wrapped round the globe and cloud sprites standing in it.
##
## One quad, far in front of the camera and a child of it. Its shader works out which way every pixel
## looks, so the sky stays where it is while the camera turns, and its lowest row follows the ground's
## edge however round the ground is.

extends MeshInstance3D

const Bend = preload("res://worldmap/WorldMapBend.gd")
const SKY_SHADER = preload("res://assets/shaders/worldmap_round_sky.gdshader")

## Behind any ground there is, and wide enough for the widest lens.
const DISTANCE := 2000.0
const SIZE := 24000.0

## The pieces of temp2_clouds.png, each [the piece's index, what of it].
const PIECES := {
	"white": [0, "cloud"], "white_2": [1, "cloud"], "teal": [0, "shadow"], "orange": [1, "shadow"],
}
## Where the clouds stand in a quarter of the sky: heading, height over the horizon and width, in
## radians. None reaches past its quarter, so the next one's never cover them.
const CLOUDS: Array[Vector3] = [
	Vector3(-0.52, 0.17, 0.34), Vector3(-0.2, 0.205, 0.42), Vector3(0.06, 0.13, 0.2), Vector3(0.28, 0.19, 0.24),
	Vector3(0.5, 0.16, 0.36), Vector3(-0.36, 0.1, 0.18), Vector3(0.66, 0.11, 0.2),
]

var _material := ShaderMaterial.new()


func _init() -> void:
	name = "RoundSky"
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	mesh = quad
	position = Vector3(0.0, 0.0, -DISTANCE)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_material.shader = SKY_SHADER
	material_override = _material


## Takes over a view's sky (`WorldMapView`) and the ground's bend. `haze` is the colour the ground ends in.
func showView(view: Dictionary, bend: Bend, haze: Color) -> void:
	var picture := WorldMapSkyCatalog.textureFor(view["sky"])
	# With no picture the haze goes all the way up.
	_material.set_shader_parameter("sky", picture)
	_material.set_shader_parameter("tint", Color(view["sky_tint"]) if picture != null else haze)
	_material.set_shader_parameter("below", haze)
	_material.set_shader_parameter("horizon_row", float(view["sky_row"]))
	_material.set_shader_parameter("rows_per_radian", rad_to_deg(float(view["sky_rows"])))
	_material.set_shader_parameter("with_sun", view["sun"])
	_material.set_shader_parameter("sun_heading", deg_to_rad(view["sun_heading"]))
	_material.set_shader_parameter("curvature_k", bend.k)
	_material.set_shader_parameter("curve_round", bend.arc)

	var sheet := WorldMapCloudCatalog.textureFor(WorldMapCloudCatalog.TEMP2)
	var piece: Array = PIECES[view["cloud_piece"]]
	var frame: Rect2i = WorldMapCloudCatalog.pieceAt(WorldMapCloudCatalog.TEMP2, piece[0])[piece[1]]
	_material.set_shader_parameter("clouds", sheet)
	_material.set_shader_parameter("cloud_frame", Vector4(frame.position.x, frame.position.y, frame.size.x, frame.size.y))
	_material.set_shader_parameter("cloud_at", PackedVector3Array(CLOUDS))
	_material.set_shader_parameter("cloud_count", int(view["clouds"]))
	_material.set_shader_parameter("cloud_every", TAU / 4.0)
	_material.set_shader_parameter("cloud_size", float(view["cloud_size"]))
	_material.set_shader_parameter("cloud_squash", float(view["cloud_flatness"]))
	_material.set_shader_parameter("cloud_lift", deg_to_rad(view["cloud_lift"]))
	_material.set_shader_parameter("cloud_drift", deg_to_rad(view["cloud_drift"]))
