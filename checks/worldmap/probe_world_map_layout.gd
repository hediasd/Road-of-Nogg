## The world map is put together from its layout file and the desert sheet, and a layout that
## does not add up is refused.
##
##  1. REGION. `world_map` loads at 256x176 px and 16x11 walk tiles with an opaque ground, and
##     brings its path tiles, level buttons and buildings as positions. None is in the ground
##     picture, and the ground under a building is whole.
##  2. SAVED SHEET. A change saved to the sheet is in the next load, with no import and no build.
##     Shown on a copy of the sheet under user://; Henri's own file is only ever read.
##  3. REFUSED. An unknown piece, a cel off the sheet, a missing cel and every other mistake a
##     layout can hold gives no map and an error that names the mistake.

extends SceneTree

const RegionCatalog = preload("res://worldmap/WorldMapRegionCatalog.gd")
const SheetLayout = preload("res://worldmap/WorldMapSheetLayout.gd")

const REGION := "world_map"
const LAYOUT := "res://data/worldmap/maps/world_map.json"
const DESCRIPTOR := "res://data/worldmap/biomes/desert.json"
const SCRATCH := "user://world_map_layout_probe"

var _failures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	_checkRegion()
	_checkSavedSheet()
	_checkRefused()
	for name in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(SCRATCH.path_join(name))
	DirAccess.remove_absolute(SCRATCH)
	print("")
	print("probe_world_map_layout: %s" % ("PASS" if _failures == 0 else "%d FAILURE(S)" % _failures))
	if _failures == 0:
		print("WORLD MAP LAYOUT OK")
	quit(1 if _failures > 0 else 0)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		print("  FAIL  %s" % message)
	return condition


func _checkRegion() -> void:
	print("-- the world map region --")
	var region := RegionCatalog.loadRegion(REGION)
	if not _require(not region.is_empty(), "region '%s' did not load" % REGION):
		return
	_require(region["kind"] == RegionCatalog.KIND_LAYOUT, "its kind is '%s'" % region["kind"])
	_require(region["map_px"] == Vector2i(256, 176), "it is %s px, not 256x176" % region["map_px"])
	_require(region["tiles"] == Vector2(16, 11), "it is %s tiles, not 16x11" % region["tiles"])
	var ground: Image = (region["texture"] as Texture2D).get_image()
	if not _require(ground != null and ground.get_size() == Vector2i(256, 176), "its texture has no 256x176 picture"):
		return
	_require(ground.detect_alpha() == Image.ALPHA_NONE, "the ground has transparent pixels")

	var layout := _json(LAYOUT)
	var pieces: Dictionary = region["pieces"]
	var sheet: Image = pieces["sheet"]
	_require(pieces["path"].size() == layout["PATH"].size() and not pieces["path"].is_empty(),
		"%d path tiles for %d in the layout" % [pieces["path"].size(), layout["PATH"].size()])
	_require(pieces["buttons"].size() == 4, "%d buttons, not 4" % pieces["buttons"].size())
	var dots := 0
	for tile: Dictionary in pieces["path"]:
		for y in 16:
			for x in 16:
				var dot := sheet.get_pixelv(tile["frame"].position + Vector2i(x, y))
				if dot.a > 0.0:
					dots += 1
					_require(ground.get_pixelv(tile["rect"].position + Vector2i(x, y)) != dot,
						"the path's dot at %s is in the ground" % [tile["rect"].position + Vector2i(x, y)])
	_require(dots > 0, "the path tiles are empty")
	for button: Dictionary in pieces["buttons"]:
		var disc := sheet.get_pixelv(button["frame"].get_center())
		_require(disc.a > 0.0 and ground.get_pixelv(Vector2i(button["centre"])) != disc,
			"button '%s' is in the ground" % button["id"])
	# The same map without its buildings must have the same ground.
	var folded := {}
	for entry: Dictionary in _json(DESCRIPTOR)["ENTRIES"]:
		folded[entry["ID"]] = entry.has("FOLD")
	var standing: Array = layout["PROPS"].filter(func(prop): return folded[prop["PIECE"]])
	_require(not standing.is_empty() and pieces["buildings"].map(func(b): return b["piece"])
			== standing.map(func(prop): return prop["PIECE"]),
		"%d buildings for %d props that stand up" % [pieces["buildings"].size(), standing.size()])
	layout["PROPS"] = layout["PROPS"].filter(func(prop): return not folded[prop["PIECE"]])
	var bare := SheetLayout.read(_write("bare.json", layout))
	_require(bare["success"] and bare["image"].get_data() == ground.get_data(), "a building is in the ground")
	if _failures == 0:
		print("  ok    256x176 px, 16x11 tiles, %d path tiles (%d px), 4 buttons and %d buildings kept out of the ground" % [
			pieces["path"].size(), dots, standing.size()])


