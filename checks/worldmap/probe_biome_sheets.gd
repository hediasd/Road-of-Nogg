## Every biome tile sheet agrees with its descriptor; a built one also with its inputs and
## the source map.
## The contract is docs/BIOME_SHEETS.md; the builder is tools/build_biome_sheets.gd.
##
## For each descriptor data/worldmap/biomes/<biome>.json (props.json and *.picks.json aside):
##
##  1. SHAPE. The PNG is COLUMNS x ROWS tiles, sections run ground, decal, prop with no gap,
##     every entry lies inside the grid and its own section, no two entries overlap, no entry
##     is empty, and no opaque pixel lies outside every entry.
##  2. PALETTE. Every pixel is fully opaque or fully transparent, and every opaque colour
##     occurs in the source.
##  3. TRACE. A ground tile is its SOURCE cell, cel by cel, except the cels PAINTED names,
##     which are their donor cel; every cel it shows is clean ground. A decal tile's pixels
##     are the source's at SOURCE. A prop frame is its RECT under KEEP, nothing else in its
##     span, and every prop of the biome in props.json is on the sheet once.
##  4. REBUILD. Building again from <biome>.picks.json, props.json and the source gives the
##     same PNG and the same descriptor text, so nothing was edited by hand or went stale.
##
## A sheet painted by hand (Builder.HAND_PAINTED) is its own source, so 3 and 4 do not apply
## and its pixels are free. What a hand edit can break is still checked: 1 in full; 2 with
## data/worldmap/palette.json as the list of colours, because the map needs each colour's
## shadow partner from there; and HAND: a ground tile has no hole, no prop pixel lies outside
## its FRAME (the game would cut it off), and an entry holds either SOURCE, where it was first
## cut from, or MADE_FROM, the entry of this sheet it was made from.
##
## With no sheet yet it still decodes the source, runs the ground classifier and validates
## props.json, then passes with a note. Run against fixtures with: -- --dir <res:// dir>

extends SceneTree

const Builder = preload("res://tools/build_biome_sheets.gd")
const PALETTE_PATH := "res://data/worldmap/palette.json"
const MAX_REPORTS := 12

var _failures := 0
var _reported := {}


func _initialize() -> void:
	var dir := Builder.DATA_DIR
	var args := OS.get_cmdline_user_args()
	var index := args.find("--dir")
	if index >= 0 and index + 1 < args.size():
		dir = args[index + 1].trim_suffix("/")
	_run(dir)
	print("")
	print("probe_biome_sheets: %s" % ("PASS" if _failures == 0 else "%d FAILURE(S)" % _failures))
	if _failures == 0:
		print("BIOME SHEETS OK")
	quit(1 if _failures > 0 else 0)


func _fail(topic: String, message: String) -> void:
	_failures += 1
	var count: int = _reported.get(topic, 0) + 1
	_reported[topic] = count
	if count <= MAX_REPORTS:
		print("  FAIL  %s" % message)
	elif count == MAX_REPORTS + 1:
		print("  FAIL  (%s: further failures not listed)" % topic)


