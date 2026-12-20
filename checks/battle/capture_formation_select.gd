## Renders the formation battle's team selection screen alone, over a flat
## backdrop, so its layout can be looked at without playing.
##
##   walker.png     Walker of the Woods, two sets and seven spells, nothing chosen
##   snowzilla.png  Snowzilla, a short list and a passive, two chosen
##   healer.png     Healer Mage, the widest sprite
##   lilypad.png    Lilypad Tender, two short sets
##   bigua.png      Lesser Bigua, a 16-pixel stand-in sprite
##   team.png       a full team, the cursor on Start
##   refused.png    a fifth pick being refused
##   full_hd.png    the full team at 1920x1080
##
## Images land in `battle_output/formation_select/` (gitignored). Needs a
## renderer, so it is not registered in a probe manifest:
##
##   ./Godot_v4.4-stable_win64.exe --path . --script checks/battle/capture_formation_select.gd

extends SceneTree

const PoolScript = preload("res://battle/formation/FormationPool.gd")
const SelectScript = preload("res://battle/formation/FormationTeamSelect.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const OUT_DIR := "res://battle_output/formation_select"
const VIEW := Vector2i(1280, 720)
const VIEW_HD := Vector2i(1920, 1080)

var _screen
var _monsters: Array = []
var _viewport: SubViewport
var _host: SubViewportContainer


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var pool = PoolScript.new()
	if not pool.load_file():
		quit(1)
		return
	for slot in pool.size():
		_monsters.append(pool.info(slot))
	# Its own viewport, so a screen smaller than 1920x1080 does not cut the image.
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var back := ColorRect.new()
	back.color = Color8(52, 74, 58)
	back.size = VIEW_HD
	_viewport.add_child(back)
	_screen = SelectScript.new()
	_host = PixelDraw.build_host(_screen, VIEW)
	_viewport.add_child(_host)
	_resize(VIEW)

	_screen.open(_monsters, pool.team_size, [])
	await _save("walker")
	_screen.open(_monsters, pool.team_size, [7, 1])
	await _save("snowzilla")
	_screen.open(_monsters, pool.team_size, [3])
	await _save("healer")
	_screen.open(_monsters, pool.team_size, [9])
	await _save("lilypad")
	_screen.open(_monsters, pool.team_size, [1, 5, 8])
	await _save("bigua")
	_screen.open(_monsters, pool.team_size, pool.default_team)
	for step in 3:
		_press("ui_down")
	await _save("team")
	_press("ui_up")
	_press("ui_accept")
	await _save("refused", 0.14)
	_resize(VIEW_HD)
	_screen.open(_monsters, pool.team_size, pool.default_team)
	await _save("full_hd")
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _resize(view: Vector2i) -> void:
	_viewport.size = view
	PixelDraw.fit_host(_host, view)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_screen.handle_input(event, 1)


## Waits out the left half's fade unless told otherwise.
func _save(file_name: String, seconds: float = 0.25) -> void:
	await create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), file_name])
