## Pictures of the world map screen, at button heights of 1, 2 and 3 map pixels, and measurements
## only a rendered frame can answer.
##
## For each height, at 1280x720 in `debug/wm_rework/` (gitignored):
##
##   button_<n>px_default.png   the map as the game opens on it
##   button_<n>px_low.png       the same distance, camera tilted down to 40 degrees
##   button_<n>px_close.png     close up on the first button
##
## It then prints, from the small internal picture before it is enlarged:
##
##   - FLICKER. How many path pixels the ground hides, over several camera positions and framings:
##     must be 0. A path fighting the ground for depth loses some.
##   - MATCH. The whole ground drawn a second time as path tiles, against the ground itself, in fog,
##     at a low tilt, and at dusk with a curved ground: colours must agree within 1 of 255, except
##     where two texels meet and rounding picks the other one, for at most 1 pixel in 100.
##
## Prints CAPTURE_WORLD_MAP_SCREEN_OK, or what failed and exits 1. Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/worldmap/capture_world_map_screen.gd

extends SceneTree

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const SCENE := "res://scenes/WorldMapScreen.tscn"
const OUT_DIR := "res://debug/wm_rework"
const VIEW := Vector2i(1280, 720)
const HEIGHTS := [1, 2, 3]
const LOW_PITCH := 40.0
const CLOSE_DISTANCE := 7.0
const PANS := [Vector2.ZERO, Vector2(0.13, 0.07), Vector2(-0.31, 0.45), Vector2(1.77, -1.21), Vector2(-2.4, 2.03)]

var _failures := 0
var _framings := {}
var _middle := Vector2.ZERO


func _initialize() -> void:
	_run()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("needs a renderer; run without --headless")
		quit(1)
		return
	DisplayServer.window_set_size(VIEW)
	root.size = VIEW
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await process_frame
	for height: int in HEIGHTS:
		var screen := _open(height)
		if screen.pieces == null:
			printerr("the world map did not load")
			quit(1)
			return
		await _save("button_%dpx_default" % height)
		screen.setFraming(_framings["low"], _middle)
		await _save("button_%dpx_low" % height)
		var first: Vector3 = screen.pieces.button(screen.pieces.buttonIDs()[0]).position
		screen.setFraming(_framings["close"], Vector2(first.x, first.z))
		await _save("button_%dpx_close" % height)
		screen.free()

	var screen := _open(HEIGHTS[1])
	await _measureFlicker(screen)
	await _measureMatch(screen)
	if _failures == 0:
		print("CAPTURE_WORLD_MAP_SCREEN_OK")
	quit(1 if _failures > 0 else 0)


func _open(height: int) -> Node:
	var screen: Node = load(SCENE).instantiate()
	screen.buttonHeightPx = height
	root.add_child(screen)
	var usual: Dictionary = screen.defaultFraming()
	var distance: float = usual[Uniforms.K_HEIGHT] / sin(deg_to_rad(usual[Uniforms.K_PITCH]))
	_middle = screen._ground.regionRect().get_center()
	_framings = {
		"default": usual,
		"low": _seenFrom(usual, LOW_PITCH, distance),
		"close": _seenFrom(usual, usual[Uniforms.K_PITCH], CLOSE_DISTANCE),
	}
	var dusk: Dictionary = _framings["default"].duplicate()
	dusk.merge({Uniforms.K_TIME_OF_DAY: 19.0, Uniforms.K_CURVATURE: 0.0039}, true)
	_framings["dusk, curved"] = dusk
	return screen


## The framing from another tilt and distance to the point in the middle, its fog moved along so
## that point stays as hazy as it was.
func _seenFrom(framing: Dictionary, pitch: float, distance: float) -> Dictionary:
	var result := framing.duplicate()
	result[Uniforms.K_PITCH] = pitch
	result[Uniforms.K_HEIGHT] = distance * sin(deg_to_rad(pitch))
	var moved: float = result[Uniforms.K_HEIGHT] / tan(deg_to_rad(pitch)) \
		- framing[Uniforms.K_HEIGHT] / tan(deg_to_rad(framing[Uniforms.K_PITCH]))
	result[Uniforms.K_FOG_START] += moved
	result[Uniforms.K_FOG_END] += moved
	return result


func _measureFlicker(screen: Node) -> void:
	# A background no piece contains, so a pixel that is not background is a piece.
	for name: String in _framings:
		var seen := 0
		var hidden := 0
		for pan: Vector2 in PANS:
			screen.setFraming(_framings[name], _middle + pan)
			screen._ground.visible = false
			var alone := await _buffer(screen)
			screen._ground.visible = true
			var together := await _buffer(screen)
			var empty := alone.get_pixel(0, 0)
			for y in alone.get_height():
				for x in alone.get_width():
					var piece := alone.get_pixel(x, y)
					if piece == empty:
						continue
					seen += 1
					if together.get_pixel(x, y) != piece:
						hidden += 1
		print("flicker, %s: %d of %d piece pixels hidden by the ground" % [name, hidden, seen])
		if hidden > 0 or (seen == 0 and name != "close"):
			_failures += 1


func _measureMatch(screen: Node) -> void:
	var picture: Image = (screen._ground.material_override.get_shader_parameter(
		Uniforms.U_REGION_NEAREST) as Texture2D).get_image()
	var tiles: Array = []
	var tile := Vector2i(Uniforms.TILE_PIXELS, Uniforms.TILE_PIXELS)
	for y in picture.get_height() / tile.y:
		for x in picture.get_width() / tile.x:
			var rect := Rect2i(Vector2i(x, y) * tile, tile)
			tiles.append({"frame": rect, "rect": rect})
	screen.pieces.build({"sheet": picture, "path": tiles, "buttons": []})
	for node: MeshInstance3D in screen.pieces.pathTiles():
		node.position.y = 0.0
	for name: String in _framings:
		screen.setFraming(_framings[name], _middle)
		screen.pieces.visible = false
		var ground := await _buffer(screen)
		screen.pieces.visible = true
		screen._ground.visible = false
		var copy := await _buffer(screen)
		screen._ground.visible = true
		var empty := copy.get_pixel(0, 0) if name != "close" else Color(-1, 0, 0)
		var compared := 0
		var off := 0
		var worst := 0
		for y in copy.get_height():
			for x in copy.get_width():
				var a := copy.get_pixel(x, y)
				if a == empty:
					continue
				compared += 1
				var b := ground.get_pixel(x, y)
				var difference := maxi(absi(a.r8 - b.r8), maxi(absi(a.g8 - b.g8), absi(a.b8 - b.b8)))
				worst = maxi(worst, difference)
				if difference > 1:
					off += 1
		print("match, %s: %d of %d pixels differ from the ground, by up to %d" % [name, off, compared, worst])
		# Where two texels meet, rounding may pick the other one. More than that is a wrong colour.
		if compared == 0 or off > compared / 100:
			_failures += 1


func _buffer(screen: Node) -> Image:
	await _settle()
	return screen._viewport.get_texture().get_image()


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _save(name: String) -> void:
	await _settle()
	var path := OUT_DIR.path_join(name + ".png")
	if root.get_texture().get_image().save_png(path) != OK:
		printerr("could not write %s" % path)
		_failures += 1
	print("saved %s" % ProjectSettings.globalize_path(path))
