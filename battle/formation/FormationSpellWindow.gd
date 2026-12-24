## The formation battle's spell window: the arc prototype's tabs and list, with
## names in the formation battle's name font and every element cube centred on the
## text beside it, and at the right the two panes of `FormationSpellDetails.gd`,
## which say what the spell does; the team selection screen shows the same two.
## A name too long for its row is cut and scrolls (`FormationMarquee.gd`).

extends "res://battle/arc_prototype/hud/ArcSpellWindow.gd"

const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Details = preload("res://battle/formation/FormationSpellDetails.gd")
const Painter = preload("res://battle/formation/FormationPainter.gd")
const AreaTiles = preload("res://battle/formation/FormationAreaTiles.gd")
const StatusTip = preload("res://battle/formation/FormationStatusTip.gd")

## The most a row's name may take; a longer one is cut and scrolls, so the
## details keep the room they need. Thirteen letters.
const NAME_ROOM_MAX := 93
## How dark a status icon is on a spell that cannot be cast.
const CHIP_DIM := Color(0.55, 0.55, 0.55)

## How much wider than the base's a row's status icon is.
const CHIP_EXTRA := Painter.STATUS_ROW - CHIP
## How much further from its ball than in the base a row's name starts.
const NAME_EXTRA := 1

## Where the mouse is on the canvas, for the name of the status under it.
var mouse_at := StatusTip.NOWHERE
## The spell whose row is being drawn, and the row's box.
var _row := {}
var _row_box := Rect2i()
var _tip := StatusTip.new()
## How far the base's cubes are being raised to sit centred on their text.
var _cube_lift := 0
var _scroll_t := 0.0
var _painter := Painter.new(self)


func _init() -> void:
	add_child(_tip)


## The base asks for Nogg Herald only for a row's name, now that the details are
## drawn elsewhere; it gets the name font, cut to the row's room.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = Color.BLACK,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	if font == HERALD:
		_painter.marquee.write(pos + Vector2i(NAME_EXTRA, 0), value, name_room(), color, shadow, Fonts.name_font(), Fonts.NAME_FONT_SIZE,
			_scroll_t)
	else:
		super(pos, value, color, shadow, font, size)