func _checkSavedSheet() -> void:
	print("-- a saved change reaches the map --")
	var before := _failures
	var descriptor := _json(DESCRIPTOR)
	var sheetPath := SCRATCH.path_join("sheet.png")
	var sheet := SheetLayout.loadSheet(str(descriptor["SHEET"]))
	sheet.save_png(sheetPath)
	descriptor["SHEET"] = sheetPath
	_write("sheet.json", descriptor)
	var layout := _json(LAYOUT)
	layout["SHEET"] = SCRATCH.path_join("sheet.json")
	var path := _write("map.json", layout)

	var first := SheetLayout.read(path)
	if not _require(first["success"], "the copied map did not load: %s" % first["error"]):
		return
	# The top-left pixel of the plain sand tile, which the layout uses all over the desert.
	var marked := Color("bdd106")
	_require(first["image"].get_pixel(0, 0) != marked, "the map already has the mark; pick another colour")
	sheet.set_pixel(0, 0, marked)
	sheet.save_png(sheetPath)
	var second := SheetLayout.read(path)
	_require(second["success"] and second["image"].get_pixel(0, 0) == marked, "the change is not in the next load")
	sheet.fill_rect(Rect2i(0, 0, 8, 8), Color(0, 0, 0, 0))
	sheet.save_png(sheetPath)
	_expect(path, "transparent pixels", "a ground tile rubbed out on the sheet")
	if _failures == before:
		print("  ok    a pixel saved to the sheet is on the map at the next load")


