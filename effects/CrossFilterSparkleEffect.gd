## Cross-filter sparkle aura: pink pixel-art stars twinkling round a body, on a
## held 12 fps clock.
##
## Structurally new, so authored fresh against the `VfxPlayback` contract (no
## donor). One layer, one draw call: a MultiMesh of quads whose every property
## is computed in `cross_filter_sparkle.gdshader` from the slot index, the seed
## and the effect's own clock. Each lit quad copies one tile of the baked sheet
## to the screen on a virtual 240-row pixel grid. The only time state here is
## `_elapsedTime`, and the shader receives it floored to the profile's frame
## rate, so seeks are exact and the held-drawing look survives scrubbing.
##
## The MultiMesh is drawn in 2D, on the canvas of the viewport the effect lives
## in, above the rendered 3D world: 2D additive blending sums sRGB bytes and
## clips, which is how the approved preview composited the sheet onto the
## scene. The shader projects the 3D placement itself, with the viewport's
## camera matrices pushed just before every frame is drawn.
##
## Body-bound: it surrounds every cast-context target (up to
## `Profile.MAX_BODIES`), or the effect's own position with the standard body
## box when there is none. The element colour the factory receives is ignored
## on purpose; the palette is baked into the sheet.

class_name CrossFilterSparkleEffect
extends VfxPlayback

const Profile = preload("res://effects/CrossFilterSparkleProfile.gd")
const SparkleShader = preload("res://assets/shaders/cross_filter_sparkle.gdshader")

const LAYER_SPARKLES := "sparkles"
## Culling bounds in canvas pixels: the shader places every quad, so the CPU
## never knows where they are. Covers any viewport.
const _CULL_AABB := AABB(Vector3(-100000.0, -100000.0, -1.0), Vector3(200000.0, 200000.0, 2.0))

var _context: VfxCastContext = null
var _instance: MultiMeshInstance2D
var _multimesh: MultiMesh
var _material: ShaderMaterial
var _sheet: Texture2D

var _sparklesPerBody := Profile.SPARKLE_COUNT
var _frameRate := Profile.FRAME_RATE
var _elapsedTime := 0.0
var _totalDuration := Profile.BATTLE_DURATION_SECONDS
var _playbackScale := 1.0
var _activeSeed := 0
var _playing := false
var _finished := true
var _disposed := false
var _layerVisible := true


## Catalog factory: `SpellVfxCatalog.create()` calls it with these four
## arguments.
static func create(
		parent: Node3D,
		worldPosition: Vector3,
		_elementColor: Color,
		overrides: Dictionary = {}) -> CrossFilterSparkleEffect:
	var playback := CrossFilterSparkleEffect.new()
	playback.name = "CrossFilterSparkles"
	parent.add_child(playback)
	playback.global_position = worldPosition
	playback.set_tunable_overrides(overrides)
	return playback


static func tunables() -> Array[Dictionary]:
	return [
		{"id": "FRAME_RATE", "label": "Frame rate (0 = smooth)", "group": "Timing",
			"min": 0.0, "max": 24.0, "step": 1.0, "default": Profile.FRAME_RATE, "rebuild": false},
		{"id": "SPARKLE_COUNT", "label": "Sparkles per body", "group": "Population",
			"min": 1.0, "max": float(Profile.MAX_SPARKLES_PER_BODY), "step": 1.0,
			"default": float(Profile.SPARKLE_COUNT), "rebuild": true},
		{"id": "RING_RADIUS", "label": "Ring radius", "group": "Placement",
			"min": 0.5, "max": 3.0, "step": 0.05, "default": Profile.RING_RADIUS, "rebuild": false},
		{"id": "RING_SPREAD", "label": "Ring spread", "group": "Placement",
			"min": 0.0, "max": 1.5, "step": 0.05, "default": Profile.RING_SPREAD, "rebuild": false},
		{"id": "DRIFT_UP", "label": "Drift up", "group": "Placement",
			"min": 0.0, "max": 1.0, "step": 0.01, "default": Profile.DRIFT_UP, "rebuild": false},
	]


func configure_cast_context(context: VfxCastContext) -> void:
	_context = context
	if _material != null:
		_applyBodies()


