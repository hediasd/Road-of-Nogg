## Renders the formation battle's stage so it can be looked at, and measures it:
##
##   empty.png         the board alone
##   formation.png     the starting formation, the actor's tile marked
##   menu.png          the same with the prompt, the main menu and the feet bars, to judge room
##   aim_square3.png   a square3 aim on the enemy side, with every enemy tile in reach
##   aim_big_cross.png a big_cross aim, the same way
##   orbit_left.png    the idle orbit's two extremes, with a fighter on every corner tile
##   orbit_right.png
##
## It then prints, over the entrance, the idle orbit and every focus:
##   - how many tiles ever left the screen (must be 0);
##   - whether `tile_at` finds every tile again from its centre;
##   - the furthest the tiles reach under the main menu on team A's turns, and
##     the furthest the head of a 32 px fighter reaches behind the prompt, in screen pixels.
##
## The images land in `battle_output/formation_stage/`, which is gitignored. Needs a
## renderer, so it is not registered in a probe manifest:
##
##   ./Godot_v4.4-stable_win64.exe --path . --script checks/battle/capture_formation_stage.gd

extends SceneTree

const StageScript = preload("res://battle/formation/FormationStage.gd")
const ArcScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const PixelDrawScript = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const PromptScript = preload("res://battle/arc_prototype/hud/ArcPromptPlate.gd")
const FeetBarsScript = preload("res://battle/arc_prototype/hud/ArcFeetBars.gd")
const OUT_DIR := "res://battle_output/formation_stage"
const VIEW := Vector2i(1280, 720)

## Sprites, as [texture, frame]; a frame of zero size means the whole image.
const SHEET := "res://assets/textures/Hillslingon.png"
const CROAK := "res://assets/textures/Croak.png"
const WALKER := ["res://assets/textures/Katherine with Hoshigami Style.png", Rect2i(22, 0, 42, 64)]
const HEALER := ["res://assets/textures/Pot Girl.png", Rect2i()]
const WEATHER := [SHEET, Rect2i(32, 80, 32, 32)]
const PAPER_CAT := [SHEET, Rect2i(0, 80, 32, 32)]
const LILYPAD := [CROAK, Rect2i(0, 0, 48, 32)]
const SNOWZILLA := ["res://assets/textures/Ice Golem.png", Rect2i()]
const MEGIDOS := [SHEET, Rect2i(64, 80, 32, 32)]
const KRAKEN := [CROAK, Rect2i(96, 0, 48, 32)]

## [team, tile, sprite]: the opening team and the enemy formation.
const FORMATION := [
	[0, Vector2i(2, 2), WALKER], [0, Vector2i(2, 1), HEALER],
	[0, Vector2i(2, 3), WEATHER], [0, Vector2i(0, 2), PAPER_CAT],
	[1, Vector2i(0, 2), LILYPAD], [1, Vector2i(0, 1), SNOWZILLA],
	[1, Vector2i(0, 3), MEGIDOS], [1, Vector2i(2, 2), KRAKEN],
]
const CORNERS := [
	[0, Vector2i(0, 0), WALKER], [0, Vector2i(0, 4), HEALER],
	[0, Vector2i(2, 0), WEATHER], [0, Vector2i(2, 4), PAPER_CAT],
	[1, Vector2i(0, 0), LILYPAD], [1, Vector2i(0, 4), SNOWZILLA],
	[1, Vector2i(2, 0), MEGIDOS], [1, Vector2i(2, 4), KRAKEN],
]
## Written out, not computed: square3 and big_cross, both aimed at (1, 2).
const SQUARE3 := [Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(1, 1), Vector2i(1, 2),
	Vector2i(1, 3), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]
const BIG_CROSS := [Vector2i(0, 2), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3),
	Vector2i(1, 4), Vector2i(2, 2)]

## How long a battle the orbit is followed through, and how often the focus jumps.
const FOLLOW_SECONDS := 900.0
const FOLLOW_STEP := 0.1
const FOCUS_SECONDS := 1.7

