## A world map laid out as data: which piece of a biome sheet goes where.
##
## The layout file (`data/worldmap/maps/<map>.json`) names pieces; the pixels stay on the sheet.
## `read()` puts ground, decals and flat props together into one picture IN MEMORY, from the sheet as
## it is on disk at that moment, and hands the path, the level buttons and the props that stand up
## over as positions, because they are drawn as their own objects. Nothing here writes a file. The format is described in
## `docs/WORLDMAP_DESIGN.md` §14.
##
## Every mistake in the file is an error and no map: a piece that quietly went missing would only
## be noticed by somebody who remembers it. All mistakes are reported together, so a layout can be
## fixed in one go.

extends RefCounted

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const CoastScript = preload("res://worldmap/WorldMapCoast.gd")

const FORMAT_VERSION := 1
const TILE := Uniforms.TILE_PIXELS
const CEL := Uniforms.CEL_PIXELS
## What a part of a FOLD can be.
const SHAPES := ["box", "round", "flat", "card"]
## The quarters of a ground tile as a cel names them: "012c" is the bottom-left of ground tile 012.
const QUARTERS := {
	"a": Vector2i(0, 0), "b": Vector2i(1, 0),
	"c": Vector2i(0, 1), "d": Vector2i(1, 1),
}


## Reads a layout and assembles its map. On success:
##
## - `image`: ground, decals and flat props, one opaque RGBA8 picture of `map_px` pixels.
## - `map_px`: Vector2i.
## - `pieces`: what the caller draws itself.
##   - `sheet`: the sheet's Image, read once, so pieces and ground come from the same save.
##   - `sheet_path`: where it is.
##   - `path`: one Dictionary per path tile, in layout order: `piece` (its ID), `frame` (Rect2i on
##     the sheet) and `rect` (Rect2i on the map, same size).
##   - `buttons`: one per level button, in layout order: `id`, `frame` (Rect2i on the sheet),
##     `fold` (how that drawing becomes a solid, see `_foldOf`), `centre` (Vector2, map pixels;
##     a whole number is the edge between two pixels) and `plane` (the ground of the battle it
##     opens, a name from `data/formation_planes.json`, or "" when it opens none).
##   - `buildings`: one per prop whose piece has a FOLD, plants and mountains included, in layout
##     order: `piece`, `frame`, `rect`
##     (where its drawing lies on the map) and `fold`.
##   - `coast`: the waves, as `WorldMapCoast.build` takes them: `sheet` (Image), `frames`
##     (Array[Vector2i], the two 8 px columns of the sheet each shows), `frame_ms` (int),
##     `sway_frames` and `sway_px` (int), `lines` (each an Array of Vector2i, map pixels), and the still
##     water past the map's edge: `shallows` (Array[Rect2i], map pixels) and `shallow_tile` (Vector2i).
##
## On failure `success` is false and `error` lists everything that is wrong, one per line.
static func read(path: String) -> Dictionary:
	var errors := PackedStringArray()
	var layout := _readObject(path, errors)
	if not errors.is_empty():
		return _failure(path, errors)
	if _whole(layout.get("FORMAT_VERSION")) != FORMAT_VERSION:
		errors.append("FORMAT_VERSION is %s, this reads %d" % [layout.get("FORMAT_VERSION"), FORMAT_VERSION])
		return _failure(path, errors)

	var sheet := _openSheet(str(layout.get("SHEET", "")), errors)
	var tiles := _pair(layout.get("TILES"))
	if tiles.x <= 0 or tiles.y <= 0:
		errors.append("TILES must be two positive whole numbers")
	if not errors.is_empty():
		return _failure(path, errors)

	var mapPx: Vector2i = tiles * TILE
	var image := Image.create(mapPx.x, mapPx.y, false, Image.FORMAT_RGBA8)
	_layGround(layout.get("GROUND"), tiles, sheet, image, errors)
	var coast := _readCoast(layout.get("COAST"), mapPx, errors)
	if errors.is_empty():
		_layShallows(coast, image)
	var buildings: Array[Dictionary] = []
	for list in ["DECALS", "PROPS"]:
		for placed in _place(layout, list, sheet, mapPx, errors):
			if sheet["entries"][placed["piece"]].has("FOLD"):
				placed["fold"] = _foldOf(placed["piece"], placed["frame"], list, sheet, errors)
				buildings.append(placed)
			else:
				image.blend_rect(sheet["image"], placed["frame"], placed["rect"].position)
	var pathTiles := _place(layout, "PATH", sheet, mapPx, errors)
	var buttons := _placeButtons(layout, sheet, mapPx, errors)
	if not errors.is_empty():
		return _failure(path, errors)
	return {
		"success": true,
		"error": "",
		"image": image,
		"map_px": mapPx,
		"pieces": {
			"sheet": sheet["image"],
			"sheet_path": sheet["path"],
			"path": pathTiles,
			"buttons": buttons,
			"buildings": buildings,
			"coast": coast,
		},
	}


