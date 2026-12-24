## The one way the formation battle shows a text too long for its room, such as a
## long name: it rests cut with "..." for HOLD seconds, scrolls to its end at SPEED
## art pixels a second in whole pixels, rests there HOLD seconds, and starts over.
## A text that fits is written whole and never moves.
##
## `fit` says what a text shows at a moment, without drawing. An instance writes
## on one canvas item: call `begin` at the start of its `_draw`, then `write` or
## `write_fit` for each text, and redraw every frame while `scrolling` is true. A
## scrolling text goes on a clipped canvas item of its own, so its letters are cut
## at the room's edges.
##
## The window keeps the clock (the `seconds` passed in) and starts it over when
## what it shows changes.

extends RefCounted

const Fonts = preload("res://battle/formation/FormationFonts.gd")

const ELLIPSIS := "..."
const HOLD := 1.5
const SPEED := 20.0

## Whether a text written since `begin` was too long for its room.
var scrolling := false

var _canvas: CanvasItem
## Clipped canvas items, reused from draw to draw.
var _clips: Array[RID] = []
var _used := 0


func _init(canvas: CanvasItem) -> void:
	_canvas = canvas


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for clip in _clips:
			RenderingServer.free_rid(clip)


static func width(value: String, font: Font, size: int) -> int:
	return int(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


## What `value` shows in `room` pixels, `seconds` after it appeared: "text" is what
## is written; "cut" whether that ends in "..."; "scroll" how many pixels the
## text has moved left, or -1 while it rests cut or fits; "width" what it takes.
static func fit(value: String, room: int, font: Font, size: int, seconds: float) -> Dictionary:
	var full := width(value, font, size)
	if full <= room:
		return {"text": value, "cut": false, "scroll": -1, "width": full}
	var phase := phase_at(full - room, seconds)
	if phase < 0:
		return {"text": cut(value, room, font, size), "cut": true, "scroll": -1, "width": room}
	return {"text": value, "cut": false, "scroll": phase, "width": room}


## How far a text `overflow` pixels too long has scrolled `seconds` into its
## cycle, in whole pixels; -1 while it rests cut at its start.
static func phase_at(overflow: int, seconds: float) -> int:
	var t := fmod(seconds, HOLD * 2.0 + overflow / SPEED)
	return -1 if t < HOLD else mini(overflow, floori((t - HOLD) * SPEED))


## The longest start of `value` that fits `room` with "..." after it.
static func cut(value: String, room: int, font: Font, size: int) -> String:
	var shown := value
	while shown != "" and width(shown.strip_edges() + ELLIPSIS, font, size) > room:
		shown = shown.substr(0, shown.length() - 1)
	return shown.strip_edges() + ELLIPSIS


## Clears the last draw's texts.
func begin() -> void:
	for clip in _clips:
		RenderingServer.canvas_item_clear(clip)
	_used = 0
	scrolling = false


## Writes `value` in the `room` pixels from `at`, the top left of its text line,
## with a one-pixel shadow down and to the right.
func write(at: Vector2i, value: String, room: int, color: Color, shadow: Color, font: Font, size: int,
		seconds: float) -> void:
	write_fit(at, fit(value, room, font, size, seconds), color, shadow, font, size)


## `write` for a text already fitted by `fit`.
func write_fit(at: Vector2i, fitted: Dictionary, color: Color, shadow: Color, font: Font, size: int) -> void:
	var scroll := int(fitted["scroll"])
	var item := _canvas.get_canvas_item()
	scrolling = scrolling or bool(fitted["cut"]) or scroll >= 0
	if scroll >= 0:
		item = _clip(Rect2(at.x, at.y - Fonts.BASELINE, int(fitted["width"]), Fonts.BASELINE * 4))
	var base := Vector2(at.x - maxi(0, scroll), at.y + Fonts.BASELINE)
	font.draw_string(item, base + Vector2.ONE, fitted["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	font.draw_string(item, base, fitted["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _clip(area: Rect2) -> RID:
	if _used == _clips.size():
		var created := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(created, _canvas.get_canvas_item())
		RenderingServer.canvas_item_set_use_parent_material(created, true)
		_clips.append(created)
	var clip := _clips[_used]
	_used += 1
	# Every draw anew: clearing a canvas item also turns its clipping off.
	RenderingServer.canvas_item_set_clip(clip, true)
	RenderingServer.canvas_item_set_custom_rect(clip, true, area)
	return clip
