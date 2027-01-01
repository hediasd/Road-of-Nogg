## FormationBattle - two teams on facing 3x5 grids, as a playable experiment.
##
## It joins the pieces beside it: `FormationTeamSelect` opens every battle,
## `FormationRules` holds the battle, `FormationAI` plays whoever the player does
## not, `FormationStage` is the arena, and `FormationPlayback` keeps the units on it
## and shows what the rules' events look like. This scene takes the input, asks the
## rules, and hands their events over. It never changes battle state on
## its own. The turn loop, the motion and the input are the arc prototype's
## (`battle/arc_prototype/ArcBattlePrototype.gd`), and so are the HUD pieces it
## preloads; that prototype stays as it is.
##
## Phases:
##   select   the team selection screen is open, over the empty stage
##   busy     something is playing, or a unit the player does not steer is acting
##   command  a fighter of the player's waits for a command: the menu, or the
##            action window or Options in its place
##   move     choosing the tile to step to
##   target   choosing one unit
##   aim      choosing a tile, or looking at where an unaimed shape will land
##   over     somebody won
##   still    a roster stands on the board and nobody has a turn: `stand`
##
## `stand` puts a roster up without a battle, for looking at one thing: `act` then
## takes an action with the rules and plays it, and `play` plays a list of events
## that may be written by hand. It also puts up a battle the rules already hold in the
## middle; `take` then plays one more of its commands, and `go_on` makes it a battle again.
##
## A scene that opens the battle over itself, as the world map does, sets `plane` and
## `embedded` before it adds it. The battle then says `left` when the player goes back: with
## Enter once somebody has won, or with Esc on the team selection. Whoever opened it frees it.
##
## Every battle has a generation number. Whatever waits (a timer, a tween) checks
## it when it wakes, so leaving a battle in the middle of a turn is always safe.
##
## Keys: arrows, Enter/Space and Esc; the mouse points, clicks and, with the right
## button, goes back. Esc on the main menu takes the step back, and gives the
## team back to the player while it is on Auto. A switches Auto, R returns to team
## selection, O stops the camera's orbit, P takes its perspective away or gives it
## back, F1 shows the keys. Run from the project, F9 saves the moment for the Lab
## (`tools/lab/`), which reopens it.

extends Node

## After the rules resolved an action, before it is played. For checks.
signal acted(actor: int, action: String, aim: Variant, events: Array)
## The player goes back to what opened the battle. Only when `embedded`.
signal left

const RulesScript = preload("res://battle/formation/FormationRules.gd")
const AIScript = preload("res://battle/formation/FormationAI.gd")
const StageScript = preload("res://battle/formation/FormationStage.gd")
const PlaneScript = preload("res://battle/formation/FormationPlane.gd")
const PoolScript = preload("res://battle/formation/FormationPool.gd")
const SelectScript = preload("res://battle/formation/FormationTeamSelect.gd")
const PlaybackScript = preload("res://battle/formation/FormationPlayback.gd")
const SheetReload = preload("res://battle/formation/FormationSheetReload.gd")
const SpellWindowScript = preload("res://battle/formation/FormationSpellWindow.gd")
const CanvasScript = preload("res://battle/formation/FormationCanvas.gd")
const OptionsScript = preload("res://battle/formation/FormationOptionsWindow.gd")
const TeamBarsScript = preload("res://battle/formation/FormationTeamBars.gd")
const NoggThemeScript = preload("res://ui/NoggTheme.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")
const PixelDrawScript = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const MenuScript = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const FeetBarsScript = preload("res://battle/arc_prototype/hud/ArcFeetBars.gd")
const AnimationScript = preload("res://battle/formation/FormationAnimation.gd")

const TEAM_A := RulesScript.TEAM_A
const TEAM_B := RulesScript.TEAM_B
const NOWHERE := Vector2i(-1, -1)

## The enemy team, fixed for now: the arc prototype's.
const ENEMIES := [
	{"label": "B1", "team": TEAM_B, "monster": "Lilypad Tender", "tile": Vector2i(0, 2),
		"texture": "res://assets/textures/Croak.png", "frame": Rect2i(0, 0, 48, 32)},
	{"label": "B2", "team": TEAM_B, "monster": "Snowzilla", "tile": Vector2i(0, 1),
		"texture": "res://assets/textures/Ice Golem.png"},
	{"label": "B3", "team": TEAM_B, "monster": "Megidos", "tile": Vector2i(0, 3),
		"texture": "res://assets/textures/Hillslingon.png", "frame": Rect2i(64, 80, 32, 32)},
	{"label": "B4", "team": TEAM_B, "monster": "Kraken Summoner", "tile": Vector2i(2, 2),
		"texture": "res://assets/textures/Croak.png", "frame": Rect2i(96, 0, 48, 32)},
]

## The command menu, in reading order across two columns. Item and Run have
## nothing behind them yet.
const MENU := ["Action", "Item", "Move", "Options", "Run"]
const MENU_ACTION := 0
const MENU_MOVE := 2
const MENU_OPTIONS := 3
const MENU_EMPTY := [1, 4]
## The menu windows' buttons and room, in art pixels, as in the arc prototype.
const MENU_PITCH := 18
const MENU_CELL_WIDTH := 80
const MENU_COLUMN_GAP := 6
const MENU_PAD := 6

const ROW_ALLIES := 0
const ROW_ORDERS := 1
const OPTION_ROWS := [
	{"label": "Allies", "values": ["Manual", "Auto"]},
	{"label": "Orders", "values": ["Any", "Weakest", "Strongest"]},
]
const ORDER_VALUES := [AIScript.ORDER_ANY, AIScript.ORDER_WEAKEST, AIScript.ORDER_STRONGEST]

## Every sprite stands at the size it was drawn: all share one pixel size, and none is ever
## resampled. It turns its face to the camera, up and down too, about its feet, so it looks
## as tall as it was drawn.
const SPRITE_PIXEL_SIZE := 0.03
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)

## Waits of the turn loop, in seconds; the motion's are `FormationPlayback`'s.
const AI_THINK := 0.35
const BETWEEN_TURNS := 0.15
## Room the camera leaves between the board and a window or the prompt, in HUD pixels;
## the feet bars hang about this far below a unit's feet.
const CAMERA_ROOM_GAP := 8

## Where saved moments go, under the Lab's output, and the seconds of the action at which
## the Lab takes its pictures of one.
const MOMENTS := "moments"
const MOMENT_SHOTS := [0.0, 0.25, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 4.0]
## How long the prompt tells that one was saved.
const NOTICE_TIME := 2.0

const PHASE_SELECT := "select"
const PHASE_BUSY := "busy"
const PHASE_COMMAND := "command"
const PHASE_MOVE := "move"
const PHASE_TARGET := "target"
const PHASE_AIM := "aim"
const PHASE_OVER := "over"
const PHASE_STILL := "still"
## The phases in which something is being pointed at, and all those in which a
## fighter waits for the player.
const AIMING_PHASES := [PHASE_MOVE, PHASE_TARGET, PHASE_AIM]
const PLAYER_PHASES := [PHASE_COMMAND, PHASE_MOVE, PHASE_TARGET, PHASE_AIM]

## Whether another scene opened the battle and waits for `left`.
var embedded := false
## The ground it stands on, one of `FormationPlane.names`.
var plane := PlaneScript.DEFAULT:
	set(value):
		plane = value
		if _stage != null:
			_stage.plane = plane

var rules = RulesScript.new()
var pool = PoolScript.new()
## Laid over the spell file when a battle starts; checks inject summons with it.
var spell_table := {}
## Whether the player's fighters act on their own.
var auto_team_a := false
## Whom the player's side goes for when it acts on its own, summons included.
var order: String = AIScript.ORDER_ANY

## The units on the board, and all that moves them.
var playback
var _stage
## Holds the units, in the stage's space.
var _arena: Node3D
var _boards: Boards
var _number_layer: Control
var _hud_host: SubViewportContainer
var _feet_bars
var _team_bars
var _menu
var _spell_window
var _options
var _prompt
var _auto_tag: AutoTag
var _select
var _marker_layer: Control
var _markers: Array[TargetMarker] = []
var _help: Label

var _phase := PHASE_SELECT
var _generation := 0
var _seed := 1
## The team last chosen, as pool slots.
var _team: Array = []
var _menu_index := MENU_ACTION
var _option_row := ROW_ALLIES
var _spell_set := 0
var _spell_index := 0

