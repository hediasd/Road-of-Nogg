## The player's team's charges along the bottom of the formation battle:
##
##   start.png     the default team as its first turn comes
##   climb_<n>.png a shared climb: Walker of the Woods and Lilypad Tender, Wood at 0 to 3
##   window.png    the spell window over them, Wood full
##   auto.png      with the Auto tag
##   crowd.png     twelve elements' worth of fighters: two rows
##   hd.png        the same at 1920x1080
##
## Images land in `battle_output/formation_team_bars/` (gitignored). Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_team_bars.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const OUT_DIR := "res://battle_output/formation_team_bars"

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
	_scene.start_battle(_scene.pool.roster([0, 3, 6, 2]) + Battle.ENEMIES)
	await _my_turn()
	await _save("start", 1.2)
	_scene.start_battle(_scene.pool.roster([0, 9, 6, 2]) + Battle.ENEMIES)
	await _my_turn()
	for charge in 4:
		_scene.rules._set_bar(0, "wood", charge)
		_scene._show_charges()
		await _save("climb_%d" % charge, 0.9)
	_scene._open_actions()
	await _save("window", 1.2)
	_scene._show_menu()
	_scene._auto_tag.visible = true
	_scene._menu.close()
	await _save("auto", 0.5)
	var roster: Array = _scene.pool.roster([0, 9, 6, 3])
	roster[0]["extra_spells"] = ["Pyre Blast", "Dark Nova", "Ice Plow", "Steel Blade", "Earth Spike", "Holy Cross"]
	_scene.start_battle(roster + Battle.ENEMIES)
	await _my_turn()
	_scene.rules._set_bar(0, "fire", 3)
	_scene._show_charges()
	await _save("crowd", 1.2)
	_viewport.size = Vector2i(1920, 1080)
	await _save("hd", 1.0)
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _my_turn() -> void:
	while _scene._phase != Battle.PHASE_COMMAND:
		await process_frame


func _save(file: String, wait: float) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, file])
