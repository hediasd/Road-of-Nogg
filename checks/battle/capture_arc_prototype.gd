## Renders the arc battle prototype so it can be looked at: one full frame of
## the arena with the command menu up, then for every number style a contact
## sheet of the enemy line taking four test hits (8, 64, 512, 4096), sampled
## down the sheet over time, and one sheet of four misses.
##
## Needs a renderer, so it is not registered in a probe manifest -- run it
## directly, without --headless:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_arc_prototype.gd
##
## Images land in `battle_output/arc_prototype/`, which is gitignored.

extends SceneTree

const PrototypeScript = preload("res://battle/arc_prototype/ArcBattlePrototype.gd")
const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")
const OUT_DIR := "res://battle_output/arc_prototype"
const VIEW := Vector2i(1280, 720)
## Sample times after the hits start, in seconds of game time.
const SAMPLES := [0.0, 0.06, 0.12, 0.18, 0.24, 0.30, 0.40, 0.60, 0.85]
## Slows the game so the samples land close to their times.
const TIME_SCALE := 0.1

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
	await create_timer(1.2).timeout
	await _save("arena")

	for style in range(5):
		_scene.number_style = style
		_scene._update_help()
		await _sheet("style_%d" % (style + 1), false)
	_scene.number_style = 0
	await _sheet("miss", true)
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _sheet(name: String, misses: bool) -> void:
	var crop := _enemy_crop()
	var sheet := Image.create(crop.size.x, crop.size.y * SAMPLES.size(), false, Image.FORMAT_RGBA8)
	Engine.time_scale = TIME_SCALE
	var start := Time.get_ticks_usec()
	_scene.test_numbers(misses)
	for index in range(SAMPLES.size()):
		var wait := float(SAMPLES[index]) / TIME_SCALE \
			- float(Time.get_ticks_usec() - start) / 1000000.0
		if wait > 0.0:
			await create_timer(wait, true, false, true).timeout
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, crop, Vector2i(0, crop.size.y * index))
	Engine.time_scale = 1.0
	sheet.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
	await create_timer(1.5).timeout


## The enemy line, from just above the highest number to the feet.
func _enemy_crop() -> Rect2i:
	var box := Rect2()
	var first := true
	for id in _scene.rules.living(RulesScript.TEAM_B):
		var head: Vector2 = _scene.head_screen_position(id)
		var feet: Vector2 = _scene._camera.unproject_position(
			(_scene._units[id]["root"] as Node3D).global_position)
		var part := Rect2(head - Vector2(60, 70), Vector2(120, feet.y - head.y + 80))
		box = part if first else box.merge(part)
		first = false
	return Rect2i(box).intersection(Rect2i(Vector2i.ZERO, VIEW))


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