func _run(dir: String) -> void:
	print("-- source --")
	var source := Builder.loadPng(Builder.SOURCE_PATH)
	if source == null:
		_fail("source", "cannot decode %s" % Builder.SOURCE_PATH)
		return
	var sha := FileAccess.get_sha256(Builder.SOURCE_PATH)
	var map := Builder.analyse(source)
	if map.cels.is_empty():
		_fail("source", "the ground classifier found no clean cel in the source")
		return
	var palette := {}
	for colour in map.rgb:
		if colour >= 0:
			palette[colour] = true
	print("  ok    %dx%d, %d opaque colours, %d clean ground cels" % [map.width, map.height, palette.size(), map.cels.size()])

	print("-- props catalogue --")
	var propsPath := "%s/%s" % [dir, Builder.PROPS_FILE]
	var propsDoc: Variant = null
	var props := {}
	if FileAccess.file_exists(propsPath):
		var errors := PackedStringArray()
		propsDoc = Builder.readJson(propsPath, errors)
		for prop in Builder.parseProps(propsDoc, map, errors):
			props[prop["id"]] = prop
		for message in errors:
			_fail("props", message)
		if errors.is_empty():
			print("  ok    %s: %d props" % [propsPath, props.size()])
	else:
		print("  note  no %s yet" % propsPath)

	var descriptors := PackedStringArray()
	if DirAccess.dir_exists_absolute(dir):
		for name in DirAccess.get_files_at(dir):
			if name.ends_with(".json") and name != Builder.PROPS_FILE and not name.ends_with(Builder.PICKS_SUFFIX):
				descriptors.append(name)
	descriptors.sort()

	if dir == Builder.DATA_DIR and DirAccess.dir_exists_absolute(Builder.SHEET_DIR):
		for name in DirAccess.get_files_at(Builder.SHEET_DIR):
			if name.ends_with(".png") and not descriptors.has(name.get_basename() + ".json"):
				_fail("orphan", "%s/%s has no descriptor in %s" % [Builder.SHEET_DIR, name, dir])

	if descriptors.is_empty():
		print("-- sheets --")
		print("  note  no biome sheet in %s yet; nothing more to check" % dir)
		return
	for name in descriptors:
		_checkSheet(dir, name, map, palette, sha, propsDoc, props)