func _checkRefused() -> void:
	print("-- layouts that must be refused --")
	var before := _failures
	var cases := [
		["an unknown prop", "no piece 'desert.castle'", func(l): l["PROPS"][0]["PIECE"] = "desert.castle"],
		["an unknown path piece", "no piece 'desert.decal.nothing.0'", func(l): l["PATH"][0]["PIECE"] = "desert.decal.nothing.0"],
		["an unknown button", "no piece 'desert.lid'", func(l): l["BUTTONS"][0]["PIECE"] = "desert.lid"],
		["a button with no FOLD", "'desert.canal_lock' has no FOLD", func(l): l["BUTTONS"][0]["PIECE"] = "desert.canal_lock"],
		["a ground tile the sheet lacks", "no piece 'desert.ground.999'", func(l): _setCel(l, "999a")],
		["a quarter that does not exist", "a quarter a, b, c or d", func(l): _setCel(l, "000e")],
		["a missing cel", "GROUND row 3 has 31 cels", func(l): _setCel(l, "")],
		["a missing row", "GROUND has 21 rows", func(l): l["GROUND"].pop_back()],
		["a prop in the path", "is a prop piece, not decal", func(l): l["PATH"][0]["PIECE"] = "desert.hut"],
		["a decal off the map", "outside the", func(l): l["DECALS"][0]["AT"] = [250, 0]],
		["a piece with no place", "AT must be", func(l): l["DECALS"][0].erase("AT")],
		["a button whose plane is no name", "PLANE must be", func(l): l["BUTTONS"][0]["PLANE"] = 3],
		["two buttons with one ID", "used twice", func(l): l["BUTTONS"][1]["ID"] = l["BUTTONS"][0]["ID"]],
		["a missing list", "PATH is missing", func(l): l.erase("PATH")],
		["a map without a coast", "COAST is missing", func(l): l.erase("COAST")],
		["a coast that runs askew", "not straight", func(l): l["COAST"]["LINES"][0][1] = [16, 140]],
		["a coast with a side shorter than a tile", "at least 16 px", func(l): l["COAST"]["LINES"] = [[[0, 0], [8, 0]]]],
		["a coast that turns back", "turns back", func(l): l["COAST"]["LINES"] = [[[0, 0], [64, 0], [32, 0]]]],
		["a coast off the map", "COAST line 0", func(l): l["COAST"]["LINES"][0][0] = [300, 152]],
		["waves that are not there", "there is no file", func(l): l["COAST"]["WAVES"] = "res://data/worldmap/none.json"],
		["waves with a column the sheet lacks", "two of the sheet's", func(l): l["COAST"]["WAVES"] = _waves(func(w): w["FRAMES"][0] = [0, 99])],
		["waves with a time per frame", "whole milliseconds", func(l): l["COAST"]["WAVES"] = _waves(func(w): w["FRAME_MS"] = [100, 200])],
		["waves that sway too tightly", "SWAY_PX at least", func(l): l["COAST"]["SWAY_PX"] = 8],
		["shallows of a tile the sheet lacks", "SHALLOW must be", func(l): l["COAST"]["WAVES"] = _waves(func(w): w["SHALLOW"] = [22, 2])],
		["shallows wider than a side of the coast", "too short for", func(l): l["COAST"]["SHALLOW_PX"] = 40],
		["waves without frames", "has no FRAMES", func(l): l["COAST"]["WAVES"] = _waves(func(w): w["FRAMES"] = [])],
		["another format version", "FORMAT_VERSION", func(l): l["FORMAT_VERSION"] = 2],
		["a sheet that is not there", "there is no file", func(l): l["SHEET"] = "res://data/worldmap/biomes/none.json"],
	]
	for case: Array in cases:
		var layout := _json(LAYOUT)
		(case[2] as Callable).call(layout)
		_expect(_write("bad.json", layout), case[1], case[0])

	# The descriptor pointing off its own sheet, or folding a drawing wrongly.
	var descriptors := [
		["a cel outside the sheet", "outside the sheet", "desert.ground.000", func(e): e["CELL"] = [16, 0]],
		["a fold that leaves out a pixel", "pixel (0, 6) in 0 parts", "desert.road_stop",
			func(e): e["FOLD"] = e["FOLD"].filter(func(part): return part["RECT"] != [0.0, 6.0, 1.0, 1.0])],
		["a fold that shows a pixel twice", "pixel (0, 6) in 2 parts", "desert.road_stop",
			func(e): e["FOLD"].append({"SHAPE": "flat", "RECT": [0, 6, 1, 1]})],
		["a fold beside its drawing", "outside the drawing", "desert.road_stop",
			func(e): e["FOLD"][0]["RECT"] = [8, 0, 1, 5]],
		["a card that lies flat", "LEAN must be", "desert.palm", func(e): e["FOLD"][0]["LEAN"] = 0],
		["a card beside another part", "only part", "desert.palm",
			func(e): e["FOLD"].append({"SHAPE": "flat", "RECT": [0, 0, 1, 1]})],
		["an unknown shape", "needs a SHAPE", "desert.road_stop", func(e): e["FOLD"][0]["SHAPE"] = "dome"],
		["a tower with a floor of no colour", "FLOOR must be a painted pixel", "desert.tower",
			func(e): e["FOLD"][0]["FLOOR"] = [0, 0]],
		["a box that is all roof", "one of wall", "desert.road_stop", func(e): e["FOLD"][0]["ROOF"] = 5],
	]
	for case: Array in descriptors:
		var descriptor := _json(DESCRIPTOR)
		for entry: Dictionary in descriptor["ENTRIES"]:
			if entry["ID"] == case[2]:
				(case[3] as Callable).call(entry)
		_write("off.json", descriptor)
		var off := _json(LAYOUT)
		off["SHEET"] = SCRATCH.path_join("off.json")
		_expect(_write("bad.json", off), case[1], case[0])

	# Through the catalog, the way a scene meets it: no region at all.
	var bad := _json(LAYOUT)
	bad["PROPS"][0]["PIECE"] = "desert.castle"
	var regions := [{"NAME": "bad", "KIND": "layout", "LAYOUT": _write("bad.json", bad),
		"TILES_WIDE": 16, "TILES_TALL": 11, "GRID": 16}]
	_require(RegionCatalog.reloadCatalog(_write("regions.json", regions)), "the scratch catalog did not load")
	_require(RegionCatalog.loadRegion("bad").is_empty(), "the catalog returned a region for a bad layout")
	RegionCatalog.reloadCatalog()
	if _failures == before:
		print("  ok    %d broken layouts refused, each with its reason" % (cases.size() + descriptors.size() + 1))


func _expect(path: String, reason: String, what: String) -> void:
	var result := SheetLayout.read(path)
	if _require(not result["success"], "%s was accepted" % what):
		_require(str(result["error"]).contains(reason), "%s was refused, but for: %s" % [what, result["error"]])


## A copy of the map's waves with a mistake in it.
func _waves(spoil: Callable) -> String:
	var waves := _json(_json(LAYOUT)["COAST"]["WAVES"])
	spoil.call(waves)
	return _write("waves.json", waves)


func _setCel(layout: Dictionary, cel: String) -> void:
	var cels: PackedStringArray = str(layout["GROUND"][3]).split(" ")
	cels[5] = cel
	layout["GROUND"][3] = " ".join(cels)


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _write(name: String, value: Variant) -> String:
	var path := SCRATCH.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
	return path