## The sheet's pixels as last saved. While the game runs from the project this decodes the PNG
## itself, because the imported copy only follows the file when the editor is open. An exported
## game holds nothing but the imported copy.
static func loadSheet(path: String) -> Image:
	var image: Image
	if FileAccess.file_exists(path):
		image = Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			return null
	else:
		if not ResourceLoader.exists(path):
			return null
		var texture := ResourceLoader.load(path) as Texture2D
		image = texture.get_image() if texture != null else null
		if image == null:
			return null
		if image.is_compressed():
			image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	return image


## The FOLD of one piece as `WorldMapBuildings.solid` takes it, for a caller that raises a piece no
## map has placed. Empty when it has none or it is wrong.
static func foldFor(descriptorPath: String, id: String) -> Array[Dictionary]:
	var errors := PackedStringArray()
	var sheet := _openSheet(descriptorPath, errors)
	var frame := _frameOf(id, ["prop"], descriptorPath, sheet, errors) if errors.is_empty() else Rect2i()
	var fold: Array[Dictionary] = []
	if frame.has_area():
		fold = _foldOf(id, frame, descriptorPath, sheet, errors)
	if not errors.is_empty():
		push_warning("WorldMapSheetLayout: %s" % "\n  ".join(errors))
		return []
	return fold


## The descriptor's entries by ID plus the sheet's pixels: `{image, path, biome, entries}`.
static func _openSheet(descriptorPath: String, errors: PackedStringArray) -> Dictionary:
	var before := errors.size()
	var descriptor := _readObject(descriptorPath, errors)
	if errors.size() > before:
		return {}
	var path := str(descriptor.get("SHEET", ""))
	var image := loadSheet(path)
	if image == null:
		errors.append("cannot read the sheet '%s' named by %s" % [path, descriptorPath])
		return {}
	var size := Vector2i(_whole(descriptor.get("COLUMNS")), _whole(descriptor.get("ROWS"))) * TILE
	if image.get_size() != size:
		errors.append("the sheet %s is %s px, its descriptor says %s" % [path, image.get_size(), size])
		return {}
	var entries := {}
	for entry in descriptor.get("ENTRIES", []):
		entries[str(entry["ID"])] = entry
	return {"image": image, "path": path, "biome": str(descriptor.get("BIOME", "")), "entries": entries}


## Ground is one string per row of cels, its cels separated by spaces.
static func _layGround(raw: Variant, tiles: Vector2i, sheet: Dictionary, image: Image,
		errors: PackedStringArray) -> void:
	var size := tiles * Uniforms.CELS_PER_TILE
	var rows: Array = raw if raw is Array else []
	if rows.size() != size.y:
		errors.append("GROUND has %d rows, the map is %d cels tall" % [rows.size(), size.y])
		return
	var before := errors.size()
	for y in size.y:
		var cels := str(rows[y]).split(" ", false)
		if cels.size() != size.x:
			errors.append("GROUND row %d has %d cels, the map is %d wide" % [y, cels.size(), size.x])
			continue
		for x in size.x:
			var cel := cels[x]
			var id := "%s.ground.%s" % [sheet["biome"], cel.left(-1)]
			var where := "GROUND row %d, cel %d ('%s')" % [y, x, cel]
			if not QUARTERS.has(cel.right(1)):
				errors.append("%s: must be a ground tile's number and a quarter a, b, c or d" % where)
				continue
			var frame := _frameOf(id, ["ground"], where, sheet, errors)
			if frame.has_area():
				image.blit_rect(sheet["image"],
					Rect2i(frame.position + QUARTERS[cel.right(1)] * CEL, Vector2i(CEL, CEL)),
					Vector2i(x, y) * CEL)
	# A tile rubbed out on the sheet is still an entry, but would leave a hole in the ground.
	if errors.size() == before and image.detect_alpha() != Image.ALPHA_NONE:
		errors.append("GROUND uses a tile that has transparent pixels on the sheet")


