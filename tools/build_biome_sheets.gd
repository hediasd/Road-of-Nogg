extends SceneTree

## Cuts one biome's tile sheet out of the hand-painted source map. The contract -- layout,
## descriptor, paint-out rule -- is documented in docs/BIOME_SHEETS.md; keep the two in step.
##
##   Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . \
##       --script res://tools/build_biome_sheets.gd -- <biome> [--in <dir>] [--out <dir>]
##
## Reads <in>/<biome>.picks.json and <in>/props.json (default res://data/worldmap/biomes) plus
## the source, and writes res://assets/worldmap/biomes/<biome>.png and
## res://data/worldmap/biomes/<biome>.json. With --out both outputs go to that directory
## instead (fixtures). Exits non-zero on any error and writes nothing then.
##
## A biome in HAND_PAINTED is refused, --out included: its sheet is the user's own painting
## and nothing may be built over it.
##
## Every function the build needs is static, so checks/worldmap/probe_biome_sheets.gd can
## rebuild a sheet in memory and compare it with the committed one.

const SOURCE_PATH := "res://assets/worldmap/source/tilesource.png"
const DATA_DIR := "res://data/worldmap/biomes"
const SHEET_DIR := "res://assets/worldmap/biomes"
const PROPS_FILE := "props.json"
const PICKS_SUFFIX := ".picks.json"
const BIOMES := ["desert", "snow", "forest"]
## Biomes whose sheet and descriptor are edited by hand and are their own source.
const HAND_PAINTED := ["desert"]
const KINDS := ["ground", "decal", "prop"]

const TILE := 16
const CEL := 8
const COLUMNS := 16

const SAND := 0xffd363
## Ledge terrain and ink at once (facts: dune strokes, prop shading, sand shadows).
const LEDGE_OR_INK := 0xe69900
## Sprite outline ink, and also the bank line on some river corners.
const DARK := 0x021500
## The pasted-sprite background box, one step off sand. Never ground, never a decal.
const PASTE_BACKGROUND := 0xffd262
## Ground colours in the order the sheet groups them. Bank colours come last because they
## only ever edge water; they do not start a group of their own.
const TERRAIN_ORDER := [0xffd363, 0xe69900, 0xbdd106, 0x00a808, 0xccffca, 0x54d8d8, 0x37aeae, 0x0b696a, 0x021500]
const BANK := [0x0b696a, 0x021500]
const TERRAIN_SET := {
	0xffd363: true, 0x37aeae: true, 0x54d8d8: true, 0xbdd106: true,
	0xccffca: true, 0x00a808: true, 0x0b696a: true, 0xe69900: true,
}
const WATER_SET := {0x37aeae: true, 0x54d8d8: true}
## An e69900 component is a cliff ledge when it meets lower, non-sand ground along at least
## this many pixel edges. Ledges meet water or grass along a full cel side (16 to 30 edges in
## the source); ink never touches non-sand ground on more than 3.
const LEDGE_MIN_CONTACTS := 8
## Donor choice: a match on the covered cel's own visible ground outweighs a match across
## its border four to one.
const OWN_WEIGHT := 4


## The source decoded once: colours, the ground/foreign mask and the clean cel library.
class SourceMap extends RefCounted:
	var width := 0
	var height := 0
	## 0xRRGGBB per pixel, or -1 where the pixel is not fully opaque.
	var rgb := PackedInt32Array()
	## 1 where the pixel is not ground: a sprite, a decal mark, ink, or not opaque.
	var foreign := PackedByteArray()
	## Clean 8 px cels, unique, most frequent first, then reading order of first occurrence.
	var cels: Array[PackedInt32Array] = []
	var celOrigins: Array[Vector2i] = []
	var celCounts := PackedInt32Array()
	## Cel origin -> library index of its donor, or -1 for a clean cel. Filled lazily.
	var donors := {}


func _init() -> void:
	quit(_run())


