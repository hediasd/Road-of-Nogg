## Pictures of the world map screen, and measurements only a rendered frame can answer.
##
## At 1280x720 in `debug/wm_rework/raised/` (gitignored):
##
##   map_default.png    the map as the game opens on it
##   map_flat.png       the flat map from above, by day
##   map_low.png        the same distance, camera tilted down to 40 degrees
##   button_close.png   close up on the first button
##   town_close.png     close up on the town
##   town_low.png       the same, camera tilted down to 40 degrees
##   turned_*, tilted_lowest, zoomed_*   what turning, tilting and zooming with the mouse can show
##   compare_<piece>.png   every drawing with a FOLD from the default camera, enlarged: laid flat on
##                      the left, stood up on the right
##   tilted_<piece>.png    the same from 40 degrees
##
## Each comparison is also measured. Of a house or a button, every pixel of the drawing must have the
## same colour in the same place on both sides, and so must the ground in its gaps. Of any piece, the
## solid may show no colour that the flat drawing and the ground do not have.
##
## It then prints, from the small internal picture before it is enlarged:
##
##   - FLICKER. How many path pixels the ground hides, over several camera positions and framings:
##     must be 0. A path fighting the ground for depth loses some.
##   - MATCH. The whole ground drawn a second time as path tiles, against the ground itself, in fog,
##     at a low tilt, and at dusk with a curved ground: colours must agree within 1 of 255, except
##     where two texels meet and rounding picks the other one, for at most 1 pixel in 100.
##   - HORIZON. Where the ground's edge is drawn, against where the sums for the mouse and the sky have
##     it (`WorldMapBend`), in several views, column by column: at most one pixel apart.
##
## Prints CAPTURE_WORLD_MAP_SCREEN_OK, or what failed and exits 1. Needs a renderer:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/worldmap/capture_world_map_screen.gd

extends SceneTree

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const SheetLayout = preload("res://worldmap/WorldMapSheetLayout.gd")
const DESCRIPTOR := "res://data/worldmap/biomes/desert.json"
const SCENE := "res://scenes/WorldMapScreen.tscn"
const OUT_DIR := "res://debug/wm_rework/raised"
const VIEW := Vector2i(1280, 720)
const LOW_PITCH := 40.0
const CLOSE_DISTANCE := 7.0
const TOWN := Vector2(83.0, 98.0) / 16.0
const TOWN_DISTANCE := 11.0
## Plain sand to compare on, in map pixels, and the angle of view that enlarges it. The camera stays
## where it is, so the perspective is the game's.
const COMPARE_AT := Vector2i(88, 126)
## Pictures of what the mouse can make of the view: name, point looked at, turn, tilt and distance.
const VIEWS := [
	["turned_town_back", TOWN, 180.0, 45.0, 12.0],
	["turned_town_side", TOWN, 90.0, 40.0, 12.0],
	["turned_map", Vector2(8.0, 5.5), 135.0, 50.0, 34.0],
	["tilted_lowest", Vector2(8.0, 5.5), 30.0, 25.0, 34.0],
	["zoomed_out", Vector2(8.0, 5.5), 0.0, 60.0, 48.0],
	["zoomed_out_low", Vector2(8.0, 5.5), 200.0, 25.0, 48.0],
	["zoomed_in", TOWN, 20.0, 60.0, 9.0],
]
const COMPARE_FOV := 3.4
## Low enough for the earth to be fully round.
const ROUND_PITCH := 30.0
## Changes to the game's view that bend the horizon in other ways.
const HORIZONS := [{}, {"lean": -6.0, "turn": 35.0}, {"arc": 0.0}, {"arc": 0.5}, {"bend": 12.0}, {"distance": 48.0}]
const PANS := [Vector2.ZERO, Vector2(0.13, 0.07), Vector2(-0.31, 0.45), Vector2(1.77, -1.21), Vector2(-2.4, 2.03)]

var _failures := 0
var _framings := {}
var _middle := Vector2.ZERO


func _initialize() -> void:
	# A hidden window may be given only two frames a second when it waits for the screen.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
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
	var screen := _open()
	if screen.pieces == null:
		printerr("the world map did not load")
		quit(1)
		return
	# Pictures are compared below, so the waves must stand still.
	screen.coast.set_process(false)
	await _save("map_default")
	screen.setFraming(_framings["default"], _middle)
	await _save("map_flat")
	screen.setFraming(_framings["low"], _middle)
	await _save("map_low")
	var first: Vector3 = screen.pieces.button(screen.pieces.buttonIDs()[0]).position
	screen.setFraming(_framings["close"], Vector2(first.x, first.z))
	await _save("button_close")
	screen.setFraming(_seenFrom(_framings["default"], _framings["default"][Uniforms.K_PITCH], TOWN_DISTANCE), TOWN)
	await _save("town_close")
	screen.setFraming(_seenFrom(_framings["default"], LOW_PITCH, TOWN_DISTANCE), TOWN)
	await _save("town_low")

	for view: Array in VIEWS:
		screen.setFraming(screen.defaultFraming(), view[1])
		screen._yaw = deg_to_rad(view[2])
		screen._pitch = view[3]
		screen._distance = view[4]
		screen._applyView()
		await _save(view[0])

	# Clouds would cover what is measured from here on.
	screen._clouds.visible = false
	for name: String in _framings:
		_framings[name][Uniforms.K_CLOUD_SHADOW] = 0.0
	# The sky fills what is otherwise empty.
	screen._roundSky.visible = false
	await _measureFlicker(screen)
	await _measureMatch(screen)
	await _measureHorizon(screen)
	await _compareDrawings(screen)
	if _failures == 0:
		print("CAPTURE_WORLD_MAP_SCREEN_OK")
	quit(1 if _failures > 0 else 0)


