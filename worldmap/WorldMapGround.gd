## The world map's ground plane: a subdivided quad carrying the region texture.
##
## Sized from a region's tile dimensions at one tile to one world unit, and made
## deliberately LARGER than the region so the fog has somewhere to close before the art
## runs out. Where the plane extends past the art the shader substitutes the void colour;
## see `docs/WORLDMAP_DESIGN.md` §4.
##
## This node owns geometry and material only. Framing lives in `WorldMapCameraRig`, and
## the two are kept apart so the rig can be driven without a material and the material
## previewed without a camera.

class_name WorldMapGround
extends MeshInstance3D

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const GROUND_SHADER = preload("res://assets/shaders/worldmap_ground.gdshader")
const CloudShadowLayer = preload("res://worldmap/WorldMapCloudShadows.gd")
const ShadowPartners = preload("res://worldmap/WorldMapShadowPartners.gd")

## Curvature is a quadratic, so it needs far fewer segments than its span suggests to look
## smooth -- 64 holds up at the explorer's maximum k of 0.02 across a 250-unit plane. This
## is the only thing subdivision is for; a flat plane would be fine at 1.
const PLANE_SUBDIVISIONS := 64

## How far past the region the plane extends, as a multiple of the framing's fog end. One
## full fog length on each side guarantees geometry everywhere the fog has not yet closed,
## which is what stops the plane's own edge from appearing before the void colour can.
const FOG_MARGIN_FACTOR := 1.0

## The region's world extent in walk tiles, one world unit each. A float because art drawn on
## the 8 px cel grid does not land on a whole number of 16 px tiles.
var region_tiles := Vector2(48.0, 64.0)
## The region's own colours, used for any framing that does not name its own.
var region_fog_color := Color("cfe9f5")
var region_void_color := Color.BLACK
var region_origin := Vector2.ZERO
var region_size := Vector2(48.0, 64.0)

## Declares this ground an EDITOR AUTHORING SURFACE rather than a view of a world. An authoring
## surface is exactly the map and nothing else: no skirt past the art, and no void colour beyond
## it -- off-map fragments are discarded so the frame around the document is the editor's own
## backdrop. The skirt and the void exist to make a region read as part of a larger world, which
## is precisely the reading an author does not want while placing cells.
##
## SET ON AN INSTANCE, NEVER ON A DOCUMENT OR A FRAMING, which is what keeps it out of an export.
## `WorldMapSceneExport.buildRuntime()` constructs its own `WorldMapGround`, so a shipped scene
## carries the default `false` and the usual fogged skirt no matter what the editor was showing.
var authoring_surface := false

var _material: ShaderMaterial
var _cloudShadows: WorldMapCloudShadows


