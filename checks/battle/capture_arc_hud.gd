## Renders the arc prototype's card HUD at the moments that matter, so it can be
## looked at without playing:
##
##   command.png      A1's turn: active card out, the others tucked, menu open
##   moved.png        the same after the selection moves right and down
##   actions.png      A1's action window on its elementless tab (Punch, Slash,
##                    Press)
##   spell.png        the same window on her wood tab, Thornlash chosen
##   target.png       choosing a target: menu dimmed, candidates out, target
##                    card out further with pointer
##   hover.png        the mouse near team A's column brings it out
##   hit.png          the enemy column while a card takes a hit (tremble, count,
##                    damage chunk), sampled over time
##
## Images land in `battle_output/arc_hud/` (gitignored). Needs a renderer, so
## it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_arc_hud.gd

extends SceneTree

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const OUT_DIR := "res://battle_output/arc_hud"
const VIEW := Vector2i(1280, 720)
const TIME_SCALE := 0.1
const HIT_SAMPLES := [0.0, 0.03, 0.06, 0.10, 0.16, 0.28, 0.45, 0.70]

var _scene: Node


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DisplayServer.window_set_size(VIEW)
	root.size = VIEW
	_scene = load("res://scenes/ArcBattlePrototype.tscn").instantiate()
	root.add_child(_scene)
	# A1 is the fastest fighter, so the battle opens on her command menu.
	await create_timer(1.4).timeout
	_save(await _grab(), "command")

	_scene._menu.move(1, 0)
	_scene._menu.move(0, 1)
	_save(await _grab(), "moved")
	_scene._menu.select(0)
	# A1 (Walker of the Woods) opens the window on the elementless tab.
	_scene.rules.current_id = 0
	_scene._choose_command(0)
	_save(await _grab(), "actions")
	# Two tabs right is her wood set.
	_scene._sub_menu.move(2, 0)
	_scene._sub_menu.select(2)
	_save(await _grab(), "spell")
	_scene._sub_menu.move(-2, 0)
	_scene._sub_menu.select(0)
	var frames: Array[Image] = []

	_scene._cast_selected()
	await create_timer(0.3).timeout
	_save(await _grab(), "target")

	var foe: int = _scene._targets[0]
	frames = []
	var column := Rect2i(VIEW.x - 420, 0, 420, VIEW.y)
	await _timed(HIT_SAMPLES, func() -> void:
		_scene._schedule_event({"kind": RulesScript.EVENT_HIT, "target": foe, "amount": 640, "crit": false}, 0.0)
	, column, frames)
	_save(_row(frames), "hit")

	_scene._cards.set_candidates([])
	_scene._cards.set_target(-1)
	_scene._cards.set_pointer(Vector2(6, 120))
	await create_timer(0.4).timeout
	_save(await _grab(), "hover")
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


## Starts `action`, then grabs `crop` at each sample time (game seconds).
func _timed(samples: Array, action: Callable, crop: Rect2i, out: Array[Image]) -> void:
	Engine.time_scale = TIME_SCALE
	var start := Time.get_ticks_usec()
	action.call()
	for t: float in samples:
		var wait := t / TIME_SCALE - float(Time.get_ticks_usec() - start) / 1000000.0
		if wait > 0.0:
			await create_timer(wait, true, false, true).timeout
		out.append((await _grab()).get_region(crop))
	Engine.time_scale = 1.0


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _stack(frames: Array[Image]) -> Image:
	var size := frames[0].get_size()
	var out := Image.create(size.x, size.y * frames.size(), false, Image.FORMAT_RGBA8)
	for i in frames.size():
		out.blit_rect(frames[i], Rect2i(Vector2i.ZERO, size), Vector2i(0, i * size.y))
	return out


func _row(frames: Array[Image]) -> Image:
	var size := frames[0].get_size()
	var out := Image.create(size.x * frames.size(), size.y, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		out.blit_rect(frames[i], Rect2i(Vector2i.ZERO, size), Vector2i(i * size.x, 0))
	return out


func _save(image: Image, name: String) -> void:
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