## The action being aimed, its legal aims, and the one chosen. In the move phase
## `_aims` holds the legal tiles.
var _action := ""
var _aims: Array = []
var _aim: Variant = null
var _move_tile := NOWHERE
## Whether the mouse was the last thing to aim. What is under it is then read
## again every frame, so the aim follows the pointer while the camera moves.
var _pointing := false
var _pointer := Vector2(-1.0, -1.0)
## Whose turn is on view, or -1. The rules' `current_id`, except on a still board.
var _actor := -1
## What the action now playing lands on: {"team", "tiles"} or {}.
var _landing := {}
## The camera's orbit clock when the last action began, or -1 while the orbit was off.
var _acted_at := -1.0
## What the prompt says, and what it tells instead for a moment, or "".
var _line := ""
var _notice := ""


func _ready() -> void:
	add_child(SheetReload.new())
	NoggThemeScript.configure_for_window_height(get_window().size.y)
	if not pool.load_file():
		return
	_team = pool.default_team.duplicate()
	_build_world()
	_build_ui()
	playback.setup(_stage, _arena, _boards, _number_layer, _build_unit)
	open_selection()


# --- Selection and battle ----------------------------------------------------

## Leaves whatever is going on and shows the team selection over the empty stage.
func open_selection() -> void:
	_generation += 1
	_phase = PHASE_SELECT
	_clear_battle()
	_set_prompt("")
	_refresh_marks()
	var monsters: Array = []
	for slot in pool.size():
		monsters.append(pool.info(slot))
	_select.open(monsters, pool.team_size, _team)


func _on_team_confirmed(slots: Array) -> void:
	if _phase != PHASE_SELECT:
		return
	_team = slots
	start_battle(pool.roster(slots) + ENEMIES)


## Starts a battle between roster entries; see `FormationRules.setup`.
func start_battle(roster: Array) -> void:
	_phase = PHASE_BUSY
	if not _put_up(roster, _seed):
		return
	_seed += 1
	_stage.restart_orbit()
	_next_turn.call_deferred(_generation)


## Puts a roster on the board and leaves it there: nobody has a turn, and of the keys
## only O and F1 work. `actor` stands stepped forward, as on its turn, with the camera
## already on it; -1 for nobody, and the whole board. The camera does not orbit until O
## is pressed. Returns false, on the selection screen, when the rules refuse the roster.
##
## An empty roster puts up the battle that `rules` holds, as far as it has got, say after
## `FormationRules.replay`: everyone where they are now, summons too, the fallen out of
## sight, and whoever has the turn stepped forward. With a `clock` the camera orbits, from
## that second of the orbit on.
func stand(roster: Array, actor: int = -1, seed_value: int = 1, clock: float = -1.0) -> bool:
	_phase = PHASE_STILL
	if roster.is_empty() and _turn_is_open():
		actor = rules.current_id
	if not _put_up(roster, seed_value, actor):
		return false
	_set_prompt("")
	_refresh_marks()
	_stage.orbit_enabled = clock >= 0.0
	if _stage.orbit_enabled:
		_stage._orbit_t = clock
	_frame_camera()
	_stage.snap()
	# `snap` keeps the speed of the glide it cuts short, which would carry the camera off.
	_stage._look_velocity = Vector3.ZERO
	_stage._distance_velocity = 0.0
	return true


func _put_up(roster: Array, seed_value: int, actor: int = -1) -> bool:
	_generation += 1
	_clear_battle()
	_select.close()
	var goes_on: bool = roster.is_empty() and not rules.fighters.is_empty()
	if not goes_on and not rules.setup(roster, seed_value, spell_table):
		open_selection()
		return false
	_actor = actor
	var sprites := {}
	for entry: Dictionary in rules.fighters:
		var id := int(entry["id"])
		playback.put(entry)
		playback.root(id).visible = rules.is_alive(id)
		sprites[id] = (playback.units[id]["sprite"] as Sprite3D).texture
	_show_charges()
	_boards.setup(_stage.camera(), playback.units, rules.fighters, sprites)
	return true


## Takes down everything a battle put up. Every battle starts in the player's
## hands; the orders stay as they were.
func _clear_battle() -> void:
	_actor = -1
	_landing = {}
	_acted_at = -1.0
	_notice = ""
	_pointing = false
	auto_team_a = false
	_auto_tag.visible = false
	_menu_index = MENU_ACTION
	_spell_set = 0
	_spell_index = 0
	_close_windows()
	playback.clear()
	_boards.setup(_stage.camera(), playback.units, [], {})


func _next_turn(generation: int) -> void:
	if generation != _generation:
		return
	_boards.sync(rules.fighters)
	var winner: int = rules.winner()
	if winner != -1:
		_phase = PHASE_OVER
		_auto_tag.visible = false
		_refresh_marks()
		_set_prompt("%s wins. Enter: %s." % ["Your team" if winner == TEAM_A else "The enemy",
			"back to the map" if embedded else "choose a team"])
		return
	_begin_turn()
	_ask(rules.current_id, generation)


## The next unit has its turn.
func _begin_turn() -> void:
	_actor = rules.begin_turn()
	_show_charges()
	# Again, since a Defend ends as its turn begins.
	_boards.sync(rules.fighters)
	_refresh_marks()


## Whether a unit has begun its turn and not acted yet.
func _turn_is_open() -> bool:
	return not rules.history.is_empty() and rules.history[-1]["do"] != "act"


## The unit whose turn it is waits for the player's command, or acts on its own.
func _ask(id: int, generation: int) -> void:
	if _is_mine(id):
		_phase = PHASE_COMMAND
		_menu_index = MENU_ACTION
		_show_menu()
	else:
		_play_for(id, generation)


## Whether the player chooses for this unit now.
func _is_mine(id: int) -> bool:
	return int(rules.fighter(id)["team"]) == TEAM_A and not rules.is_summon(id) and not auto_team_a


## The AI takes the unit's turn. The unit may already have stepped.
func _play_for(id: int, generation: int) -> void:
	_phase = PHASE_BUSY
	_set_prompt("%s's turn." % rules.fighter(id)["label"])
	await _pause(AI_THINK)
	if generation != _generation:
		return
	var mine := int(rules.fighter(id)["team"]) == TEAM_A
	var choice: Dictionary = AIScript.choose(rules, id, order if mine else AIScript.ORDER_ANY)
	if choice["move"] != RulesScript.HERE:
		await _walk(rules.move(id, choice["move"]))
		if generation != _generation:
			return
	_perform(id, str(choice["action"]), choice["aim"], generation)


func _perform(actor: int, action: String, aim: Variant, generation: int) -> void:
	_phase = PHASE_BUSY
	_close_windows()
	_spell_set = 0
	_spell_index = 0
	_boards.set_target(-1)
	await act(actor, action, aim)
	if generation != _generation:
		return
	await _pause(BETWEEN_TURNS)
	_next_turn(generation)


## Takes an action with the rules and plays it as on the unit's turn, up to its step
## back. Returns its events; none, with an error, when the rules refused it.
func act(actor: int, action: String, aim: Variant = null) -> Array[Dictionary]:
	_acted_at = _stage._orbit_t if _stage.orbit_enabled else -1.0
	var landing: Dictionary = rules.affected(actor, action, aim)
	_announce(actor, action, landing)
	var events: Array[Dictionary] = rules.act(actor, action, aim)
	acted.emit(actor, action, aim, events)
	if await _play_out(actor, action, events, landing, rules.fighters):
		_show_charges()
		_boards.sync(rules.fighters)
	return events


## Takes one command, as `FormationRules.history` holds it, and plays it as the battle did.
func take(command: Dictionary) -> void:
	match command["do"]:
		"turn":
			_begin_turn()
		"move":
			await _walk(rules.move(command["id"], command["tile"]))
		"undo":
			await _walk(rules.undo_move(command["id"]))
		"act":
			await act(command["id"], command["action"], command["aim"])


## Turns a board `stand` put up into a battle that goes on from there, the player's fighters
## by hand: whoever has the turn takes it, or the next one begins. Returns when one of the
## player's waits for its command, or the battle is over or left.
func go_on() -> void:
	var generation := _generation
	_phase = PHASE_BUSY
	if _turn_is_open():
		_ask(rules.current_id, generation)
	else:
		_next_turn(generation)
	while generation == _generation and not _phase in PLAYER_PHASES + [PHASE_OVER]:
		await get_tree().process_frame


