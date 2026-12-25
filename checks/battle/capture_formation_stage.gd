## Renders the formation battle's stage so it can be looked at, and measures its camera.
##
## The camera frames what the scene names (`FormationStage.set_frame`); these pictures use
## the framings the battle scene uses:
##
##   empty.png         the whole board, as behind the team selection
##   formation.png     a unit's turn: that unit alone, in the room above the main menu
##   menu.png          the same with the prompt, the main menu and the feet bars
##   aim_square3.png   a square3 aim: every enemy tile can be chosen, so all fifteen
##   aim_big_cross.png a big_cross aim, the same way
##   blow.png          the big_cross playing: the caster and where it lands
##   blow_wide.png     the widest action: a back-corner caster on a whole side
##   orbit_left.png    the aim framing at the idle orbit's two extremes, a fighter on every
##   orbit_right.png   corner tile
##
##   plane_<name>_{board,menu,aim_square3}.png   the whole board, a turn and an aim on every plane
##
## and, for Henri to compare, `alternatives/<name>_{menu,aim_big_cross,blow}.png` at the
## other closest distances in ALTERNATIVES.
##
## It then prints, over every framing at every pose of the entrance, the idle orbit and the
## lean:
##   - how many framed points (tile corners and the head above each tile) ever leave their
##     screen box, which keeps clear of the prompt and the windows (must be 0);
##   - whether `tile_at` finds every framed tile again from its centre (must be all);
##   - the camera's distance and a 32 px sprite's width at 1280x720 in each framing;
## and, with the framing jumping on its real spring, how far points stray outside the box
## while the camera glides, and how long until it has settled.
##
## The images land in `battle_output/formation_stage/`, which is gitignored. Needs a
## renderer, so it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_stage.gd

extends SceneTree

const StageScript = preload("res://battle/formation/FormationStage.gd")
const ArcScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const PixelDrawScript = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const PromptScript = preload("res://battle/arc_prototype/hud/ArcPromptPlate.gd")
const FeetBarsScript = preload("res://battle/arc_prototype/hud/ArcFeetBars.gd")
const OUT_DIR := "res://battle_output/formation_stage"
const VIEW := Vector2i(1280, 720)
## The battle scene's gap between the board and the prompt or a window, in HUD pixels.
const ROOM_GAP := 8
## Other closest distances to show Henri, beside the stage's own.
const ALTERNATIVES := {"closer": 11.0, "farther": 16.5}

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