func _checkSheet(dir: String, name: String, map: Builder.SourceMap, palette: Dictionary, sha: String,
		propsDoc: Variant, props: Dictionary) -> void:
	var path := "%s/%s" % [dir, name]
	var biome := name.get_basename()
	print("-- %s --" % path)
	var before := _failures
	var hand := Builder.HAND_PAINTED.has(biome)
	var errors := PackedStringArray()
	var doc: Variant = Builder.readJson(path, errors)
	for message in errors:
		_fail(path, message)
	if not doc is Dictionary:
		if errors.is_empty():
			_fail(path, "%s is not an object" % path)
		return
	for key in ["BIOME", "SHEET", "SOURCE", "SOURCE_SHA256", "TILE", "COLUMNS", "ROWS", "SECTIONS", "ENTRIES"]:
		if not doc.has(key) and not (hand and key == "SOURCE_SHA256"):
			_fail(path, "%s: missing %s" % [path, key])
	if _failures > before:
		return
	if doc["BIOME"] != biome:
		_fail(path, "%s: BIOME is '%s', the file name says '%s'" % [path, doc["BIOME"], biome])
	var sheetPath := str(doc["SHEET"])
	if dir == Builder.DATA_DIR and sheetPath != "%s/%s.png" % [Builder.SHEET_DIR, biome]:
		_fail(path, "%s: SHEET must be %s/%s.png" % [path, Builder.SHEET_DIR, biome])
	if doc["SOURCE"] != Builder.SOURCE_PATH:
		_fail(path, "%s: SOURCE must be %s" % [path, Builder.SOURCE_PATH])
	if not hand and doc["SOURCE_SHA256"] != sha:
		_fail(path, "%s: SOURCE_SHA256 does not match the source; the sheet is stale" % path)
	var tile: Variant = Builder._int(doc["TILE"])
	var columns: Variant = Builder._int(doc["COLUMNS"])
	var rows: Variant = Builder._int(doc["ROWS"])
	if tile != Builder.TILE or columns == null or rows == null or columns <= 0 or rows <= 0:
		_fail(path, "%s: TILE must be 16 and COLUMNS, ROWS positive integers" % path)
		return
	var sheet := Builder.loadPng(sheetPath)
	if sheet == null:
		_fail(path, "%s: cannot decode the sheet %s" % [path, sheetPath])
		return
	if sheet.get_width() != columns * Builder.TILE or sheet.get_height() != rows * Builder.TILE:
		_fail(path, "%s: sheet is %dx%d px, descriptor says %dx%d tiles" % [
			path, sheet.get_width(), sheet.get_height(), columns, rows])
		return

	var pixels := _sheetPixels(sheet, path, _paletteColours() if hand else palette,
			"%s does not list" % PALETTE_PATH if hand else "the source does not hold")
	var sections := _checkSections(doc["SECTIONS"], rows, path)
	if sections.is_empty():
		return
	var owner := PackedInt32Array()
	owner.resize(columns * rows)
	owner.fill(-1)
	var entries: Array = doc["ENTRIES"] if doc["ENTRIES"] is Array else []
	if not doc["ENTRIES"] is Array:
		_fail(path, "%s: ENTRIES must be an array" % path)
	var ids := {}
	var lastKind := 0
	var seenProps := {}
	var madeFrom := {}
	var counts := {"ground": 0, "decal": 0, "prop": 0}
	for e in entries.size():
		var entry: Variant = entries[e]
		var where := "%s entry %d" % [path, e]
		if not entry is Dictionary:
			_fail(path, "%s: not an object" % where)
			continue
		var id := str(entry.get("ID", ""))
		where = "%s %s" % [path, id]
		if id.is_empty() or ids.has(id):
			_fail(path, "%s: ID missing or repeated" % where)
		ids[id] = true
		var kind := str(entry.get("KIND", ""))
		var kindIndex := Builder.KINDS.find(kind)
		if kindIndex < 0:
			_fail(path, "%s: KIND must be ground, decal or prop" % where)
			continue
		if kindIndex < lastKind:
			_fail(path, "%s: %s entry after a later section's entry" % [where, kind])
		lastKind = maxi(lastKind, kindIndex)
		var cell := Builder._ints(entry.get("CELL"), 2)
		var span := Builder._ints(entry.get("SPAN"), 2)
		var origin := Builder._ints(entry.get("SOURCE"), 2)
		if hand and entry.has("MADE_FROM"):
			madeFrom[id] = str(entry["MADE_FROM"])
			if entry.has("SOURCE"):
				_fail(path, "%s: has both SOURCE and MADE_FROM" % where)
			origin = [0, 0]
		if cell.is_empty() or span.is_empty() or origin.is_empty() or span[0] < 1 or span[1] < 1:
			_fail(path, "%s: CELL, SPAN and SOURCE must be integer pairs, SPAN at least 1x1" % where)
			continue
		var rect := Rect2i(cell[0], cell[1], span[0], span[1])
		if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > columns or rect.end.y > rows:
			_fail(path, "%s: cells %s fall outside the %dx%d grid" % [where, rect, columns, rows])
			continue
		var section: Vector2i = sections[kind]
		if rect.position.y < section.x or rect.end.y > section.x + section.y:
			_fail(path, "%s: cells %s lie outside the %s section" % [where, rect, kind])
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if owner[y * columns + x] != -1:
					_fail(path, "%s: cell %d,%d is also claimed by entry %d" % [where, x, y, owner[y * columns + x]])
				owner[y * columns + x] = e
		var spanPx := Rect2i(rect.position * Builder.TILE, rect.size * Builder.TILE)
		if _opaqueIn(pixels, sheet.get_width(), spanPx) == 0:
			_fail(path, "%s: its cells are empty" % where)
			continue
		counts[kind] += 1
		if hand:
			_checkHandEntry(entry, where, kind, rect, spanPx, pixels, sheet.get_width())
			continue
		match kind:
			"ground":
				_checkGround(entry, where, rect, spanPx, origin, map, pixels, sheet.get_width())
			"decal":
				_checkDecal(where, rect, spanPx, origin, map, pixels, sheet.get_width())
			"prop":
				_checkProp(entry, where, biome, spanPx, origin, props, map, pixels, sheet.get_width())
				seenProps[id] = true

	# Opaque pixels nobody claims.
	for y in rows:
		for x in columns:
			if owner[y * columns + x] == -1 and _opaqueIn(pixels, sheet.get_width(), Rect2i(x * Builder.TILE, y * Builder.TILE, Builder.TILE, Builder.TILE)) > 0:
				_fail(path, "%s: cell %d,%d holds pixels but no entry claims it" % [path, x, y])
	for id in madeFrom:
		if madeFrom[id] == id or not ids.has(madeFrom[id]):
			_fail(path, "%s %s: MADE_FROM '%s' is not another entry of this sheet" % [path, id, madeFrom[id]])
	if hand:
		if _failures == before:
			print("  ok    %d ground, %d decal, %d prop on %dx%d tiles; painted by hand, not compared with the source" % [
				counts["ground"], counts["decal"], counts["prop"], columns, rows])
		return
	for id in props:
		if props[id]["biome"] == biome and not seenProps.has(id):
			_fail(path, "%s: props.json prop %s is missing from the sheet" % [path, id])

	_checkRebuild(dir, path, biome, sheetPath, sheet, map, sha, propsDoc)
	if _failures == before:
		print("  ok    %d ground, %d decal, %d prop on %dx%d tiles; traced and rebuilt identically" % [
			counts["ground"], counts["decal"], counts["prop"], columns, rows])