## A list of `{"PIECE": id, "AT": [x, y]}`. AT is the map pixel the piece hangs from: a 16 px
## tile's top-left corner, or the pixel a prop's FOOT stands on.
static func _place(layout: Dictionary, list: String, sheet: Dictionary, mapPx: Vector2i,
		errors: PackedStringArray) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	var raw: Variant = layout.get(list)
	if not raw is Array:
		errors.append("%s is missing or not a list" % list)
		return placed
	var kinds := ["prop"] if list == "PROPS" else ["decal"]
	for index in (raw as Array).size():
		var item: Dictionary = raw[index] if raw[index] is Dictionary else {}
		var id := str(item.get("PIECE", ""))
		var where := "%s %d" % [list, index]
		var frame := _frameOf(id, kinds, where, sheet, errors)
		if not frame.has_area():
			continue
		if not _isPair(item.get("AT")):
			errors.append("%s (%s): AT must be two whole numbers" % [where, id])
			continue
		var rect := Rect2i(_pair(item["AT"]) - _pair(sheet["entries"][id].get("FOOT", [0, 0])), frame.size)
		if not Rect2i(Vector2i.ZERO, mapPx).encloses(rect):
			errors.append("%s (%s): covers %s, outside the %s px map" % [where, id, rect, mapPx])
			continue
		placed.append({"piece": id, "frame": frame, "rect": rect})
	return placed


static func _placeButtons(layout: Dictionary, sheet: Dictionary, mapPx: Vector2i,
		errors: PackedStringArray) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	var raw: Variant = layout.get("BUTTONS")
	if not raw is Array:
		errors.append("BUTTONS is missing or not a list")
		return placed
	var ids := {}
	for index in (raw as Array).size():
		var item: Dictionary = raw[index] if raw[index] is Dictionary else {}
		var id := str(item.get("ID", ""))
		var where := "BUTTONS %d (%s)" % [index, id]
		if id.is_empty() or ids.has(id):
			errors.append("%s: ID is missing or used twice" % where)
		ids[id] = true
		var piece := str(item.get("PIECE", ""))
		var frame := _frameOf(piece, ["prop"], where, sheet, errors)
		var fold: Array[Dictionary] = []
		if frame.has_area():
			if not sheet["entries"][piece].has("FOLD"):
				errors.append("%s: '%s' has no FOLD, so it cannot stand up" % [where, piece])
			fold = _foldOf(piece, frame, where, sheet, errors)
		var centre := _pair(item.get("CENTRE"))
		if not _isPair(item.get("CENTRE")) or not Rect2i(Vector2i.ZERO, mapPx).has_point(centre):
			errors.append("%s: CENTRE must be two whole numbers inside the %s px map" % [where, mapPx])
		if item.has("PLANE") and (not item["PLANE"] is String or item["PLANE"].is_empty()):
			errors.append("%s: PLANE must be the name of a battle's ground" % where)
		placed.append({"id": id, "frame": frame, "fold": fold, "centre": Vector2(centre),
			"plane": str(item.get("PLANE", ""))})
	return placed