## How long a battle the spring is followed through, and how often the framing jumps.
const FOLLOW_SECONDS := 600.0
const FOLLOW_STEP := 1.0 / 60.0
const FRAME_SECONDS := 2.5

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR + "/alternatives"))
	DisplayServer.window_set_size(VIEW)
	root.size = VIEW
	_stage = StageScript.new()
	root.add_child(_stage)
	# The poses below are held by hand.
	_stage.set_process(false)
	_build_hud()
	await process_frame

	_stage.set_frame([], _room())
	_stage.hold(Vector2.ZERO, 0.0)
	await _save("empty")

	_place(FORMATION)
	await _shoot_turn("")
	for shape: Array in [["square3", SQUARE3], ["big_cross", BIG_CROSS]]:
		await _shoot_aim(shape[0], shape[1], "")
	await _shoot_blow(BIG_CROSS, "blow", "")
	# The widest: a back-corner caster and a whole side.
	_place(CORNERS)
	_frame_tiles([{"team": 0, "tile": Vector2i(2, 0)}] + _side(1), _room())
	_stage.set_marks(_marks(0, Vector2i(2, 0), _all_tiles(), "aim"))
	_hold_on({"team": 0, "tile": Vector2i(2, 0)})
	await _save("blow_wide")

	_place(FORMATION)
	for plane: String in StageScript.PlaneScript.names():
		_stage.plane = plane
		_frame_tiles([], _room())
		_stage.hold(Vector2.ZERO, 0.0)
		await _save("plane_%s_board" % plane)
		await _shoot_turn("plane_%s_" % plane)
		await _shoot_aim("square3", SQUARE3, "plane_%s_" % plane)
	_stage.plane = StageScript.PlaneScript.DEFAULT
	_place(CORNERS)

	var span := _idle_span()
	_frame_tiles(_side(1), _room())
	_stage.set_marks(_marks(0, Vector2i(2, 2), _all_tiles(), "reach"))
	var middle: Vector3 = _stage.tile_position(1, Vector2i(1, 2))
	_stage.hold(Vector2(span.x, 0.0), StageScript.lean_goal(middle))
	await _save("orbit_left")
	_stage.hold(Vector2(span.y, 0.0), StageScript.lean_goal(middle))
	await _save("orbit_right")
	_stage.set_marks([])

	for name: String in ALTERNATIVES:
		_stage.closest = ALTERNATIVES[name]
		_place(FORMATION)
		await _shoot_turn("alternatives/%s_" % name)
		var turn_width := _sprite_width(_stage.tile_position(0, Vector2i(2, 2)))
		await _shoot_aim("big_cross", BIG_CROSS, "alternatives/%s_" % name)
		var aim_width := _sprite_width(_stage.tile_position(1, Vector2i(1, 2)))
		await _shoot_blow(BIG_CROSS, "blow", "alternatives/%s_" % name)
		print("alternative %s: closest %.1f, a sprite %.0f px wide on a turn, %.0f aiming" % [name,
			ALTERNATIVES[name], turn_width, aim_width])
	_stage.closest = StageScript.CAMERA_CLOSEST

	var failed := _measure(span) + _follow()
	if failed > 0:
		push_error("FORMATION_STAGE: %d framing failures" % failed)
		quit(1)
		return
	print("FORMATION_STAGE_CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


## A2 at (2, 2) takes its turn: the room above the menu, then the menu itself.
func _shoot_turn(prefix: String) -> void:
	var actor := {"team": 0, "tile": Vector2i(2, 2)}
	_frame_tiles([actor], _turn_room())
	_stage.set_marks(_marks(0, Vector2i(2, 2), [], ""))
	_hold_on(actor)
	if prefix == "":
		await _save("formation")
	_show_hud(true, true, "A1: choose an action.")
	await _save(prefix + "menu")
	_show_hud(false)


## Every enemy tile can be chosen; the shape is aimed at (1, 2).
func _shoot_aim(shape: String, tiles: Array, prefix: String) -> void:
	_frame_tiles(_side(1), _room())
	var marks := _marks(0, Vector2i(2, 2), _all_tiles(), "reach")
	for tile: Vector2i in tiles:
		marks.append({"team": 1, "tile": tile, "kind": "aim"})
	_stage.set_marks(marks)
	_hold_on({"team": 1, "tile": Vector2i(1, 2)})
	_show_hud(true, false, "A1: choose a tile.")
	await _save("%saim_%s" % [prefix, shape])
	_show_hud(false)
	_stage.set_marks([])


## The shape playing: its caster and where it lands.
func _shoot_blow(tiles: Array, name: String, prefix: String) -> void:
	var framed: Array = [{"team": 0, "tile": Vector2i(2, 2)}]
	for tile: Vector2i in tiles:
		framed.append({"team": 1, "tile": tile})
	_frame_tiles(framed, _room())
	_stage.set_marks(_marks(0, Vector2i(2, 2), tiles, "aim"))
	var middle: Vector3 = (_stage.tile_position(0, Vector2i(2, 2)) + _stage.tile_position(1, Vector2i(1, 2))) * 0.5
	_stage.hold(Vector2.ZERO, StageScript.lean_goal(middle))
	_show_hud(true, false, "A1: a spell.")
	await _save(prefix + name)
	_show_hud(false)
	_stage.set_marks([])


func _frame_tiles(tiles: Array, box: Rect2) -> void:
	_stage.set_frame(tiles, box)


## Holds the camera at rest, fully leaned toward a {"team", "tile"}.
func _hold_on(focus: Dictionary) -> void:
	_stage.hold(Vector2.ZERO, StageScript.lean_goal(_stage.tile_position(focus["team"], focus["tile"])))


## The actor's active mark, plus `tiles` on team B as `kind`.
func _marks(team: int, tile: Vector2i, tiles: Array, kind: String) -> Array:
	var marks := [{"team": team, "tile": tile, "kind": "active"}]
	for other: Vector2i in tiles:
		marks.append({"team": 1, "tile": other, "kind": kind})
	return marks


# --- Rooms, as the battle scene computes them ----------------------------------

func _scale() -> float:
	return float(PixelDrawScript.scale_for(VIEW))


func _prompt_bottom() -> float:
	return float((PixelDrawScript.SCREEN_MARGIN + PixelDrawScript.FRAME_BORDER * 2 + 17) * _scale())


## Under the prompt, inside the margin, above the lowest feet bars.
func _room() -> Rect2:
	var margin := PixelDrawScript.SCREEN_MARGIN * _scale()
	var top := _prompt_bottom() + ROOM_GAP * _scale()
	var bottom := VIEW.y - margin - ROOM_GAP * _scale()
	return Rect2(margin, top, VIEW.x - margin * 2.0, bottom - top)


## The room above the main menu.
func _turn_room() -> Rect2:
	var room := _room()
	room.end.y = (_menu.window_rect().position.y - ROOM_GAP) * _scale()
	return room


# --- Measuring ---------------------------------------------------------------

func _all_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for depth in 3:
		for lane in 5:
			out.append(Vector2i(depth, lane))
	return out


func _side(team: int) -> Array:
	var out := []
	for tile in _all_tiles():
		out.append({"team": team, "tile": tile})
	return out


## Every framing the battle uses, as [name, tiles, box, lean focus]: the whole board; a turn
## on every tile; a step from every tile; aiming at either side; a one-tile blow and a whole
## side from every tile.
func _framings() -> Array:
	var out := [["board", [], _room(), null]]
	for team in 2:
		for tile in _all_tiles():
			var standing := {"team": team, "tile": tile}
			var point: Vector3 = _stage.tile_position(team, tile)
			out.append(["turn", [standing], _turn_room(), point])
			var step: Array = [standing]
			for other in _all_tiles():
				if absi(other.x - tile.x) + absi(other.y - tile.y) == 1:
					step.append({"team": team, "tile": other})
			out.append(["step", step, _room(), point])
			var foe := 1 - team
			out.append(["blow", [standing, {"team": foe, "tile": tile}], _room(), point])
			out.append(["blow_side", [standing] + _side(foe), _room(), point])
		out.append(["aim", _side(team), _room(), _stage.tile_position(team, Vector2i(1, 2))])
	return out


## The least and most yaw the settled orbit reaches.
func _idle_span() -> Vector2:
	var span := Vector2(INF, -INF)
	var t := 10.0
	while t < 900.0:
		var yaw: float = _stage.orbit_pose(t).x
		span = Vector2(minf(span.x, yaw), maxf(span.y, yaw))
		t += 0.5
	return span


## How far outside `box` the framed points of `tiles` are, in screen pixels (0 inside), and
## how many framed tile centres `tile_at` does not find again.
func _look(tiles: Array, box: Rect2) -> Vector2:
	var cam: Camera3D = _stage.camera()
	var framed := tiles if not tiles.is_empty() else _side(0) + _side(1)
	var out := 0.0
	var missed := 0
	for entry: Dictionary in framed:
		var centre: Vector3 = _stage.tile_position(entry["team"], entry["tile"])
		var along: Vector3 = _stage.toward_enemy(entry["team"]) * (0.5 - StageScript.TILE_INSET)
		var across := along.rotated(Vector3.UP, PI * 0.5)
		for point: Vector3 in [centre + along + across, centre + along - across, centre - along - across,
				centre - along + across, centre + Vector3.UP * StageScript.HEAD_ROOM]:
			var at := cam.unproject_position(point)
			out = maxf(out, maxf(maxf(box.position.x - at.x, at.x - box.end.x),
				maxf(box.position.y - at.y, at.y - box.end.y)))
		if _stage.tile_at(cam.unproject_position(centre)) != {"team": entry["team"], "tile": entry["tile"]}:
			missed += 1
	return Vector2(out, missed)


## A 32 px sprite's width on screen, standing at `point`.
func _sprite_width(point: Vector3) -> float:
	var cam: Camera3D = _stage.camera()
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized() * ArcScript.SPRITE_BOX * ArcScript.SPRITE_PIXEL_SIZE * 0.5
	var top := point + Vector3.UP * 0.5
	return cam.unproject_position(top + right).x - cam.unproject_position(top - right).x


## Every framing at the entrance's start, at rest and at the idle orbit's extremes, each with
## both tilts and both full leans. Returns the failures.
func _measure(span: Vector2) -> int:
	var stats := {}
	var poses := 0
	var lost := 0
	var missed := 0
	var worst := 0.0
	for framing: Array in _framings():
		_stage.set_frame(framing[1], framing[2])
		var kind: String = framing[0]
		if not stats.has(kind):
			stats[kind] = {"near": INF, "far": -INF, "wide": -INF, "narrow": INF}
		for yaw in [StageScript.ORBIT_ENTRANCE_YAW, 0.0, span.x, span.y]:
			for tilt in [-StageScript.ORBIT_IDLE_TILT, 0.0, StageScript.ORBIT_IDLE_TILT]:
				for lean in [-StageScript.LEAN_YAW, StageScript.lean_goal(framing[3]), StageScript.LEAN_YAW]:
					_stage.hold(Vector2(yaw, tilt), lean)
					poses += 1
					var seen := _look(framing[1], framing[2])
					worst = maxf(worst, seen.x)
					if seen.x > 1.0:
						lost += 1
					missed += int(seen.y)
					if yaw == StageScript.ORBIT_ENTRANCE_YAW:
						continue
					var distance: float = _stage.camera().global_position.distance_to(_stage._look)
					var width := _sprite_width(_stage._look)
					var entry: Dictionary = stats[kind]
					entry["near"] = minf(entry["near"], distance)
					entry["far"] = maxf(entry["far"], distance)
					entry["wide"] = maxf(entry["wide"], width)
					entry["narrow"] = minf(entry["narrow"], width)
	for kind: String in stats:
		var entry: Dictionary = stats[kind]
		print("%-9s distance %.1f to %.1f, a sprite %.0f to %.0f px wide" % [kind, entry["near"], entry["far"],
			entry["narrow"], entry["wide"]])
	print("framing: %d poses, %d with a point outside its box (worst %.1f px), %d wrong tile_at" % [
		poses, lost, worst, missed])
	return lost + missed


## A long battle on the real springs: the framing jumps at random every FRAME_SECONDS. Prints
## how far points stray while the camera glides and when it is back inside. Returns the
## failures: a framing still outside its box after its first second.
func _follow() -> int:
	var framings := _framings()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_stage.restart_orbit()
	_stage.snap()
	var t := 0.0
	var next := 0.0
	var since := 0.0
	var current: Array = framings[0]
	var gliding := 0.0
	var late := 0
	var late_worst := 0.0
	var settle := 0.0
	while t < FOLLOW_SECONDS:
		if t >= next:
			next = t + FRAME_SECONDS
			since = 0.0
			current = framings[rng.randi_range(0, framings.size() - 1)]
			_stage.set_frame(current[1], current[2])
			_stage.set_focus(current[3])
		_stage._process(FOLLOW_STEP)
		var out := _look(current[1], current[2]).x
		if out > 1.0:
			if since < 1.0:
				gliding = maxf(gliding, out)
				settle = maxf(settle, since)
			else:
				late += 1
				late_worst = maxf(late_worst, out)
		t += FOLLOW_STEP
		since += FOLLOW_STEP
	print("glide: %.0f s, framing every %.1f s: at most %.0f px outside while gliding, inside after %.2f s, %d late frames (worst %.1f px)" % [
		FOLLOW_SECONDS, FRAME_SECONDS, gliding, settle, late, late_worst])
	return late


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
	_show_hud(false)


func _show_hud(shown: bool, menu: bool = false, line: String = "") -> void:
	_hud_host.visible = shown
	if not shown:
		return
	_menu.visible = menu
	_prompt.set_line(line)
	var bars := []
	for i in _feet.size():
		bars.append({"id": i, "team": _feet[i]["team"], "hp": 3, "max_hp": 3,
			"feet": _stage.camera().unproject_position(_feet[i]["unit"].global_position) / _scale()})
	var menus: Array[Rect2i] = []
	if menu:
		menus.append(Rect2i(_menu.covered_rect()))
	_bars.set_units(bars, menus)


func _save(name: String) -> void:
	# The HUD's canvas draws a frame behind the stage.
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
