## ArcBattlePrototype - a fourth battle mode, as a playable prototype.
##
## The arena is the tetris battle's backdrop idea with nothing on top of it: a
## sky, a flat ground plane, and two teams standing on facing arcs, every
## character a flat pixel-art sprite turned to the camera. The battle itself is
## a classic JRPG round: fastest first, each fighter picks an action (an
## elementless Punch, Slash or Press, or a spell) or Defend, and the result
## plays out on the arena. The player's menu offers Action; its other entries
## are placeholders, and Defend is left to the AI. Every fighter is a catalog monster (its name is the roster's
## `monster` key) and casts its catalog spells under the canonical rules.
##
## It is also the test bed for the hop-per-digit hit number
## (`effects/HopDamageNumber.gd`) and the miss dodge. Keys 1-5 switch the number
## style live, so the candidates can be compared on the same battle; style 5 is
## the shipping arcing number, for reference.
##
## Prototype boundaries: the rules live in `ArcBattleRules.gd` (headless, not
## `BattleSimulator`), and the HUD is the prototype's own (`hud/`): a card per
## fighter down each side, team A left and team B right, a prompt plate, and a
## two-column action menu. It is drawn on a ~240-line pixel canvas in the old
## black-and-white window art, with modern behaviour on top (cards tremble on
## hits, HP counts and drains). Windows may overlap. Nothing here is wired into
## the hex battle or its setup screen.
##
## Keys: arrows move in the action menu, Enter/Space or a click chooses (Action
## opens the action window: left and right change the tab, the elementless
## actions first and then one per element, up and down the action, Enter or a
## click uses a ready one), arrows pick a target, Esc
## goes back; targets can be
## clicked on the arena or on their card. Cards rest tucked at the screen
## edges: the mouse near a column brings it out, and holding Tab brings all of
## them out. 1-5 number style, H test hits, M test misses, A
## auto-battle for your team, R new battle, F1 hides or shows the key help.

extends Node

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const HopNumberScript = preload("res://effects/HopDamageNumber.gd")
const BillboardScript = preload("res://effects/DamageNumberBillboard.gd")
const NoggThemeScript = preload("res://ui/NoggTheme.gd")
const PixelDrawScript = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const CardsScript = preload("res://battle/arc_prototype/hud/ArcTeamCards.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const SpellWindowScript = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")
const WorldBoardsScript = preload("res://battle/arc_prototype/world/ArcWorldBoards.gd")
const FeetBarsScript = preload("res://battle/arc_prototype/hud/ArcFeetBars.gd")
## The fighter cards stand in the world as boards; the side-card HUD is kept, hidden, so it
## can come back by flipping this.
const SHOW_SIDE_CARDS := false
const PromptScript = preload("res://battle/arc_prototype/hud/ArcPromptPlate.gd")
const SKY_SHADER = preload("res://assets/textures/retro_sky_2d.gdshader")

## Fighters built from sprites already in the project, labelled by slot because
## naming them is Henri's call. Each plays a catalog monster (my default pairing
## of sprite and monster); stats, elements and spells come from the catalog via
## the rules. `frame` picks one cell of a sheet; the opaque part of that cell is
## what gets drawn, standing on the ground.
const KATHERINE := "res://assets/textures/Katherine with Hoshigami Style.png"
const POT_GIRL := "res://assets/textures/Pot Girl.png"
const CROAK := "res://assets/textures/Croak.png"
const ICE_GOLEM := "res://assets/textures/Ice Golem.png"
const SHEET := "res://assets/textures/Hillslingon.png"
const ROSTER := [
	{"label": "A1", "team": 0, "monster": "Walker of the Woods",
		"texture": KATHERINE, "frame": Rect2i(22, 0, 42, 64)},
	{"label": "A2", "team": 0, "monster": "Healer Mage",
		"texture": POT_GIRL},
	{"label": "A3", "team": 0, "monster": "Polar Weather Wizard",
		"texture": SHEET, "frame": Rect2i(32, 80, 32, 32)},
	{"label": "A4", "team": 0, "monster": "Paper Cat",
		"texture": SHEET, "frame": Rect2i(0, 80, 32, 32)},
	{"label": "B1", "team": 1, "monster": "Lilypad Tender",
		"texture": CROAK, "frame": Rect2i(0, 0, 48, 32)},
	{"label": "B2", "team": 1, "monster": "Snowzilla",
		"texture": ICE_GOLEM},
	{"label": "B3", "team": 1, "monster": "Megidos",
		"texture": SHEET, "frame": Rect2i(64, 80, 32, 32)},
	{"label": "B4", "team": 1, "monster": "Kraken Summoner",
		"texture": CROAK, "frame": Rect2i(96, 0, 48, 32)},
]

