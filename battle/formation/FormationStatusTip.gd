## The small window that names a status while the mouse is over its icon. The
## windows show only the icon; whoever shows icons gives this the ones it drew
## (`FormationPainter.statuses`) and where the mouse is, every frame.

extends Node2D

const Painter = preload("res://battle/formation/FormationPainter.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const Sheet = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")

## A status whose name in the data is a code name has no wording yet.
const WORD_TBD := "TBD"
const INSET := Vector2i(PixelDraw.FRAME_BORDER + 4, PixelDraw.FRAME_BORDER + 1)
const LINE := 12
## Between the icon and the window.
const GAP := 1
const FADE := 0.12
## Behind the see-through frame, so what lies under it does not show.
const BACKING := Color8(18, 26, 34)
## The mouse, when it is nowhere.
const NOWHERE := Vector2i(-1, -1)

## The status being named, "" for none.
var status := ""
var _icon := Rect2i()
var _bounds := Vector2i()
var _t := 0.0
var _painter := Painter.new(self)


func _init() -> void:
	# Over the pictures and texts that the windows draw on canvas items of their own.
	z_index = 1


## "Poison" for "poison".
static func word(of: String) -> String:
	return WORD_TBD if of.contains("_") else of.capitalize()


## Names the status whose icon is under `pointer`, on a canvas `bounds` large.
func look(statuses: Array, pointer: Vector2i, bounds: Vector2i, delta: float) -> void:
	var found := ""
	var icon := Rect2i()
	for item: Dictionary in statuses:
		if (item["rect"] as Rect2i).has_point(pointer):
			found = item["status"]
			icon = item["rect"]
	var fading := _t < FADE
	_t += delta
	if found != status or icon != _icon:
		_t = 0.0
	elif not fading:
		return
	status = found
	_icon = icon
	_bounds = bounds
	queue_redraw()


## Over the icon, or under it when there is no room, and always inside the screen.
func window_rect() -> Rect2i:
	if status == "":
		return Rect2i()
	var width := Marquee.width(word(status), Fonts.name_font(), Fonts.NAME_FONT_SIZE)
	# The last column of a letter's cell is empty.
	var box := Vector2i(width - 1, LINE) + INSET * 2
	var at := Vector2i(_icon.position.x + (_icon.size.x - box.x) / 2, _icon.position.y - GAP - box.y)
	if at.y < PixelDraw.SCREEN_MARGIN:
		at.y = _icon.end.y + GAP
	at.x = clampi(at.x, PixelDraw.SCREEN_MARGIN, _bounds.x - PixelDraw.SCREEN_MARGIN - box.x)
	return Rect2i(at, box)


func _draw() -> void:
	_painter.begin()
	if status == "":
		return
	var alpha := clampf(_t / FADE, 0.0, 1.0)
	var rect := window_rect()
	draw_rect(Rect2(rect.grow(-2)), Color(BACKING, alpha))
	_painter.frame(rect, Color(Color.WHITE, alpha))
	_painter.paint(Painter.text_item(rect, rect.position + INSET, word(status), Sheet.INK, Fonts.name_font(),
		Fonts.NAME_FONT_SIZE, 0.0), alpha)