func _run() -> int:
	var options := _parseArguments(OS.get_cmdline_user_args())
	if options.has("error"):
		printerr("build_biome_sheets: %s" % options["error"])
		printerr("usage: -- <biome> [--in <dir>] [--out <dir>]")
		return 2
	var biome: String = options["biome"]
	if HAND_PAINTED.has(biome):
		return _report(PackedStringArray([
			"the %s sheet is painted by hand and is never built; edit %s/%s.png and %s/%s.json" % [
				biome, SHEET_DIR, biome, DATA_DIR, biome]]))
	var inDir: String = options.get("in", DATA_DIR)
	var picksPath := "%s/%s%s" % [inDir, biome, PICKS_SUFFIX]
	var propsPath := "%s/%s" % [inDir, PROPS_FILE]
	var sheetPath := "%s/%s.png" % [SHEET_DIR, biome]
	var descriptorPath := "%s/%s.json" % [DATA_DIR, biome]
	if options.has("out"):
		sheetPath = "%s/%s.png" % [options["out"], biome]
		descriptorPath = "%s/%s.json" % [options["out"], biome]

	var errors := PackedStringArray()
	var picks: Variant = readJson(picksPath, errors)
	var props: Variant = readJson(propsPath, errors)
	var image := loadPng(SOURCE_PATH)
	if image == null:
		errors.append("cannot read the source %s" % SOURCE_PATH)
	if not errors.is_empty():
		return _report(errors)

	var map := analyse(image)
	var result := build(biome, picks, props, map, FileAccess.get_sha256(SOURCE_PATH), sheetPath)
	errors.append_array(result["errors"])
	if not errors.is_empty():
		return _report(errors)

	for path in [sheetPath, descriptorPath]:
		var dir := ProjectSettings.globalize_path(String(path).get_base_dir())
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			return _report(PackedStringArray(["cannot create %s" % dir]))
	var sheet: Image = result["image"]
	if sheet.save_png(sheetPath) != OK:
		return _report(PackedStringArray(["cannot write %s" % sheetPath]))
	var file := FileAccess.open(descriptorPath, FileAccess.WRITE)
	if file == null:
		return _report(PackedStringArray(["cannot write %s" % descriptorPath]))
	file.store_string(descriptorText(result["descriptor"]))
	file.close()

	var stats: Dictionary = result["stats"]
	print("wrote %s and %s" % [sheetPath, descriptorPath])
	print("ground %d (from %d cells, %d cels painted out, %d of those approximated), decal %d, prop %d, rows %d" % [
		stats["ground"], stats["groundCells"], stats["painted"], stats["approximated"],
		stats["decal"], stats["prop"], stats["rows"]])
	print("BIOME SHEET BUILT %s" % biome)
	return 0


func _report(errors: PackedStringArray) -> int:
	for message in errors:
		printerr("build_biome_sheets: %s" % message)
	return 1


static func _parseArguments(args: PackedStringArray) -> Dictionary:
	var options := {}
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == "--in" or arg == "--out":
			if i + 1 >= args.size():
				return {"error": "%s needs a directory" % arg}
			options[arg.substr(2)] = args[i + 1].trim_suffix("/")
			i += 2
			continue
		if arg.begins_with("--"):
			return {"error": "unknown option %s" % arg}
		if options.has("biome"):
			return {"error": "more than one biome given"}
		options["biome"] = arg
		i += 1
	if not options.has("biome"):
		return {"error": "no biome given"}
	var pattern := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	if pattern.search(String(options["biome"])) == null:
		return {"error": "biome '%s' is not a lower-case identifier" % options["biome"]}
	return options


# --- reading -------------------------------------------------------------------------------