## Plays a list of events on a board `stand` put up, as on the turn of `actor`, up to its
## step back. The rules do not change and are not asked whether it is possible.
## `FormationPlayback.play` says what each argument may be; without a `landing`, the
## events are taken to land on the units they name.
func play(actor: int, action: String, events: Array, landing: Dictionary = {},
		fighters: Array = rules.fighters) -> void:
	if landing.is_empty():
		landing = _landing_of(actor, events)
	_actor = actor
	_announce(actor, action, landing)
	await _play_out(actor, action, events, landing, fighters)


## Tells the action on the prompt, and the camera where it lands. Comes before the rules
## take it, since the line counts who still stands.
func _announce(actor: int, action: String, landing: Dictionary) -> void:
	var stays: bool = action in [RulesScript.ACTION_DEFEND, RulesScript.ACTION_WAIT]
	_landing = {} if stays or (landing["tiles"] as Array).is_empty() else landing
	_set_prompt("" if action == "" else action_line(action, landing, "%s: " % playback.units[actor]["entry"]["label"]))


## Returns false when the battle was left meanwhile.
func _play_out(actor: int, action: String, events: Array, landing: Dictionary, fighters: Array) -> bool:
	var generation := _generation
	_refresh_marks()
	await playback.play(actor, action, events, landing, fighters)
	if generation != _generation:
		return false
	_landing = {}
	_refresh_marks()
	return true


## Where events land that came without it: everyone they name on the side of the first,
## and the tile of a summon.
func _landing_of(actor: int, events: Array) -> Dictionary:
	var team := -1
	var tiles: Array = []
	var targets: Array = []
	for event: Dictionary in events:
		var id := int(event["target"])
		var summons: bool = event["kind"] == RulesScript.EVENT_SUMMON
		var unit: Dictionary = playback.units.get(actor if summons else id, {})
		if unit.is_empty() or event["kind"] == RulesScript.EVENT_MOVE or targets.has(id):
			continue
		if team == -1:
			team = int(unit["entry"]["team"])
		if team != int(unit["entry"]["team"]):
			continue
		tiles.append(event["to"] if summons else unit["tile"])
		if not summons:
			targets.append(id)
	return {"team": team, "tiles": tiles, "targets": targets}


## "A3: Dark Nova on B1, B3.", for the action being aimed as for the one playing.
## Names that would not fit on the screen become a count.
func action_line(action: String, landing: Dictionary, before: String = "") -> String:
	var line: String = before + rules.action_label(action)
	if rules.target_kind(action) in [RulesScript.TARGET_SELF, RulesScript.TARGET_SUMMON]:
		return line + "."
	var names: Array = (landing["targets"] as Array).map(
		func(id: int) -> String: return str(playback.units[id]["entry"]["label"]))
	if names.is_empty():
		return line + " on nobody."
	var full := "%s on %s." % [line, ", ".join(names)]
	return full if _prompt.fits(full) else "%s on all %d." % [line, names.size()] \
		if names.size() == rules.living(int(landing["team"])).size() else "%s on %d." % [line, names.size()]


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


# --- Moments -----------------------------------------------------------------

## Writes the battle so far as a case of the Lab's `moment` station and tells its name on
## the prompt. Returns the file's path, or "" with an error.
##
## The text under "moment" is `FormationRules.moment` with these added:
##   traces  `trace` before every command, and now. A replay that comes to another one is
##           not this battle any more.
##   order   the orders of the player's side, which its summons go by
##   plane   the ground it was played on
##   clock   where the camera's orbit was when the last action began, or -1
func save_moment() -> String:
	var moment: Dictionary = str_to_var(rules.moment())
	moment["traces"] = _traces(moment["history"])
	moment["order"] = order
	moment["plane"] = plane
	moment["clock"] = _acted_at
	var title := "Saved in round %d" % rules.round_number
	for command: Dictionary in moment["history"]:
		if command["do"] == "act":
			title = "Saved in round %d, after %s: %s" % [rules.round_number, rules.fighter(command["id"])["label"],
				rules.action_label(command["action"])]
	var number := 1
	while FileAccess.file_exists(_moment_path(number)):
		number += 1
	var path := _moment_path(number)
	Paths.ensureParent(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("FormationBattle: cannot write %s" % path)
		_tell("This moment could not be saved.")
		return ""
	file.store_string(JSON.stringify({"station": "moment", "title": title, "view": [_view().x, _view().y],
		"setup": {"moment": var_to_str(moment)}, "shots": MOMENT_SHOTS}, "\t", false) + "\n")
	_tell("Saved as %s." % path.get_file().get_basename())
	return path


static func _moment_path(number: int) -> String:
	return Paths.pathFor(Paths.LAB, MOMENTS).path_join("moment_%d.json" % number)


## From a replay, except the last, which is the battle's own. So the file shows it too when
## the replay does not lead here.
func _traces(history: Array) -> Array[int]:
	var out: Array[int] = []
	var again := RulesScript.new()
	if again.replay(rules.moment(), 0):
		for command: Dictionary in history:
			out.append(trace(again))
			if not again._replay_command(command):
				return out
		out.append(trace(rules))
	return out


## What shows of a battle's state, as one number: the round, whose turn it is, and every
## unit's tile, HP and guard.
static func trace(of: RulesScript) -> int:
	var seen: Array = [of.round_number, of.current_id]
	for unit in of.fighters:
		seen.append([unit["tile"], unit["hp"], unit["defending"]])
	return str(seen).hash()


## Whether this is no exported game, which has neither the Lab nor a folder to save to.
static func _runs_from_project() -> bool:
	return not OS.has_feature("template")


# --- Units -------------------------------------------------------------------

## A unit's nodes, for `FormationPlayback.put`: {root, sprite, shadow, height} and, for one
## drawn in several pictures, animation.
func _build_unit(entry: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Unit_%d" % int(entry["id"])

	var source := _art_source(entry)
	var pictures := _unit_art(source)
	var art := pictures[0]
	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = ImageTexture.create_from_image(art)
	sprite.pixel_size = SPRITE_PIXEL_SIZE
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.offset.y = art.get_height() * 0.5
	sprite.shaded = false
	# Opaque prepass rather than discard: sprites still sort cleanly against each
	# other, and the knock-out fade can actually fade.
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Of something upright that looks as tall to the camera, which looks down on it.
	var height := art.get_height() * SPRITE_PIXEL_SIZE / cos(deg_to_rad(StageScript.CAMERA_PITCH_DEGREES))
	var width := float(art.get_width()) * SPRITE_PIXEL_SIZE
	root.add_child(sprite)
	var out := {"root": root, "sprite": sprite, "height": height}
	if source.has("idle"):
		var textures: Array[Texture2D] = []
		for picture in pictures:
			textures.append(ImageTexture.create_from_image(picture))
		var animation := AnimationScript.new()
		animation.name = "Animation"
		animation.setup(sprite, textures, source["idle"], source.get("attack", []))
		sprite.add_child(animation)
		out["animation"] = animation

	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(width * 0.9, width * 0.35)
	shadow.mesh = quad
	shadow.rotation_degrees.x = -90.0
	shadow.position.y = 0.01
	shadow.material_override = _shadow_material()
	root.add_child(shadow)
	out["shadow"] = shadow
	return out


## What says how to draw the unit: its own entry, or for a summon whose table entry has no
## sheet, the pool's for that monster.
func _art_source(entry: Dictionary) -> Dictionary:
	if not entry.has("texture"):
		for slot in pool.size():
			var owned: Dictionary = pool.info(slot)
			if owned["monster"] == entry["monster"]:
				return owned
	return entry


## The unit's pictures: one, or all its animations use. A monster with no sheet anywhere is
## a plain block, with an error.
func _unit_art(source: Dictionary) -> Array[Image]:
	var texture: Texture2D = load(str(source["texture"])) if source.has("texture") else null
	if texture == null:
		push_error("FormationBattle: no sprite for %s" % source["monster"])
		var block := Image.create(16, 24, false, Image.FORMAT_RGBA8)
		block.fill(Color.MAGENTA)
		return [block]
	var image := texture.get_image()
	var frame: Rect2i = source.get("frame", Rect2i(Vector2i.ZERO, image.get_size()))
	if source.has("idle"):
		return AnimationScript.cut(image, frame, AnimationScript.count(source["idle"] + source.get("attack", [])))
	return [drawn_part(image, frame)]


## The opaque part of `frame`.
static func drawn_part(image: Image, frame: Rect2i) -> Image:
	var cell := image.get_region(frame)
	var used := cell.get_used_rect()
	return cell.get_region(used) if used.size != Vector2i.ZERO else cell


func _shadow_material() -> StandardMaterial3D:
	var gradient := Gradient.new()
	gradient.set_color(0, SHADOW_COLOR)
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
	return material


func feet_screen_position(id: int) -> Vector2:
	return _stage.camera().unproject_position(playback.root(id).global_position)


## Plays the acting unit's step, or its step back, after the rules took it.
func _walk(events: Array[Dictionary]) -> void:
	if not events.is_empty():
		await playback.play(int(events[0]["target"]), "", events)


## The marks go along with a step, and the charges change as the action lands.
func _on_started(event: Dictionary, _seconds: float) -> void:
	_show_charges()
	if event["kind"] == RulesScript.EVENT_MOVE:
		_refresh_marks()


# --- Building ----------------------------------------------------------------

func _build_world() -> void:
	_stage = StageScript.new()
	_stage.plane = plane
	_stage.name = "Stage"
	add_child(_stage)
	_arena = Node3D.new()
	_arena.name = "Arena"
	_stage.add_child(_arena)
	_boards = Boards.new()
	_boards.name = "Boards"
	_arena.add_child(_boards)
	playback = PlaybackScript.new()
	playback.name = "Playback"
	playback.started.connect(_on_started)
	add_child(playback)


func _build_ui() -> void:
	var number_canvas := CanvasLayer.new()
	number_canvas.name = "Numbers"
	number_canvas.layer = NoggThemeScript.WORLD_EFFECT_LAYER
	add_child(number_canvas)
	_number_layer = _full_rect()
	number_canvas.add_child(_number_layer)

	var ui_canvas := CanvasLayer.new()
	ui_canvas.name = "UI"
	ui_canvas.layer = NoggThemeScript.GAME_LAYER
	add_child(ui_canvas)
	var ui := _full_rect()
	ui.theme = NoggThemeScript.build_game_theme()
	ui_canvas.add_child(ui)

	var hud := _full_rect()
	hud.name = "Hud"
	_feet_bars = FeetBarsScript.new()
	_feet_bars.name = "FeetBars"
	_team_bars = TeamBarsScript.new()
	_team_bars.name = "TeamBars"
	_menu = MenuScript.new()
	_menu.name = "Actions"
	_menu.columns = 2
	# Its size frames the camera before it first opens.
	_menu.labels.assign(MENU)
	_spell_window = SpellWindowScript.new()
	_spell_window.name = "SpellWindow"
	_options = OptionsScript.new()
	_options.name = "Options"
	for window in _windows():
		window.pitch = MENU_PITCH
		window.cell_width = MENU_CELL_WIDTH
		window.column_gap = MENU_COLUMN_GAP
		window.pad = MENU_PAD
		window.visible = false
	_auto_tag = AutoTag.new()
	_auto_tag.name = "AutoTag"
	_auto_tag.visible = false
	_prompt = Prompt.new()
	_prompt.name = "Prompt"
	_select = SelectScript.new()
	_select.name = "TeamSelect"
	_select.visible = false
	_select.confirmed.connect(_on_team_confirmed)
	for part: Control in [_feet_bars, _team_bars, _auto_tag, _menu, _spell_window, _options, _prompt, _select]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud.add_child(part)
	_hud_host = CanvasScript.build(hud, _view())
	ui.add_child(_hud_host)

	_marker_layer = _full_rect()
	ui.add_child(_marker_layer)

	_help = Label.new()
	_help.name = "Help"
	_help.add_theme_font_override("font", load(NoggThemeScript.DEV_FONT_PATH))
	_help.add_theme_font_size_override("font_size", NoggThemeScript.FONT_SIZE_DEV)
	_help.add_theme_color_override("font_color", NoggThemeScript.DEV_TEXT)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 2)
	_help.visible = false
	_help.text = "Arrows, Enter, Esc, or the mouse (right button: back)\nA auto   R team selection   O orbit   P flat camera   %s%sF1 hide this" % [
		"Esc on team selection: the map   " if embedded else "",
		"F9 save this moment   " if _runs_from_project() else ""]
	ui.add_child(_help)

	_layout_ui()
	get_viewport().size_changed.connect(_layout_ui)


func _full_rect() -> Control:
	var control := Control.new()
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	return control


func _layout_ui() -> void:
	CanvasScript.fit(_hud_host, _view())
	playback.number_ceiling = _prompt_bottom()
	_help.position = Vector2(NoggThemeScript.SCREEN_MARGIN,
		_view().y - NoggThemeScript.SCREEN_MARGIN - _help.get_combined_minimum_size().y)


func _view() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size)