## Every colour palette.json lists, as 0xRRGGBB -> true.
func _paletteColours() -> Dictionary:
	var errors := PackedStringArray()
	var doc: Variant = Builder.readJson(PALETTE_PATH, errors)
	for message in errors:
		_fail(PALETTE_PATH, message)
	var out := {}
	if doc is Dictionary and doc.get("COLOURS") is Array:
		for colour in doc["COLOURS"]:
			out[str(colour["HEX"]).hex_to_int()] = true
	if out.is_empty():
		_fail(PALETTE_PATH, "%s lists no colour" % PALETTE_PATH)
	return out


## What a hand edit can break inside one entry; which pixels it holds is the painter's choice.
func _checkHandEntry(entry: Dictionary, where: String, kind: String, rect: Rect2i, spanPx: Rect2i,
		pixels: PackedInt32Array, width: int) -> void:
	if kind != "prop":
		if rect.size != Vector2i.ONE:
			_fail(where, "%s: a %s tile spans one cell" % [where, kind])
		if kind == "ground" and _opaqueIn(pixels, width, spanPx) != spanPx.get_area():
			_fail(where, "%s: a ground tile must be fully opaque" % where)
		return
	var frameArr := Builder._ints(entry.get("FRAME"), 4)
	var foot := Builder._ints(entry.get("FOOT"), 2)
	if frameArr.is_empty() or foot.is_empty():
		_fail(where, "%s: FRAME and FOOT must be integer lists" % where)
		return
	var frame := Rect2i(frameArr[0], frameArr[1], frameArr[2], frameArr[3])
	if not frame.has_area() or not spanPx.encloses(frame):
		_fail(where, "%s: FRAME %s is empty or leaves its span %s" % [where, frame, spanPx])
		return
	if not Rect2i(Vector2i.ZERO, frame.size).has_point(Vector2i(foot[0], foot[1])):
		_fail(where, "%s: FOOT %s lies outside its FRAME" % [where, foot])
	var outside := _opaqueIn(pixels, width, spanPx) - _opaqueIn(pixels, width, frame)
	if outside > 0:
		_fail(where, "%s: %d pixels lie outside its FRAME %s; the game would cut them off" % [where, outside, frame])


## The sheet as 0xRRGGBB per pixel, -1 where transparent. Fails partial alpha and colours
## outside the palette; `missing` words the second failure.
func _sheetPixels(sheet: Image, path: String, palette: Dictionary, missing: String) -> PackedInt32Array:
	var data := sheet.get_data()
	var count := sheet.get_width() * sheet.get_height()
	var out := PackedInt32Array()
	out.resize(count)
	for i in count:
		var o := i * 4
		var alpha := data[o + 3]
		if alpha == 0:
			out[i] = -1
			continue
		var colour := (data[o] << 16) | (data[o + 1] << 8) | data[o + 2]
		out[i] = colour
		var x := i % sheet.get_width()
		var y := i / sheet.get_width()
		if alpha != 255:
			_fail(path + "alpha", "%s: pixel %d,%d has alpha %d; sheets are fully opaque or clear" % [path, x, y, alpha])
		if not palette.has(colour):
			_fail(path + "palette", "%s: pixel %d,%d is %s, a colour %s" % [path, x, y, Builder.hexOf(colour), missing])
	return out