func text_width(value: String, font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> int:
	if font == HERALD:
		return super(value, Fonts.name_font(), Fonts.NAME_FONT_SIZE)
	return super(value, font, size)


func _draw_cube(at: Vector2i, element: String, lit: bool) -> void:
	super(at - Vector2i(0, _cube_lift), element, lit)


func _draw_hollow(at: Vector2i, element: String) -> void:
	super(at - Vector2i(0, _cube_lift), element)


## In the base a row's text line starts 2 px below its top and the cluster box
## 1 px below it.
func _draw_row(cell: Rect2i, spell: Dictionary, charge: int, bright: bool) -> void:
	var level := int(spell.get("level", 0))
	var count := pip_count(level) if _charged(_set) else clampi(level, 1, 3)
	var layout: Array = CLUSTER_LAYOUT[maxi(1, count)]
	var top := 99
	var bottom := 0
	for at: Vector2i in layout:
		top = mini(top, at.y - Painter.CUBE_ABOVE)
		bottom = maxi(bottom, at.y + CUBE_SIZE)
	_cube_lift = 1 + top - Fonts.centred(2, bottom - top)
	_row = spell
	_row_box = cell
	super(cell, spell, charge, bright)
	_cube_lift = 0


## The status icon, larger than the base's and in the middle of the row; darkened on
## a spell that cannot be cast.
func _draw_chip(at: Vector2i, _key: String, bright: bool) -> void:
	_painter.paint(Painter.status_item(Rect2i(),
		Vector2i(at.x - CHIP_EXTRA, _row_box.position.y + (_row_box.size.y - Painter.STATUS_ROW) / 2),
		Painter.STATUS_ROW, str(_row["status"]), bool(_row.get("negative", false)), {"tint": Color.WHITE if bright else CHIP_DIM}), 1.0)


## Where the base puts its icon of whom a spell reaches, on 5 px below the row's top,
## goes the target's ball, centred on the row's text and darkened as the status
## icon is. The cubes are shown whole.
func _tile(at: Vector2i, col: int, row: int, size_px: int, tint: Color = Color.WHITE) -> void:
	if row in [ROW_CUBE, ROW_HOLLOW]:
		_painter.cube(at - Vector2i(0, Painter.CUBE_ABOVE), col, row, tint)
		return
	if row != ROW_TARGET:
		super(at, col, row, size_px, tint)
		return
	# Two pixels in, clear of the selection bar's edge.
	var place := Vector2i(at.x + 2, at.y - 5 + 2)
	var item := Painter.ball_item(Rect2i(), place, TARGET_TILES.find_key(col),
		{"tint": Color.WHITE if tint != DIM else CHIP_DIM})
	_painter.paint(item, 1.0)


## As the base, less the area pane.
func _ledger_width(list_w: int) -> int:
	var room := int(size.x) - SCREEN_MARGIN * 2 - list_w - Details.AREA_WIDTH + FRAME_BORDER * 2
	return clampi(room, LEDGER_MIN_W, LEDGER_MAX_W)


## The three panes are centred together.
func window_rect() -> Rect2i:
	var rect := super()
	rect.position.x -= (Details.AREA_WIDTH - FRAME_BORDER) / 2
	return rect


## The area pane: from the details' right border (shared) to its own.
func area_rect() -> Rect2i:
	var ledger := ledger_rect()
	return Rect2i(ledger.end.x - FRAME_BORDER, ledger.position.y, Details.AREA_WIDTH, ledger.size.y)


func covered_rect() -> Rect2i:
	return super().merge(area_rect())


## What the two panes show of `spell`. The drawing and the probe both read this.
func details(spell: Dictionary) -> Array:
	var panes: Array[Rect2i] = [ledger_rect(), area_rect()]
	return Details.items(spell, panes, Details.Place.BATTLE, _scroll_t)


## The room every row's name gets.
func name_room() -> int:
	return _column_width() - _row_fixed_width()


## A row without its name.
func _row_fixed_width() -> int:
	var stats := false
	for set: Dictionary in _sets:
		for spell: Dictionary in set.get("spells", []):
			stats = stats or _has_stats(spell)
	return 1 + NAME_X + NAME_EXTRA + NAME_GAP + (STAT_W + CHIP_EXTRA + CUBE_GAP if stats else 0) + CLUSTER_W + RIGHT_INSET


## As the base, but a long name never takes more than NAME_ROOM_MAX from the
## details.
func _column_width() -> int:
	var names := 0
	for set: Dictionary in _sets:
		for spell: Dictionary in set.get("spells", []):
			names = maxi(names, name_width(str(spell["name"])))
	var fixed := (FRAME_BORDER + pad) * 2 + column_gap * (columns - 1)
	return maxi(maxi(_row_fixed_width() + mini(names, NAME_ROOM_MAX), cell_width), (min_width - fixed) / columns)


func open_sets(sets: Array, set_index: int, row_index: int) -> void:
	super(sets, set_index, row_index)
	_scroll_t = 0.0


## The scrolling texts and the light on the area start over with every row the
## player moves to.
func _process(delta: float) -> void:
	var key := _ledger_key
	var light := AreaTiles.light_at(_scroll_t)
	super(delta)
	_scroll_t = _scroll_t + delta if key == _ledger_key else 0.0
	if visible and (_painter.marquee.scrolling or AreaTiles.light_at(_scroll_t) != light):
		queue_redraw()
	_tip.look(_painter.statuses if visible else [], mouse_at, Vector2i(size), delta)


func _draw() -> void:
	_painter.begin()
	super()


func _draw_ledger(spell: Dictionary, tint: Color) -> void:
	_painter.frame(ledger_rect(), tint)
	_painter.frame(area_rect(), tint)
	for item: Dictionary in details(spell):
		_painter.paint(item, clampf(_ledger_t / LEDGER_FADE, 0.0, 1.0))
