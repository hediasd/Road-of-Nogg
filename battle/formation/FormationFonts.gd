## The formation battle's fonts, shared by the team selection screen, the spell
## window and the raised cards. Names, spell names, descriptions and headings are
## set in basis33, Henri's choice of 2026-12-21 over Nogg Herald; numbers and
## menus stay in Nogg Terminal.

extends RefCounted

const NAME_FONT_PATH := "res://assets/Fonts/basis33.ttf"
## The size at which every glyph lands on whole pixels.
const NAME_FONT_SIZE := 16
## Every text sits on this baseline below the top of its line, whatever its font.
const BASELINE := 9
## The capitals of basis33, Nogg Terminal and Nogg Herald are this tall.
const CAPITAL := 8

## A text too long for its room rests cut with "..." for SCROLL_HOLD seconds,
## scrolls to its end at SCROLL_SPEED art pixels a second, holds, and starts over.
const ELLIPSIS := "..."
const SCROLL_HOLD := 1.5
const SCROLL_SPEED := 20.0

static var _name_font: Font


static func name_font() -> Font:
	if _name_font == null:
		_name_font = pixel_font(NAME_FONT_PATH)
	return _name_font


## The top of something `height` tall centred on the capitals of the line whose
## top is `line_top`. With an odd height the spare pixel goes below.
static func centred(line_top: int, height: int) -> int:
	return line_top + BASELINE - CAPITAL - floori((height - CAPITAL) / 2.0)


## How far a text `overflow` pixels too long has scrolled `seconds` into its
## cycle, in whole pixels; -1 while it rests cut at its start.
static func scroll_phase(overflow: int, seconds: float) -> int:
	var cycle := SCROLL_HOLD * 2.0 + overflow / SCROLL_SPEED
	var t := fmod(seconds, cycle)
	if t < SCROLL_HOLD:
		return -1
	return mini(overflow, floori((t - SCROLL_HOLD) * SCROLL_SPEED))


## The longest start of `value` that fits `room` with "..." after it.
static func cut(value: String, room: int, font: Font, font_size: int) -> String:
	var shown := value
	while shown != "" and font.get_string_size(shown.strip_edges() + ELLIPSIS, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size).x > room:
		shown = shown.substr(0, shown.length() - 1)
	return shown.strip_edges() + ELLIPSIS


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
