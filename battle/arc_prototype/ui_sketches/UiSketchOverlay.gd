## Direction B, "Overlay": the Mana series, Legend of Mana, Vagrant Story and
## FF9-status family.
##
## The party readouts have no window at all: name, HP and a thin gauge sit on
## the scene along the bottom edge, with a one-pixel outline. Only the choice
## the player is making gets a frame -- a small opaque command plate, sized to
## its labels, in the sky to the left of the board. The prompt is a bare
## outlined caption at the top centre.
##
## Motion: the plate slides in from the left along a halving step table
## (whole pixels: 160, 80, 40, 20, 10, 5, 2, 1, 0), nine frames, 150 ms.
## Nothing fades. The readouts are always there and never animate.

extends "res://battle/arc_prototype/ui_sketches/UiSketchBase.gd"

const SLIDE := [160, 80, 40, 20, 10, 5, 2, 1, 0]
const PITCH := 12
const PAD := 5
const GUTTER := 12

const PLATE_EDGE := [Color8(16, 12, 24), Color8(206, 198, 181), Color8(99, 90, 82)]
const PLATE_BODY := Color8(49, 45, 57)
const INK := Color8(247, 243, 231)
const ACCENT := Color8(255, 214, 90)
const OUTLINE := Color8(8, 8, 16)
const GAUGE_OK := Color8(115, 222, 140)
const GAUGE_WARN := Color8(239, 206, 66)
const GAUGE_LOW := Color8(239, 82, 66)
const GAUGE_EMPTY := Color8(33, 33, 41)
const POINTER_FILL := Color8(255, 214, 90)
const POINTER_EDGE := Color8(8, 8, 16)


func _draw() -> void:
	var view := VIRTUAL_SIZE
	var commands := StateScript.commands()
	# Caption, top centre, on the sky.
	var caption_w := text_width(StateScript.PROMPT, HERALD, HERALD_SIZE)
	text(Vector2i((view.x - caption_w) / 2, 6), StateScript.PROMPT, INK, "outline", OUTLINE, HERALD, HERALD_SIZE)

	# Readouts along the bottom.
	var rows: Array = StateScript.PARTY
	var column := (view.x - 12) / rows.size()
	for i in rows.size():
		var entry: Dictionary = rows[i]
		var x := 6 + i * column + 4
		var ratio := hp_ratio(entry)
		var name_color := ACCENT if i == StateScript.ACTING else INK
		text(Vector2i(x, view.y - 40), str(entry["label"]), name_color, "outline", OUTLINE, HERALD, HERALD_SIZE)
		var hp := "%d/%d" % [int(entry["hp"]), int(entry["max_hp"])]
		text(Vector2i(x, view.y - 26), hp, GAUGE_LOW if ratio < 0.25 else INK, "outline", OUTLINE)
		var color := GAUGE_OK if ratio >= 0.5 else (GAUGE_WARN if ratio >= 0.25 else GAUGE_LOW)
		gauge(Rect2i(x, view.y - 11, column - 14, 4), ratio, color, GAUGE_EMPTY, OUTLINE)

	# The command plate.
	var longest := 0
	for label in commands:
		longest = maxi(longest, text_width(label))
	var plate := Rect2i(6, view.y - 48 - (commands.size() * PITCH + PAD * 2 + 6),
		3 + PAD + GUTTER + longest + PAD + 3, commands.size() * PITCH + PAD * 2 + 6)
	plate.position.x -= SLIDE[clampi(frames(), 0, SLIDE.size() - 1)]
	fill(plate.grow(-3), PLATE_BODY)
	rings(plate, PLATE_EDGE)
	var row0 := plate.position + Vector2i(3 + PAD, 3 + PAD)
	for i in commands.size():
		text(row0 + Vector2i(GUTTER, i * PITCH), commands[i], INK, "shadow", OUTLINE)
	pointer(row0 + Vector2i(-2 + bob(8), StateScript.CURSOR_ROW * PITCH + 2), POINTER_FILL, POINTER_EDGE)