func _hud_scale() -> int:
	return PixelDrawScript.scale_for(_view())


## Screen position to HUD canvas pixels.
func _to_hud(screen: Vector2) -> Vector2:
	return screen / float(_hud_scale())


# --- Every frame -------------------------------------------------------------

func _process(_delta: float) -> void:
	if _stage == null:
		return
	if _pointing:
		_point_at(_pointer)
	_frame_camera()
	_team_bars.visible = _phase != PHASE_SELECT and not _covers_team_bars()
	_place_boards_and_bars()
	_place_markers()


## The player's team's charges, as the rules have them now.
func _show_charges() -> void:
	var mine: bool = playback.units.has(_actor) and _team_on_view() == TEAM_A
	_team_bars.show_charges(rules.team_charges(TEAM_A), rules.charges(_actor).keys() if mine else [])


## Whether an open window needs the room of the team's tabs. The spell window does; its own
## tabs show the acting unit's charges meanwhile.
func _covers_team_bars() -> bool:
	return _windows().any(func(window) -> bool: return window.visible and _team_bars.tab_rects().any(
		func(tab: Rect2i) -> bool: return tab.intersects(window.covered_rect())))


func _frame_camera() -> void:
	_stage.set_focus(focus_point())
	var frame := camera_frame()
	_stage.set_frame((frame["tiles"] as Array).map(_with_head), frame["box"])


## A framed tile, with the height its tallest unit needs where that is more than usual.
func _with_head(place: Dictionary) -> Dictionary:
	var head := 0.0
	for id: int in playback.units:
		var unit: Dictionary = playback.units[id]
		if unit["tile"] == place["tile"] and int(unit["entry"]["team"]) == int(place["team"]) and playback.root(id).visible:
			head = maxf(head, float(unit["height"]) + StageScript.NUMBER_ROOM)
	return place if head <= StageScript.HEAD_ROOM else place.merged({"head": head})


## What the camera keeps in view now, for `FormationStage.set_frame`: {"tiles", "box"}, the
## box in screen pixels.
##   - Choosing a tile, a target or a step: every tile that can be chosen, and where the
##     choice lands, in the whole screen under the prompt (no window is open then).
##   - An action playing: the acting unit and where it lands, the same way.
##   - Otherwise, while a unit acts: that unit alone, in the room above the main menu, or
##     above a taller window when one is open. Since the box holds one tile, the camera comes
##     as close as it ever does there.
##   - Selection and the end: the whole board.
func camera_frame() -> Dictionary:
	var box := _camera_room()
	if _phase in [PHASE_SELECT, PHASE_OVER] or not playback.units.has(_actor):
		return {"tiles": [], "box": box}
	var team := _team_on_view()
	var standing := {"team": team, "tile": playback.units[_actor]["tile"]}
	var tiles: Array = []
	var landing := _landing
	match _phase:
		PHASE_MOVE:
			tiles.append(standing)
			for tile: Vector2i in _aims:
				tiles.append({"team": team, "tile": tile})
			landing = {}
		PHASE_TARGET, PHASE_AIM:
			landing = rules.affected(_actor, _action, _aim)
			for aim: Variant in _aims:
				if aim is int:
					tiles.append({"team": int(rules.fighter(aim)["team"]), "tile": rules.fighter(aim)["tile"]})
				elif aim != null:
					tiles.append({"team": int(landing["team"]), "tile": aim})
			if tiles.is_empty():
				tiles.append(standing)
		_:
			tiles.append(standing)
			if landing.is_empty():
				box.end.y = minf(box.end.y, _window_top())
	for tile: Vector2i in landing.get("tiles", []):
		tiles.append({"team": int(landing["team"]), "tile": tile})
	return {"tiles": tiles, "box": box}