var _stage: Node3D
var _units: Array[Node3D] = []
var _feet: Array = []
var _hud_host: Control
var _menu
var _prompt
var _bars


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DisplayServer.window_set_size(VIEW)
	root.size = VIEW
	_stage = StageScript.new()
	root.add_child(_stage)
	# The poses below are held by hand.
	_stage.set_process(false)
	_build_hud()
	await process_frame

	_hold(Vector2.ZERO, null)
	await _save("empty")

	var actor := {"team": 0, "tile": Vector2i(2, 2)}
	var active := {"team": 0, "tile": Vector2i(2, 2), "kind": "active"}
	_place(FORMATION)
	_stage.set_marks([active])
	_hold(Vector2.ZERO, actor)
	await _save("formation")
	_show_hud(true)
	await _save("menu")
	_show_hud(false)

	var target := {"team": 1, "tile": Vector2i(1, 2)}
	for shape: Array in [["square3", SQUARE3], ["big_cross", BIG_CROSS]]:
		var marks := [active]
		for tile in _all_tiles():
			marks.append({"team": 1, "tile": tile, "kind": "reach"})
		for tile: Vector2i in shape[1]:
			marks.append({"team": 1, "tile": tile, "kind": "aim"})
		_stage.set_marks(marks)
		_hold(Vector2.ZERO, target)
		await _save("aim_%s" % shape[0])
	_stage.set_marks([])

	var span := _idle_span()
	_place(CORNERS)
	_hold(Vector2(span.x, 0.0), null)
	await _save("orbit_left")
	_hold(Vector2(span.y, 0.0), null)
	await _save("orbit_right")

	var lost := _measure(span)
	if lost > 0:
		push_error("FORMATION_STAGE: %d tiles left the screen" % lost)
		quit(1)
		return
	print("FORMATION_STAGE_CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


## Holds the camera at an orbit pose, fully leaned toward a {"team", "tile"} or null.
func _hold(pose: Vector2, focus: Variant) -> void:
	var point: Variant = null
	if focus != null:
		point = _stage.tile_position(focus["team"], focus["tile"])
	_stage.pose_camera(pose, StageScript.lean_goal(point))


# --- Measuring ---------------------------------------------------------------

func _all_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for depth in 3:
		for lane in 5:
			out.append(Vector2i(depth, lane))
	return out


## The least and most yaw the settled orbit reaches.
func _idle_span() -> Vector2:
	var span := Vector2(INF, -INF)
	var t := 10.0
	while t < FOLLOW_SECONDS:
		var yaw: float = _stage.orbit_pose(t).x
		span = Vector2(minf(span.x, yaw), maxf(span.y, yaw))
		t += 0.5
	return span


## Follows a long battle with the focus jumping between tiles on its real spring, then every
## focus at the orbit's outer poses. Returns how many tiles ever left the screen.
func _measure(span: Vector2) -> int:
	var view := Rect2(Vector2.ZERO, Vector2(VIEW))
	var cam: Camera3D = _stage.camera()
	var tiles := []
	for team in 2:
		for tile in _all_tiles():
			var centre: Vector3 = _stage.tile_position(team, tile)
			var along: Vector3 = _stage.toward_enemy(team) * 0.5
			var across := along.rotated(Vector3.UP, PI * 0.5)
			tiles.append({"team": team, "tile": tile, "centre": centre, "corners": [
				centre + along + across, centre + along - across,
				centre - along - across, centre - along + across]})
	var lost := {}
	var stats := {"margin": INF, "menu": -INF, "prompt": -INF, "poses": 0, "missed": 0}
	var menu := _menu_box()
	var prompt_end := float((PixelDrawScript.SCREEN_MARGIN + PixelDrawScript.FRAME_BORDER * 2 + 17)
		* PixelDrawScript.scale_for(VIEW))
	var tall := Vector3.UP * ArcScript.SPRITE_BOX * ArcScript.SPRITE_PIXEL_SIZE
	# `held` poses also check `tile_at`; `menu_up` ones are those a player sees the menu in.
	var look := func(held: bool, menu_up: bool) -> void:
		stats["poses"] += 1
		for i in tiles.size():
			for corner: Vector3 in tiles[i]["corners"]:
				var at := cam.unproject_position(corner)
				if not view.has_point(at):
					lost[i] = true
				stats["margin"] = minf(stats["margin"], minf(
					minf(at.x, view.end.x - at.x), minf(at.y, view.end.y - at.y)))
				if menu_up and at.x > menu.position.x and at.x < menu.end.x:
					stats["menu"] = maxf(stats["menu"], at.y - menu.position.y)
			# The prompt is about as wide as the menu.
			var head := cam.unproject_position(tiles[i]["centre"] + tall)
			if menu_up and head.x > menu.position.x and head.x < menu.end.x:
				stats["prompt"] = maxf(stats["prompt"], prompt_end - head.y)
			if held:
				var hit: Dictionary = _stage.tile_at(cam.unproject_position(tiles[i]["centre"]))
				if hit != {"team": tiles[i]["team"], "tile": tiles[i]["tile"]}:
					stats["missed"] += 1

	_hold(Vector2.ZERO, null)
	look.call(true, true)
	print("rest: tiles reach %.0f px under the menu, heads %.0f px behind the prompt, %.0f px from the screen edge" % [
		stats["menu"], stats["prompt"], stats["margin"]])

	for yaw in [StageScript.ORBIT_ENTRANCE_YAW, 0.0, span.x, span.y]:
		for rise in [-StageScript.ORBIT_IDLE_RISE, 0.0, StageScript.ORBIT_IDLE_RISE]:
			for focus in [null] + tiles:
				_hold(Vector2(yaw, rise), focus)
				look.call(true, yaw != StageScript.ORBIT_ENTRANCE_YAW
					and (focus == null or focus["team"] == 0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_stage.restart_orbit()
	var t := 0.0
	var next_focus := 0.0
	while t < FOLLOW_SECONDS:
		if t >= next_focus:
			next_focus = t + FOCUS_SECONDS
			_stage.set_focus(tiles[rng.randi_range(0, tiles.size() - 1)]["centre"])
		_stage._process(FOLLOW_STEP)
		look.call(false, false)
		t += FOLLOW_STEP
	print("orbit: idle yaw %.1f to %.1f, %d poses, %d tiles left the screen, closest %.0f px from the edge, at most %.0f px under the menu and %.0f px behind the prompt, %d wrong tile_at" % [
		span.x, span.y, stats["poses"], lost.size(), stats["margin"], stats["menu"], stats["prompt"], stats["missed"]])
	return lost.size() + int(stats["missed"])


## The open main menu in screen pixels.
func _menu_box() -> Rect2:
	var scale := float(PixelDrawScript.scale_for(VIEW))
	var box := Rect2(_menu.covered_rect())
	return Rect2(box.position * scale, box.size * scale)


# --- Fighters and HUD --------------------------------------------------------

func _place(entries: Array) -> void:
	for unit in _units:
		unit.free()
	_units.clear()
	_feet.clear()
	for entry: Array in entries:
		var unit := _make_unit(entry[2])
		unit.position = _stage.tile_position(entry[0], entry[1])
		_stage.add_child(unit)
		_units.append(unit)
		_feet.append({"team": entry[0], "unit": unit})


## A fighter as the arc prototype builds one: a 32 px sprite that only turns, and a shadow.
func _make_unit(look: Array) -> Node3D:
	var image: Image = (load(look[0]) as Texture2D).get_image()
	var frame: Rect2i = look[1]
	var art: Image = ArcScript.fit_sprite(image,
		frame if frame.size != Vector2i.ZERO else Rect2i(Vector2i.ZERO, image.get_size()))
	var size := Vector2(art.get_size()) * ArcScript.SPRITE_PIXEL_SIZE
	var unit := Node3D.new()
	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(art)
	sprite.pixel_size = ArcScript.SPRITE_PIXEL_SIZE
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.position.y = size.y * 0.5
	unit.add_child(sprite)
	var shadow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x * 0.9, size.x * 0.35)
	shadow.mesh = quad
	shadow.rotation_degrees.x = -90.0
	shadow.position.y = 0.01
	var gradient := Gradient.new()
	gradient.set_color(0, ArcScript.SHADOW_COLOR)
	gradient.set_color(1, Color(0, 0, 0, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.material_override = material
	unit.add_child(shadow)
	return unit


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var hud := Control.new()
	_bars = FeetBarsScript.new()
	_menu = MenuScript.new()
	_menu.pitch = ArcScript.MENU_PITCH
	_menu.cell_width = ArcScript.MENU_CELL_WIDTH
	_menu.column_gap = ArcScript.MENU_COLUMN_GAP
	_menu.pad = ArcScript.MENU_PAD
	_menu.columns = 2
	_prompt = PromptScript.new()
	for part: Control in [_bars, _menu, _prompt]:
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud.add_child(part)
	_hud_host = PixelDrawScript.build_host(hud, VIEW)
	layer.add_child(_hud_host)
	_menu.open(["Action", "Item", "Move", "Options", "Run"] as Array[String], 0)
	_menu.disabled = [1, 4] as Array[int]
	_prompt.set_line("A1: choose an action.")
	_show_hud(false)


func _show_hud(shown: bool) -> void:
	_hud_host.visible = shown
	if not shown:
		return
	var scale := float(PixelDrawScript.scale_for(VIEW))
	var bars := []
	for i in _feet.size():
		bars.append({"id": i, "team": _feet[i]["team"], "hp": 3, "max_hp": 3,
			"feet": _stage.camera().unproject_position(_feet[i]["unit"].global_position) / scale})
	_bars.set_units(bars, [Rect2i(_menu.covered_rect())] as Array[Rect2i])


func _save(name: String) -> void:
	# The HUD's canvas draws a frame behind the stage.
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
