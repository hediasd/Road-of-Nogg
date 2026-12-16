## The world map palette's fixed shadow partners, baked into a texture the ground shader reads.
##
## Darkening a colour and snapping it to the nearest palette entry is a guess, and it guesses
## wrong wherever the palette holds no darker relative: white `f5fff5` darkened lands nearest a
## teal, so every shadowed white building turned blue. `data/worldmap/palette.json` names each
## colour's shadow outright, the way the artist paired sand with `e69900` and sea with `0b696a`.
##
## The partner is baked per MAP PIXEL from the texture the ground actually shows, rather than
## matched against the albedo in the shader. That keeps the lookup exact (no colour-space or
## float comparison in the fragment) and correct when structures are painted out of the ground,
## since the bake reads the painted-out texture, not the source art. A pixel with no partner is
## left transparent and the shader falls back to darken-and-snap for it. See docs/PALETTE.md.

class_name WorldMapShadowPartners
extends RefCounted

const PALETTE_PATH := "res://data/worldmap/palette.json"

static var _partners: Dictionary = {}
static var _loaded := false


## Hex (lowercase, no '#') -> partner Color, for every palette colour that names a shadow.
static func partners() -> Dictionary:
	if _loaded:
		return _partners
	_loaded = true
	_partners = {}
	var text := FileAccess.get_file_as_string(PALETTE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("COLOURS"):
		push_error("WorldMapShadowPartners: %s is missing or has no COLOURS" % PALETTE_PATH)
		return _partners
	for entry in (parsed as Dictionary)["COLOURS"]:
		var shadow := str(entry.get("SHADOW", ""))
		if shadow.is_empty():
			continue
		_partners[str(entry["HEX"]).to_lower()] = Color.html(shadow)
	return _partners


## Every colour the palette file lists, as lowercase hex. A probe's "on palette" set.
static func paletteHexes() -> PackedStringArray:
	var out := PackedStringArray()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PALETTE_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		for entry in (parsed as Dictionary).get("COLOURS", []):
			out.append(str(entry["HEX"]).to_lower())
	return out


## A texture the size of `source` holding each pixel's shadow partner at alpha 1, or alpha 0
## where the pixel's colour has none. Null when the source has no readable image or no pixel
## has a partner, which the shader reads as "darken and snap everywhere", as before.
static func bake(source: Texture2D) -> Texture2D:
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var table := partners()
	if table.is_empty():
		return null
	var out := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	var found := 0
	# Colour runs repeat heavily in pixel art, so cache the last lookup.
	var lastKey := -1
	var lastPartner: Variant = null
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var key := (c.r8 << 16) | (c.g8 << 8) | c.b8
			if key != lastKey:
				lastKey = key
				lastPartner = table.get("%06x" % key, null)
			if lastPartner != null:
				var p: Color = lastPartner
				out.set_pixel(x, y, Color(p.r, p.g, p.b, 1.0))
				found += 1
	if found == 0:
		return null
	return ImageTexture.create_from_image(out)
