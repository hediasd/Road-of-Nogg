## The formation battle's fonts, shared by the team selection screen and the spell
## window. Monster names there, spell names, descriptions and headings are
## set in basis33, Henri's choice of 2026-12-21 over Nogg Herald; numbers and
## menus stay in Nogg Terminal, and so do the creature tags (`FormationTag`), which look like
## the line at the top of the screen.

extends RefCounted

const NAME_FONT_PATH := "res://assets/Fonts/basis33.ttf"
## The size at which every glyph lands on whole pixels.
const NAME_FONT_SIZE := 16
## Every text sits on this baseline below the top of its line, whatever its font.
const BASELINE := 9
## The capitals of basis33, Nogg Terminal and Nogg Herald are this tall.
const CAPITAL := 8

static var _name_font: Font


static func name_font() -> Font:
	if _name_font == null:
		_name_font = pixel_font(NAME_FONT_PATH)
	return _name_font


## The top of something `height` tall centred on the capitals of the line whose
## top is `line_top`. With an odd height the spare pixel goes below.
static func centred(line_top: int, height: int) -> int:
	return line_top + BASELINE - CAPITAL - floori((height - CAPITAL) / 2.0)


## The top of the text line whose capitals sit in the middle of a box.
static func line_top(box_top: int, box_height: int) -> int:
	return box_top + (box_height - CAPITAL) / 2 - (BASELINE - CAPITAL)


## An outline font set to keep its pixel grid: no smoothing, hinting or
## sub-pixel placement, and no ligatures (some faces join "..." into one glyph).
static func pixel_font(path: String) -> Font:
	var font := (load(path) as FontFile).duplicate() as FontFile
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.oversampling = 1.0
	font.generate_mipmaps = false
	var plain := FontVariation.new()
	plain.base_font = font
	plain.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
	return plain
