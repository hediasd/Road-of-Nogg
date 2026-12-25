## Plays the formation battle with key and mouse events and renders what it looks
## like, at the default settings.
##
##   select.png       the selection screen over the empty stage
##   menu.png         a fighter's turn
##   move.png         choosing where to step
##   window.png       the action window on an area spell
##   target.png       choosing one foe
##   aim_<shape>.png  aiming each shape, summons included
##   options.png      the Options window
##   auto.png         the team on Auto, a foe's spell landing
##   strikes.png      a sheet of three strikes over time
##   full_<n>.png     twelve units on the board, at a menu, aiming and in a blow
##   over.png         the end
##   hd_*.png         the menu and an aim at 1920x1080
##
## The camera glides to each new framing in about a second, so pictures of a new phase wait
## that long. Images land in `battle_output/formation_battle/` (gitignored). Needs a renderer,
## so it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_battle.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const OUT_DIR := "res://battle_output/formation_battle"
const VIEW := Vector2i(1280, 720)
const VIEW_HD := Vector2i(1920, 1080)
const FAST := 8.0

## Catalog spells turned into summons for these pictures only.
const TABLE := {
	"Corrupting Splatter": {"SUMMON": {"MONSTER": "Humility", "BEHAVIOUR": "turret"}},
	"Ice Statue": {"SUMMON": {"MONSTER": "Megidos", "BEHAVIOUR": "monster"}},
}
## One castable spell per shape, given to one fighter.
const SHAPES := {"lane": "Ice Plow", "row": "Magenta Reduction", "cross": "Dark Nova", "square2": "Sudden Storm",
	"square3": "Falling Ceiling", "big_cross": "Smoke Tower", "row_pair": "Solar Storm",
	"all": "Corallitic Acid Reflux", "caster_lane": "Chill", "caster": "Cheers"}
## Seconds after three strikes start, for the sheet.
const SAMPLES := [0.12, 0.25, 0.42, 0.55, 0.72, 0.85, 1.0, 1.2]

var _scene
var _viewport: SubViewport


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# Its own viewport, so a screen smaller than 1920x1080 does not cut the image.
	root.size = VIEW
	_viewport = SubViewport.new()
	_viewport.size = VIEW
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_scene = load("res://scenes/FormationBattle.tscn").instantiate()
	_viewport.add_child(_scene)
	await create_timer(1.0).timeout
	await _save("select")
	await _shoot_turn()
	await _shoot_shapes()
	await _shoot_strikes()
	await _shoot_full_board()
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _shoot_turn() -> void:
	for step in 3:
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	await _my_turn()
	await _settle()
	await _save("menu")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	await _save("move", 1.2)
	_key(KEY_ESCAPE)
	_scene._menu.select(3)
	_key(KEY_ENTER)
	await _save("options", 1.0)
	_key(KEY_ESCAPE)
	_scene._menu.select(0)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _save("target", 1.2)
	# On Auto until a foe's blow is landing.
	_key(KEY_A)
	while _scene._landing.is_empty() or int(_scene._landing["team"]) == 1:
		await process_frame
	await _save("auto", 0.55)


func _shoot_shapes() -> void:
	var roster: Array = _scene.pool.roster([6, 0, 3, 2])
	roster[0]["extra_spells"] = SHAPES.values()
	_scene.start_battle(roster + Battle.ENEMIES)
	# The whole-side spell is a Level IV: its bar is filled by hand, for the picture.
	_scene.rules._monsters[0].resonance_bars["water"] = 3
	await _my_turn(0)
	await _settle()
	for shape: String in SHAPES:
		_open_spell(SHAPES[shape])
		if shape == "cross":
			await _save("window", 1.0)
		_key(KEY_ENTER)
		await _save("aim_%s" % shape, 1.2)
		if shape == "cross":
			_viewport.size = VIEW_HD
			await _save("hd_aim", 0.5)
			_viewport.size = VIEW
		_key(KEY_ESCAPE)
		_key(KEY_ESCAPE)


