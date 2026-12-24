## The formation battle's spell window: the arc prototype's window, with names
## and descriptions in the formation battle's name font, every element cube
## centred on the text beside it, and one addition: a third pane at the right
## with the picture of the spell's area (its `"tiles"`, an Array of Vector2i,
## depth then lane, drawn by `FormationAreaTiles.gd`) over the words for it (its
## `"reach"`: "Lane", "Cross", "3 x 3"; the base's target word when it is "").
## The ledger's reach line keeps the power, with the spell's Level at its right,
## so that a long name has the whole title line.

extends "res://battle/arc_prototype/hud/ArcSpellWindow.gd"

const Fonts = preload("res://battle/formation/FormationFonts.gd")
const AreaTiles = preload("res://battle/formation/FormationAreaTiles.gd")

## The most a row's name may take; a longer one is cut and scrolls, so the
## ledger keeps the room it needs. Fourteen letters.
const NAME_ROOM_MAX := 98

## Between the area pane's border and the picture, and between the picture and
## its words.
const AREA_PAD := 4
const AREA_WORDS_GAP := 4
## How dark a status icon is on a spell that cannot be cast.
const CHIP_DIM := Color(0.55, 0.55, 0.55)

## How far the base's cubes are being raised to sit centred on their text.
var _cube_lift := 0
## The room of the texts being drawn that may be too long, by text.
var _rooms := {}
var _overflows := false
var _scroll_t := 0.0
## Clipped canvas items for the scrolling texts, reused from draw to draw.
var _clips: Array[RID] = []
var _clips_used := 0


## The base asks for Nogg Herald where a name or a description goes; it gets the
## name font, on the same baseline.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = Color.BLACK,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	if font == HERALD:
		if _rooms.has(value) and name_width(value) > int(_rooms[value]):
			_write_in(int(_rooms[value]), pos + Vector2i(0, Fonts.BASELINE), value, color, shadow)
			return
		font = Fonts.name_font()
		size = Fonts.NAME_FONT_SIZE
		pos.y += Fonts.BASELINE - int(font.get_ascent(size))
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
		top = mini(top, at.y)
		bottom = maxi(bottom, at.y + CUBE_SIZE)
	_cube_lift = 1 + top - Fonts.centred(2, bottom - top)
	_rooms = {str(spell["name"]): name_room()}
	super(cell, spell, charge, bright)
	_rooms = {}
	_cube_lift = 0


## A spell that cannot be cast shows the same icon darkened: the sheet's own
## dimmed row still holds the drawings from before the user repainted them.
func _draw_chip(at: Vector2i, key: String, bright: bool) -> void:
	_tile(at, STATUS_TILES[key], ROW_CHIP, CHIP, Color.WHITE if bright else CHIP_DIM)


## As the base, with the cubes, the ring and the arrow centred on the text.
func _draw_bar_change(at: Vector2i, bar: String, before: int, after: int, color: Color) -> int:
	var lift := _cube_lift
	_cube_lift = 0
	var shade := Color(SHADOW, color.a)
	var cube_y := Fonts.centred(at.y, CUBE_SIZE)
	var x := at.x
	var code := ElementCode.code(bar)
	text(Vector2i(x, at.y), code, color, shade)
	x += text_width(code) + 5
	for c in 3:
		_draw_cube(Vector2i(x + c * TAB_CUBE_STEP, cube_y), bar, c < before)
	x += 3 * TAB_CUBE_STEP + 3
	if after == before:
		x += 2
		text(Vector2i(x, at.y), "No climb", Color(DIM, color.a), shade, HERALD, HERALD_SIZE)
		x += name_width("No climb")
	else:
		for k in 3:
			fill(Rect2i(x + k, Fonts.centred(at.y, 7) + k, 1, 7 - 2 * k), color)
		x += 7
		for c in 3:
			_draw_cube(Vector2i(x + c * TAB_CUBE_STEP, cube_y), bar, c < after)
			if c < after and c >= before:
				_ring(Rect2i(x + c * TAB_CUBE_STEP - 1, cube_y - 1, CUBE_SIZE + 2, CUBE_SIZE + 2), Color(RING, color.a))
		x += 3 * TAB_CUBE_STEP
	_cube_lift = lift
	return x