func play(seed: int, mode: String) -> void:
	assert(not _disposed, "Cannot play a disposed cross-filter sparkle effect.")
	assert(mode == MODE_REFERENCE or mode == MODE_BATTLE, "Unknown VFX playback mode.")
	_activeSeed = seed
	_totalDuration = (Profile.REFERENCE_DURATION_SECONDS if mode == MODE_REFERENCE
			else Profile.BATTLE_DURATION_SECONDS)
	_build()
	_elapsedTime = 0.0
	_finished = false
	_playing = true
	_applyTime()
	set_process(true)


func set_playback_scale(scale: float) -> void:
	_playbackScale = maxf(scale, 0.0)


func seek_normalized(time: float) -> void:
	if _disposed:
		return
	if _material == null:
		_build()
	var progress := clampf(time, 0.0, 1.0)
	_elapsedTime = progress * _totalDuration
	_finished = progress >= 1.0
	if _finished:
		_playing = false
	_applyTime()


func skip_to_settle() -> void:
	seek_normalized(1.0)


func get_normalized_time() -> float:
	return clampf(_elapsedTime / maxf(_totalDuration, 0.001), 0.0, 1.0)


func get_elapsed_time() -> float:
	return _elapsedTime


func get_total_duration() -> float:
	return _totalDuration


func is_finished() -> bool:
	return _finished


func get_layer_names() -> Array[String]:
	return [LAYER_SPARKLES]


func set_layer_visible(layerName: String, visible: bool) -> void:
	if layerName != LAYER_SPARKLES:
		push_warning("Unknown cross-filter sparkle layer: %s" % layerName)
		return
	_layerVisible = visible
	if _material != null:
		_material.set_shader_parameter("layer_visible", visible)


func get_live_particle_count() -> int:
	return 0


## Slots submitted to the GPU: one per sparkle per surrounded body. Which of
## them are lit at a given instant is decided in the shader; idle slots
## collapse to zero-area quads.
func get_live_instance_count() -> int:
	return _multimesh.visible_instance_count if _multimesh != null and not _disposed else 0


func get_live_node_count() -> int:
	return 0 if _disposed else 1 + get_child_count()


func get_live_draw_call_count() -> int:
	return 1 if _instance != null and not _disposed else 0


func is_particle_seek_exact() -> bool:
	return true


func get_active_seed() -> int:
	return _activeSeed


func dispose() -> void:
	if _disposed:
		return
	_disposed = true
	_playing = false
	set_process(false)
	_disconnectCameraFeed()
	if is_queued_for_deletion():
		return
	if is_inside_tree() or get_parent() != null:
		queue_free()
	else:
		call_deferred("free")


func _on_tunables_applied() -> void:
	if _material != null:
		_applyUniforms()
		_applyTime()


func _process(delta: float) -> void:
	if _disposed or not _playing:
		return
	_elapsedTime += delta * _playbackScale
	if _elapsedTime >= _totalDuration:
		_elapsedTime = _totalDuration
		_playing = false
		_finished = true
	_applyTime()