## Arena. Team A stands on an arc in the board's bottom-left corner (nearest
## the camera), team B on one in the top-right corner; each arc is part of one
## circle around the centre, so the ends of a line sit nearer the enemy than its
## middle and the two lines face each other across the board's diagonal.
##
## The ground is a small square board floating in the sky, gameboard-sized:
## just big enough for both lines, with the sky showing past every edge.
const BOARD_SIZE := 6.4
const BOARD_THICKNESS := 0.3
const BOARD_TOP_COLOR := Color(0.39, 0.45, 0.30)
const BOARD_SIDE_COLOR := Color(0.24, 0.20, 0.15)
const ARC_RADIUS := 2.5
const ARC_SPAN_DEGREES := 116.0
## How far the whole formation is turned about the vertical axis: 0 would put
## the teams straight left and right; 45 puts them on the diagonal, team A
## toward the bottom-left corner and team B toward the top-right.
const FORMATION_TURN_DEGREES := 45.0
## The circle's centre sits a little toward the camera, so the lines use the
## board's front half too and the back fighters are not crowded by the front.
const ARC_CENTRE_Z := 0.1
## Every sprite is fitted inside a SPRITE_BOX x SPRITE_BOX pixel box (larger
## art is scaled down with nearest-neighbour; smaller art keeps its size), and
## every sprite pixel is the same world size, so all fighters share one pixel
## density.
const SPRITE_BOX := 32
const SPRITE_PIXEL_SIZE := 0.03
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)
const CAMERA_POSITION := Vector3(0.0, 7.0, 13.4)
const CAMERA_TARGET := Vector3(0.0, -0.2, -0.2)
const CAMERA_FOV := 23.0
## The camera orbits CAMERA_TARGET, Colosseum-style, on two layers multiplied onto its yaw
## and height (docs/VFX_DESIGN.md, "Living motion"):
##   - an entrance per battle: a damped spring from ORBIT_ENTRANCE_YAW down to rest, which
##     swings past rest once before settling;
##   - an idle sway that never resolves: noise at two unrelated rates, its amplitude ramping
##     up on the same decay that kills the entrance.
## O switches it off (the camera then holds the rest pose).
const ORBIT_ENTRANCE_YAW := 38.0
const ORBIT_ENTRANCE_PERIOD := 5.2
const ORBIT_ENTRANCE_DECAY := 0.75
const ORBIT_IDLE_YAW := 24.0
const ORBIT_IDLE_RISE := 0.45
const ORBIT_RATE_SLOW := 0.037
const ORBIT_RATE_FAST := 0.093
const ORBIT_NOISE_SEED := 7
## On top of the orbit, the camera leans toward what matters now: the actor while it
## chooses, the selected target while targeting, and the midpoint of actor and target while
## an action plays. The look point pans LEAN_PAN of the way toward that focus sideways and
## LEAN_PAN_DEPTH of the way in depth (on the ground plane) and the yaw swings up to LEAN_YAW degrees to the focus's side, full at
## LEAN_REACH world units off centre. Both follow on a soft spring (LEAN_PERIOD seconds,
## damping LEAN_DAMPING) that swings a touch past and settles, so a change of focus reads
## as the camera moving there rather than snapping.
const LEAN_PAN := 0.3
## Depth (toward or away from the camera) pans less: leaning back toward the far row would
## otherwise push the near row under the menu.
const LEAN_PAN_DEPTH := 0.12
const LEAN_YAW := 7.0
const LEAN_REACH := 3.0
const LEAN_PERIOD := 1.25
const LEAN_DAMPING := 0.68

## The player's command menu, in reading order across two columns, as the
## user listed it. Action opens the action window (`"spells": true`): the
## elementless actions, then the spell sets; Item, A, B and Run have nothing
## behind them yet.
const MENU_ENTRIES := [
	{"label": "Action", "actions": [], "spells": true},
	{"label": "Item", "actions": []},
	{"label": "A", "actions": []},
	{"label": "B", "actions": []},
	{"label": "Run", "actions": []},
]
## The menu windows' buttons and room, in art pixels: row pitch, narrowest
## button, gap between columns, padding inside the frame.
const MENU_PITCH := 18
const MENU_CELL_WIDTH := 80
const MENU_COLUMN_GAP := 6
const MENU_PAD := 6

## Motion, in seconds and world units.
const STEP_FORWARD := 0.3
const STEP_TIME := 0.14
const LUNGE := 0.3
const LUNGE_TIME := 0.10
const CAST_TIME := 0.32
const TARGET_STAGGER := 0.09
const DODGE_DISTANCE := 0.35
const DODGE_HEIGHT := 0.18
const DODGE_OUT := 0.14
const DODGE_HOLD := 0.12
const DODGE_BACK := 0.18
## Taking a hit: snap this far away from the attackers, stay, snap back.
const KNOCK_DISTANCE := 0.1
const KNOCK_HOLD := 0.16
const DOWN_FADE := 0.45
const AI_THINK := 0.35
const BETWEEN_TURNS := 0.15
## Gap between the top of the sprite and the bottom of its number.
const NUMBER_CLEARANCE := 0.12

## The fifth number style: the shipping arcing number, kept for comparison.
const STYLE_SHIPPING_ARC := 4
const SAMPLE_HITS := [8, 64, 512, 4096]

const PHASE_BUSY := "busy"
const PHASE_COMMAND := "command"
const PHASE_TARGET := "target"
const PHASE_OVER := "over"

var rules = RulesScript.new()
var number_style := HopNumberScript.STYLE_WAVE
var auto_team_a := false
var orbit_enabled := true
var _orbit_t := 0.0
var _orbit_noise: FastNoiseLite
## The lean's spring state: x/z pan and yaw, with their velocities.
var _lean := Vector3.ZERO
var _lean_velocity := Vector3.ZERO
## The target of the action now playing, for the lean; -1 when none.
var _lean_strike := -1

var _camera: Camera3D
var _world: Node3D
var _units := {}
var _number_layer: Control
var _theme: Theme
var _hud_host: SubViewportContainer
var _cards
var _boards
var _feet_bars
var _menu
## The spell window, opened in the main menu's place.
var _sub_menu
var _prompt
var _target_marker: Control
var _help: Label
var _phase := PHASE_BUSY
## Main-menu entries: {"label", "actions"[, "spells"]}, from `MENU_ENTRIES`. The
## "spells" entry opens the spell window; one with no actions and no spells is
## shown dim and does nothing yet.
var _entries: Array[Dictionary] = []
var _command_index := 0
var _sub_open := false
var _sub_set := 0
var _sub_index := 0
var _pending_action := ""
var _targets: Array[int] = []
var _target_index := 0
var _seed := 1
var _battle_generation := 0


func _ready() -> void:
	NoggThemeScript.configure_for_window_height(get_window().size.y)
	_theme = NoggThemeScript.build_game_theme()
	_build_world()
	_build_ui()
	await get_tree().process_frame
	start_battle()


