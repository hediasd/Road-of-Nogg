## The one-line prompt, top centre between the card columns, in the old
## black-and-white frame sized to its text. A new line replaces the old one at
## once; nothing fades.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const PAD := 6
const TOP := 4
const INK := Color8(247, 247, 247)
const SHADOW := Color8(0, 0, 0)

var line := ""


func set_line(value: String) -> void:
	line = value
	queue_redraw()


func _draw() -> void:
	if line == "":
		return
	var w := FRAME_BORDER + PAD + text_width(line) + PAD + FRAME_BORDER
	var h := FRAME_BORDER * 2 + 15
	var rect := Rect2i((int(size.x) - w) / 2, TOP, w, h)
	frame(rect)
	text(rect.position + Vector2i(FRAME_BORDER + PAD, FRAME_BORDER + 2), line, INK, SHADOW)
