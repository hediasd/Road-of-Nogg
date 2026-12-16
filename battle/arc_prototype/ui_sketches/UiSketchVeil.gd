## Direction C, "Veil": the Suikoden II, Shining Force III and Brigandine
## family, and the closest of the three to docs/UI_DESIGN.md's stated intent.
##
## Compact plates sized to their content, docked to three corners: the prompt
## top-left, the commands bottom-left, the party bottom-right. The body is a
## 50% darken of whatever is behind it (the PS1's B/2 recipe with a black F),
## so the scene keeps its hue and reads as scene; the edge is one light pixel
## inside one dark pixel, square corners.
##
## Motion: a plate's body wipes open left to right in quarter widths over 4
## frames (about 67 ms); its rim and text appear together on the fifth.

extends "res://battle/arc_prototype/ui_sketches/UiSketchBase.gd"

const MARGIN := 4
const PITCH := 12
const PAD := 6
const GUTTER := 12
const WIPE_FRAMES := 4

const DARKEN := Color(0.0, 0.0, 0.0, 0.5)
const RIM_LIGHT := Color8(222, 226, 239)
const RIM_DARK := Color8(0, 0, 0)
const INK := Color8(247, 247, 255)
const DIM := Color8(165, 165, 189)
const LOW := Color8(255, 132, 115)
const SHADOW := Color8(0, 0, 0)
const GAUGE_OK := Color8(132, 222, 255)
const GAUGE_LOW := Color8(255, 115, 99)
const GAUGE_EMPTY := Color8(24, 24, 33)
const POINTER_FILL := Color8(255, 255, 255)
const POINTER_EDGE := Color8(0, 0, 0)


func _draw() -> void:
	var view := VIRTUAL_SIZE
	var commands := StateScript.commands()

	var prompt := Rect2i(MARGIN, MARGIN, text_width(StateScript.PROMPT) + PAD * 2 + 4, PITCH + PAD + 4)
	if _plate(prompt):
		text(prompt.position + Vector2i(PAD + 2, PAD / 2 + 2), StateScript.PROMPT, INK, "shadow", SHADOW)

	var longest := 0
	for label in commands:
		longest = maxi(longest, text_width(label))
	var command_h := commands.size() * PITCH + PAD * 2 + 2
	var command_rect := Rect2i(MARGIN, view.y - MARGIN - command_h, 2 + PAD + GUTTER + longest + PAD + 2, command_h)
	if _plate(command_rect):
		var row0 := command_rect.position + Vector2i(2 + PAD, 2 + PAD - 1)
		for i in commands.size():
			text(row0 + Vector2i(GUTTER, i * PITCH), commands[i], INK, "shadow", SHADOW)
		pointer(row0 + Vector2i(-2 + bob(8), StateScript.CURSOR_ROW * PITCH + 2), POINTER_FILL, POINTER_EDGE)

	var rows: Array = StateScript.PARTY
	var hp_w := text_width("0000/0000")
	var status_w := 2 + PAD + 16 + 8 + hp_w + PAD + 2
	var status_h := rows.size() * (PITCH + 3) + PAD * 2 + 1
	var status_rect := Rect2i(view.x - MARGIN - status_w, view.y - MARGIN - status_h, status_w, status_h)
	if _plate(status_rect):
		var x := status_rect.position.x + 2 + PAD
		for i in rows.size():
			var entry: Dictionary = rows[i]
			var y := status_rect.position.y + 2 + PAD - 1 + i * (PITCH + 3)
			var ratio := hp_ratio(entry)
			text(Vector2i(x, y), str(entry["label"]), INK if i == StateScript.ACTING else DIM, "shadow", SHADOW)
			var hp := "%d/%d" % [int(entry["hp"]), int(entry["max_hp"])]
			text_right(status_rect.end.x - 2 - PAD, y, hp, LOW if ratio < 0.25 else INK, "shadow", SHADOW)
			gauge(Rect2i(x + 24, y + 11, status_rect.end.x - 2 - PAD - x - 24, 3), ratio,
				GAUGE_LOW if ratio < 0.25 else GAUGE_OK, GAUGE_EMPTY, SHADOW)


## Draws the plate as far as it has wiped; true once its rim and text show.
func _plate(rect: Rect2i) -> bool:
	var step := clampi(frames() + 1, 1, WIPE_FRAMES + 1)
	var w := int(ceil(float(rect.size.x) * float(mini(step, WIPE_FRAMES)) / float(WIPE_FRAMES)))
	fill(Rect2i(rect.position, Vector2i(w, rect.size.y)), DARKEN)
	if step <= WIPE_FRAMES:
		return false
	rings(rect, [RIM_DARK, RIM_LIGHT])
	return true