func _open() -> Node:
	var screen: Node = load(SCENE).instantiate()
	root.add_child(screen)
	var usual: Dictionary = screen.defaultFraming()
	var distance: float = usual[Uniforms.K_HEIGHT] / sin(deg_to_rad(usual[Uniforms.K_PITCH]))
	_middle = screen._ground.regionRect().get_center()
	_framings = {
		"default": usual,
		"low": _seenFrom(usual, LOW_PITCH, distance),
		"round": _seenFrom(usual, ROUND_PITCH, distance),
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
	screen.pieces.build({"sheet": picture, "path": tiles, "buttons": [], "buildings": []})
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


func _measureHorizon(screen: Node) -> void:
	var game: Dictionary = screen.view
	screen.pieces.visible = false
	for changes: Dictionary in HORIZONS:
		var view := game.duplicate()
		view.merge(changes, true)
		view["map_clouds"] = 0.0
		screen.setView(view)
		var picture := await _buffer(screen)
		var enlarged := Vector2(VIEW) / Vector2(picture.get_size())
		var empty := picture.get_pixel(0, 0)
		var worst := 0
		var columns := 0
		for x in range(0, picture.get_width(), 8):
			var drawn := 0
			while drawn < picture.get_height() and picture.get_pixel(x, drawn) == empty:
				drawn += 1
			var sums := 0
			while sums < picture.get_height() and not screen.groundAt((Vector2(x, sums) + Vector2(0.5, 0.5)) * enlarged).is_finite():
				sums += 1
			if drawn > 0 and drawn < picture.get_height():
				columns += 1
				worst = maxi(worst, absi(drawn - sums))
		print("horizon, %s: %d columns, up to %d pixels off" % [changes, columns, worst])
		if worst > 1 or columns < 30:
			_failures += 1
	screen._roundSky.visible = true
	screen.pieces.visible = true
	screen.setView(game)


func _compareDrawings(screen: Node) -> void:
	# Enlarged by the lens, which the round earth would change.
	screen.view = screen.view.merged({"when": "never"}, true)
	var descriptor: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DESCRIPTOR))
	var sheet := SheetLayout.loadSheet(descriptor["SHEET"])
	for entry: Dictionary in descriptor["ENTRIES"]:
		if not entry.has("FOLD"):
			continue
		var name := str(entry["ID"]).get_slice(".", 1)
		var box: Array = entry["FRAME"]
		var frame := Rect2i(box[0], box[1], box[2], box[3])
		var left := COMPARE_AT - Vector2i(frame.size.x + 3, frame.size.y / 2)
		var right := COMPARE_AT + Vector2i(3, -frame.size.y / 2)
		screen.pieces.build({"sheet": sheet, "buttons": [],
			"path": [{"frame": frame, "rect": Rect2i(left, frame.size)}],
			"buildings": [{"frame": frame, "rect": Rect2i(right, frame.size), "fold": SheetLayout.foldFor(DESCRIPTOR, entry["ID"])}]})
		var framing: Dictionary = _framings["default"].duplicate()
		framing.merge({Uniforms.K_FOV: COMPARE_FOV, Uniforms.K_RENDER_SCALE: 1.0,
			# Without haze a colour is the same wherever it lies.
			Uniforms.K_FOG_START: 900.0, Uniforms.K_FOG_END: 1000.0}, true)
		screen.setFraming(framing, Vector2(COMPARE_AT) / 16.0)
		await _save("compare_%s" % name)
		var image := await _buffer(screen)
		var camera: Camera3D = screen._camera
		var allowed := _coloursAround(image, camera, Rect2i(left, frame.size))
		var strange := _coloursAround(image, camera, Rect2i(right, frame.size))
		for colour in allowed:
			strange.erase(colour)
		var isRound: bool = entry["FOLD"].any(func(part): return part["SHAPE"] == "round")
		var cells := 0
		var off := PackedStringArray()
		if not isRound:
			for y in frame.size.y:
				for x in frame.size.x:
					var colours: Array[Color] = []
					for corner: Vector2i in [left, right]:
						var at := (Vector2(corner) + Vector2(x + 0.5, y + 0.5)) / 16.0
						colours.append(image.get_pixelv(Vector2i(camera.unproject_position(Vector3(at.x, 0.0, at.y)))))
					cells += 1
					if colours[0] != colours[1]:
						off.append("%d,%d" % [x, y])
		print("compare, %s: %s; colours the drawing lacks: %s" % [name,
			"round, order checked by the probe" if isRound else "%d of %d cells differ %s" % [off.size(), cells, ", ".join(off)],
			strange if not strange.is_empty() else "none"])
		if not off.is_empty() or not strange.is_empty():
			_failures += 1

		framing = _seenFrom(framing, LOW_PITCH, framing[Uniforms.K_HEIGHT] / sin(deg_to_rad(framing[Uniforms.K_PITCH])))
		screen.setFraming(framing, Vector2(COMPARE_AT) / 16.0)
		await _save("tilted_%s" % name)


## The colours on and two map pixels around a drawing, with how many picture pixels have each.
func _coloursAround(image: Image, camera: Camera3D, rect: Rect2i) -> Dictionary:
	var around := Rect2(rect.grow(2))
	var from := camera.unproject_position(Vector3(around.position.x, 0.0, around.position.y) / 16.0)
	var to := camera.unproject_position(Vector3(around.end.x, 0.0, around.end.y) / 16.0)
	var colours := {}
	for y in range(maxi(int(from.y), 0), mini(int(to.y), image.get_height())):
		for x in range(int(from.x), int(to.x)):
			var colour := image.get_pixel(x, y).to_html(false)
			colours[colour] = int(colours.get(colour, 0)) + 1
	return colours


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