## The screen the board may fill, in screen pixels: inside the screen margin, under the
## prompt, and above the Auto tag and the feet bars of the lowest tile.
func _camera_room() -> Rect2:
	var scale := float(_hud_scale())
	var margin := PixelDrawScript.SCREEN_MARGIN * scale
	var top := _prompt_bottom() + CAMERA_ROOM_GAP * scale
	var bottom := _view().y - margin - CAMERA_ROOM_GAP * scale
	if _auto_tag.visible:
		bottom = minf(bottom, _auto_tag.window_rect().position.y * scale - CAMERA_ROOM_GAP * scale)
	return Rect2(margin, top, _view().x - margin * 2.0, bottom - top)


## The top of the main menu, or of a taller window and its tabs when one is open, in screen
## pixels. The main menu counts even while it is closed, so the camera does not move when
## it opens.
func _window_top() -> float:
	var top := float(_menu.window_rect().position.y)
	for window in _windows():
		if window.visible:
			var tabs := 0 if window.title == "" else PixelDrawScript.FRAME_BORDER * 2 + 13
			top = minf(top, window.covered_rect().position.y - tabs)
	return (top - CAMERA_ROOM_GAP) * _hud_scale()


## What the camera leans toward: the acting unit while it chooses; the selected
## target, or the middle of the side being aimed at; and, while an action plays,
## halfway between the unit and where it lands. While the mouse aims the point
## stays fixed, so the board does not slide away under it.
func focus_point() -> Variant:
	if _phase in [PHASE_SELECT, PHASE_OVER] or not playback.units.has(_actor):
		return null
	if _phase == PHASE_TARGET and not _pointing:
		return playback.root(int(_aim)).position
	if _phase in [PHASE_TARGET, PHASE_AIM]:
		return _stage.tile_position(rules.aim_team(_actor, _action), Vector2i(1, 2))
	if _landing.is_empty():
		return playback.root(_actor).position
	var middle := Vector3.ZERO
	var tiles: Array = _landing["tiles"]
	for tile: Vector2i in tiles:
		middle += _stage.tile_position(int(_landing["team"]), tile) / float(tiles.size())
	return (playback.root(_actor).position + middle) * 0.5


func _team_on_view() -> int:
	return int(playback.units[_actor]["entry"]["team"])


func _place_boards_and_bars() -> void:
	var scale := float(_hud_scale())
	var units: Array = []
	var soft: Array[Rect2] = []
	for id: int in playback.units:
		var entry: Dictionary = playback.units[id]["entry"]
		# The HP its board shows, so the bar drains with it and not before the blow
		# lands.
		var hp: int = 0 if _boards.is_down(id) else _boards.shown_hp(id)
		var feet := feet_screen_position(id) / scale
		units.append({"id": id, "team": int(entry["team"]), "hp": hp,
			"max_hp": int(entry["max_hp"]), "feet": feet})
		if hp > 0:
			soft.append(_to_screen(FeetBarsScript.bar_rect(feet).grow_side(SIDE_LEFT, FeetBarsScript.CAP_W)))
	# The acting unit's board stays up, but not over the tiles being chosen.
	_boards.set_active(-1 if _phase in AIMING_PHASES + [PHASE_SELECT, PHASE_OVER] else _actor)
	_boards.set_keep_out(_board_keep_out())
	_boards.set_soft_keep_out(soft)
	var menus: Array[Rect2i] = []
	for window in _windows():
		if window.visible:
			menus.append(window.covered_rect())
	if _auto_tag.visible:
		menus.append(_auto_tag.window_rect())
	if _team_bars.visible:
		menus.append_array(_team_bars.tab_rects())
	var boards: Array[Rect2i] = []
	for id: int in playback.units:
		if _boards.is_shown(id):
			var box: Rect2 = _boards.board_screen_box(id)
			boards.append(Rect2i(Rect2(box.position / scale, box.size / scale)))
	_feet_bars.set_units(units, menus, boards)


## A box in HUD canvas pixels as one in screen pixels.
func _to_screen(box: Rect2i) -> Rect2:
	return Rect2(Vector2(box.position) * _hud_scale(), Vector2(box.size) * _hud_scale())


## Screen boxes the world boards leave clear: the prompt band and any open window
## with the tabs above it.
func _board_keep_out() -> Array[Rect2]:
	var out: Array[Rect2] = [Rect2(0.0, 0.0, _view().x, _prompt_bottom())]
	for window in _windows():
		if window.visible:
			out.append(_to_screen(window.covered_rect().grow_side(SIDE_TOP,
				PixelDrawScript.FRAME_BORDER * 2 + 13)))
	if _auto_tag.visible:
		out.append(_to_screen(_auto_tag.window_rect()))
	if _team_bars.visible:
		for tab: Rect2i in _team_bars.tab_rects():
			out.append(_to_screen(tab))
	return out


## A triangle over everyone the action being aimed would land on.
func _place_markers() -> void:
	var ids := aimed_units()
	while _markers.size() < ids.size():
		var marker := TargetMarker.new()
		_marker_layer.add_child(marker)
		_markers.append(marker)
	for index in _markers.size():
		var marker := _markers[index]
		marker.visible = index < ids.size()
		if marker.visible:
			marker.position = (playback.head_screen_position(ids[index])
				- Vector2(marker.size.x * 0.5, marker.size.y)).round()


## The units the action being aimed would land on now.
func aimed_units() -> Array[int]:
	if not _phase in [PHASE_TARGET, PHASE_AIM]:
		return []
	return rules.affected(rules.current_id, _action, _aim)["targets"]


func _refresh_marks() -> void:
	var marks: Array = []
	if not _phase in [PHASE_SELECT, PHASE_OVER] and playback.units.has(_actor):
		var team := _team_on_view()
		_mark(marks, team, [playback.units[_actor]["tile"]], StageScript.MARK_ACTIVE)
		var landing := _landing
		match _phase:
			PHASE_MOVE:
				_mark(marks, team, _aims, StageScript.MARK_REACH)
				_mark(marks, team, [_move_tile], StageScript.MARK_AIM)
			PHASE_TARGET, PHASE_AIM:
				landing = rules.affected(_actor, _action, _aim)
				var reach: Array = []
				for aim: Variant in _aims:
					if aim != null:
						reach.append(rules.fighter(aim)["tile"] if aim is int else aim)
				_mark(marks, int(landing["team"]), reach, StageScript.MARK_REACH)
		if not landing.is_empty():
			_mark(marks, int(landing["team"]), landing["tiles"], StageScript.MARK_AIM)
	_stage.set_marks(marks)


static func _mark(marks: Array, team: int, tiles: Array, kind: String) -> void:
	for tile: Vector2i in tiles:
		marks.append({"team": team, "tile": tile, "kind": kind})


# --- Windows -----------------------------------------------------------------

func _windows() -> Array:
	return [_menu, _spell_window, _options]


func _close_windows() -> void:
	for window in _windows():
		window.close()


## The prompt's lower edge, in screen pixels.
func _prompt_bottom() -> float:
	return float((PixelDrawScript.SCREEN_MARGIN + PixelDrawScript.FRAME_BORDER * 2 + 17) * _hud_scale())


func _set_prompt(text: String) -> void:
	_line = text
	if _notice == "":
		_prompt.set_line(text)


## Tells something on the prompt for a moment. What the prompt is given meanwhile shows
## after it.
func _tell(text: String) -> void:
	_notice = text
	_prompt.set_line(text)
	await _pause(NOTICE_TIME)
	if _notice == text:
		_notice = ""
		_prompt.set_line(_line)


## The main menu, for the acting fighter as it stands now.
func _show_menu() -> void:
	_close_windows()
	var labels: Array[String] = []
	labels.assign(MENU)
	var dim: Array[int] = []
	dim.assign(MENU_EMPTY)
	if rules.legal_moves(rules.current_id).is_empty():
		dim.append(MENU_MOVE)
		if _menu_index == MENU_MOVE:
			_menu_index = MENU_ACTION
	_menu.disabled = dim
	_menu.open(labels, _menu_index)
	_set_prompt("%s: choose an action." % rules.fighter(rules.current_id)["label"])
	_refresh_marks()


func _open_actions() -> void:
	var sets: Array = [rules.basic_set(rules.current_id)]
	sets.append_array(rules.spell_sets(rules.current_id))
	_spell_set = clampi(_spell_set, 0, sets.size() - 1)
	_spell_window.min_width = _menu.window_rect().size.x
	_spell_window.title = MENU[MENU_ACTION]
	_close_windows()
	_spell_window.open_sets(sets, _spell_set, _spell_index)


