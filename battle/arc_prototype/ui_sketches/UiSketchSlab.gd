## Direction A, "Slab": the Final Fantasy VI / VII and Chrono Trigger family.
##
## Opaque windows abutting along the bottom (command list, then party status),
## plus a one-line prompt slab across the top. A 3-pixel bevel frame around a
## body in an authored hue, banded vertically at 5-bit steps. Text in a
## near-white with a one-pixel shadow. Every HP number has a gauge.
##
## Motion: each window unrolls from its top edge in whole rows, 4 frames
## (about 67 ms), contents appearing on the last. The pointer jumps rows
## instantly and bobs one pixel every 8 frames.

extends "res://battle/arc_prototype/ui_sketches/UiSketchBase.gd"

const MARGIN := 4
const PITCH := 12
const PAD := 5
const GUTTER := 12

## Bevel, outside in: light, mid, dark. Body: deep blue, top to bottom.
const BEVEL := [Color8(222, 222, 231), Color8(148, 148, 173), Color8(33, 33, 57)]
const BODY_TOP := Color8(41, 57, 148)
const BODY_BOTTOM := Color8(8, 16, 66)
const BAND := 4
const INK := Color8(239, 239, 247)
const SHADOW := Color8(8, 8, 33)
const DIM := Color8(156, 156, 189)
const LOW := Color8(255, 222, 74)
const GAUGE_OK := Color8(99, 214, 132)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const GAUGE_EMPTY := Color8(16, 16, 41)
const GAUGE_EDGE := Color8(0, 0, 8)
const POINTER_FILL := Color8(255, 255, 255)
const POINTER_EDGE := Color8(16, 16, 41)
const OPEN_FRAMES := 4


func _draw() -> void:
	var view := VIRTUAL_SIZE
	var commands := StateScript.commands()
	# Top prompt slab.
	var prompt := Rect2i(MARGIN, MARGIN, view.x - MARGIN * 2, PITCH + PAD * 2 + 2)
	# Bottom band: commands then status, sharing one frame edge.
	var band_h := commands.size() * PITCH + PAD * 2 + 6
	var band_y := view.y - MARGIN - band_h
	var longest := 0
	for label in commands:
		longest = maxi(longest, text_width(label))
	var command_rect := Rect2i(MARGIN, band_y, 3 + PAD + GUTTER + longest + PAD + 3, band_h)
	var status_rect := Rect2i(command_rect.end.x - 3, band_y, view.x - MARGIN - (command_rect.end.x - 3), band_h)

	var unrolled := _window(prompt)
	if unrolled:
		text(prompt.position + Vector2i(3 + PAD + 2, 3 + PAD - 1), StateScript.PROMPT, INK, "shadow", SHADOW)
	if _window(command_rect):
		var row0 := Vector2i(command_rect.position.x + 3 + PAD, command_rect.position.y + 3 + PAD)
		for i in commands.size():
			text(row0 + Vector2i(GUTTER, i * PITCH), commands[i], INK, "shadow", SHADOW)
		pointer(row0 + Vector2i(-2 + bob(8), StateScript.CURSOR_ROW * PITCH + 2), POINTER_FILL, POINTER_EDGE)
	if _window(status_rect):
		_status(status_rect)


## Draws the window as far as it has unrolled; true once fully open.
func _window(rect: Rect2i) -> bool:
	var step := clampi(frames() + 1, 1, OPEN_FRAMES)
	var h := maxi(7, int(ceil(float(rect.size.y) * float(step) / float(OPEN_FRAMES))))
	var shown := Rect2i(rect.position, Vector2i(rect.size.x, h))
	banded(shown.grow(-3), BODY_TOP, BODY_BOTTOM.lerp(BODY_TOP, 1.0 - float(h) / float(rect.size.y)), BAND)
	rings(shown, BEVEL)
	return step >= OPEN_FRAMES


func _status(rect: Rect2i) -> void:
	var rows: Array = StateScript.PARTY
	var top := rect.position.y + (rect.size.y - rows.size() * PITCH) / 2
	var name_x := rect.position.x + 3 + PAD + 6
	var hp_right := name_x + 32 + text_width("0000/0000")
	var gauge_x := hp_right + 10
	var gauge_w := rect.end.x - 3 - PAD - 6 - gauge_x
	for i in rows.size():
		var entry: Dictionary = rows[i]
		var y := top + i * PITCH
		var ratio := hp_ratio(entry)
		text(Vector2i(name_x, y), str(entry["label"]), INK if i == StateScript.ACTING else DIM, "shadow", SHADOW)
		var hp := "%d/%d" % [int(entry["hp"]), int(entry["max_hp"])]
		text_right(hp_right, y, hp, LOW if ratio < 0.25 else INK, "shadow", SHADOW)
		var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
		gauge(Rect2i(gauge_x, y + 3, gauge_w, 5), ratio, color, GAUGE_EMPTY, GAUGE_EDGE)
