## The raised boards of the formation battle, with their tethers, over the real board:
##
##   turn.png     a turn as it comes: the acting unit's board, the menu open
##   hurt_<n>.png the boards of a unit on each side at full, half, low and no HP
##   all.png      everyone's board at once, which the game never does: the worst crowd
##   target.png   choosing a target, its board up
##   hd.png       the worst crowd at 1920x1080
##
## Images land in `battle_output/formation_boards/` (gitignored). Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_boards.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const OUT_DIR := "res://battle_output/formation_boards"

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
	await create_timer(0.5).timeout
	var roster: Array = _scene.pool.roster([0, 3, 6, 2]) + Battle.ENEMIES
	_scene.start_battle(roster)
	var waited := 0.0
	while _scene._phase != Battle.PHASE_COMMAND and waited < 20.0:
		await create_timer(0.1).timeout
		waited += 0.1
	await _save("turn", 1.2)
	_scene._choose_action("Punch")
	await _save("target", 1.2)

	_scene.stand(roster)
	var ids: Array = _scene.playback.units.keys()
	var pair := [ids[0], ids[-1]]
	for share: float in [1.0, 0.5, 0.2, 0.0]:
		for id: int in pair:
			_scene.rules.fighter(id)["hp"] = int(_scene.rules.fighter(id)["max_hp"] * share)
		_scene._boards.sync(_scene.rules.fighters)
		for id: int in pair:
			_scene._boards._boards[id]["news_t"] = -60.0
		await _save("hurt_%d" % int(share * 100.0), 0.6)
	_scene.stand(roster)
	for id: int in _scene.playback.units:
		_scene._boards._boards[id]["news_t"] = -60.0
	await _save("all", 0.6)
	_viewport.size = Vector2i(1920, 1080)
	await _save("hd", 1.0)
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit()


func _save(file: String, seconds: float) -> void:
	await create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, file])