func _build() -> void:
	if _instance != null:
		remove_child(_instance)
		_instance.queue_free()
		_instance = null
	_sparklesPerBody = tunable_int("SPARKLE_COUNT", Profile.SPARKLE_COUNT)
	assert(_sparklesPerBody >= 1 and _sparklesPerBody <= Profile.MAX_SPARKLES_PER_BODY,
			"Cross-filter sparkles: %d sparkles per body is outside 1..%d." % [
				_sparklesPerBody, Profile.MAX_SPARKLES_PER_BODY])
	# Room for every body the shader can surround; _applyBodies() shows only
	# the slots of the bodies actually present.
	var count := _sparklesPerBody * Profile.MAX_BODIES
	assert(count <= Profile.MAX_INSTANCES,
			"Cross-filter sparkles: %d instances exceeds MAX_INSTANCES %d." % [count, Profile.MAX_INSTANCES])
	assert(Profile.LEVELS.size() == Profile.SHEET_COLUMNS
			and Profile.ROW_WEIGHTS.size() == Profile.SHEET_ROWS,
			"Cross-filter sparkles: LEVELS and ROW_WEIGHTS must match the sheet's columns and rows.")
	_sheet = load(Profile.SHEET_PATH) as Texture2D
	assert(_sheet != null, "Cross-filter sparkles: cannot load %s." % Profile.SHEET_PATH)
	assert(Vector2i(_sheet.get_width(), _sheet.get_height()) == Profile.SHEET_SIZE,
			"Cross-filter sparkles: the tile sheet is not %s." % str(Profile.SHEET_SIZE))

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_multimesh.mesh = quad
	_multimesh.instance_count = count
	for index in count:
		_multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
	_multimesh.custom_aabb = _CULL_AABB

	_material = ShaderMaterial.new()
	_material.shader = SparkleShader
	# A CanvasItem under a Node3D draws on its viewport's own canvas, above the
	# 3D world, at the canvas origin; the shader writes canvas pixels.
	_instance = MultiMeshInstance2D.new()
	_instance.name = "Sparkles"
	_instance.multimesh = _multimesh
	_instance.material = _material
	add_child(_instance)

	assert(1 + get_child_count() <= Profile.MAX_EFFECT_NODES,
			"Cross-filter sparkles exceeded MAX_EFFECT_NODES.")
	_applyUniforms()
	_applyBodies()
	_material.set_shader_parameter("layer_visible", _layerVisible)
	_applyCamera()
	if not RenderingServer.frame_pre_draw.is_connected(_applyCamera):
		RenderingServer.frame_pre_draw.connect(_applyCamera)


func _applyUniforms() -> void:
	_frameRate = tunable("FRAME_RATE", Profile.FRAME_RATE)
	var m := _material
	m.set_shader_parameter("sheet", _sheet)
	m.set_shader_parameter("tile_size", Profile.TILE_SIZE)
	m.set_shader_parameter("tile_centre", Profile.TILE_CENTRE)
	m.set_shader_parameter("sheet_columns", Profile.SHEET_COLUMNS)
	m.set_shader_parameter("sheet_rows", Profile.SHEET_ROWS)
	m.set_shader_parameter("design_height", Profile.RETRO_DESIGN_HEIGHT)
	m.set_shader_parameter("levels", PackedFloat32Array(Profile.LEVELS))
	m.set_shader_parameter("row_cumulative", _rowCumulative())
	m.set_shader_parameter("min_brightness", Profile.MIN_BRIGHTNESS)
	m.set_shader_parameter("seed", _activeSeed)
	m.set_shader_parameter("total_duration", _totalDuration)
	m.set_shader_parameter("settle_seconds", Profile.SETTLE_SECONDS)
	m.set_shader_parameter("sparkles_per_body", _sparklesPerBody)
	m.set_shader_parameter("entrance_count", Profile.ENTRANCE_COUNT)
	m.set_shader_parameter("entrance_window", Profile.ENTRANCE_WINDOW_SECONDS)
	m.set_shader_parameter("entrance_peak_boost", Profile.ENTRANCE_PEAK_BOOST)
	m.set_shader_parameter("peak_exponent", Profile.PEAK_EXPONENT)
	m.set_shader_parameter("rest_start", Profile.REST_START_SECONDS)
	m.set_shader_parameter("rest_end_margin", Profile.REST_END_MARGIN_SECONDS)
	m.set_shader_parameter("rest_passes", _restPasses(_totalDuration))
	m.set_shader_parameter("life_min", Profile.LIFE_MIN_SECONDS)
	m.set_shader_parameter("life_max", Profile.LIFE_MAX_SECONDS)
	m.set_shader_parameter("rise_seconds", Profile.RISE_SECONDS)
	m.set_shader_parameter("fall_exponent", Profile.FALL_EXPONENT)
	m.set_shader_parameter("flicker_base", Profile.FLICKER_BASE)
	m.set_shader_parameter("flicker_depth", Profile.FLICKER_DEPTH)
	m.set_shader_parameter("flicker_rate", Profile.FLICKER_RATE)
	m.set_shader_parameter("ring_radius", tunable("RING_RADIUS", Profile.RING_RADIUS))
	m.set_shader_parameter("ring_spread", tunable("RING_SPREAD", Profile.RING_SPREAD))
	m.set_shader_parameter("inner_chance", Profile.INNER_CHANCE)
	m.set_shader_parameter("inner_min", Profile.INNER_MIN)
	m.set_shader_parameter("inner_max", Profile.INNER_MAX)
	m.set_shader_parameter("raise", Profile.RAISE)
	m.set_shader_parameter("drift_up", tunable("DRIFT_UP", Profile.DRIFT_UP))


