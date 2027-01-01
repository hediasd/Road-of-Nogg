## The creatures' name tags of the formation battle, over the real board:
##
##   turn.png     a turn as it comes: the acting unit's tag, the menu open
##   target.png   choosing a target that is nearly down
##   window.png   the spell window, with the units' codes on the tags
##   light.png    three tags at once, two of them side by side, on snow, with the longest names
##   hd.png       the same at 1920x1080
##   orbit_<n>.jpg  the same three while the camera goes once around the board, at 15 frames
##                  a second of a turn of ORBIT_SECONDS
##
## It prints how often a tag moved against its creature during the turn: it must not, but
## for the times it changes its slot, which happens while it is out of sight.
##
## Images land in `battle_output/formation_tags/` (gitignored). Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_tags.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const OUT_DIR := "res://battle_output/formation_tags"
const ORBIT_SECONDS := 24.0
const STEP := 1.0 / 30.0
const LONG_NAMES := {3: "Ruby Priest Cockatiel", 4: "River Shallows Guard", 5: "Kraken Summoner"}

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
	await _save("turn")
	_set_hp(5, 1400, 260)
	_scene._choose_action("Punch")
	_scene._set_aim(5)
	await create_timer(1.6).timeout
	await _save("target")
	_scene._cancel_aim()
	_scene._show_menu()
	_scene._open_actions()
	await create_timer(1.0).timeout
	await _save("window")

	await _begin("snow")
	_set_hp(3, 2800, 1120)
	_set_hp(4, 3000, 540)
	_set_hp(5, 2750, 2750)
	_scene._menu.close()
	_scene._set_prompt("")
	for id: int in LONG_NAMES:
		_scene._boards._states[id]["tag"].set_label(LONG_NAMES[id])
	_hold_up()
	await create_timer(1.2).timeout
	await _save("light")
	_viewport.size = Vector2i(1920, 1080)
	await create_timer(1.2).timeout
	await _save("hd")
	_viewport.size = Vector2i(1280, 720)
	await create_timer(0.3).timeout
	await _orbit()
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit()


## Once around the board, whole in view, in even steps whatever the real time.
func _orbit() -> void:
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	_scene._stage.set_frame([], _scene._camera_room())
	var steps := int(ORBIT_SECONDS / STEP)
	var last := {}
	var moved := 0
	var swaps := 0
	for step in steps:
		_scene._stage.hold(Vector2(360.0 * step / steps, 0.0), 0.0)
		_hold_up()
		_scene._boards._process(STEP)
		_scene._place_boards_and_bars()
		for id: int in LONG_NAMES:
			var state: Dictionary = _scene._boards._states[id]
			var slot: Variant = state["slot"]
			var at: Vector2 = state["tag"].position - _scene._boards._hold(id, slot)
			if last.has(id):
				swaps += int(last[id][0] != slot)
				moved += int(last[id][0] == slot and at.distance_to(last[id][1]) > 1.5)
			last[id] = [slot, at]
		if step % 2 == 0:
			await RenderingServer.frame_post_draw
			_viewport.get_texture().get_image().save_jpg("%s/orbit_%03d.jpg" % [OUT_DIR, step / 2])
	print("ORBIT: a tag moved against its creature %d times and changed its slot %d times" % [moved, swaps])
	_scene.process_mode = Node.PROCESS_MODE_INHERIT


## Keeps the three tags up as if their creatures had just been hit.
func _hold_up() -> void:
	for id: int in LONG_NAMES:
		_scene._boards._states[id]["news"] = -60.0


func _begin(plane: String) -> void:
	_scene.plane = plane
	_scene.start_battle(_scene.pool.roster([0, 3, 6, 2]) + Battle.ENEMIES)
	while _scene._phase != Battle.PHASE_COMMAND:
		await process_frame
	await create_timer(1.3).timeout


func _set_hp(id: int, most: int, now: int) -> void:
	_scene.rules.fighter(id)["max_hp"] = most
	_scene.rules.fighter(id)["hp"] = now
	_scene._boards.sync(_scene.rules.fighters)


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, file])