## The waves and the lines they run along. A line is followed with the land on its right. Its legs run
## straight along the map's pixels, each at least a tile long, so that no two corners overlap.
static func _readCoast(raw: Variant, mapPx: Vector2i, errors: PackedStringArray) -> Dictionary:
	if not raw is Dictionary or not raw.get("LINES") is Array or raw["LINES"].is_empty():
		errors.append("COAST is missing or has no LINES")
		return {}
	var lines: Array = []
	for index in (raw["LINES"] as Array).size():
		var where := "COAST line %d" % index
		var line: Array[Vector2i] = []
		for point: Variant in raw["LINES"][index]:
			if not _isPair(point) or not Rect2i(Vector2i.ZERO, mapPx + Vector2i.ONE).has_point(_pair(point)):
				errors.append("%s: %s is not two whole numbers on the %s px map" % [where, point, mapPx])
				return {}
			line.append(_pair(point))
		if line.size() < 2:
			errors.append("%s: needs at least two points" % where)
		for leg in line.size() - 1:
			var step := line[leg + 1] - line[leg]
			if (step.x != 0) == (step.y != 0) or absi(step.x + step.y) < TILE:
				errors.append("%s: from %s to %s is not straight along the map and at least %d px" % [
					where, line[leg], line[leg + 1], TILE])
			elif leg > 0 and step.sign() == -(line[leg] - line[leg - 1]).sign():
				errors.append("%s: turns back on itself at %s" % [where, line[leg]])
		lines.append(line)

	var wavesPath := str(raw.get("WAVES", ""))
	var waves := _readObject(wavesPath, errors)
	if waves.is_empty():
		return {}
	if _whole(waves.get("FORMAT_VERSION")) != FORMAT_VERSION or _whole(waves.get("TILE")) != CEL:
		errors.append("%s: must have FORMAT_VERSION %d and TILE %d" % [wavesPath, FORMAT_VERSION, CEL])
	var image := loadSheet(str(waves.get("SHEET", "")))
	if image == null:
		errors.append("cannot read the sheet '%s' named by %s" % [waves.get("SHEET", ""), wavesPath])
		return {}
	if image.get_height() != TILE or image.get_width() % CEL != 0:
		errors.append("the sheet %s is %s px, which is not two rows of %d px tiles" % [waves["SHEET"], image.get_size(), CEL])
	var frameMs := _whole(waves.get("FRAME_MS"))
	if frameMs <= 0:
		errors.append("%s: FRAME_MS must be whole milliseconds, the same for every frame" % wavesPath)
	var frames: Array[Vector2i] = []
	for pair: Variant in waves.get("FRAMES", []):
		var columns := _pair(pair)
		if not _isPair(pair) or maxi(columns.x, columns.y) >= image.get_width() / CEL:
			errors.append("%s frame %d: must be two of the sheet's %d columns" % [
				wavesPath, frames.size(), image.get_width() / CEL])
		frames.append(columns)
	if frames.is_empty() or frames.size() > CoastScript.MOST_FRAMES:
		errors.append("%s: has no FRAMES, or more than %d" % [wavesPath, CoastScript.MOST_FRAMES])
	var swayFrames := _whole(raw.get("SWAY_FRAMES", 0))
	var swayPx := _whole(raw.get("SWAY_PX", TILE * 2))
	if swayFrames < 0 or swayPx < TILE * 2:
		errors.append("COAST: SWAY_FRAMES must be whole, and SWAY_PX at least %d whole pixels" % (TILE * 2))
	var width := _whole(raw.get("SHALLOW_PX", 0))
	var tile := _pair(waves.get("SHALLOW"))
	if width < 0:
		errors.append("COAST: SHALLOW_PX must be whole pixels")
	elif width > 0:
		if not _isPair(waves.get("SHALLOW")) or not Rect2i(Vector2i.ZERO, image.get_size() / CEL).has_point(tile):
			errors.append("%s: SHALLOW must be one of the sheet's tiles, as column and row" % wavesPath)
		for line: Array in lines:
			for leg in line.size() - 1:
				if (line[leg + 1] - line[leg]).length() < TILE + width:
					errors.append("COAST: from %s to %s is too short for %d px of shallows" % [line[leg], line[leg + 1], width])
	return {"sheet": image, "frames": frames, "frame_ms": frameMs, "sway_frames": swayFrames, "sway_px": swayPx,
		"lines": lines, "shallow_px": width, "shallows": [] as Array[Rect2i], "shallow_tile": tile}


## Paints the still water that lies on the map into the ground, and leaves the rest for the coast. The
## waves float a little above the ground, so the water goes on under them: at a low angle the ground
## shows past their edge. For the same reason the coast repeats the water in the map's outermost cels.
static func _layShallows(coast: Dictionary, image: Image) -> void:
	if coast["shallow_px"] == 0:
		return
	var map := Rect2i(Vector2i.ZERO, image.get_size())
	var far: int = CoastScript.HALF + coast["shallow_px"]
	for rect in CoastScript.shallows(coast["lines"], 0, far):
		if map.encloses(rect):
			var shown := Rect2i(coast["shallow_tile"] * CEL + Vector2i(Vector2(rect.position).posmod(CEL)), rect.size)
			image.blit_rect(coast["sheet"], shown, rect.position)
	coast["shallows"] = CoastScript.shallows(coast["lines"], CoastScript.HALF, far).filter(
		func(rect: Rect2i) -> bool: return not map.grow(-CEL).encloses(rect))


