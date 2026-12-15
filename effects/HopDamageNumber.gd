## HopDamageNumber - a hit number that appears in place, then hops one digit at
## a time, left to right. Also carries "MISS" the same way.
##
## Built for the arc battle prototype as its own effect, not as a change to
## `DamageNumberBillboard`: that one is the shipping hit number and a
## compatibility surface. This file only *uses* it -- its `DamageGlyph` draws
## each character (outline ring, game font, art-pixel blow-up) and its
## `art_pixel()` sets the grid -- so a hopping digit is drawn exactly like an
## arcing one and the two can be compared fairly side by side.
##
## Several styles exist because this is an investigation: they are the
## candidate answers to "how should the digits hop", switchable live in the
## prototype. Every style keeps the same structure:
##
##   appear (full size, outlined) -> lead-in -> a hop that walks left to right,
##   one digit every `stagger` seconds -> hold -> outline drops, fill lightens,
##   fade (the exit idiom of the shipping number, copied here).
##
## The whole motion is a closed-form function of the effect's clock
## (`digit_offset`), so seeking and playing land on the same pixel, and the
## vertical offset is snapped to whole art pixels before it is drawn.

extends Control

const NoggThemeScript = preload("res://ui/NoggTheme.gd")
const BillboardScript = preload("res://effects/DamageNumberBillboard.gd")

const STYLE_WAVE := 0
const STYLE_SLOW_WAVE := 1
const STYLE_DOUBLE := 2
const STYLE_POP_IN := 3

## Heights are in glyph heights (G), times in seconds. `hop_time` is the length
## of a 1 G hop; a hop of height h lasts `hop_time * sqrt(h)`, which is what one
## gravity gives, so a smaller second bounce is also a quicker one.
##
## - Wave: the plain reading of the request. The number shows, then one hop
##   ripples across it.
## - Slow wave: the same with a wider stagger and a higher hop, so each digit's
##   turn is easy to see.
## - Double bounce: each digit hops, lands, and hops again at a third the height.
## - Pop-in wave: a digit is hidden until its hop starts, so the number is
##   written out left to right by the hop itself.
const STYLES := [
	{"name": "Wave", "lead_in": 0.08, "stagger": 0.05, "hops": [1.0],
		"hop_time": 0.20, "hold": 0.45, "pop_in": false},
	{"name": "Slow wave", "lead_in": 0.10, "stagger": 0.09, "hops": [1.5],
		"hop_time": 0.20, "hold": 0.40, "pop_in": false},
	{"name": "Double bounce", "lead_in": 0.08, "stagger": 0.05, "hops": [1.0, 0.35],
		"hop_time": 0.20, "hold": 0.40, "pop_in": false},
	{"name": "Pop-in wave", "lead_in": 0.0, "stagger": 0.06, "hops": [1.0],
		"hop_time": 0.20, "hold": 0.45, "pop_in": true},
]

const FLASH_DURATION := 0.12
const FLASH_LIGHTEN := 0.25

## Same floor as the shipping number: Nogg Terminal draws nothing below 6.
const MIN_FONT_STRIKE := 6

static var _font: Font = null

var _style := STYLE_WAVE
var _glyph_height := 1.0
var _digits: Array = []
var _digit_base_y := 0.0


static func style_count() -> int:
	return STYLES.size()


static func style_name(style: int) -> String:
	return str(STYLES[style]["name"])


## How long one hop of every digit takes, all bounces included.
static func hop_span(style: int) -> float:
	var spec: Dictionary = STYLES[style]
	var total := 0.0
	for height in spec["hops"]:
		total += float(spec["hop_time"]) * sqrt(float(height))
	return total


static func hop_start(style: int, index: int) -> float:
	var spec: Dictionary = STYLES[style]
	return float(spec["lead_in"]) + float(index) * float(spec["stagger"])


## When the outline drops and the fade begins.
static func flash_start(style: int, count: int) -> float:
	return hop_start(style, maxi(count, 1) - 1) + hop_span(style) + float(STYLES[style]["hold"])