## Builds the plane for a region and applies a framing. Safe to call again with a
## different region or framing; the mesh is rebuilt only when the size actually changes.
## `surface` replaces the flat plane with a prebuilt one, which is how sculpted terrain gets
## here: `WorldMapHeightField.buildSurfaceMesh()` emits the hex triangulation with every vertex at
## the height the field holds, so the rendered ground IS the sampled surface rather than an
## approximation of it. Passed in as a finished `Mesh` rather than built here on purpose -- this
## file ships, the height field is editor code, and an exported scene must carry geometry rather
## than the code that generated it.
##
## Region space, not draw space: the mesh carries height only, and the shader subtracts curvature
## from it afterwards. Curvature must never reach the mesh, or it would be stored in the export.
func configure(tiles: Vector2, texture: Texture2D, framing: Dictionary,
		fogColor := Color("cfe9f5"), voidColor := Color.BLACK, surface: Mesh = null) -> void:
	region_fog_color = fogColor
	region_void_color = voidColor
	var complete := Uniforms.completeForRegion(framing, region_fog_color, region_void_color)
	region_tiles = tiles
	# One tile is one world unit, so the region's world size IS its tile count. A map pixel is a
	# fixed 1/16 of a unit, and the conversion happened in the catalog -- see
	# WORLDMAP_DESIGN.md section 1.
	region_size = tiles
	region_origin = Vector2.ZERO

	var margin := planeMargin(framing, region_fog_color, region_void_color)
	if surface != null:
		# A prebuilt surface is already in region-local coordinates starting at the origin, so it
		# is placed rather than centred -- unlike `PlaneMesh`, which is centred on its own origin
		# and has to be offset back.
		mesh = surface
		position = Vector3(region_origin.x, 0.0, region_origin.y)
	else:
		_rebuildMesh(region_size + Vector2(margin, margin) * 2.0)

	_ensureMaterial()
	for sampler in Uniforms.REGION_SAMPLERS:
		_material.set_shader_parameter(sampler, texture)
	# Baked from the texture the ground actually shows -- the painted-out one when structures
	# stand up -- so a partner always belongs to the colour under it. See docs/PALETTE.md.
	var partners := ShadowPartners.bake(texture)
	_material.set_shader_parameter(Uniforms.U_SHADOW_PARTNER, partners)
	_material.set_shader_parameter(Uniforms.U_HAS_SHADOW_PARTNER, partners != null)
	Uniforms.applyToMaterial(_material, complete, region_origin, region_size)
	_applyAuthoringSurface()


## Receives the cast-shadow mask from `WorldMapProps`. The mask is in MAP-PIXEL space and is
## sampled with the region's own UV and its own nearest filter, which is the whole reason
## shadows land on the terrain's pixel grid rather than at arbitrary screen positions. It also
## means fog, curvature and filtering apply to a shadow for free -- it rides the ground's
## sample because it IS the ground.
func setLighting(mask: Texture2D, shadowStrength: float, light: Vector3, night: float) -> void:
	_ensureMaterial()
	_material.set_shader_parameter(Uniforms.U_SHADOW_MASK, mask)
	_material.set_shader_parameter(
		Uniforms.U_SHADOW_STRENGTH, shadowStrength if mask != null else 0.0
	)
	_material.set_shader_parameter(Uniforms.U_LIGHT_TINT, light)
	_material.set_shader_parameter(Uniforms.U_NIGHT_AMOUNT, night if mask != null else 0.0)


## The rendered cloud shadow coverage, or null before `configureCloudShadows` has run once.
## `WorldMapProps` reads this too -- a standing structure has to agree with the ground beneath
## it about where a cloud shadow falls, and there is exactly one render of the layer to agree
## on.
func cloudShadowTexture() -> Texture2D:
	return null if _cloudShadows == null else _cloudShadows.shadowTexture()


## Points the cloud shadow layer at this region and hands its texture to the material.
##
## The layer is a child of the ground rather than a sibling because it is not a thing in the
## world -- it is a channel of the ground's own surface, in the ground's own map-pixel space,
## and the only node that ever reads it is this one.
func configureCloudShadows(mapPixels: Vector2i, setID: String) -> void:
	_ensureMaterial()
	if _cloudShadows == null:
		_cloudShadows = CloudShadowLayer.new()
		_cloudShadows.name = "CloudShadows"
		add_child(_cloudShadows)
	_cloudShadows.configure(mapPixels, setID)
	_material.set_shader_parameter(Uniforms.U_CLOUD_MASK, _cloudShadows.shadowTexture())
	# The dither is anchored to MAP pixels, so the shader has to know how many there are. A
	# screen-anchored pattern swims under a panning camera, which is the fastest way to stop
	# pixel art looking like pixel art.
	_material.set_shader_parameter(Uniforms.U_MAP_SIZE, Vector2(mapPixels))


## The cloud positions `WorldMapClouds` already placed. Pushed rather than recomputed: two
## derivations of the same field is two chances for a shadow to sit under nothing.
func setCloudField(field: Array) -> void:
	if _cloudShadows != null:
		_cloudShadows.setField(field)