func _open_options() -> void:
	_options.min_width = _menu.window_rect().size.x
	_options.title = MENU[MENU_OPTIONS]
	_close_windows()
	var chosen: Array[int] = [int(auto_team_a), ORDER_VALUES.find(order)]
	_options.open_rows(OPTION_ROWS, chosen, _option_row)
	_explain_option()


## The prompt says what the selected setting does.
func _explain_option() -> void:
	_set_prompt("Auto: your team acts on its own." if _options.index() == ROW_ALLIES
		else "Orders: whom your team attacks on its own.")


## Takes the orders as they are set. Auto waits until the window closes, so it can
## still be changed back.
func _read_options() -> void:
	_option_row = _options.index()
	order = ORDER_VALUES[_options.value(ROW_ORDERS)]
	_explain_option()


func _close_options() -> void:
	var wants_auto: bool = _options.value(ROW_ALLIES) == 1
	_show_menu()
	if wants_auto:
		set_auto(true)


## Switches the player's team between its player and the AI. Turned on while a
## fighter waits for a command, that fighter is handed over at once, whatever was
## open or being aimed. Turned off, the AI finishes the turn it is on and the next
## fighter waits again.
func set_auto(on: bool) -> void:
	if _phase in [PHASE_SELECT, PHASE_OVER, PHASE_STILL]:
		return
	auto_team_a = on
	_auto_tag.visible = on
	if on and _phase in PLAYER_PHASES:
		_close_windows()
		_boards.set_target(-1)
		_pointing = false
		# This leaves the player's phases before it waits, so nothing pressed from
		# here on can act for this fighter as well.
		_play_for(rules.current_id, _generation)
		_refresh_marks()


# --- Choosing ----------------------------------------------------------------

func _choose_command(index: int) -> void:
	_menu_index = index
	if _menu.is_disabled(index):
		return
	match index:
		MENU_ACTION:
			_open_actions()
		MENU_MOVE:
			_begin_move()
		MENU_OPTIONS:
			_open_options()


## Marks the tiles the fighter can step to, the one nearest the enemy chosen.
func _begin_move() -> void:
	_aims = rules.legal_moves(rules.current_id)
	_move_tile = _aims[0]
	for tile: Vector2i in _aims:
		if tile.x < _move_tile.x:
			_move_tile = tile
	_pointing = false
	_phase = PHASE_MOVE
	_close_windows()
	_set_prompt("%s: choose a tile to step to." % rules.fighter(rules.current_id)["label"])
	_refresh_marks()


## Plays a step, or a step back, that the rules just took, and returns to the menu.
func _take_step(events: Array[Dictionary]) -> void:
	var generation := _generation
	_phase = PHASE_BUSY
	_pointing = false
	_close_windows()
	await _walk(events)
	if generation != _generation:
		return
	if auto_team_a:
		# Auto was switched on during the step.
		_play_for(rules.current_id, generation)
		return
	_phase = PHASE_COMMAND
	_show_menu()


func _choose_spell() -> void:
	var spell: Dictionary = _spell_window.selected_spell()
	if not spell.is_empty() and bool(spell["castable"]):
		_choose_action(str(spell["name"]))


## Aims the action, or performs it when there is nothing to show: only what lands
## on the caster alone is done at once. A shape the caster cannot aim still shows
## its tiles first.
func _choose_action(action: String) -> void:
	var actor: int = rules.current_id
	if rules.target_kind(action) == RulesScript.TARGET_SELF:
		_perform(actor, action, null, _generation)
		return
	_action = action
	_aims = rules.legal_aims(actor, action)
	_pointing = false
	_close_windows()
	if rules.aim_kind(action) == RulesScript.AIM_UNIT:
		if rules.target_kind(action) == RulesScript.TARGET_ALLY:
			_aims.sort_custom(_before)
		_phase = PHASE_TARGET
		_set_aim(_aims[0])
	else:
		_phase = PHASE_AIM
		_set_aim(_first_aim(action))


## Far lane to near lane, then front to back: the order up and down go through
## allies.
func _before(a: int, b: int) -> bool:
	var ta: Vector2i = rules.fighter(a)["tile"]
	var tb: Vector2i = rules.fighter(b)["tile"]
	return ta.y < tb.y if ta.y != tb.y else ta.x < tb.x


## Where aiming starts: the tile that catches the most units, and among those the
## one nearest the caster's lane, then the front. A summon starts on the free tile
## nearest the caster. Null for a shape that is not aimed.
func _first_aim(action: String) -> Variant:
	var actor: int = rules.current_id
	var standing: Vector2i = rules.fighter(actor)["tile"]
	var summons: bool = rules.target_kind(action) == RulesScript.TARGET_SUMMON
	var best: Variant = null
	var best_score := -INF
	for aim: Variant in _aims:
		if aim == null:
			continue
		var tile: Vector2i = aim
		var score := -absi(tile.y - standing.y) * 10.0 - tile.x
		if summons:
			score -= absi(tile.x - standing.x) * 10.0
		else:
			score += (rules.affected(actor, action, aim)["targets"] as Array).size() * 100.0
		if score > best_score:
			best_score = score
			best = aim
	return best


func _set_aim(aim: Variant) -> void:
	_aim = aim
	_boards.set_target(int(aim) if _phase == PHASE_TARGET else -1)
	if rules.target_kind(_action) == RulesScript.TARGET_SUMMON:
		_set_prompt("%s: choose a tile." % rules.action_label(_action))
	else:
		_set_prompt(action_line(_action, rules.affected(rules.current_id, _action, aim)))
	_refresh_marks()


func _confirm_aim() -> void:
	_pointing = false
	_perform(rules.current_id, _action, _aim, _generation)


## Back from choosing a target or a tile to where it was chosen from.
func _cancel_aim() -> void:
	var moving := _phase == PHASE_MOVE
	_phase = PHASE_COMMAND
	_pointing = false
	_boards.set_target(-1)
	_show_menu()
	if not moving:
		_open_actions()


## The tile an arrow key reaches from the one aimed at. A shape goes straight on,
## past tiles that would catch the very same ones, so every press shows something.
## A summon goes to the next free tile, or, when that line holds none, to the
## nearest on that side.
func _tile_toward(step: Vector2i) -> Vector2i:
	var actor: int = rules.current_id
	var at: Vector2i = _aim
	var summons: bool = rules.target_kind(_action) == RulesScript.TARGET_SUMMON
	var here: Array = rules.affected(actor, _action, at)["tiles"]
	var best := at
	var best_distance := INF
	for tile: Vector2i in _aims:
		var off := tile - at
		var along := off.x * step.x + off.y * step.y
		var across := absi(off.x * step.y) + absi(off.y * step.x)
		if along <= 0 or (across > 0 and not summons):
			continue
		if not summons and rules.affected(actor, _action, tile)["tiles"] == here:
			continue
		var distance := along + across * 10.0
		if distance < best_distance:
			best_distance = distance
			best = tile
	return best


## The grid step of an arrow key on a team's side. On screen the right is team B's
## back and team A's front, and down leads to the near lanes.
static func _arrow_step(event: InputEvent, team: int) -> Vector2i:
	var right := Vector2i(-1 if team == TEAM_A else 1, 0)
	if event.is_action_pressed("ui_right", true):
		return right
	if event.is_action_pressed("ui_left", true):
		return -right
	if event.is_action_pressed("ui_up", true):
		return Vector2i(0, -1)
	if event.is_action_pressed("ui_down", true):
		return Vector2i(0, 1)
	return Vector2i.ZERO


# --- Pointing with the mouse -------------------------------------------------

## What a screen point aims at: a tile, a unit's id while choosing a target, or
## null. A shape or a target takes the unit whose sprite is there before the ground
## behind it; an empty tile to step or summon onto has only its ground.
func _aim_under(point: Vector2) -> Variant:
	var actor: int = rules.current_id
	var ground: Dictionary = _stage.tile_at(point)
	var moving := _phase == PHASE_MOVE
	var team := int(rules.fighter(actor)["team"]) if moving else int(rules.aim_team(actor, _action))
	if not ground.is_empty() and ground["team"] != team:
		ground = {}
	if moving or rules.target_kind(_action) == RulesScript.TARGET_SUMMON:
		return ground["tile"] if not ground.is_empty() and _aims.has(ground["tile"]) else null
	var unit: int = _boards.unit_at(point, team)
	if _phase == PHASE_TARGET:
		if not _aims.has(unit) and not ground.is_empty():
			unit = rules.unit_at(team, ground["tile"])
		return unit if _aims.has(unit) else null
	if unit != -1:
		return rules.fighter(unit)["tile"]
	return ground.get("tile")