func _shoot_strikes() -> void:
	_scene.start_battle(_scene.pool.roster([2]) + Battle.ENEMIES)
	await _my_turn(0)
	await _settle()
	_scene._menu.select(0)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _pause(1.0)
	var foe: int = _scene._aim
	var box: Rect2 = _scene._boards.unit_screen_box(foe)
	var crop := Rect2i(Rect2(box.get_center() - Vector2(170, 200), Vector2(340, 270)))
	var sheet := Image.create(crop.size.x * 4, crop.size.y * 2, false, Image.FORMAT_RGBA8)
	Engine.time_scale = 0.1
	_key(KEY_ENTER)
	var start := Time.get_ticks_usec()
	for index in SAMPLES.size():
		while float(Time.get_ticks_usec() - start) / 1000000.0 * Engine.time_scale < float(SAMPLES[index]):
			await process_frame
		await RenderingServer.frame_post_draw
		var frame := _viewport.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, crop, Vector2i(crop.size.x * (index % 4), crop.size.y * (index / 4)))
	Engine.time_scale = 1.0
	sheet.save_png("%s/strikes.png" % ProjectSettings.globalize_path(OUT_DIR))


## Both sides with four fighters and two summons, then the battle played out.
func _shoot_full_board() -> void:
	_scene.spell_table = TABLE
	_scene.start_battle(_scene.pool.roster([7, 5, 0, 2]) + Battle.ENEMIES)
	for entry: Dictionary in _scene.rules.fighters:
		entry["hp"] = 90000
		entry["max_hp"] = 90000
	await _my_turn()
	_open_spell("Punch")
	_key(KEY_ESCAPE)
	while _scene.rules.fighters.size() < 12 and _scene.rules.round_number < 4:
		await _hand_over()
	await _my_turn(1)
	for entry: Dictionary in _scene.rules.fighters:
		entry["max_hp"] = 2000
		entry["hp"] = 400 + 130 * int(entry["id"])
	_scene._boards.sync(_scene.rules.fighters)
	await _settle()
	await _save("full_menu")
	_viewport.size = VIEW_HD
	await _save("hd_full", 0.5)
	_viewport.size = VIEW
	_open_spell("Aurora Veil")
	_key(KEY_ENTER)
	await _save("full_aim", 1.2)
	_key(KEY_ENTER)
	await _save("full_blow", 0.62)
	_key(KEY_A)
	Engine.time_scale = FAST
	while _scene._phase != Battle.PHASE_OVER:
		await process_frame
	Engine.time_scale = 1.0
	await _save("over", 1.2)
	_scene.spell_table = {}


# --- Playing ---


func _my_turn(id: int = -1) -> void:
	Engine.time_scale = FAST
	while true:
		while _scene._phase != Battle.PHASE_COMMAND:
			await process_frame
		if id == -1 or _scene.rules.current_id == id:
			break
		_key(KEY_A)
		_key(KEY_A)
	Engine.time_scale = 1.0


## Lets the AI play this fighter's turn and waits for the next one of the player's.
func _hand_over() -> void:
	_key(KEY_A)
	_key(KEY_A)
	await _my_turn()


func _open_spell(spell_name: String) -> void:
	_scene._menu.select(0)
	_key(KEY_ENTER)
	for index in _scene._spell_window._sets.size():
		_key(KEY_LEFT)
	for row in 16:
		_key(KEY_UP)
	for index in _scene._spell_window._sets.size():
		for row in _scene._spell_window.labels.size():
			if _scene._spell_window.selected_spell()["name"] == spell_name:
				if not _scene._spell_window.selected_spell()["castable"]:
					print("%s cannot be cast" % spell_name)
				return
			_key(KEY_DOWN)
		_key(KEY_RIGHT)
		for row in 16:
			_key(KEY_UP)
	print("no %s in the window" % spell_name)


func _settle() -> void:
	Engine.time_scale = FAST
	await create_timer(6.0).timeout
	Engine.time_scale = 1.0
	await _pause(0.3)


func _pause(seconds: float) -> void:
	await create_timer(seconds).timeout


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_viewport.push_input(event, true)


func _save(file_name: String, seconds: float = 0.1) -> void:
	await _pause(seconds)
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), file_name])