## Decodes a PNG from its raw bytes, so it works whether or not Godot imports the file.
static func loadPng(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return null
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image


static func readJson(path: String, errors: PackedStringArray) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("missing %s" % path)
		return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data


static func hexOf(colour: int) -> String:
	return "%06x" % colour


static func _int(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float and is_equal_approx(value, floorf(value)):
		return int(value)
	return null


static func _ints(value: Variant, count: int) -> Array:
	if not value is Array or (value as Array).size() != count:
		return []
	var out := []
	for item in value:
		var number: Variant = _int(item)
		if number == null:
			return []
		out.append(number)
	return out


# --- source analysis -----------------------------------------------------------------------

static func analyse(image: Image) -> SourceMap:
	var map := SourceMap.new()
	map.width = image.get_width()
	map.height = image.get_height()
	var data := image.get_data()
	var count := map.width * map.height
	map.rgb.resize(count)
	map.foreign.resize(count)
	var ledgeOrInk := PackedInt32Array()
	var dark := PackedInt32Array()
	for i in count:
		var o := i * 4
		if data[o + 3] != 255:
			map.rgb[i] = -1
			map.foreign[i] = 1
			continue
		var colour := (data[o] << 16) | (data[o + 1] << 8) | data[o + 2]
		map.rgb[i] = colour
		if colour == LEDGE_OR_INK:
			ledgeOrInk.append(i)
			map.foreign[i] = 1
		elif colour == DARK:
			dark.append(i)
			map.foreign[i] = 1
		elif not TERRAIN_SET.has(colour):
			map.foreign[i] = 1
	_clearLedges(map, ledgeOrInk)
	_clearDarkBanks(map, dark)
	_buildLibrary(map)
	return map


## Pixels of one colour grouped into connected components, 4- or 8-connected.
static func _components(map: SourceMap, seeds: PackedInt32Array, eight: bool) -> Array[PackedInt32Array]:
	var components: Array[PackedInt32Array] = []
	var seen := {}
	var w := map.width
	var h := map.height
	for start in seeds:
		if seen.has(start):
			continue
		var colour := map.rgb[start]
		var component := PackedInt32Array()
		var stack := PackedInt32Array([start])
		seen[start] = true
		while not stack.is_empty():
			var i := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			component.append(i)
			var x := i % w
			var y := i / w
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					if not eight and dx != 0 and dy != 0:
						continue
					var nx := x + dx
					var ny := y + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var n := ny * w + nx
					if not seen.has(n) and map.rgb[n] == colour:
						seen[n] = true
						stack.append(n)
		components.append(component)
	return components


static func _neighbours4(map: SourceMap, i: int) -> PackedInt32Array:
	## Colours of the four neighbours; -2 off the image, -1 where not opaque.
	var x := i % map.width
	var y := i / map.width
	var out := PackedInt32Array()
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx := x + step.x
		var ny := y + step.y
		if nx < 0 or ny < 0 or nx >= map.width or ny >= map.height:
			out.append(-2)
		else:
			out.append(map.rgb[ny * map.width + nx])
	return out


## e69900 is ledge terrain only where its component meets lower ground (anything but sand).
## Dune strokes, sand shadows and prop shading sit on sand or against sprites.
static func _clearLedges(map: SourceMap, seeds: PackedInt32Array) -> void:
	for component in _components(map, seeds, false):
		var contacts := 0
		for i in component:
			for colour in _neighbours4(map, i):
				if TERRAIN_SET.has(colour) and colour != SAND and colour != LEDGE_OR_INK:
					contacts += 1
		if contacts >= LEDGE_MIN_CONTACTS:
			for i in component:
				map.foreign[i] = 0


## 021500 is a bank line only where its 8-connected component touches water and nothing but
## ground. Sprite outlines always touch a sprite colour (f5fff5, 89d689, 08696a, ...).
static func _clearDarkBanks(map: SourceMap, seeds: PackedInt32Array) -> void:
	for component in _components(map, seeds, true):
		var wet := false
		var clean := true
		for i in component:
			for colour in _neighbours4(map, i):
				if colour == DARK:
					continue
				if colour < 0 or not TERRAIN_SET.has(colour):
					clean = false
				elif WATER_SET.has(colour):
					wet = true
		if clean and wet:
			for i in component:
				map.foreign[i] = 0


static func _celPixels(map: SourceMap, cx: int, cy: int) -> PackedInt32Array:
	var cel := PackedInt32Array()
	cel.resize(CEL * CEL)
	for j in CEL:
		for i in CEL:
			cel[j * CEL + i] = map.rgb[(cy + j) * map.width + cx + i]
	return cel


static func isCleanCel(map: SourceMap, cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx + CEL > map.width or cy + CEL > map.height:
		return false
	for j in CEL:
		for i in CEL:
			if map.foreign[(cy + j) * map.width + cx + i] != 0:
				return false
	return true


static func isOpaqueTile(map: SourceMap, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x + TILE > map.width or y + TILE > map.height:
		return false
	for j in TILE:
		for i in TILE:
			if map.rgb[(y + j) * map.width + x + i] == -1:
				return false
	return true


## A bank line only ever edges water; a cel made of nothing but bank colour is a painted
## block (the dark teal under the jar at 1550,686), not ground.
static func _onlyBank(cel: PackedInt32Array) -> bool:
	for colour in cel:
		if not BANK.has(colour):
			return false
	return true


## Donor cels come only from fully opaque 16 px cells, the cells a ground area can pick, and
## never from a cel of bank colour alone. That keeps out the isolated 8 px squares of the
## palette swatch, the ragged edges of the map, and the dark teal block under the jar, which
## otherwise "matches" a teal house's 0b696a body and paints the house out as a teal square.
static func _buildLibrary(map: SourceMap) -> void:
	var byKey := {}
	var found: Array[Dictionary] = []
	for cy in range(0, map.height - CEL + 1, CEL):
		for cx in range(0, map.width - CEL + 1, CEL):
			if not isOpaqueTile(map, cx - cx % TILE, cy - cy % TILE) or not isCleanCel(map, cx, cy):
				continue
			var cel := _celPixels(map, cx, cy)
			if _onlyBank(cel):
				continue
			var key := cel.to_byte_array().hex_encode()
			if byKey.has(key):
				found[byKey[key]]["count"] += 1
			else:
				byKey[key] = found.size()
				found.append({"cel": cel, "origin": Vector2i(cx, cy), "count": 1})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["count"] != b["count"]:
			return a["count"] > b["count"]
		var oa: Vector2i = a["origin"]
		var ob: Vector2i = b["origin"]
		return oa.y < ob.y or (oa.y == ob.y and oa.x < ob.x))
	for entry in found:
		map.cels.append(entry["cel"])
		map.celOrigins.append(entry["origin"])
		map.celCounts.append(entry["count"])


# --- painting out --------------------------------------------------------------------------

## The library index of the clean cel that replaces a dirty cel, or -1 for a clean cel.
## The whole cel is replaced, not just its foreign pixels: sprites are drawn partly in ground
## colours (pine and broadleaf bodies in 00a808, house outlines in 0b696a, sand inside
## sprites), so keeping a dirty cel's "ground-coloured" pixels would keep sprite residue.
static func donorFor(map: SourceMap, cx: int, cy: int) -> int:
	var origin := Vector2i(cx, cy)
	if map.donors.has(origin):
		return map.donors[origin]
	var chosen := -1
	if not isCleanCel(map, cx, cy):
		var best := -1
		for k in map.cels.size():
			var cel := map.cels[k]
			var score := 0
			for j in CEL:
				for i in CEL:
					var p := (cy + j) * map.width + cx + i
					if map.foreign[p] == 0 and map.rgb[p] == cel[j * CEL + i]:
						score += OWN_WEIGHT
			for t in CEL:
				score += _borderAgrees(map, cx + t, cy - 1, cel[t])
				score += _borderAgrees(map, cx + t, cy + CEL, cel[(CEL - 1) * CEL + t])
				score += _borderAgrees(map, cx - 1, cy + t, cel[t * CEL])
				score += _borderAgrees(map, cx + CEL, cy + t, cel[t * CEL + CEL - 1])
			if score > best:
				best = score
				chosen = k
	map.donors[origin] = chosen
	return chosen


static func _borderAgrees(map: SourceMap, x: int, y: int, colour: int) -> int:
	if x < 0 or y < 0 or x >= map.width or y >= map.height:
		return 0
	var p := y * map.width + x
	return 1 if map.foreign[p] == 0 and map.rgb[p] == colour else 0


## Visible ground pixels of a dirty cel that its donor does not reproduce: sprite bodies in
## ground colours, or ground detail unique to the covered cel. Reported, not an error.
static func _donorDisagreement(map: SourceMap, cx: int, cy: int, donor: int) -> int:
	var cel := map.cels[donor]
	var count := 0
	for j in CEL:
		for i in CEL:
			var p := (cy + j) * map.width + cx + i
			if map.foreign[p] == 0 and map.rgb[p] != cel[j * CEL + i]:
				count += 1
	return count


# --- validation of the inputs --------------------------------------------------------------

static func parseProps(doc: Variant, map: SourceMap, errors: PackedStringArray) -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	if not doc is Dictionary:
		errors.append("props.json: not an object")
		return props
	if doc.get("SOURCE") != SOURCE_PATH:
		errors.append("props.json: SOURCE must be %s" % SOURCE_PATH)
	if not doc.get("PROPS") is Array:
		errors.append("props.json: PROPS must be an array")
		return props
	var seen := {}
	for raw in doc["PROPS"]:
		if not raw is Dictionary:
			errors.append("props.json: a PROPS entry is not an object")
			continue
		var id := str(raw.get("ID", ""))
		var where := "props.json %s" % id
		var biome := str(raw.get("BIOME", ""))
		var rect := _ints(raw.get("RECT"), 4)
		var foot := _ints(raw.get("FOOT"), 2)
		var keep: Variant = raw.get("KEEP")
		var before := errors.size()
		if id.is_empty() or seen.has(id):
			errors.append("%s: ID missing or repeated" % where)
		seen[id] = true
		if not BIOMES.has(biome):
			errors.append("%s: BIOME must be one of %s" % [where, BIOMES])
		elif not id.begins_with(biome + "."):
			errors.append("%s: ID must start with '%s.'" % [where, biome])
		if not raw.get("LABEL") is String or String(raw.get("LABEL")).is_empty():
			errors.append("%s: LABEL missing" % where)
		if rect.is_empty() or rect[2] <= 0 or rect[3] <= 0 or rect[0] < 0 or rect[1] < 0 \
				or rect[0] + rect[2] > map.width or rect[1] + rect[3] > map.height:
			errors.append("%s: RECT must be [x, y, w, h] inside the source" % where)
		elif foot.is_empty() or foot[0] < 0 or foot[1] < 0 or foot[0] >= rect[2] or foot[1] >= rect[3]:
			errors.append("%s: FOOT must be [x, y] inside RECT" % where)
		elif not keep is Array or (keep as Array).size() != rect[3]:
			errors.append("%s: KEEP must have one string per RECT row" % where)
		else:
			var kept := 0
			for row in keep:
				if not row is String or String(row).length() != rect[2]:
					errors.append("%s: every KEEP row must be %d characters" % [where, rect[2]])
					break
				for ch in String(row):
					if ch == "#":
						kept += 1
					elif ch != ".":
						errors.append("%s: KEEP may only hold '#' and '.'" % where)
						break
			if kept == 0:
				errors.append("%s: KEEP keeps nothing" % where)
		if errors.size() > before:
			continue
		var r := Rect2i(rect[0], rect[1], rect[2], rect[3])
		for j in r.size.y:
			var row: String = keep[j]
			for i in r.size.x:
				var p := (r.position.y + j) * map.width + r.position.x + i
				if row[i] == "#" and map.rgb[p] == -1:
					errors.append("%s: KEEP keeps a pixel that is not opaque at %d,%d" % [
						where, r.position.x + i, r.position.y + j])
		props.append({
			"id": id, "biome": biome, "label": String(raw["LABEL"]), "rect": r,
			"keep": PackedStringArray(keep), "foot": Vector2i(foot[0], foot[1]),
		})
	return props


static func _parseRect(value: Variant, map: SourceMap) -> Variant:
	var r := _ints(value, 4)
	if r.is_empty() or r[2] <= 0 or r[3] <= 0:
		return null
	for v in r:
		if v % TILE != 0:
			return null
	if r[0] < 0 or r[1] < 0 or r[0] + r[2] > map.width or r[1] + r[3] > map.height:
		return null
	return Rect2i(r[0], r[1], r[2], r[3])


static func _parseCell(value: Variant, map: SourceMap) -> Variant:
	var c := _ints(value, 2)
	if c.is_empty() or c[0] % TILE != 0 or c[1] % TILE != 0:
		return null
	if c[0] < 0 or c[1] < 0 or c[0] + TILE > map.width or c[1] + TILE > map.height:
		return null
	return Vector2i(c[0], c[1])


static func decalSlug(label: String) -> String:
	var slug := RegEx.create_from_string("[^a-z0-9]+").sub(label.to_lower(), "_", true)
	return slug.trim_prefix("_").trim_suffix("_")


# --- the build -----------------------------------------------------------------------------

## Builds a sheet in memory. Returns {errors, image, descriptor, stats}; image and descriptor
## are only meaningful when errors is empty.
static func build(biome: String, picks: Variant, propsDoc: Variant, map: SourceMap,
		sourceSha: String, sheetPath: String) -> Dictionary:
	var errors := PackedStringArray()
	var result := {"errors": errors, "image": null, "descriptor": {}, "stats": {}}
	if map.cels.is_empty():
		errors.append("the source has no clean ground cel to paint out with")
		return result
	if not picks is Dictionary:
		errors.append("picks: not an object")
		return result
	if picks.get("BIOME") != biome:
		errors.append("picks: BIOME must be '%s'" % biome)
	var areas: Array[Rect2i] = []
	if not picks.get("GROUND_AREAS") is Array or (picks["GROUND_AREAS"] as Array).is_empty():
		errors.append("picks: GROUND_AREAS must be a non-empty array")
	else:
		for raw in picks["GROUND_AREAS"]:
			var area: Variant = _parseRect(raw, map)
			if area == null:
				errors.append("picks: ground area %s must be 16 px aligned and inside the source" % [raw])
			else:
				areas.append(area)
	var decalKinds: Array[Dictionary] = []
	if not picks.get("DECALS") is Array:
		errors.append("picks: DECALS must be an array")
	else:
		var slugs := {}
		for raw in picks["DECALS"]:
			if not raw is Dictionary or not raw.get("LABEL") is String or not raw.get("CELLS") is Array:
				errors.append("picks: every DECALS entry needs LABEL and CELLS")
				continue
			var label: String = raw["LABEL"]
			var slug := decalSlug(label)
			if slug.is_empty() or slugs.has(slug):
				errors.append("picks: decal label '%s' is empty or repeats another" % label)
				continue
			slugs[slug] = true
			var cells: Array[Vector2i] = []
			for rawCell in raw["CELLS"]:
				var cell: Variant = _parseCell(rawCell, map)
				if cell == null:
					errors.append("picks: decal '%s' cell %s must be 16 px aligned and inside the source" % [label, rawCell])
				else:
					cells.append(cell)
			if cells.is_empty():
				errors.append("picks: decal '%s' has no cells" % label)
			decalKinds.append({"label": label, "slug": slug, "cells": cells})
	var allProps := parseProps(propsDoc, map, errors)
	if not errors.is_empty():
		return result

	var stats := {"groundCells": 0, "painted": 0, "approximated": 0}
	var groups := _groundGroups(map, areas, stats)
	if groups.is_empty():
		errors.append("no fully opaque 16 px cell inside GROUND_AREAS")
		return result
	var kept := PackedByteArray()
	kept.resize(map.width * map.height)
	for prop in allProps:
		var r: Rect2i = prop["rect"]
		for j in r.size.y:
			for i in r.size.x:
				if prop["keep"][j][i] == "#":
					kept[(r.position.y + j) * map.width + r.position.x + i] = 1
	var decals := _decalTiles(map, decalKinds, kept, errors)
	var props: Array[Dictionary] = []
	for prop in allProps:
		if prop["biome"] == biome:
			props.append(prop)
	for prop in props:
		if ceili(prop["rect"].size.x / float(TILE)) > COLUMNS:
			errors.append("prop %s is wider than the sheet" % prop["id"])
	if not errors.is_empty():
		return result

	# Layout: ground groups, then decal kinds, each starting a row; then props, shelf-packed.
	var entries: Array = []
	var placed: Array[Dictionary] = []  # {cell, pixels(16x16 rgb, -1 transparent) or prop}
	var row := 0
	var groundCount := 0
	var sections: Array = []
	var sectionStart := row
	for group in groups:
		var col := 0
		for tile in group:
			if col == COLUMNS:
				col = 0
				row += 1
			var cell := Vector2i(col, row)
			var source: Vector2i = tile["source"]
			entries.append({
				"ID": "%s.ground.%03d" % [biome, groundCount], "KIND": "ground",
				"CELL": [cell.x, cell.y], "SPAN": [1, 1], "SOURCE": [source.x, source.y],
				"COLOURS": tile["colours"], "COUNT": tile["count"], "PAINTED": tile["painted"],
			})
			placed.append({"cell": cell, "pixels": tile["pixels"]})
			groundCount += 1
			col += 1
		row += 1
	sections.append({"KIND": "ground", "FIRST_ROW": sectionStart, "ROWS": row - sectionStart})
	sectionStart = row
	var decalCount := 0
	for kind in decals:
		var col := 0
		var index := 0
		for tile in kind["tiles"]:
			if col == COLUMNS:
				col = 0
				row += 1
			var cell := Vector2i(col, row)
			var source: Vector2i = tile["source"]
			entries.append({
				"ID": "%s.decal.%s.%d" % [biome, kind["slug"], index], "KIND": "decal",
				"LABEL": kind["label"], "CELL": [cell.x, cell.y], "SPAN": [1, 1],
				"SOURCE": [source.x, source.y], "COUNT": tile["count"],
			})
			placed.append({"cell": cell, "pixels": tile["pixels"]})
			decalCount += 1
			index += 1
			col += 1
		row += 1
	sections.append({"KIND": "decal", "FIRST_ROW": sectionStart, "ROWS": row - sectionStart})
	sectionStart = row
	var shelfCol := 0
	var shelfHeight := 0
	for prop in props:
		var r: Rect2i = prop["rect"]
		var span := Vector2i(ceili(r.size.x / float(TILE)), ceili(r.size.y / float(TILE)))
		if shelfCol + span.x > COLUMNS:
			row += shelfHeight
			shelfCol = 0
			shelfHeight = 0
		var cell := Vector2i(shelfCol, row)
		var frame := propFrame(cell, span, r.size, prop["foot"])
		var source := r.position
		var foot: Vector2i = prop["foot"]
		entries.append({
			"ID": prop["id"], "KIND": "prop", "LABEL": prop["label"],
			"CELL": [cell.x, cell.y], "SPAN": [span.x, span.y], "SOURCE": [source.x, source.y],
			"FRAME": [frame.position.x, frame.position.y, frame.size.x, frame.size.y],
			"FOOT": [foot.x, foot.y],
		})
		placed.append({"prop": prop, "frame": frame})
		shelfCol += span.x
		shelfHeight = maxi(shelfHeight, span.y)
	row += shelfHeight
	sections.append({"KIND": "prop", "FIRST_ROW": sectionStart, "ROWS": row - sectionStart})

	var width := COLUMNS * TILE
	var height := row * TILE
	var bytes := PackedByteArray()
	bytes.resize(width * height * 4)
	for item in placed:
		if item.has("prop"):
			var prop: Dictionary = item["prop"]
			var r: Rect2i = prop["rect"]
			var frame: Rect2i = item["frame"]
			for j in r.size.y:
				for i in r.size.x:
					if prop["keep"][j][i] == "#":
						_put(bytes, width, frame.position.x + i, frame.position.y + j,
							map.rgb[(r.position.y + j) * map.width + r.position.x + i])
		else:
			var cell: Vector2i = item["cell"]
			var pixels: PackedInt32Array = item["pixels"]
			for j in TILE:
				for i in TILE:
					_put(bytes, width, cell.x * TILE + i, cell.y * TILE + j, pixels[j * TILE + i])
	result["image"] = Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, bytes)
	result["descriptor"] = {
		"BIOME": biome,
		"SHEET": sheetPath,
		"SOURCE": SOURCE_PATH,
		"SOURCE_SHA256": sourceSha,
		"TILE": TILE,
		"COLUMNS": COLUMNS,
		"ROWS": row,
		"SECTIONS": sections,
		"ENTRIES": entries,
	}
	stats["ground"] = groundCount
	stats["decal"] = decalCount
	stats["prop"] = props.size()
	stats["rows"] = row
	result["stats"] = stats
	return result


## Where a prop's RECT lands inside its span: FOOT on the span's bottom-centre pixel
## (column span_px / 2, the bottom row), clamped so the frame stays inside the span.
static func propFrame(cell: Vector2i, span: Vector2i, size: Vector2i, foot: Vector2i) -> Rect2i:
	var spanPx := span * TILE
	var x := clampi(spanPx.x / 2 - foot.x, 0, spanPx.x - size.x)
	var y := clampi(spanPx.y - 1 - foot.y, 0, spanPx.y - size.y)
	return Rect2i(cell * TILE + Vector2i(x, y), size)


static func _put(bytes: PackedByteArray, width: int, x: int, y: int, colour: int) -> void:
	if colour < 0:
		return
	var o := (y * width + x) * 4
	bytes[o] = (colour >> 16) & 0xff
	bytes[o + 1] = (colour >> 8) & 0xff
	bytes[o + 2] = colour & 0xff
	bytes[o + 3] = 255


## Ground tiles, painted out and deduplicated, as groups in sheet order. A group is the set
## of ground colours a tile holds (bank colours aside); groups run from one colour to many,
## then by TERRAIN_ORDER. Inside a group, the most frequent tile comes first.
static func _groundGroups(map: SourceMap, areas: Array[Rect2i], stats: Dictionary) -> Array:
	var origins := {}
	for area in areas:
		for y in range(area.position.y, area.end.y, TILE):
			for x in range(area.position.x, area.end.x, TILE):
				origins[Vector2i(x, y)] = true
	var ordered: Array = origins.keys()
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var tiles := {}
	var order: Array[String] = []
	var paintedCels := {}
	for origin: Vector2i in ordered:
		if not isOpaqueTile(map, origin.x, origin.y):
			continue
		stats["groundCells"] += 1
		var pixels := PackedInt32Array()
		pixels.resize(TILE * TILE)
		var painted: Array = []
		for q: Vector2i in [Vector2i(0, 0), Vector2i(CEL, 0), Vector2i(0, CEL), Vector2i(CEL, CEL)]:
			var cx := origin.x + q.x
			var cy := origin.y + q.y
			var donor := donorFor(map, cx, cy)
			var cel := _celPixels(map, cx, cy) if donor == -1 else map.cels[donor]
			if donor != -1:
				var from := map.celOrigins[donor]
				painted.append([q.x, q.y, from.x, from.y])
				if not paintedCels.has(Vector2i(cx, cy)):
					paintedCels[Vector2i(cx, cy)] = true
					stats["painted"] += 1
					if _donorDisagreement(map, cx, cy, donor) > 0:
						stats["approximated"] += 1
			for j in CEL:
				for i in CEL:
					pixels[(q.y + j) * TILE + q.x + i] = cel[j * CEL + i]
		var key := pixels.to_byte_array().hex_encode()
		if tiles.has(key):
			var tile: Dictionary = tiles[key]
			tile["count"] += 1
			if painted.size() < (tile["painted"] as Array).size():
				tile["source"] = origin
				tile["painted"] = painted
		else:
			tiles[key] = {"pixels": pixels, "source": origin, "painted": painted, "count": 1}
			order.append(key)
	var groups := {}
	for key in order:
		var tile: Dictionary = tiles[key]
		var present := {}
		for colour in tile["pixels"]:
			present[colour] = true
		var colours: Array = []
		var groupKey: Array = []
		for index in TERRAIN_ORDER.size():
			var colour: int = TERRAIN_ORDER[index]
			if present.has(colour):
				colours.append(hexOf(colour))
				if not BANK.has(colour):
					groupKey.append(index)
		tile["colours"] = colours
		var name := ",".join(groupKey.map(func(v: int) -> String: return str(v)))
		if not groups.has(name):
			groups[name] = {"key": groupKey, "tiles": []}
		groups[name]["tiles"].append(tile)
	var keys: Array = groups.values()
	keys.sort_custom(func(ga: Dictionary, gb: Dictionary) -> bool:
		var a: Array = ga["key"]
		var b: Array = gb["key"]
		if a.size() != b.size():
			return a.size() < b.size()
		for i in a.size():
			if a[i] != b[i]:
				return a[i] < b[i]
		return false)
	var out: Array = []
	for entry in keys:
		var group: Array = entry["tiles"]
		# Stable: first-seen order breaks ties in count.
		var indexed: Array = []
		for i in group.size():
			indexed.append([group[i], i])
		indexed.sort_custom(func(a: Array, b: Array) -> bool:
			if a[0]["count"] != b[0]["count"]:
				return a[0]["count"] > b[0]["count"]
			return a[1] < b[1])
		var sorted: Array = []
		for pair in indexed:
			sorted.append(pair[0])
		out.append(sorted)
	return out


## Decal tiles: the foreign pixels of each picked cell, minus the pasted background and any
## pixel a catalogued prop keeps. Ground pixels become transparent. Identical tiles of one
## kind are merged.
static func _decalTiles(map: SourceMap, kinds: Array[Dictionary], kept: PackedByteArray,
		errors: PackedStringArray) -> Array:
	var out: Array = []
	for kind in kinds:
		var tiles: Array = []
		var byKey := {}
		for origin: Vector2i in kind["cells"]:
			var pixels := PackedInt32Array()
			pixels.resize(TILE * TILE)
			var marks := 0
			for j in TILE:
				for i in TILE:
					var p := (origin.y + j) * map.width + origin.x + i
					var colour := map.rgb[p]
					if colour >= 0 and map.foreign[p] == 1 and colour != PASTE_BACKGROUND and kept[p] == 0:
						pixels[j * TILE + i] = colour
						marks += 1
					else:
						pixels[j * TILE + i] = -1
			if marks == 0:
				errors.append("decal '%s' cell %d,%d holds no decal pixel" % [kind["label"], origin.x, origin.y])
				continue
			var key := pixels.to_byte_array().hex_encode()
			if byKey.has(key):
				byKey[key]["count"] += 1
			else:
				byKey[key] = {"pixels": pixels, "source": origin, "count": 1}
				tiles.append(byKey[key])
		out.append({"label": kind["label"], "slug": kind["slug"], "tiles": tiles})
	return out


## The descriptor as written: top-level keys one per line, one SECTIONS or ENTRIES item per
## line, so a diff shows exactly which entries moved.
static func descriptorText(descriptor: Dictionary) -> String:
	var lines := PackedStringArray(["{"])
	var keys: Array = descriptor.keys()
	for k in keys.size():
		var key: String = keys[k]
		var comma := "," if k < keys.size() - 1 else ""
		var value: Variant = descriptor[key]
		if value is Array and (key == "SECTIONS" or key == "ENTRIES"):
			lines.append('\t"%s": [' % key)
			var items: Array = value
			for i in items.size():
				lines.append("\t\t%s%s" % [JSON.stringify(items[i], "", false), "," if i < items.size() - 1 else ""])
			lines.append("\t]%s" % comma)
		else:
			lines.append('\t"%s": %s%s' % [key, JSON.stringify(value, "", false), comma])
	lines.append("}")
	return "\n".join(lines) + "\n"