func _process(delta: float) -> void:
	if _camera != null:
		_orbit_t += delta
		_step_lean(delta)
		_place_camera(orbit_pose(_orbit_t) if orbit_enabled else Vector2.ZERO)
	if _boards != null and _menu != null:
		_boards.set_keep_out(_board_keep_out())
		var hud_scale := float(PixelDrawScript.scale_for(Vector2i(get_viewport().get_visible_rect().size)))
		var bars: Array[Rect2] = []
		for u: Dictionary in _feet_bar_units():
			if int(u["hp"]) > 0:
				var bar := Rect2(FeetBarsScript.bar_rect(u["feet"]).grow_side(SIDE_LEFT, FeetBarsScript.CAP_W))
				bars.append(Rect2(bar.position * hud_scale, bar.size * hud_scale))
		_boards.set_soft_keep_out(bars)
		var art := 1.0 / hud_scale
		var menus: Array[Rect2i] = []
		for menu in [_menu, _sub_menu]:
			if menu.visible:
				menus.append(menu.covered_rect())
		var boards: Array[Rect2i] = []
		for id in _units:
			if _boards.is_shown(int(id)):
				var box: Rect2 = _boards.board_screen_box(int(id))
				boards.append(Rect2i(Rect2(box.position * art, box.size * art)))
		_feet_bars.set_units(_feet_bar_units(), menus, boards)
	if _target_marker == null:
		return
	_target_marker.visible = _phase == PHASE_TARGET and not _targets.is_empty()
	if _target_marker.visible:
		var anchor := head_screen_position(_targets[_target_index])
		_target_marker.position = (anchor - Vector2(_target_marker.size.x * 0.5,
			_target_marker.size.y)).round()


## The orbit at clock `t` seconds into the battle: x is the yaw in degrees around
## CAMERA_TARGET, y the camera's rise in world units.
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


func _place_camera(pose: Vector2) -> void:
	var look := CAMERA_TARGET + Vector3(_lean.x, 0.0, _lean.z)
	var offset := (CAMERA_POSITION - CAMERA_TARGET).rotated(Vector3.UP, deg_to_rad(pose.x + _lean.y))
	offset.y += pose.y
	_camera.look_at_from_position(look + offset, look, Vector3.UP)


## The fighter or point the camera leans toward now, or null for none.
func lean_focus() -> Variant:
	if _units.is_empty() or _phase == PHASE_OVER:
		return null
	if _phase == PHASE_TARGET and not _targets.is_empty():
		return _root(_targets[_target_index]).global_position
	var actor: int = rules.current_id
	if actor < 0 or not _units.has(actor):
		return null
	if _lean_strike != -1 and _units.has(_lean_strike) and _lean_strike != actor:
		return (_root(actor).global_position + _root(_lean_strike).global_position) * 0.5
	return _root(actor).global_position


## The lean's resting value for a focus point: x/z pan and yaw in degrees.
static func lean_goal(focus: Variant) -> Vector3:
	if focus == null:
		return Vector3.ZERO
	var off: Vector3 = (focus as Vector3) - CAMERA_TARGET
	return Vector3(off.x * LEAN_PAN, LEAN_YAW * clampf(off.x / LEAN_REACH, -1.0, 1.0), off.z * LEAN_PAN_DEPTH)


func _step_lean(delta: float) -> void:
	var stiffness := pow(TAU / LEAN_PERIOD, 2.0)
	var friction := 2.0 * LEAN_DAMPING * sqrt(stiffness)
	var goal := lean_goal(lean_focus())
	# Semi-implicit Euler in small steps, so a long frame cannot blow the spring up.
	var steps := maxi(1, ceili(delta / 0.01))
	var h := delta / float(steps)
	for i in steps:
		_lean_velocity += ((goal - _lean) * stiffness - _lean_velocity * friction) * h
		_lean += _lean_velocity * h


# --- Arena -------------------------------------------------------------------

func _build_world() -> void:
	var sky_layer := CanvasLayer.new()
	sky_layer.name = "Sky"
	sky_layer.layer = -1
	add_child(sky_layer)
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky.material = sky_material
	sky_layer.add_child(sky)

	_world = Node3D.new()
	_world.name = "Arena"
	add_child(_world)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_world.add_child(world_environment)

	# The board's body, with its top face at y = 0, and a separate top so the
	# edge reads as a slab rather than a flat sheet. It turns with the
	# formation, so the two lines sit square on it, across from each other.
	var board_turn := deg_to_rad(FORMATION_TURN_DEGREES)
	var board := MeshInstance3D.new()
	board.name = "Board"
	var box := BoxMesh.new()
	box.size = Vector3(BOARD_SIZE, BOARD_THICKNESS, BOARD_SIZE)
	board.mesh = box
	board.position.y = -BOARD_THICKNESS * 0.5
	board.rotation.y = board_turn
	board.material_override = _flat_material(BOARD_SIDE_COLOR)
	_world.add_child(board)
	var top := MeshInstance3D.new()
	top.name = "BoardTop"
	var plane := PlaneMesh.new()
	plane.size = Vector2(BOARD_SIZE, BOARD_SIZE)
	top.mesh = plane
	top.position.y = 0.002
	top.rotation.y = board_turn
	top.material_override = _flat_material(BOARD_TOP_COLOR)
	_world.add_child(top)

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = CAMERA_FOV
	_world.add_child(_camera)
	_orbit_noise = FastNoiseLite.new()
	_orbit_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_orbit_noise.seed = ORBIT_NOISE_SEED
	_orbit_noise.frequency = 1.0
	_place_camera(Vector2.ZERO)
	_camera.current = true
	_boards = WorldBoardsScript.new()
	_boards.name = "Boards"
	_world.add_child(_boards)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## Where fighter `index` of `count` on `team` stands.