func _point_at(point: Vector2) -> void:
	var aim: Variant = _aim_under(point) if _phase in AIMING_PHASES else null
	if aim == null:
		return
	if _phase == PHASE_MOVE:
		if aim != _move_tile:
			_move_tile = aim
			_refresh_marks()
	elif _aim != null and aim != _aim:
		_set_aim(aim)


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _stage == null:
		return
	if event is InputEventMouseMotion:
		_move_pointer((event as InputEventMouseMotion).position)
	elif not event is InputEventMouse:
		_spell_window.mouse_at = SpellWindowScript.StatusTip.NOWHERE
	var used := false
	if event is InputEventKey and event.pressed and not event.echo:
		used = _battle_key((event as InputEventKey).keycode)
	if not used:
		match _phase:
			PHASE_SELECT:
				used = _select.handle_input(event, _hud_scale())
				if not used and embedded and event.is_action_pressed("ui_cancel"):
					get_viewport().set_input_as_handled()
					left.emit()
					return
			PHASE_COMMAND:
				used = _command_input(event)
			PHASE_MOVE, PHASE_TARGET, PHASE_AIM:
				used = _aim_input(event)
			PHASE_BUSY:
				if auto_team_a and _is_back(event):
					set_auto(false)
					used = true
			PHASE_OVER:
				if event.is_action_pressed("ui_accept") or _is_click(event):
					if embedded:
						get_viewport().set_input_as_handled()
						left.emit()
						return
					open_selection()
					used = true
	if used:
		get_viewport().set_input_as_handled()


func _battle_key(key: Key) -> bool:
	if key == KEY_F1:
		_help.visible = not _help.visible
	elif key == KEY_O:
		_stage.orbit_enabled = not _stage.orbit_enabled
	elif key == KEY_P:
		_stage.orthogonal = not _stage.orthogonal
	elif _phase in [PHASE_SELECT, PHASE_STILL]:
		return false
	elif key == KEY_A:
		set_auto(not auto_team_a)
	elif key == KEY_R:
		open_selection()
	elif key == KEY_F9 and _runs_from_project():
		save_moment()
	else:
		return false
	return true


## The boards show who is under the mouse, except through an open window.
func _move_pointer(point: Vector2) -> void:
	_pointer = point
	_spell_window.mouse_at = Vector2i(_to_hud(point))
	_pointing = _phase in AIMING_PHASES
	var covered := _windows().any(func(window) -> bool:
		return window.visible and window.covered_rect().has_point(Vector2i(_to_hud(point))))
	_boards.set_pointer(Vector2(-1.0, -1.0) if covered else point)


static func _is_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT


static func _is_back(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)


func _command_input(event: InputEvent) -> bool:
	if _spell_window.visible:
		return _spell_input(event)
	if _options.visible:
		return _options_input(event)
	if event is InputEventMouseMotion or _is_click(event):
		var cell: int = _menu.cell_at(_to_hud(event.position))
		if cell == -1:
			return false
		_menu.select(cell)
		if _is_click(event):
			_choose_command(cell)
	elif _is_back(event):
		if rules.can_undo_move(rules.current_id):
			_menu_index = MENU_MOVE
			_take_step(rules.undo_move(rules.current_id))
	elif event.is_action_pressed("ui_accept"):
		_choose_command(_menu.index())
	else:
		return _steer(event, _menu)
	return true


func _spell_input(event: InputEvent) -> bool:
	var chosen := event.is_action_pressed("ui_accept")
	if event is InputEventMouseMotion or _is_click(event):
		var point := _to_hud(event.position)
		var tab: int = _spell_window.tab_at(point)
		var cell: int = _spell_window.cell_at(point)
		if cell != -1:
			_spell_window.select(cell)
			chosen = _is_click(event)
		elif tab != -1 and _is_click(event):
			_spell_window.move_set(tab - _spell_window.selected_set())
		else:
			return false
	elif _is_back(event):
		_show_menu()
		return true
	elif not chosen and not _steer(event, _spell_window):
		return false
	_spell_set = _spell_window.selected_set()
	_spell_index = _spell_window.index()
	if chosen:
		_choose_spell()
	return true


func _options_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion or _is_click(event):
		var point := _to_hud(event.position)
		var row: int = _options.cell_at(point)
		if row == -1:
			return false
		_options.select(row)
		var at: Vector2i = _options.value_at(point)
		if _is_click(event) and at.x != -1:
			_options.set_value(at.x, at.y)
	elif _is_back(event):
		_close_options()
		return true
	elif event.is_action_pressed("ui_accept"):
		_options.cycle_value()
	elif event.is_action_pressed("ui_left", true):
		_options.shift_value(-1)
	elif event.is_action_pressed("ui_right", true):
		_options.shift_value(1)
	elif not _steer(event, _options):
		return false
	_read_options()
	return true


static func _steer(event: InputEvent, window) -> bool:
	if event.is_action_pressed("ui_up", true):
		window.move(0, -1)
	elif event.is_action_pressed("ui_down", true):
		window.move(0, 1)
	elif event.is_action_pressed("ui_left", true):
		window.move(-1, 0)
	elif event.is_action_pressed("ui_right", true):
		window.move(1, 0)
	else:
		return false
	return true


func _aim_input(event: InputEvent) -> bool:
	if _is_back(event):
		_cancel_aim()
	elif _is_click(event):
		# What is under the click is what gets confirmed, also when the mouse never
		# moved; a click on nothing does nothing.
		if _aim_under(event.position) != null:
			_point_at(event.position)
			_confirm()
	elif event.is_action_pressed("ui_accept"):
		_confirm()
	else:
		return _steer_aim(event)
	return true


func _confirm() -> void:
	if _phase == PHASE_MOVE:
		_take_step(rules.move(rules.current_id, _move_tile))
	else:
		_confirm_aim()


func _steer_aim(event: InputEvent) -> bool:
	var actor: int = rules.current_id
	var moving := _phase == PHASE_MOVE
	var step := _arrow_step(event,
		int(rules.fighter(actor)["team"]) if moving else int(rules.aim_team(actor, _action)))
	if step == Vector2i.ZERO:
		return false
	_pointing = false
	if moving:
		# The arrows point from where the fighter stands.
		var next: Vector2i = rules.fighter(actor)["tile"] + step
		if _aims.has(next):
			_move_tile = next
			_refresh_marks()
	elif _phase == PHASE_TARGET:
		var back := event.is_action_pressed("ui_up", true) or event.is_action_pressed("ui_left", true)
		_set_aim(_aims[posmod(_aims.find(_aim) + (-1 if back else 1), _aims.size())])
	elif _aim != null:
		_set_aim(_tile_toward(step))
	return true


# --- Pieces of its own -------------------------------------------------------