## As the base, less the area pane.
func _ledger_width(list_w: int) -> int:
	var room := int(size.x) - SCREEN_MARGIN * 2 - list_w - _area_width() + FRAME_BORDER * 2
	return clampi(room, LEDGER_MIN_W, LEDGER_MAX_W)


func _area_width() -> int:
	return AreaTiles.SIZE.x + (FRAME_BORDER + AREA_PAD) * 2


## The three panes are centred together.
func window_rect() -> Rect2i:
	var rect := super()
	rect.position.x -= (_area_width() - FRAME_BORDER) / 2
	return rect


## The area pane: from the ledger's right border (shared) to its own.
func area_rect() -> Rect2i:
	var ledger := ledger_rect()
	return Rect2i(ledger.end.x - FRAME_BORDER, ledger.position.y, _area_width(), ledger.size.y)


func covered_rect() -> Rect2i:
	return super().merge(area_rect())


## The words under the picture, one to a line; a size stays whole.
func area_words(spell: Dictionary) -> PackedStringArray:
	var words := str(spell.get("reach", ""))
	if words == "":
		words = str(TARGET_WORDS.get(str(spell.get("target", "")), ""))
	return PackedStringArray([words]) if words.contains(" x ") else words.split(" ", false)


## The room of each of those words.
func area_words_room() -> int:
	return _area_width() - FRAME_BORDER * 2


## The spell's power alone: whom it reaches is told in the area pane.
func ledger_reach(spell: Dictionary) -> String:
	if int(spell.get("power", -1)) < 0:
		return ""
	var plain := spell.duplicate()
	plain["target"] = ""
	return super(plain).strip_edges()


## The description wrapped to the ledger. What the first lines leave over stays
## whole on the last one, which is cut and scrolled like any text too long for
## its room; "rooms" holds each line's.
func ledger_text(spell: Dictionary) -> Dictionary:
	var rooms: Array[int] = []
	for i in LEDGER_DESC_LINES:
		rooms.append(ledger_rect().size.x - (FRAME_BORDER + LEDGER_PAD) * 2)
	var lines: Array[String] = []
	for word in str(spell.get("desc", "")).split(" ", false):
		if lines.is_empty():
			lines.append(word)
			continue
		var next := lines[-1] + " " + word
		if lines.size() < LEDGER_DESC_LINES and name_width(next) > rooms[lines.size() - 1]:
			lines.append(word)
		else:
			lines[-1] = next
	return {"lines": lines, "rooms": rooms,
		"cut": not lines.is_empty() and name_width(lines[-1]) > rooms[lines.size() - 1]}


## The room of the ledger's name, right of its cube.
func title_room() -> int:
	return ledger_rect().size.x - (FRAME_BORDER + LEDGER_PAD) * 2 - 11


## The room of the power line, between its glyph and the spell's Level.
func reach_room(spell: Dictionary) -> int:
	var room := ledger_rect().size.x - (FRAME_BORDER + LEDGER_PAD) * 2 - 10
	var level := _level_word(spell)
	return room - (name_width(level) + LEDGER_LEVEL_GAP if level != "" else 0)


func _level_word(spell: Dictionary) -> String:
	var level := int(spell.get("level", 0))
	return LEVEL_WORDS[clampi(level, 0, 4)] if level > 0 else ""


## The room every row's name gets.
func name_room() -> int:
	return _column_width() - _row_fixed_width()


## A row without its name.
func _row_fixed_width() -> int:
	var stats := false
	for set: Dictionary in _sets:
		for spell: Dictionary in set.get("spells", []):
			stats = stats or _has_stats(spell)
	return 1 + NAME_X + NAME_GAP + (STAT_W + CUBE_GAP if stats else 0) + CLUSTER_W + RIGHT_INSET