static func lifetime(style: int, count: int) -> float:
	return flash_start(style, count) + FLASH_DURATION


## Vertical offset of digit `index` at `seconds`, in glyph heights; negative is
## up. Zero before the digit's hop starts and after its last bounce lands.
static func digit_offset(style: int, index: int, seconds: float) -> float:
	var spec: Dictionary = STYLES[style]
	var u := seconds - hop_start(style, index)
	if u <= 0.0:
		return 0.0
	for height in spec["hops"]:
		var h := float(height)
		var duration := float(spec["hop_time"]) * sqrt(h)
		if u < duration:
			var p := u / duration
			return -4.0 * h * p * (1.0 - p)
		u -= duration
	return 0.0


static func digit_visible(style: int, index: int, seconds: float) -> bool:
	if not bool(STYLES[style]["pop_in"]):
		return true
	return seconds >= hop_start(style, index)


## `screen_position` is where the number's bottom centre sits, in the host
## viewport's native coordinates. Returns the tween that drives the number, so
## a caller can await it or a capture can step it.
static func spawn(parent: Control, screen_position: Vector2, text: String,
		color: Color, style: int = STYLE_WAVE) -> Tween:
	if parent == null or not is_instance_valid(parent) or text.is_empty():
		return null
	if _font == null:
		_font = NoggThemeScript.build_game_theme().default_font
	var number = load("res://effects/HopDamageNumber.gd").new()
	number.name = "HopNumber"
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(number)
	return number._build(screen_position, text, color, clampi(style, 0, STYLES.size() - 1))


func _build(screen_position: Vector2, text: String, color: Color, style: int) -> Tween:
	_style = style
	var pixel: float = BillboardScript.art_pixel()
	var art_font_size := maxi(MIN_FONT_STRIKE, int(NoggThemeScript.FONT_SIZE_BODY_UNITS))
	var advances: Array[int] = []
	var total_width := 0
	for index in range(text.length()):
		var advance := maxi(1, ceili(_font.get_string_size(
			text.substr(index, 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, art_font_size).x))
		advances.append(advance)
		total_width += advance

	_glyph_height = BillboardScript.ART_PIXELS_PER_GLYPH * pixel
	size = Vector2(float(total_width), float(art_font_size)) * pixel
	position = Vector2(screen_position.x - size.x * 0.5, screen_position.y - size.y).round()

	var x := 0
	for index in range(text.length()):
		var glyph = BillboardScript.DamageGlyph.new()
		glyph.name = "Glyph_%d" % index
		glyph.position = Vector2(float(x) * pixel, _digit_base_y)
		glyph.configure(_font, text.substr(index, 1), advances[index], art_font_size, color, pixel)
		add_child(glyph)
		_digits.append(glyph)
		x += advances[index]

	var total := lifetime(style, _digits.size())
	var flash_color := color.lightened(FLASH_LIGHTEN)
	_applyClock(0.0, color, flash_color)
	var tween := create_tween()
	tween.tween_method(
		func(seconds: float) -> void: _applyClock(seconds, color, flash_color),
		0.0, total, total
	).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(func() -> void:
		if is_instance_valid(self):
			queue_free()
	)
	return tween


func _applyClock(seconds: float, color: Color, flash_color: Color) -> void:
	var art: float = BillboardScript.art_pixel()
	var flash_at := flash_start(_style, _digits.size())
	var flashing := seconds >= flash_at
	for index in range(_digits.size()):
		var glyph = _digits[index]
		var offset := digit_offset(_style, index, seconds) * _glyph_height
		glyph.position.y = _digit_base_y + roundf(offset / art) * art
		glyph.visible = digit_visible(_style, index, seconds)
		glyph.setFlashing(flashing, flash_color if flashing else color)
	modulate.a = clampf(1.0 - (seconds - flash_at) / FLASH_DURATION, 0.0, 1.0) \
		if flashing else 1.0