## How a shadowed pixel gets its colour. `multiply` darkens arithmetically and invents colours
## the palette does not contain; `palette` snaps the darkened result back to the nearest colour
## the art actually uses, so a shadowed pixel is always one somebody painted.
func setShadowPalette(mode: String, palette: PackedColorArray) -> void:
	_ensureMaterial()
	_material.set_shader_parameter(
		Uniforms.U_SHADOW_COLOR_MODE, 1 if mode == Uniforms.SHADOW_COLOR_PALETTE else 0
	)
	_material.set_shader_parameter(Uniforms.U_PALETTE_SIZE, palette.size())
	if palette.size() > 0:
		_material.set_shader_parameter(Uniforms.U_PALETTE, palette)


## Re-applies framing without touching the mesh or the texture. This is the call the debug
## scene makes on every control change, so it must stay allocation-free.
func applyFraming(framing: Dictionary) -> void:
	_ensureMaterial()
	Uniforms.applyToMaterial(
		_material,
		Uniforms.completeForRegion(framing, region_fog_color, region_void_color),
		region_origin,
		region_size
	)
	_applyAuthoringSurface()


## How far the plane extends past the region art, in world units. THE single definition, so the
## mesh and any prebuilt surface handed to `configure()` cannot disagree about where the plane
## ends -- `WorldMapSceneExport.configureGround()` sizes the height-field surface from this same
## call. A fog length on each side for a view of a world; nothing at all for an authoring surface,
## where the skirt has no fog to hide behind and nothing to be part of.
func planeMargin(framing: Dictionary, fogColor: Color, voidColor: Color) -> float:
	if authoring_surface:
		return 0.0
	var complete := Uniforms.completeForRegion(framing, fogColor, voidColor)
	return float(complete[Uniforms.K_FOG_END]) * FOG_MARGIN_FACTOR


## Applied AFTER every `Uniforms.applyToMaterial()`, because that call writes the whole framing
## and would otherwise put the void back. `show_sky_beyond` is named for the case it was written
## for; what it means to the shader is "discard off-map", which is what an authoring surface wants
## for its own reason -- there is no sky here either, only the editor's backdrop.
func _applyAuthoringSurface() -> void:
	if not authoring_surface:
		return
	_material.set_shader_parameter(Uniforms.U_SHOW_SKY_BEYOND, true)


## World-space rectangle the region art occupies, for the camera rig's pan clamp.
func regionRect() -> Rect2:
	return Rect2(region_origin, region_size)


func _rebuildMesh(plane_size: Vector2) -> void:
	var plane := mesh as PlaneMesh
	if plane == null:
		plane = PlaneMesh.new()
		mesh = plane
	elif plane.size.is_equal_approx(plane_size):
		return
	plane.size = plane_size
	plane.subdivide_width = PLANE_SUBDIVISIONS
	plane.subdivide_depth = PLANE_SUBDIVISIONS
	# PlaneMesh is centred on its origin; the shader locates the region in world space from
	# region_origin, so the plane is placed to keep the region centred within its margin.
	position = Vector3(
		region_origin.x + region_size.x * 0.5, 0.0, region_origin.y + region_size.y * 0.5
	)


## ADOPTS AN EXISTING `material_override` BEFORE MAKING A NEW ONE, and that is not defensive
## padding -- it is what keeps an EXPORTED map working. `_material` is a plain variable, so it
## does not survive `PackedScene.pack()`; a loaded gameplay scene therefore has a perfectly good
## deserialised `material_override` and a null `_material`. Without the adopt below, the first
## call to `applyFraming()` or `setLighting()` would replace that material with a blank one and
## the map would lose its texture, its region extent and its colours in a single call -- a scene
## that loads correctly and breaks the moment anything touches it.
func _ensureMaterial() -> void:
	if _material != null:
		return
	_material = material_override as ShaderMaterial
	if _material != null:
		return
	_material = ShaderMaterial.new()
	_material.shader = GROUND_SHADER
	material_override = _material