## Kind -> Vector2i(first row, row count), or {} when the sections are malformed.
func _checkSections(value: Variant, rows: int, path: String) -> Dictionary:
	var out := {}
	if not value is Array or (value as Array).size() != Builder.KINDS.size():
		_fail(path, "%s: SECTIONS must list ground, decal and prop" % path)
		return {}
	var next := 0
	for i in Builder.KINDS.size():
		var section: Variant = value[i]
		var first: Variant = Builder._int(section.get("FIRST_ROW")) if section is Dictionary else null
		var count: Variant = Builder._int(section.get("ROWS")) if section is Dictionary else null
		if not section is Dictionary or section.get("KIND") != Builder.KINDS[i] or first != next or count == null or count < 0:
			_fail(path, "%s: section %d must be %s starting at row %d" % [path, i, Builder.KINDS[i], next])
			return {}
		out[Builder.KINDS[i]] = Vector2i(first, count)
		next = first + count
	if next != rows:
		_fail(path, "%s: sections end at row %d, ROWS is %d" % [path, next, rows])
		return {}
	return out


func _opaqueIn(pixels: PackedInt32Array, width: int, rect: Rect2i) -> int:
	var count := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if pixels[y * width + x] >= 0:
				count += 1
	return count


func _sourceAt(map: Builder.SourceMap, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= map.width or y >= map.height:
		return -3
	return map.rgb[y * map.width + x]


func _checkGround(entry: Dictionary, where: String, rect: Rect2i, spanPx: Rect2i, origin: Array,
		map: Builder.SourceMap, pixels: PackedInt32Array, width: int) -> void:
	if rect.size != Vector2i.ONE or origin[0] % Builder.TILE != 0 or origin[1] % Builder.TILE != 0:
		_fail(where, "%s: a ground tile spans one cell and its SOURCE is 16 px aligned" % where)
		return
	if not Builder.isOpaqueTile(map, origin[0], origin[1]):
		_fail(where, "%s: SOURCE %d,%d is not a fully opaque source cell" % [where, origin[0], origin[1]])
		return
	if _opaqueIn(pixels, width, spanPx) != Builder.TILE * Builder.TILE:
		_fail(where, "%s: a ground tile must be fully opaque" % where)
	var donors := {}
	if not entry.get("PAINTED") is Array:
		_fail(where, "%s: PAINTED must be an array" % where)
		return
	for raw in entry["PAINTED"]:
		var p := Builder._ints(raw, 4)
		if p.is_empty() or not [0, Builder.CEL].has(p[0]) or not [0, Builder.CEL].has(p[1]) or donors.has(Vector2i(p[0], p[1])):
			_fail(where, "%s: PAINTED entry %s must be [0|8, 0|8, x, y], one per cel" % [where, raw])
			return
		donors[Vector2i(p[0], p[1])] = Vector2i(p[2], p[3])
	for q: Vector2i in [Vector2i(0, 0), Vector2i(Builder.CEL, 0), Vector2i(0, Builder.CEL), Vector2i(Builder.CEL, Builder.CEL)]:
		var from := Vector2i(origin[0], origin[1]) + q
		if donors.has(q):
			from = donors[q]
			if Builder.isCleanCel(map, from.x, from.y) and Builder.isOpaqueTile(map, from.x - from.x % Builder.TILE, from.y - from.y % Builder.TILE):
				pass
			else:
				_fail(where, "%s: cel %s is painted from %s, which is not a clean ground cel" % [where, q, from])
				continue
		elif not Builder.isCleanCel(map, from.x, from.y):
			_fail(where, "%s: cel %s shows source cel %s, which holds a sprite, decal or ink pixel (paint-out residue)" % [where, q, from])
			continue
		var mismatched := 0
		for j in Builder.CEL:
			for i in Builder.CEL:
				var sheetColour := pixels[(spanPx.position.y + q.y + j) * width + spanPx.position.x + q.x + i]
				if sheetColour != _sourceAt(map, from.x + i, from.y + j):
					mismatched += 1
		if mismatched > 0:
			_fail(where, "%s: cel %s differs from source cel %s in %d pixels" % [where, q, from, mismatched])


func _checkDecal(where: String, rect: Rect2i, spanPx: Rect2i, origin: Array,
		map: Builder.SourceMap, pixels: PackedInt32Array, width: int) -> void:
	if rect.size != Vector2i.ONE or origin[0] % Builder.TILE != 0 or origin[1] % Builder.TILE != 0:
		_fail(where, "%s: a decal tile spans one cell and its SOURCE is 16 px aligned" % where)
		return
	var mismatched := 0
	for j in Builder.TILE:
		for i in Builder.TILE:
			var colour := pixels[(spanPx.position.y + j) * width + spanPx.position.x + i]
			if colour >= 0 and colour != _sourceAt(map, origin[0] + i, origin[1] + j):
				mismatched += 1
	if mismatched > 0:
		_fail(where, "%s: %d pixels differ from the source cell %d,%d" % [where, mismatched, origin[0], origin[1]])


func _checkProp(entry: Dictionary, where: String, biome: String, spanPx: Rect2i, origin: Array,
		props: Dictionary, map: Builder.SourceMap, pixels: PackedInt32Array, width: int) -> void:
	var id := str(entry.get("ID"))
	if not props.has(id) or props[id]["biome"] != biome:
		_fail(where, "%s: no %s prop with this ID in props.json" % [where, biome])
		return
	var prop: Dictionary = props[id]
	var r: Rect2i = prop["rect"]
	var frameArr := Builder._ints(entry.get("FRAME"), 4)
	var foot := Builder._ints(entry.get("FOOT"), 2)
	if frameArr.is_empty() or foot.is_empty():
		_fail(where, "%s: FRAME and FOOT must be integer lists" % where)
		return
	var frame := Rect2i(frameArr[0], frameArr[1], frameArr[2], frameArr[3])
	if Vector2i(origin[0], origin[1]) != r.position or frame.size != r.size:
		_fail(where, "%s: SOURCE and FRAME size must match RECT %s" % [where, r])
		return
	if Vector2i(foot[0], foot[1]) != prop["foot"]:
		_fail(where, "%s: FOOT %s differs from props.json %s" % [where, foot, prop["foot"]])
	if spanPx.size != Vector2i(ceili(r.size.x / float(Builder.TILE)), ceili(r.size.y / float(Builder.TILE))) * Builder.TILE:
		_fail(where, "%s: SPAN must be ceil(w/16) x ceil(h/16) cells" % where)
	if not spanPx.encloses(frame):
		_fail(where, "%s: FRAME %s leaves its span %s" % [where, frame, spanPx])
		return
	var wrong := 0
	for y in range(spanPx.position.y, spanPx.end.y):
		for x in range(spanPx.position.x, spanPx.end.x):
			var expected := -1
			if frame.has_point(Vector2i(x, y)):
				var i := x - frame.position.x
				var j := y - frame.position.y
				if prop["keep"][j][i] == "#":
					expected = map.rgb[(r.position.y + j) * map.width + r.position.x + i]
			if pixels[y * width + x] != expected:
				wrong += 1
	if wrong > 0:
		_fail(where, "%s: %d pixels of its span differ from RECT under KEEP" % [where, wrong])


func _checkRebuild(dir: String, path: String, biome: String, sheetPath: String, sheet: Image,
		map: Builder.SourceMap, sha: String, propsDoc: Variant) -> void:
	var errors := PackedStringArray()
	var picks: Variant = Builder.readJson("%s/%s%s" % [dir, biome, Builder.PICKS_SUFFIX], errors)
	if propsDoc == null:
		errors.append("no props.json to rebuild from")
	if errors.is_empty():
		var rebuilt := Builder.build(biome, picks, propsDoc, map, sha, sheetPath)
		errors.append_array(rebuilt["errors"])
		if errors.is_empty():
			var image: Image = rebuilt["image"]
			if image.get_size() != sheet.get_size() or image.get_data() != sheet.get_data():
				_fail(path, "%s: the PNG is not what the builder makes from its picks; rebuild it" % path)
			var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
			if text != Builder.descriptorText(rebuilt["descriptor"]):
				_fail(path, "%s: the descriptor is not what the builder writes from its picks; rebuild it" % path)
			return
	for message in errors:
		_fail(path, "%s: cannot rebuild: %s" % [path, message])
