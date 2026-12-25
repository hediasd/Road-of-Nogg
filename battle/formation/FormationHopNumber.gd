## FormationHopNumber - the hit number of the formation battle, whose digits hop by a curve.
##
## Everything but the hop is `HopDamageNumber`'s "Wave": how a digit is drawn, how long the
## number shows before the first one leaves, how far they follow each other, and the stay
## after the last one lands. A digit's height follows from the curve it is given, and with a
## longer hop the number lives that much longer.

extends "res://effects/HopDamageNumber.gd"

const MotionCurveScript = preload("res://effects/MotionCurve.gd")

var _hop: MotionCurveScript
## How long the hop of one digit takes.
var _hop_seconds := 0.0
var _begins: Callable


## Puts a number up. Its bottom centre is at `screen_position`, in the host viewport's
## native coordinates. `begins` is called once, when the first digit has left its line, with
## the seconds since it did.
static func show_number(parent: Control, screen_position: Vector2, text: String, color: Color,
		hop: MotionCurveScript, hop_seconds: float, begins: Callable) -> void:
	if _font == null:
		_font = NoggThemeScript.build_game_theme().default_font
	var number := new()
	number.name = "HopNumber"
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	number._hop = hop
	number._hop_seconds = hop_seconds
	number._begins = begins
	parent.add_child(number)
	number._build(screen_position, text, color, STYLE_WAVE)


## How long a number of `count` digits is up.
static func seconds_up(count: int, hop_seconds: float) -> float:
	return hop_start(STYLE_WAVE, maxi(count, 1) - 1) + hop_seconds + float(STYLES[STYLE_WAVE]["hold"])


## The digits come from there; the clock is this script's, since it may run longer.
func _build(screen_position: Vector2, text: String, color: Color, style: int) -> Tween:
	super(screen_position, text, color, style).kill()
	var total := seconds_up(_digits.size(), _hop_seconds)
	var tween := create_tween()
	tween.tween_method(_applyClock, 0.0, total, total)
	tween.tween_callback(queue_free)
	return tween


func _applyClock(seconds: float) -> void:
	var gone := seconds - hop_start(_style, 0)
	if gone > 0.0 and _begins.is_valid():
		_begins.call(gone)
		_begins = Callable()
	var art: float = BillboardScript.art_pixel()
	for index in _digits.size():
		var time := (seconds - hop_start(_style, index)) / _hop_seconds
		var height: float = _hop.at(time) if time > 0.0 and time < 1.0 else 0.0
		_digits[index].position.y = roundf(-height * _glyph_height / art) * art