static func _rowCumulative() -> PackedFloat32Array:
	var sums := PackedFloat32Array()
	var total := 0.0
	for weight: float in Profile.ROW_WEIGHTS:
		total += weight
	assert(is_equal_approx(total, 1.0), "Cross-filter sparkle row weights must sum to 1.")
	var running := 0.0
	for weight: float in Profile.ROW_WEIGHTS:
		running += weight / total
		sums.append(running)
	return sums


## Idle slots are reborn once per window about as long as the mock-up's idle
## window, so a longer playback keeps the same density: one pass in battle
## mode (2.6 s), three in reference mode (6 s).
static func _restPasses(duration: float) -> int:
	var window := duration - Profile.REST_START_SECONDS - Profile.REST_END_MARGIN_SECONDS
	return maxi(1, roundi(window / Profile.MOCK_REST_WINDOW_SECONDS))


## One body per cast-context target, or the effect's own position with the
## standard body box when the context has none.
func _applyBodies() -> void:
	var centres := PackedVector3Array()
	var halves := PackedVector2Array()
	if _context != null:
		for index in _context.target_world_positions.size():
			if centres.size() >= Profile.MAX_BODIES:
				push_warning("Cross-filter sparkles surround only the first %d of %d targets." % [
					Profile.MAX_BODIES, _context.target_world_positions.size()])
				break
			var bounds: AABB = _context.target_body_bounds[index]
			centres.append(_context.target_world_positions[index] + bounds.get_center())
			halves.append(_halvesOf(bounds))
	if centres.is_empty():
		var bounds := VfxCastContext.DEFAULT_TARGET_BODY_BOUNDS
		centres.append(global_position + bounds.get_center())
		halves.append(_halvesOf(bounds))
	var count := centres.size()
	if _multimesh != null:
		_multimesh.visible_instance_count = count * _sparklesPerBody
	while centres.size() < Profile.MAX_BODIES:
		centres.append(Vector3.ZERO)
		halves.append(Vector2.ZERO)
	_material.set_shader_parameter("body_count", count)
	_material.set_shader_parameter("body_centers", centres)
	_material.set_shader_parameter("body_halves", halves)


## Pushes this viewport's camera to the shader right before each frame is
## drawn, so the projected stars never lag a camera move by a frame.
func _applyCamera() -> void:
	if _material == null or _disposed or not is_inside_tree():
		return
	var viewport := get_viewport()
	var camera: Camera3D = viewport.get_camera_3d() if viewport != null else null
	_material.set_shader_parameter("has_camera", camera != null)
	if camera == null:
		return
	var cameraTransform := camera.global_transform
	_material.set_shader_parameter("camera_matrix", Projection(cameraTransform))
	_material.set_shader_parameter("view_matrix", Projection(cameraTransform.affine_inverse()))
	_material.set_shader_parameter("projection_matrix", camera.get_camera_projection())
	_material.set_shader_parameter("viewport_size", viewport.get_visible_rect().size)


func _disconnectCameraFeed() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_applyCamera):
		RenderingServer.frame_pre_draw.disconnect(_applyCamera)


func _exit_tree() -> void:
	_disconnectCameraFeed()


func _enter_tree() -> void:
	if _material != null and not _disposed \
			and not RenderingServer.frame_pre_draw.is_connected(_applyCamera):
		RenderingServer.frame_pre_draw.connect(_applyCamera)


static func _halvesOf(bounds: AABB) -> Vector2:
	return Vector2(maxf(bounds.size.x, bounds.size.z) * 0.5, bounds.size.y * 0.5)


func _applyTime() -> void:
	if _material == null:
		return
	var shown := _elapsedTime
	if _frameRate > 0.0:
		shown = floorf(_elapsedTime * _frameRate) / _frameRate
	_material.set_shader_parameter("playback_time", shown)