## The arc prototype's world boards, for units that come and go. The base reads the
## scene's unit table live and keeps its own table of boards, so a summon needs only
## a board of its own added beside the others.
class Boards:
	extends "res://battle/arc_prototype/world/ArcWorldBoards.gd"

	const FormationCard = preload("res://battle/formation/FormationBoardCard.gd")

	## How far up a fighter its tether ends, as a share of its height, and how far the
	## tether runs level out of the card at least, in card pixels.
	const TETHER_HOLD := 0.9
	const TETHER_STUB := 6

	## While set, a blow raises no board. Several at once would bury the fighters they
	## belong to; the numbers and the feet bars say it all.
	var quiet := false

	func hit(id: int, amount: int) -> void:
		var news: float = _boards[id]["news_t"]
		super(id, amount)
		if quiet:
			_boards[id]["news_t"] = news

	func heal(id: int, amount: int) -> void:
		var news: float = _boards[id]["news_t"]
		super(id, amount)
		if quiet:
			_boards[id]["news_t"] = news

	## As the base, with the formation battle's own card face.
	func _make_board(f: Dictionary, sprite: Texture2D) -> Dictionary:
		var made := super(f, sprite)
		var old = made["card"]
		var card = FormationCard.new()
		for key in ["size", "label", "team", "sprite", "shown", "max_hp"]:
			card.set(key, old.get(key))
		var viewport: SubViewport = made["viewport"]
		viewport.remove_child(old)
		old.free()
		viewport.add_child(card)
		made["card"] = card
		return made

	## As the base, with the line from the board to its fighter drawn anew: it takes on
	## the rule under the name, on the card's own pixels, and only ever runs level, at
	## 45 degrees or upright, so its steps do not crawl while the camera orbits.
	func _place(id: int, b: Dictionary, taken: Array[Rect2]) -> void:
		super(id, b, taken)
		var alpha := float(b["alpha"])
		if alpha <= 0.0:
			return
		var board := b["board"] as Sprite3D
		var depth := (board.global_position - _camera.global_position).dot(-_camera.global_transform.basis.z)
		var corner := (_camera.unproject_position(board.global_position) - _board_screen_size() * 0.5).round()
		var unit: Dictionary = _units[id]
		var held := (unit["root"] as Node3D).global_position + Vector3.UP * float(unit["height"]) * TETHER_HOLD
		var route := tether_route(Vector2i(((_camera.unproject_position(held) - corner) / _hud_scale()).round()))
		var side: int = 0 if route[0].y != FormationCard.RULE_Y else (-1 if route[0].x == 0 else 1)
		if b["card"].exit != side:
			b["card"].exit = side
			b["card"].queue_redraw()
		var color: Color = FormationCard.TEAM_COLORS[int(b["team"])]
		if not bool(b["alive"]):
			color *= FormationCard.DOWN_TINT
		var runs := _runs(route)
		var mesh := b["mesh"] as ImmediateMesh
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for run in runs:
			_quad(mesh, run.grow(1), Color.BLACK, corner, depth)
		for run in runs:
			_quad(mesh, run, color, corner, depth)
		mesh.surface_end()
		var material := b["material"] as StandardMaterial3D
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = Color(1.0, 1.0, 1.0, alpha)

	## The tether's corners, from the card to `to`, in card pixels from the card's top left.
	## Beside the card it leaves level with the rule under the name; with the fighter
	## under or over the card it hangs straight from the frame. It starts under the card's
	## last pixel, so no gap shows where the two meet.
	static func tether_route(to: Vector2i) -> Array[Vector2i]:
		var size: Vector2i = FormationCard.SIZE
		if to.x > -TETHER_STUB and to.x < size.x + TETHER_STUB:
			var x := clampi(to.x, 6, size.x - 7)
			return [Vector2i(x, size.y - 1 if to.y > size.y / 2 else 0), Vector2i(x, to.y)]
		var side := -1 if to.x < 0 else 1
		var from := Vector2i(0 if side < 0 else size.x - 1, FormationCard.RULE_Y)
		var across := absi(to.x - from.x)
		var down := absi(to.y - from.y)
		var slant := mini(down, across - TETHER_STUB)
		var bend := Vector2i(to.x - side * slant, from.y)
		return [from, bend, bend + Vector2i(side, signi(to.y - from.y)) * slant, to]

	## The boxes that draw a route, as thick as the rule: one for every level or upright piece, one for
	## every step of a slant.
	static func _runs(route: Array[Vector2i]) -> Array[Rect2i]:
		var out: Array[Rect2i] = []
		var thick := Vector2i.ONE * FormationCard.RULE_H
		for k in route.size() - 1:
			var a := route[k]
			var b := route[k + 1]
			var step := (b - a).sign()
			if step.x == 0 or step.y == 0:
				out.append(Rect2i(a.min(b), (b - a).abs() + thick))
				continue
			while a != b + step:
				out.append(Rect2i(a, thick))
				a += step
		return out

	## A box of card pixels as a quad facing the camera, at the board's depth.
	func _quad(mesh: ImmediateMesh, box: Rect2i, color: Color, corner: Vector2, depth: float) -> void:
		var at: Array[Vector3] = []
		for point: Vector2i in [box.position, Vector2i(box.end.x, box.position.y), box.end,
				Vector2i(box.position.x, box.end.y)]:
			at.append(_camera.project_position(corner + Vector2(point) * _hud_scale(), depth))
		for k: int in [0, 1, 2, 0, 2, 3]:
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(at[k])

	## Gives a unit that joined in the middle of a battle its board, up for a
	## moment. It must already be in the scene's unit table.
	func join(entry: Dictionary, sprite: Texture2D) -> void:
		var id := int(entry["id"])
		_boards[id] = _make_board(entry, sprite)
		_boards[id]["news_t"] = 0.0

	## The unit fell or left: its board shows it down, then goes.
	func lay_down(id: int) -> void:
		_boards[id]["hp"] = 0
		_boards[id]["shown"] = 0.0
		_boards[id]["alive"] = false

	func is_down(id: int) -> bool:
		return not bool(_boards[id]["alive"])

	## As the base, without the fallen, whose tile may be somebody else's by now;
	## `team` narrows it to one side.
	func unit_at(point: Vector2, team: int = -1) -> int:
		if _camera == null or point.x < 0.0:
			return -1
		var best := -1
		var best_depth := INF
		for id: int in _units:
			if not _boards.has(id) or is_down(id) or (team != -1 and int(_boards[id]["team"]) != team):
				continue
			if unit_screen_box(id).has_point(point):
				var depth := _camera.global_position.distance_to((_units[id]["root"] as Node3D).global_position)
				if depth < best_depth:
					best = id
					best_depth = depth
		return best


## The arc prototype's prompt, which also says whether a line fits on the screen. One
## that does not, say for a long name, is cut and scrolls in the widest plate there is.
class Prompt:
	extends "res://battle/arc_prototype/hud/ArcPromptPlate.gd"

	const Marquee = preload("res://battle/formation/FormationMarquee.gd")

	var _marquee := Marquee.new(self)
	var _seconds := 0.0

	func room() -> int:
		return int(size.x) - (SCREEN_MARGIN + FRAME_BORDER + PAD) * 2

	func fits(value: String) -> bool:
		return text_width(value) <= room()

	func set_line(value: String) -> void:
		if value != line:
			_seconds = 0.0
		super(value)

	func _process(delta: float) -> void:
		_seconds += delta
		if visible and _marquee.scrolling:
			queue_redraw()

	func _draw() -> void:
		_marquee.begin()
		if fits(line):
			super()
			return
		var rect := Rect2i(SCREEN_MARGIN, SCREEN_MARGIN, int(size.x) - SCREEN_MARGIN * 2, FRAME_BORDER * 2 + 17)
		frame(rect)
		_marquee.write(rect.position + Vector2i(FRAME_BORDER + PAD, FRAME_BORDER + 3), line, room(), INK, SHADOW,
			TERMINAL, TERMINAL_SIZE, _seconds)


## A small plate in the menu's place while the team is on Auto: what is on, and the
## way out.
class AutoTag:
	extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

	const PAD := 6
	const GAP := 8
	const WORD := "Auto"
	const WAY_OUT := "Esc: Manual"
	const INK := Color8(247, 247, 247)
	const SOFT := Color8(176, 184, 186)

	func window_rect() -> Rect2i:
		var w := (FRAME_BORDER + PAD) * 2 + text_width(WORD) + GAP + text_width(WAY_OUT)
		var h := FRAME_BORDER * 2 + 17
		return Rect2i((int(size.x) - w) / 2, int(size.y) - SCREEN_MARGIN - h, w, h)

	func _draw() -> void:
		var rect := window_rect()
		frame(rect)
		var at := rect.position + Vector2i(FRAME_BORDER + PAD, FRAME_BORDER + 3)
		text(at, WORD, INK)
		text(at + Vector2i(text_width(WORD) + GAP, 0), WAY_OUT, SOFT)


## Gold downward triangle over a unit being aimed at, bobbing gently. The arc
## prototype's, larger and with a heavier outline, to stand out on gold tiles.
class TargetMarker:
	extends Control

	var _clock := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var width := float(NoggThemeScript.CURSOR_WIDTH) * 2.0
		size = Vector2(width, width * 0.8)

	func _process(delta: float) -> void:
		_clock += delta
		queue_redraw()

	func _draw() -> void:
		var bob := roundf(sin(_clock * TAU * 1.5) * size.y * 0.15) - size.y * 0.2
		var outline := PackedVector2Array([
			Vector2(-5, bob - 3), Vector2(size.x + 5, bob - 3), Vector2(size.x * 0.5, size.y + bob + 5)])
		draw_colored_polygon(outline, NoggThemeScript.OUTLINE)
		var fill := PackedVector2Array([
			Vector2(0, bob), Vector2(size.x, bob), Vector2(size.x * 0.5, size.y + bob)])
		draw_colored_polygon(fill, NoggThemeScript.CURSOR)
