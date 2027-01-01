## The creatures' name tags of the formation battle, over the real board:
##
##   turn.png      a turn begins: the acting unit's tag, the menu open
##   target.png    choosing a target that is nearly down
##   area.png      a spell aimed at four, on grass
##   landed.png    that spell has landed: the bars have drained
##   snow.png      the same spell aimed on snow, with the longest names
##   hd.png        that at 1920x1080
##   six.png       six creatures in sight of one spell, the most there can be
##   orbit_<n>.jpg   four aimed at while the camera goes once around the board, at 15 frames
##                   a second of a turn of ORBIT_SECONDS
##
## Images land in `battle_output/formation_tags/` (gitignored). Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --fixed-fps 30 --script checks/battle/capture_formation_tags.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const OUT_DIR := "res://battle_output/formation_tags"
const SPELL := "Falling Ceiling"
const ORBIT_SECONDS := 24.0
const STEP := 1.0 / 30.0
const LONG_NAMES := {4: "River Shallows Guard", 5: "Ruby Priest Cockatiel", 7: "Kraken Summoner"}

var _scene
var _viewport: SubViewport


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_scene = load("res://scenes/FormationBattle.tscn").instantiate()
	_viewport.add_child(_scene)
	await create_timer(0.3).timeout
	await _begin("grass")
	await create_timer(1.1).timeout
	await _save("turn")
	_set_hp(5, 1400, 260)
	_scene._choose_action("Punch")
	_scene._set_aim(5)
	await create_timer(2.0).timeout
	await _save("target")
	_scene._cancel_aim()
	await _aim()
	await _save("area")
	_scene._confirm_aim()
	while not [4, 5, 6, 7].all(func(id: int) -> bool: return _scene._boards.shown_hp(id) < _scene.rules.fighter(id)["max_hp"]):
		await process_frame
	await create_timer(0.2).timeout
	await _save("landed")

	await _begin("snow")
	for id: int in LONG_NAMES:
		_scene._boards._states[id]["tag"].set_label(LONG_NAMES[id])
	await _aim()
	await _save("snow")
	_viewport.size = Vector2i(1920, 1080)
	await create_timer(1.5).timeout
	await _save("hd")
	_viewport.size = Vector2i(1280, 720)

	var more: Array = []
	for k in 2:
		more.append(Battle.ENEMIES[k].merged({"label": "B%d" % (5 + k), "tile": [Vector2i(2, 0), Vector2i(1, 4)][k]}, true))
	await _begin("desert", more)
	await _aim()
	for id in range(4, 10):
		_scene._boards._states[id]["news"] = -60.0
	await create_timer(1.5).timeout
	await _save("six")

	await _begin("grass")
	await _aim()
	await _orbit()
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit()


## Once around the board in even steps, whatever the real time.
func _orbit() -> void:
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	var steps := int(ORBIT_SECONDS / STEP)
	for step in steps:
		_scene._stage.hold(Vector2(360.0 * step / steps, 0.0), 0.0)
		_scene._place_boards_and_bars()
		_scene._place_markers()
		_scene._boards._process(STEP)
		if step % 2 == 0:
			await RenderingServer.frame_post_draw
			_viewport.get_texture().get_image().save_jpg("%s/orbit_%03d.jpg" % [OUT_DIR, step / 2])
	_scene.process_mode = Node.PROCESS_MODE_INHERIT


func _begin(plane: String, more: Array = []) -> void:
	_scene.plane = plane
	var roster: Array = _scene.pool.roster([0, 3, 6, 2])
	for entry: Dictionary in roster:
		entry["extra_spells"] = [SPELL]
	_scene.start_battle(roster + Battle.ENEMIES + more)
	while _scene._phase != Battle.PHASE_COMMAND:
		await process_frame


func _aim() -> void:
	_scene.rules.stand_ready(_scene.rules.current_id)
	_scene._choose_action(SPELL)
	await create_timer(2.0).timeout


func _set_hp(id: int, most: int, now: int) -> void:
	_scene.rules.fighter(id)["max_hp"] = most
	_scene.rules.fighter(id)["hp"] = now
	_scene._boards.sync(_scene.rules.fighters)


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, file])