## How a drawing stands up: its descriptor's FOLD as `{shape, rect, roof, floor, lean, shadow}` per part, in
## the drawing's own pixels. The shapes are described in `docs/WORLDMAP_DESIGN.md` §14. Every painted
## pixel must belong to exactly one part, or the solid would lose or repeat some of the drawing.
static func _foldOf(id: String, frame: Rect2i, where: String, sheet: Dictionary,
		errors: PackedStringArray) -> Array[Dictionary]:
	var fold: Array[Dictionary] = []
	var image: Image = sheet["image"]
	var owners := {}
	for raw: Dictionary in sheet["entries"][id].get("FOLD", []):
		var shape := str(raw.get("SHAPE", ""))
		var box: Array = raw.get("RECT", [])
		var part := "%s: '%s' part %d" % [where, id, fold.size()]
		if not SHAPES.has(shape) or box.size() != 4:
			errors.append("%s needs a SHAPE of %s and a RECT" % [part, SHAPES])
			return []
		var rect := Rect2i(int(box[0]), int(box[1]), int(box[2]), int(box[3]))
		var roof := int(raw.get("ROOF", 0))
		if not rect.has_area() or not Rect2i(Vector2i.ZERO, frame.size).encloses(rect):
			errors.append("%s: RECT %s lies outside the drawing" % [part, rect])
			return []
		if ["box", "round"].has(shape) and (roof < 1 or roof >= rect.size.y):
			errors.append("%s: ROOF must leave at least one row of roof and one of wall" % part)
		var floorPx := _pair(raw.get("FLOOR"))
		if shape == "round" and (not _isPair(raw.get("FLOOR")) or not Rect2i(Vector2i.ZERO, frame.size).has_point(floorPx)
				or image.get_pixelv(frame.position + floorPx).a == 0.0):
			errors.append("%s: FLOOR must be a painted pixel of the drawing" % part)
		var lean := float(raw.get("LEAN", 0.0))
		if shape == "card":
			if lean <= 0.0 or lean > 90.0:
				errors.append("%s: LEAN must be more than 0 and at most 90 degrees" % part)
			# A card turns with the camera, which nothing else in a drawing does.
			if sheet["entries"][id]["FOLD"].size() != 1:
				errors.append("%s: a card must be the drawing's only part" % part)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				owners[Vector2i(x, y)] = int(owners.get(Vector2i(x, y), 0)) + 1
		fold.append({"shape": shape, "rect": rect, "roof": roof, "floor": floorPx,
			"lean": lean, "shadow": bool(raw.get("SHADOW", false))})
	if not fold.is_empty():
		for y in frame.size.y:
			for x in frame.size.x:
				var at := Vector2i(x, y)
				if image.get_pixelv(frame.position + at).a > 0.0 and int(owners.get(at, 0)) != 1:
					errors.append("%s: '%s' has its pixel %s in %d parts, not one" % [
						where, id, at, owners.get(at, 0)])
	return fold


## Where a piece is on the sheet, or an empty Rect2i with the reason in `errors`.
static func _frameOf(id: String, kinds: Array, where: String, sheet: Dictionary,
		errors: PackedStringArray) -> Rect2i:
	var entry: Dictionary = sheet["entries"].get(id, {})
	if entry.is_empty():
		errors.append("%s: the sheet has no piece '%s'" % [where, id])
		return Rect2i()
	if not kinds.has(str(entry.get("KIND", ""))):
		errors.append("%s: '%s' is a %s piece, not %s" % [where, id, entry.get("KIND", ""), kinds[0]])
		return Rect2i()
	var frame := Rect2i(_pair(entry.get("CELL")) * TILE, _pair(entry.get("SPAN")) * TILE)
	if entry.has("FRAME"):
		var box: Array = entry["FRAME"]
		frame = Rect2i(int(box[0]), int(box[1]), int(box[2]), int(box[3]))
	var image: Image = sheet["image"]
	if not frame.has_area() or not Rect2i(Vector2i.ZERO, image.get_size()).encloses(frame):
		errors.append("%s: '%s' lies outside the sheet, at %s" % [where, id, frame])
		return Rect2i()
	return frame


static func _readObject(path: String, errors: PackedStringArray) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("there is no file '%s'" % path)
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return {}
	if not parser.data is Dictionary:
		errors.append("%s is not a JSON object" % path)
		return {}
	return parser.data


## JSON numbers arrive as floats. -1 for anything that is not a whole number.
static func _whole(value: Variant) -> int:
	if (value is float or value is int) and value == floorf(value):
		return int(value)
	return -1


static func _isPair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _whole(value[0]) >= 0 and _whole(value[1]) >= 0


static func _pair(value: Variant) -> Vector2i:
	return Vector2i(_whole(value[0]), _whole(value[1])) if _isPair(value) else Vector2i.ZERO


static func _failure(path: String, errors: PackedStringArray) -> Dictionary:
	return {"success": false, "error": "%s:\n  %s" % [path, "\n  ".join(errors)]}