static func arc_position(team: int, index: int, count: int) -> Vector3:
	var t := 0.5 if count <= 1 else float(index) / float(count - 1)
	var angle := deg_to_rad(lerpf(-ARC_SPAN_DEGREES * 0.5, ARC_SPAN_DEGREES * 0.5, t))
	var side := -1.0 if team == RulesScript.TEAM_A else 1.0
	var flat := Vector3(side * cos(angle) * ARC_RADIUS, 0.0, sin(angle) * ARC_RADIUS)
	return flat.rotated(Vector3.UP, deg_to_rad(FORMATION_TURN_DEGREES)) + Vector3(0.0, 0.0, ARC_CENTRE_Z)


## Unit vector from a team's line toward the centre of the arena.
static func toward_centre(team: int) -> Vector3:
	var flat := Vector3.RIGHT if team == RulesScript.TEAM_A else Vector3.LEFT
	return flat.rotated(Vector3.UP, deg_to_rad(FORMATION_TURN_DEGREES))


func _build_units() -> void:
	for id in _units:
		(_units[id]["root"] as Node3D).queue_free()
	_units.clear()
	var counts := {0: 0, 1: 0}
	for entry in rules.fighters:
		counts[int(entry["team"])] += 1
	var placed := {0: 0, 1: 0}
	for entry in rules.fighters:
		var team := int(entry["team"])
		var home := arc_position(team, placed[team], counts[team])
		placed[team] += 1
		_units[int(entry["id"])] = _build_unit(entry, home)


