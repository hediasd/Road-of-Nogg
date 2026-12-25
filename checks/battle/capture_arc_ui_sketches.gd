## Renders the arc prototype's three interface sketches over the live arena, for
## side-by-side comparison with the current interface.
##
## Writes, to `battle_output/arc_ui_sketches/` (gitignored):
##   before.png                 the prototype's own interface, A1's command menu
##   a_slab.png, b_overlay.png, c_veil.png   each sketch fully open
##   compare.png                all four at half size in a 2x2 grid
##   motion_<sketch>.png        the opening frames, half size, stacked
##
## Needs a renderer, so it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_arc_ui_sketches.gd

extends SceneTree

const BaseScript = preload("res://battle/arc_prototype/ui_sketches/UiSketchBase.gd")
const OUT_DIR := "res://battle_output/arc_ui_sketches"
const VIEW := Vector2i(1280, 720)
const SKETCHES := [
	{"id": "a_slab", "script": "res://battle/arc_prototype/ui_sketches/UiSketchSlab.gd", "frames": [0, 1, 2, 3, 12]},
	{"id": "b_overlay", "script": "res://battle/arc_prototype/ui_sketches/UiSketchOverlay.gd", "frames": [0, 1, 2, 3, 5, 12]},
	{"id": "c_veil", "script": "res://battle/arc_prototype/ui_sketches/UiSketchVeil.gd", "frames": [0, 1, 2, 3, 4, 12]},
]

var _scene: Node
var _layer: CanvasLayer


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
	var shots := {"before": await _grab()}
	_save(shots["before"], "before")

	(_scene.get_node("UI") as CanvasLayer).visible = false
	_layer = CanvasLayer.new()
	_layer.layer = 10
	root.add_child(_layer)
	for entry in SKETCHES:
		var sketch: Control = load(str(entry["script"])).new()
		var host := BaseScript.build_host(sketch, VIEW)
		_layer.add_child(host)
		var strip: Array[Image] = []
		for f: int in entry["frames"]:
			sketch.clock = (float(f) + 0.5) * BaseScript.FRAME
			strip.append(await _grab())
		sketch.clock = 10.0
		var settled := await _grab()
		shots[entry["id"]] = settled
		_save(settled, str(entry["id"]))
		_save(_stack(strip), "motion_" + str(entry["id"]))
		host.queue_free()
		await process_frame

	var grid := Image.create(VIEW.x, VIEW.y, false, Image.FORMAT_RGBA8)
	var order := ["before", "a_slab", "b_overlay", "c_veil"]
	for i in order.size():
		var half: Image = (shots[order[i]] as Image).duplicate()
		half.resize(VIEW.x / 2, VIEW.y / 2, Image.INTERPOLATE_BILINEAR)
		grid.blit_rect(half, Rect2i(Vector2i.ZERO, half.get_size()),
			Vector2i((i % 2) * VIEW.x / 2, (i / 2) * VIEW.y / 2))
	_save(grid, "compare")
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _stack(frames: Array[Image]) -> Image:
	var w := VIEW.x / 2
	var h := VIEW.y / 2
	var out := Image.create(w, h * frames.size(), false, Image.FORMAT_RGBA8)
	for i in frames.size():
		var half := frames[i].duplicate()
		half.resize(w, h, Image.INTERPOLATE_NEAREST)
		out.blit_rect(half, Rect2i(0, 0, w, h), Vector2i(0, i * h))
	return out


func _save(image: Image, name: String) -> void:
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