## As the base, but a long name never takes more than NAME_ROOM_MAX from the
## ledger.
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


## The scrolling texts start over with every row the player moves to.
func _process(delta: float) -> void:
	var key := _ledger_key
	super(delta)
	_scroll_t = _scroll_t + delta if key == _ledger_key else 0.0
	if visible and _overflows:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for clip in _clips:
			RenderingServer.free_rid(clip)
		_clips.clear()


func _draw() -> void:
	for clip in _clips:
		RenderingServer.canvas_item_clear(clip)
	_clips_used = 0
	_overflows = false
	super()


## A name-font text whose baseline is `base`, cut or scrolled to `room`.
func _write_in(room: int, base: Vector2i, value: String, color: Color, shadow: Color) -> void:
	var font := Fonts.name_font()
	var size := Fonts.NAME_FONT_SIZE
	_overflows = true
	var phase := Fonts.scroll_phase(name_width(value) - room, _scroll_t)
	if phase < 0:
		super.text(base - Vector2i(0, int(font.get_ascent(size))), Fonts.cut(value, room, font, size), color,
			shadow, font, size)
		return
	if _clips_used == _clips.size():
		var created := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(created, get_canvas_item())
		_clips.append(created)
	var clip := _clips[_clips_used]
	_clips_used += 1
	# Every draw anew: clearing a canvas item also turns its clipping off.
	RenderingServer.canvas_item_set_clip(clip, true)
	RenderingServer.canvas_item_set_custom_rect(clip, true, Rect2(base.x, base.y - 16, room, 24))
	var at := Vector2(base.x - phase, base.y)
	font.draw_string(clip, at + Vector2.ONE, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	font.draw_string(clip, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_ledger(spell: Dictionary, tint: Color) -> void:
	# The base draws the title's cube 3 px below the top of its line.
	_cube_lift = 3 - Fonts.centred(0, CUBE_SIZE)
	_rooms = {str(spell["name"]): title_room(), ledger_reach(spell): reach_room(spell)}
	var desc := ledger_text(spell)
	for i in (desc["lines"] as Array).size():
		_rooms[desc["lines"][i]] = desc["rooms"][i]
	# The base writes the Level beside the name, and a glyph on the power line.
	var plain := spell.duplicate()
	plain["level"] = 0
	if ledger_reach(spell) == "":
		plain["target"] = ""
	super(plain, tint)
	_rooms = {}
	_cube_lift = 0
	var fade := clampf(_ledger_t / LEDGER_FADE, 0.0, 1.0)
	var level := _level_word(spell)
	if level != "":
		var ledger := ledger_rect()
		text(Vector2i(ledger.end.x - FRAME_BORDER - LEDGER_PAD - name_width(level),
			ledger.end.y - FRAME_BORDER - 2 - 13 - 13), level, Color(SOFT, fade), Color(SHADOW, fade), HERALD, HERALD_SIZE)
	_draw_area(spell, tint, fade)


## The area pane: the picture and its words, together in the pane's middle.
func _draw_area(spell: Dictionary, tint: Color, fade: float) -> void:
	var area := area_rect()
	frame(area, tint)
	var words := area_words(spell)
	var y := area.position.y + (area.size.y - AreaTiles.SIZE.y - AREA_WORDS_GAP - words.size() * LEDGER_LINE) / 2
	AreaTiles.draw(self, Vector2i(area.position.x + (area.size.x - AreaTiles.SIZE.x) / 2, y), spell.get("tiles", []), fade)
	y += AreaTiles.SIZE.y + AREA_WORDS_GAP
	for word in words:
		# The last column of a letter's cell is empty.
		text(Vector2i(area.position.x + (area.size.x - name_width(word) + 1) / 2, y), word, Color(SOFT, fade),
			Color(SHADOW, fade), HERALD, HERALD_SIZE)
		y += LEDGER_LINE