func _build_unit(entry: Dictionary, home: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.name = "Unit_%d" % int(entry["id"])
	root.position = home
	_world.add_child(root)

	var texture := load(str(entry["texture"])) as Texture2D
	var image := texture.get_image() if texture != null else null
	if image == null:
		image = Image.load_from_file(str(entry["texture"]))
	var art := fit_sprite(image, entry.get("frame", Rect2i(Vector2i.ZERO, image.get_size())))

	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = ImageTexture.create_from_image(art)
	sprite.pixel_size = SPRITE_PIXEL_SIZE
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	# Opaque prepass rather than discard: sprites still sort cleanly against
	# each other, and the knock-out fade can actually fade.
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var height := float(art.get_height()) * SPRITE_PIXEL_SIZE
	var width := float(art.get_width()) * SPRITE_PIXEL_SIZE
	sprite.position.y = height * 0.5
	root.add_child(sprite)

	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(width * 0.9, width * 0.35)
	shadow.mesh = quad
	shadow.rotation_degrees.x = -90.0
	shadow.position.y = 0.01
	shadow.material_override = _shadow_material()
	root.add_child(shadow)

	return {"root": root, "sprite": sprite, "shadow": shadow, "home": home, "height": height}


## The opaque part of `frame`, scaled down with nearest-neighbour to fit a
## SPRITE_BOX square when it is bigger. Never scaled up.
static func fit_sprite(image: Image, frame: Rect2i) -> Image:
	var cell := image.get_region(frame)
	var used := cell.get_used_rect()
	var art := cell.get_region(used) if used.size != Vector2i.ZERO else cell
	var longest := maxi(art.get_width(), art.get_height())
	if longest > SPRITE_BOX:
		var scale := float(SPRITE_BOX) / float(longest)
		art.resize(maxi(1, roundi(art.get_width() * scale)),
			maxi(1, roundi(art.get_height() * scale)), Image.INTERPOLATE_NEAREST)
	return art


func _shadow_material() -> StandardMaterial3D:
	var gradient := Gradient.new()
	gradient.set_color(0, SHADOW_COLOR)
	gradient.set_color(1, Color(0, 0, 0, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := _flat_material(Color.WHITE)
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


## The point just above a fighter's head, in screen pixels.
func head_screen_position(id: int) -> Vector2:
	var unit: Dictionary = _units[id]
	var root := unit["root"] as Node3D
	var top := root.global_position + Vector3(0.0, float(unit["height"]) + NUMBER_CLEARANCE, 0.0)
	return _camera.unproject_position(top)


# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	var number_canvas := CanvasLayer.new()
	number_canvas.name = "Numbers"
	number_canvas.layer = NoggThemeScript.WORLD_EFFECT_LAYER
	add_child(number_canvas)
	_number_layer = Control.new()
	_number_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	number_canvas.add_child(_number_layer)

	var ui_canvas := CanvasLayer.new()
	ui_canvas.name = "UI"
	ui_canvas.layer = NoggThemeScript.GAME_LAYER
	add_child(ui_canvas)
	var ui := Control.new()
	ui.theme = _theme
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_canvas.add_child(ui)

	# The pixel HUD: one canvas holding the cards, the action menu and the
	# prompt, in that order, so the menu draws over the bottom cards.
	var hud := Control.new()
	hud.name = "Hud"
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards = CardsScript.new()
	_cards.name = "Cards"
	_cards.visible = SHOW_SIDE_CARDS
	_feet_bars = FeetBarsScript.new()
	_feet_bars.name = "FeetBars"
	_menu = MenuScript.new()
	_menu.name = "Actions"
	_menu.visible = false
	_sub_menu = SpellWindowScript.new()
	_sub_menu.name = "SpellWindow"
	for menu in [_menu, _sub_menu]:
		menu.pitch = MENU_PITCH
		menu.cell_width = MENU_CELL_WIDTH
		menu.column_gap = MENU_COLUMN_GAP
		menu.pad = MENU_PAD
	_menu.columns = 2
	_sub_menu.visible = false
	_prompt = PromptScript.new()
	_prompt.name = "Prompt"
	for part: Control in [_feet_bars, _cards, _menu, _sub_menu, _prompt]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud.add_child(part)
	_hud_host = PixelDrawScript.build_host(hud, Vector2i(get_viewport().get_visible_rect().size))
	ui.add_child(_hud_host)

	_target_marker = TargetMarker.new()
	_target_marker.visible = false
	ui.add_child(_target_marker)

	_help = Label.new()
	_help.name = "Help"
	_help.add_theme_font_override("font", load(NoggThemeScript.DEV_FONT_PATH))
	_help.add_theme_font_size_override("font_size", NoggThemeScript.FONT_SIZE_DEV)
	_help.add_theme_color_override("font_color", NoggThemeScript.DEV_TEXT)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 2)
	# Dev key help starts hidden to keep the screen clear; F1 shows it.
	_help.visible = false
	ui.add_child(_help)
	_update_help()

	_layout_ui()
	get_viewport().size_changed.connect(_layout_ui)


func _layout_ui() -> void:
	var view := get_viewport().get_visible_rect().size
	PixelDrawScript.fit_host(_hud_host, Vector2i(view))
	# Dev key help: bottom-left, under team A's cards.
	_help.position = Vector2(NoggThemeScript.SCREEN_MARGIN,
		view.y - NoggThemeScript.SCREEN_MARGIN - _help.get_combined_minimum_size().y)


## Every fighter's feet point in HUD art pixels and the HP its board shows, for the feet bars.
func _feet_bar_units() -> Array:
	var out := []
	if rules == null or _camera == null:
		return out
	var scale := float(PixelDrawScript.scale_for(Vector2i(get_viewport().get_visible_rect().size)))
	for id in _units:
		var f: Dictionary = rules.fighter(int(id))
		out.append({"id": int(id), "team": int(f["team"]), "hp": _boards.shown_hp(int(id)),
			"max_hp": int(f["max_hp"]),
			"feet": _camera.unproject_position((_units[id]["root"] as Node3D).global_position) / scale})
	return out


## Screen boxes the world boards must leave clear: the prompt band and any open menu with
## the tabs above it.
func _board_keep_out() -> Array[Rect2]:
	var view := get_viewport().get_visible_rect().size
	var scale := float(PixelDrawScript.scale_for(Vector2i(view)))
	var prompt_bottom := float(PixelDrawScript.SCREEN_MARGIN + PixelDrawScript.FRAME_BORDER * 2 + 17)
	var out: Array[Rect2] = [Rect2(0.0, 0.0, view.x, prompt_bottom * scale)]
	for menu in [_menu, _sub_menu]:
		if menu.visible:
			var window := Rect2(menu.covered_rect())
			window = window.grow_individual(0.0, PixelDrawScript.FRAME_BORDER * 2 + 13, 0.0, 0.0)
			out.append(Rect2(window.position * scale, window.size * scale))
	return out


## Screen position to HUD canvas pixels.
func _to_hud(screen: Vector2) -> Vector2:
	return screen / float(PixelDrawScript.scale_for(Vector2i(get_viewport().get_visible_rect().size)))


func _set_prompt(text: String) -> void:
	_prompt.set_line(text)


func _refresh_status() -> void:
	_cards.sync(rules.fighters)
	_boards.sync(rules.fighters)


func _show_commands() -> void:
	_entries.clear()
	var labels: Array[String] = []
	var disabled: Array[int] = []
	for entry: Dictionary in MENU_ENTRIES:
		if (entry["actions"] as Array).is_empty() and not bool(entry.get("spells", false)):
			disabled.append(_entries.size())
		_entries.append(entry)
		labels.append(str(entry["label"]))
	_menu.disabled = disabled
	_command_index = clampi(_command_index, 0, labels.size() - 1)
	_menu.open(labels, _command_index)
	_close_sub()


func _hide_commands() -> void:
	_close_sub()
	_menu.close()


## Opens the action window in the main menu's place: at least as wide, titled
## with the entry's label, fed from the acting fighter's elementless set and
## spell view.
func _open_sub(index: int) -> void:
	var sets: Array = [rules.basic_set(rules.current_id)]
	sets.append_array(rules.spell_sets(rules.current_id))
	_sub_set = clampi(_sub_set, 0, maxi(0, sets.size() - 1))
	_sub_open = true
	_sub_menu.min_width = _menu.window_rect().size.x
	_sub_menu.title = str(_entries[index]["label"])
	_menu.close()
	_sub_menu.open_sets(sets, _sub_set, _sub_index)


## Closes the list and puts the main menu back, active.
func _close_sub() -> void:
	if not _sub_open:
		return
	_sub_open = false
	_sub_menu.close()
	_menu.visible = true
	_menu.set_active(true)


## Re-activates whichever menu the player was last choosing in.
func _resume_commands() -> void:
	if _sub_open:
		_sub_menu.set_active(true)
	else:
		_menu.set_active(true)


func _update_help() -> void:
	var style_name := "Shipping arc" if number_style == STYLE_SHIPPING_ARC \
		else HopNumberScript.style_name(number_style)
	_help.text = "Number style %d: %s   (1-5 switch)\nH test hits   M test misses   A auto (%s)   R new battle   Tab show cards   O orbit (%s)" % [
		number_style + 1, style_name, "on" if auto_team_a else "off", "on" if orbit_enabled else "off"]


# --- Turn loop ---------------------------------------------------------------

func start_battle() -> void:
	_battle_generation += 1
	rules.setup(ROSTER, _seed)
	_seed += 1
	_orbit_t = 0.0
	_lean_strike = -1
	_build_units()
	var sprites := {}
	for id in _units:
		sprites[id] = (_units[id]["sprite"] as Sprite3D).texture
	_cards.setup(rules.fighters, sprites)
	_boards.setup(_camera, _units, rules.fighters, sprites)
	_hide_commands()
	_refresh_status()
	_phase = PHASE_BUSY
	_next_turn.call_deferred(_battle_generation)


func _next_turn(generation: int) -> void:
	if generation != _battle_generation:
		return
	var winner: int = rules.winner()
	if winner != -1:
		_phase = PHASE_OVER
		_cards.set_active(-1)
		_boards.set_active(-1)
		_set_prompt("%s wins. R for a new battle." % ("Your team" if winner == RulesScript.TEAM_A
			else "The enemy"))
		return
	var id: int = rules.begin_turn()
	var entry: Dictionary = rules.fighter(id)
	_cards.set_active(id)
	_boards.set_active(id)
	await _step(id, true)
	if generation != _battle_generation:
		return
	if int(entry["team"]) == RulesScript.TEAM_A and not auto_team_a:
		_phase = PHASE_COMMAND
		_set_prompt("%s: choose an action." % entry["label"])
		_show_commands()
		return
	_set_prompt("%s's turn." % entry["label"])
	await get_tree().create_timer(AI_THINK).timeout
	if generation != _battle_generation:
		return
	var choice: Dictionary = rules.choose_ai(id)
	_perform(id, str(choice["action"]), int(choice["target"]), generation)


func _perform(actor: int, action: String, target: int, generation: int) -> void:
	_phase = PHASE_BUSY
	_hide_commands()
	_cards.set_candidates([])
	_boards.set_candidates([])
	_cards.set_target(-1)
	_boards.set_target(-1)
	var entry: Dictionary = rules.fighter(actor)
	_sub_set = 0
	_sub_index = 0
	var line := "%s: %s" % [entry["label"], rules.action_label(action)]
	if target != -1 and action != RulesScript.ACTION_DEFEND:
		line += " on %s" % rules.fighter(target)["label"]
	_set_prompt(line + ".")
	var events: Array[Dictionary] = rules.act(actor, action, target)
	_lean_strike = target if action != RulesScript.ACTION_DEFEND else -1
	await _play(actor, action, target, events)
	_lean_strike = -1
	if generation != _battle_generation:
		return
	await _step(actor, false)
	_refresh_status()
	await get_tree().create_timer(BETWEEN_TURNS).timeout
	_next_turn(generation)


## Plays one action's events. Every target reacts at once, each a little after
## the one before, and the turn waits until the last number has gone.
func _play(actor: int, action: String, target: int, events: Array[Dictionary]) -> void:
	var team := int(rules.fighter(actor)["team"])
	if RulesScript.is_basic(action) and target != -1:
		await _lunge(actor, team)
	elif action != RulesScript.ACTION_DEFEND:
		await _cast_flash(actor)

	var wait := 0.0
	var slot := -1
	var last_slot_target := -2
	for event in events:
		var kind := str(event["kind"])
		var event_target := int(event["target"])
		if event_target != last_slot_target and kind != RulesScript.EVENT_DOWN:
			slot += 1
			last_slot_target = event_target
		var delay := maxf(slot, 0) * TARGET_STAGGER
		var shown := _schedule_event(event, delay)
		wait = maxf(wait, delay + shown)
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout


## Starts an event's reaction after `delay` and returns how long it runs.
func _schedule_event(event: Dictionary, delay: float) -> float:
	var kind := str(event["kind"])
	var target := int(event["target"])
	var run := func() -> void:
		match kind:
			RulesScript.EVENT_HIT:
				_knock(target)
				_cards.hit(target, int(event["amount"]))
				_boards.hit(target, int(event["amount"]))
				_spawn_number(target, str(event["amount"]),
					NoggThemeScript.TEXT_ACCENT if bool(event["crit"]) else NoggThemeScript.TEXT_PRIMARY)
			RulesScript.EVENT_MISS:
				_spawn_number(target, "MISS", NoggThemeScript.TEXT_PRIMARY)
				_dodge(target)
			RulesScript.EVENT_HEAL:
				_cards.heal(target, int(event["amount"]))
				_boards.heal(target, int(event["amount"]))
				_spawn_number(target, str(event["amount"]), NoggThemeScript.TEXT_HEAL)
			RulesScript.EVENT_DOWN:
				_fall(target)
	match kind:
		RulesScript.EVENT_DEFEND, RulesScript.EVENT_EFFECT:
			return 0.0
		RulesScript.EVENT_DOWN:
			# Falls once its number has had a moment on screen.
			delay += 0.35
	if delay <= 0.0:
		run.call()
	else:
		get_tree().create_timer(delay).timeout.connect(run, CONNECT_ONE_SHOT)
	match kind:
		RulesScript.EVENT_HIT, RulesScript.EVENT_HEAL:
			return number_lifetime(str(event["amount"]).length())
		RulesScript.EVENT_MISS:
			return maxf(number_lifetime(4), DODGE_OUT + DODGE_HOLD + DODGE_BACK)
		RulesScript.EVENT_DOWN:
			return DOWN_FADE + 0.35
	return 0.0


func number_lifetime(length: int) -> float:
	if number_style == STYLE_SHIPPING_ARC:
		return BillboardScript.DAMAGE_VISIBLE_DURATION
	return HopNumberScript.lifetime(number_style, length)


## Spawns a hit number (or MISS) above a fighter in the current style. The
## shipping number can only show integers, so in its style MISS falls back to
## the first hop style.
func _spawn_number(id: int, text: String, color: Color) -> void:
	var anchor := head_screen_position(id)
	if number_style == STYLE_SHIPPING_ARC and text.is_valid_int():
		var heal := color == NoggThemeScript.TEXT_HEAL
		# The shipping number centres itself on the point it is given.
		var half := float(NoggThemeScript.FONT_SIZE_BODY) * 0.5
		BillboardScript.spawn(_number_layer, anchor - Vector2(0.0, half), int(text), heal)
		return
	var style := HopNumberScript.STYLE_WAVE if number_style == STYLE_SHIPPING_ARC else number_style
	HopNumberScript.spawn(_number_layer, anchor, text, color, style)


# --- Unit motion -------------------------------------------------------------

func _root(id: int) -> Node3D:
	return _units[id]["root"] as Node3D


func _step(id: int, forward: bool) -> void:
	var unit: Dictionary = _units[id]
	var team := int(rules.fighter(id)["team"])
	var home: Vector3 = unit["home"]
	var goal := home + toward_centre(team) * STEP_FORWARD if forward else home
	var tween := create_tween()
	tween.tween_property(_root(id), "position", goal, STEP_TIME)
	await tween.finished


func _lunge(id: int, team: int) -> void:
	var root := _root(id)
	var start := root.position
	var tween := create_tween()
	tween.tween_property(root, "position", start + toward_centre(team) * LUNGE, LUNGE_TIME)
	tween.tween_property(root, "position", start, LUNGE_TIME)
	await get_tree().create_timer(LUNGE_TIME).timeout


func _cast_flash(id: int) -> void:
	var sprite := _units[id]["sprite"] as Sprite3D
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color(1.0, 0.92, 0.55), CAST_TIME * 0.5)
	tween.tween_property(sprite, "modulate", Color.WHITE, CAST_TIME * 0.5)
	await tween.finished


## Taking a hit: one abrupt step away from the attackers, a short stay, and an
## abrupt step back. No easing, no shake, no blink -- two position changes.
func _knock(id: int) -> void:
	var root := _root(id)
	var start := root.position
	root.position = start + knock_offset(int(rules.fighter(id)["team"]))
	var tween := create_tween()
	tween.tween_interval(KNOCK_HOLD)
	tween.tween_callback(func() -> void: root.position = start)


static func knock_offset(team: int) -> Vector3:
	return -toward_centre(team) * KNOCK_DISTANCE


## The miss: a quick hop sideways, away from the attackers, a short hold, and a
## smaller hop back home.
func _dodge(id: int) -> void:
	var root := _root(id)
	var start := root.position
	var away := -toward_centre(int(rules.fighter(id)["team"]))
	var total := DODGE_OUT + DODGE_HOLD + DODGE_BACK
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		root.position = start + dodge_offset(t, away)
	, 0.0, total, total)


