## Saves a picture of the world map, exactly as the debug scene shows it.
##
##     powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script tools/capture_worldmap.gd -- \
##         --preset=closer --time_of_day=16 --cloud_count=8 --out=debug/worldmap/captures/x.png
##
## It opens `scenes/WorldMapDebugScene.tscn` rather than rebuilding the map itself, so every
## command-line option that scene documents works here unchanged (`--preset=`, `--region=`,
## `--tile-grid`, and an override for every framing key such as `--time_of_day=`,
## `--clouds=off`, `--cloud_seed=`, `--wind_speed=`), and a capture can never drift from what
## the scene renders. The scene's own header lists the options; this tool adds only these:
##
##   --out=<path>        PNG to write (default: debug/worldmap/captures/worldmap.png;
##                       res://, project-relative or absolute)
##   --size=<w>x<h>      window size the map is shown at (default: 1280x720)
##   --frames=<n>        frames to wait before capturing (default: 10); wind moves the clouds
##                       a little every frame, so this also ages the weather
##   --show-hud          keep the debug panel in the picture
##   --raw=<path>        also write the internal render buffer, before upscaling
##
## It needs a renderer: run it WITHOUT --headless. The window opens for a moment and closes
## itself. Prints CAPTURE_WORLDMAP_OK on success and exits non-zero on failure.

extends SceneTree

const Arguments = preload("res://effects/VfxDebugArguments.gd")
const DEBUG_SCENE := "res://scenes/WorldMapDebugScene.tscn"
const DEFAULT_OUT := "res://debug/worldmap/captures/worldmap.png"


func _initialize() -> void:
	_run()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("needs a renderer; run without --headless")
		return
	var outPath := _resolve(Arguments.string("--out="), DEFAULT_OUT)
	var rawArg := Arguments.string("--raw=")
	var rawPath := "" if rawArg.is_empty() else _resolve(rawArg, "")
	var frames := maxi(Arguments.integer("--frames=", 10), 3)
	var size := _parseSize(Arguments.string("--size="), Vector2i(1280, 720))
	if size == Vector2i.ZERO:
		_fail("--size must look like 1280x720")
		return

	# Both: setting only the root's size is ignored for the main window, which then stays at
	# the engine's default 1152x648.
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var packed: PackedScene = load(DEBUG_SCENE)
	if packed == null:
		_fail("could not load %s" % DEBUG_SCENE)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	if not Arguments.flag("--show-hud"):
		(scene.get_node("Ui") as CanvasLayer).visible = false

	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw

	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("the window gave back no image")
		return
	if not _save(image, outPath):
		return
	print("saved %s (%dx%d)" % [outPath, image.get_width(), image.get_height()])

	if not rawPath.is_empty():
		var buffer := (scene.get_node("World") as SubViewport).get_texture().get_image()
		if buffer == null or buffer.is_empty():
			_fail("the render buffer gave back no image")
			return
		if not _save(buffer, rawPath):
			return
		print("saved %s (%dx%d, render buffer)" % [rawPath, buffer.get_width(), buffer.get_height()])

	print("CAPTURE_WORLDMAP_OK")
	quit(0)


## res:// and user:// paths pass through; anything else is taken relative to the project.
func _resolve(raw: String, fallback: String) -> String:
	var path := fallback if raw.is_empty() else raw
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://").path_join(path)


func _parseSize(raw: String, fallback: Vector2i) -> Vector2i:
	if raw.is_empty():
		return fallback
	var parts := raw.to_lower().split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	var w := parts[0].to_int()
	var h := parts[1].to_int()
	if w < 16 or h < 16:
		return Vector2i.ZERO
	return Vector2i(w, h)


func _save(image: Image, path: String) -> bool:
	var dirError := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dirError != OK and dirError != ERR_ALREADY_EXISTS:
		_fail("could not create %s (error %d)" % [path.get_base_dir(), dirError])
		return false
	var error := image.save_png(path)
	if error != OK:
		_fail("could not write %s (error %d)" % [path, error])
		return false
	return true


func _fail(reason: String) -> void:
	printerr("CAPTURE_WORLDMAP_FAILED: %s" % reason)
	quit(1)