static func dodge_offset(t: float, away: Vector3) -> Vector3:
	if t <= 0.0:
		return Vector3.ZERO
	if t < DODGE_OUT:
		var p := t / DODGE_OUT
		return away * DODGE_DISTANCE * p + Vector3.UP * 4.0 * DODGE_HEIGHT * p * (1.0 - p)
	if t < DODGE_OUT + DODGE_HOLD:
		return away * DODGE_DISTANCE
	var q := clampf((t - DODGE_OUT - DODGE_HOLD) / DODGE_BACK, 0.0, 1.0)
	return away * DODGE_DISTANCE * (1.0 - q) + Vector3.UP * 2.0 * DODGE_HEIGHT * q * (1.0 - q)


func _fall(id: int) -> void:
	var sprite := _units[id]["sprite"] as Sprite3D
	var shadow := _units[id]["shadow"] as MeshInstance3D
	var tween := create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, DOWN_FADE)
	tween.tween_callback(func() -> void: shadow.visible = false)


# --- Test hooks --------------------------------------------------------------

func test_numbers(misses: bool) -> void:
	var foes: Array[int] = rules.living(RulesScript.TEAM_B)
	for index in range(foes.size()):
		var id := foes[index]
		var event := {"kind": RulesScript.EVENT_MISS if misses else RulesScript.EVENT_HIT,
			"target": id, "amount": SAMPLE_HITS[index % SAMPLE_HITS.size()], "crit": false}
		# Reactions only: test hits move nothing in the rules.
		var delay := index * TARGET_STAGGER
		var run := func() -> void:
			if misses:
				_spawn_number(id, "MISS", NoggThemeScript.TEXT_PRIMARY)
				_dodge(id)
			else:
				_knock(id)
				_cards.tremble(id)
				_boards.tremble(id)
				_spawn_number(id, str(event["amount"]), NoggThemeScript.TEXT_PRIMARY)
		if delay <= 0.0:
			run.call()
		else:
			get_tree().create_timer(delay).timeout.connect(run, CONNECT_ONE_SHOT)


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_cards.set_pointer(_to_hud((event as InputEventMouseMotion).position))
		_boards.set_pointer((event as InputEventMouseMotion).position)
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_TAB and not event.echo:
		_cards.set_peek_all(event.pressed)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key >= KEY_1 and key <= KEY_5:
			number_style = key - KEY_1
			_update_help()
			get_viewport().set_input_as_handled()
			return
		match key:
			KEY_F1:
				_help.visible = not _help.visible
				get_viewport().set_input_as_handled()
				return
			KEY_H, KEY_M:
				if _phase != PHASE_BUSY:
					test_numbers(key == KEY_M)
				get_viewport().set_input_as_handled()
				return
			KEY_A:
				auto_team_a = not auto_team_a
				_update_help()
				if auto_team_a and (_phase == PHASE_COMMAND or _phase == PHASE_TARGET):
					var choice: Dictionary = rules.choose_ai(rules.current_id)
					_perform(rules.current_id, str(choice["action"]), int(choice["target"]),
						_battle_generation)
				get_viewport().set_input_as_handled()
				return
			KEY_O:
				orbit_enabled = not orbit_enabled
				_update_help()
				get_viewport().set_input_as_handled()
				return
			KEY_R:
				if _phase != PHASE_BUSY:
					start_battle()
				get_viewport().set_input_as_handled()
				return

	if _phase == PHASE_COMMAND:
		_command_input(event)
	elif _phase == PHASE_TARGET:
		_target_input(event)


func _command_input(event: InputEvent) -> void:
	if _sub_open:
		if not _spell_input(event):
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up"):
		_menu.move(0, -1)
	elif event.is_action_pressed("ui_down"):
		_menu.move(0, 1)
	elif event.is_action_pressed("ui_left"):
		_menu.move(-1, 0)
	elif event.is_action_pressed("ui_right"):
		_menu.move(1, 0)
	elif event.is_action_pressed("ui_accept"):
		_command_index = _menu.index()
		_choose_command(_command_index)
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var cell: int = _menu.cell_at(_to_hud(event.position))
		if cell == -1:
			return
		_command_index = cell
		_menu.select(cell)
		_choose_command(cell)
	else:
		return
	get_viewport().set_input_as_handled()


## Input in the spell window; false when the event is not for it.
func _spell_input(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_up"):
		_sub_menu.move(0, -1)
	elif event.is_action_pressed("ui_down"):
		_sub_menu.move(0, 1)
	elif event.is_action_pressed("ui_left"):
		_sub_menu.move(-1, 0)
	elif event.is_action_pressed("ui_right"):
		_sub_menu.move(1, 0)
	elif event.is_action_pressed("ui_accept"):
		_cast_selected()
	elif event.is_action_pressed("ui_cancel"):
		_close_sub()
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _to_hud(event.position)
		var tab: int = _sub_menu.tab_at(point)
		var cell: int = _sub_menu.cell_at(point)
		if tab != -1:
			_sub_menu.move_set(tab - _sub_menu.selected_set())
		elif cell != -1:
			_sub_menu.select(cell)
			_cast_selected()
		else:
			return false
	else:
		return false
	_sub_set = _sub_menu.selected_set()
	_sub_index = _sub_menu.index()
	return true


## Casts the spell window's selected spell, if it can be cast now.
func _cast_selected() -> void:
	var spell: Dictionary = _sub_menu.selected_spell()
	if spell.is_empty() or not bool(spell["castable"]):
		return
	_sub_set = _sub_menu.selected_set()
	_sub_index = _sub_menu.index()
	_choose_action(str(spell["name"]))


## Main entry `index`: Action opens the action window, anything else is chosen.
func _choose_command(index: int) -> void:
	var entry: Dictionary = _entries[index]
	if bool(entry.get("spells", false)):
		_open_sub(index)
		return
	var actions: Array = entry["actions"]
	if actions.is_empty():
		return
	_choose_action(actions[0])


func _choose_action(action: String) -> void:
	var actor: int = rules.current_id
	if not rules.needs_target(action):
		_perform(actor, action, -1, _battle_generation)
		return
	_pending_action = action
	_targets = rules.targets_for(action, actor)
	_targets.sort_custom(func(a: int, b: int) -> bool:
		return (_units[a]["home"] as Vector3).z < (_units[b]["home"] as Vector3).z)
	_target_index = 0
	_phase = PHASE_TARGET
	_menu.set_active(false)
	_sub_menu.set_active(false)
	_cards.set_candidates(_targets)
	_boards.set_candidates(_targets)
	_cards.set_target(_targets[_target_index])
	_boards.set_target(_targets[_target_index])
	_set_prompt("%s: choose a target." % rules.action_label(action))


func _target_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left"):
		_target_index = posmod(_target_index - 1, _targets.size())
		_cards.set_target(_targets[_target_index])
		_boards.set_target(_targets[_target_index])
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_right"):
		_target_index = posmod(_target_index + 1, _targets.size())
		_cards.set_target(_targets[_target_index])
		_boards.set_target(_targets[_target_index])
	elif event.is_action_pressed("ui_accept"):
		_perform(rules.current_id, _pending_action, _targets[_target_index], _battle_generation)
	elif event.is_action_pressed("ui_cancel"):
		_phase = PHASE_COMMAND
		_resume_commands()
		_cards.set_candidates([])
		_boards.set_candidates([])
		_cards.set_target(-1)
		_boards.set_target(-1)
		_set_prompt("%s: choose an action." % rules.fighter(rules.current_id)["label"])
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var best := -1
		var best_distance := INF
		var card: int = _cards.card_at(_to_hud(event.position)) if SHOW_SIDE_CARDS else -1
		if _targets.has(card):
			best = _targets.find(card)
			best_distance = 0.0
		for index in range(_targets.size()):
			var unit: Dictionary = _units[_targets[index]]
			var head := head_screen_position(_targets[index])
			var feet := _camera.unproject_position((unit["root"] as Node3D).global_position)
			var centre := (head + feet) * 0.5
			var distance: float = centre.distance_to(event.position)
			if best_distance > 0.0 and distance < best_distance and distance < maxf(feet.y - head.y, 40.0):
				best = index
				best_distance = distance
		if best == -1:
			return
		_target_index = best
		_perform(rules.current_id, _pending_action, _targets[best], _battle_generation)
	else:
		return
	get_viewport().set_input_as_handled()


## Gold downward triangle over the fighter being aimed at, bobbing gently.
class TargetMarker:
	extends Control

	var _clock := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var width := float(NoggThemeScript.CURSOR_WIDTH) * 1.4
		size = Vector2(width, width * 0.8)

	func _process(delta: float) -> void:
		_clock += delta
		queue_redraw()

	func _draw() -> void:
		var bob := roundf(sin(_clock * TAU * 1.5) * size.y * 0.15) - size.y * 0.2
		var outline := PackedVector2Array([
			Vector2(-1, bob - 1), Vector2(size.x + 1, bob - 1), Vector2(size.x * 0.5, size.y + bob + 1)])
		draw_colored_polygon(outline, NoggThemeScript.OUTLINE)
		var fill := PackedVector2Array([
			Vector2(0, bob), Vector2(size.x, bob), Vector2(size.x * 0.5, size.y + bob)])
		draw_colored_polygon(fill, NoggThemeScript.CURSOR)
