## The team selection screen that opens a formation battle: the owned monsters
## in a grid on the right, the one under the cursor described on the left.
##
## Left half, arranged like a status screen: a plate across the top (Level,
## elements, HP, name, portrait) and two panes under it of about the same width:
## the stats with race and family, and the spells by element set with the
## passives last. The three share their borders, like the action window and its
## ledger. Right half: four columns of sprites, a light blue window outline on
## every chosen monster, the count, and Start.
##
## Stats sit in two columns of four places, filled row by row; STAT_KEYS says
## which stat takes which place, and an empty key leaves its place empty.
##
## A text too long for its room is cut and scrolls (`FormationMarquee.gd`).
##
## A left click on a spell opens a small window beside the spell list, level with
## the spell: the two panes of `FormationSpellDetails.gd`, which the battle's
## spell window shows too. A second click on the spell, a click anywhere else, a
## right click or Esc closes it. While it is open the cursor stays where it is.
##
## It draws from plain data (see `open`) and does not read the pool file or the
## catalogs. Like the other HUD windows it lives on the pixel canvas of
## `ArcPixelDraw.build_host` and is handed its input by the scene that owns it
## (`handle_input`). It is one fixed block, centred, so larger canvases only
## show more of what is behind it.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

## The chosen slots, in the order they were chosen.
signal confirmed(slots: Array)

const Menu = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")
const SpellWindow = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Painter = preload("res://battle/formation/FormationPainter.gd")
const Details = preload("res://battle/formation/FormationSpellDetails.gd")
const StatusTip = preload("res://battle/formation/FormationStatusTip.gd")

const INK := Menu.INK
const DIM := Menu.DIM
const SHADOW := Menu.SHADOW
const SOFT := SpellWindow.SOFT
const REFUSED := Color8(255, 115, 99)
const RULE := Color8(60, 66, 68)
const CHOSEN_FILL := Color8(30, 42, 52)
## The chosen monsters' outline: the window frame, tinted.
const MARK_FILL := Color8(110, 170, 255)

const COLUMNS := 4
const CELL_W := 36
const CELL_H := 43
## A sprite is drawn at its own pixel size, shrunk only when it is bigger than
## this and the pool does not keep it at its own size, as on the arena.
const SPRITE_BOX := 32
const PAD := 3
const GAP := 3

## The whole screen: the 427x240 canvas less its margins.
const BLOCK := Vector2i(411, 224)
const RIGHT_W := (FRAME_BORDER + PAD) * 2 + COLUMNS * CELL_W
const LEFT_W := BLOCK.x - GAP - RIGHT_W
## Wide enough for two stat columns and the longest family the pool shows
## today; the spell list takes the rest and cuts the names that do not fit.
const STATS_W := 120
const SPELLS_W := LEFT_W - STATS_W + FRAME_BORDER
const PLATE_H := 69
const PANE_H := BLOCK.y - PLATE_H + FRAME_BORDER
const TEXT_PAD := 4
## Wide enough for the widest sprite (47) at the portrait's scale, so only the
## height is ever cut.
const PORTRAIT_W := 94
const PORTRAIT_SCALE := 2
## Every text sits on this baseline below the top of its line, whatever its
## font: both game faces have this ascent, and a font tried in their place
## keeps the lines where they are.
const BASELINE := Fonts.BASELINE

## The stat places, two to a row. "" leaves a place empty.
const STAT_KEYS := ["atk", "def", "spd", "luck", "", "", "", ""]
const STAT_WORDS := {"atk": "ATK", "def": "DEF", "spd": "SPD", "luck": "LCK"}
const STAT_COLUMNS := 2
const STAT_LINE := 11
const STAT_COLUMN_GAP := 12

## basis33 stands 10 px above its baseline and 4 below; at 11 a label's tails
## would reach into the value under it.
const LINE := 12
const SPELL_PITCH_MAX := 14
const SPELL_PITCH_MIN := 12
const SET_GAP := 4
## Least room between a spell's name and its cubes.
const NAME_GAP := 4
const START_H := 18
const HEADER_H := 17

## The spell's window. Its right edge lands on the Team window's.
const CARD_W := 165
## Everything under the spell's window is left out, so it is as see-through as
## the others and no darker.
const HOLE_SHADER := preload("res://battle/formation/window_hole.gdshader")

const FADE := 0.12
const REFUSE_TIME := 1.1
const TREMBLE_TIME := 0.18
const TREMBLE_PIXELS := 2.0
const TREMBLE_HZ := 22.0
const BOB_HZ := 1.6

## Screen words. Placeholders for the user to rename.
const WORD_TEAM := "Team"
const WORD_START := "Start"
const WORD_FULL := "Team is full"
const WORD_EMPTY := "Choose a monster"
const WORD_PASSIVES := "Passives"
## The font of names, spell names, race, family and headings. The font capture
## swaps it.
var name_font: Font = Fonts.name_font()
var name_font_size := Fonts.NAME_FONT_SIZE


var _monsters: Array = []
var _limit := 0
var _sprites: Array[Texture2D] = []
var _portraits: Array[Texture2D] = []
var _chosen: Array[int] = []
var _cursor := 0
var _on_start := false
var _refusal := ""
var _refuse_t := REFUSE_TIME
var _fade_t := FADE
var _clock := 0.0
## Seconds since the left half last changed: the clock of its scrolling texts.
var _scroll_t := 0.0
## The spell whose window is open, as an index into `_spell_list`, or -1.
var _card := -1
var _card_t := Details.FADE
## The spell's window is drawn on a layer of its own, above the screen's hole.
var _card_layer := Node2D.new()
var _hole := ShaderMaterial.new()
var _painter := Painter.new(self)
var _card_painter := Painter.new(_card_layer)
## Where the mouse is on the canvas, for the name of the status under it.
var _pointer := StatusTip.NOWHERE
var _tip := StatusTip.new()

static var _outline_box: StyleBoxTexture


func _init() -> void:
	_hole.shader = HOLE_SHADER
	material = _hole
	_card_layer.draw.connect(_draw_card)
	add_child(_card_layer)
	add_child(_tip)


## Shows the screen. `monsters` holds one `FormationPool.info` per slot, `limit`
## the team size, `chosen` the slots already picked.
func open(monsters: Array, limit: int, chosen: Array = []) -> void:
	_monsters = monsters
	_limit = limit
	_sprites.clear()
	_portraits.clear()
	for monster: Dictionary in _monsters:
		var image := _load_image(str(monster["texture"]))
		var art := _used_art(image, monster.get("frame", Rect2i(Vector2i.ZERO, image.get_size())))
		_portraits.append(ImageTexture.create_from_image(art))
		_sprites.append(ImageTexture.create_from_image(art if monster.get("own_size", false) else _fit(art)))
	_chosen.clear()
	for slot in chosen:
		_chosen.append(int(slot))
	_cursor = _chosen[0] if not _chosen.is_empty() else 0
	_on_start = false
	_refuse_t = REFUSE_TIME
	_fade_t = FADE
	_scroll_t = 0.0
	_card = -1
	visible = true
	queue_redraw()


func close() -> void:
	visible = false
	_card = -1


## The chosen slots, in order. A copy.
func chosen() -> Array[int]:
	return _chosen.duplicate()


## The slot the left half describes.
func cursor() -> int:
	return _cursor


func is_on_start() -> bool:
	return _on_start


## The line shown while a choice is being refused, else "".
func refusal() -> String:
	return _refusal if _refuse_t < REFUSE_TIME else ""


## The spell whose window is open, or {}.
func card_spell() -> Dictionary:
	return _spell_list()[_card] if _card != -1 else {}


## Takes one input event, with mouse positions in screen pixels; `canvas_scale` is
## `ArcPixelDraw.scale_for` of the view. True when the event was used.
func handle_input(event: InputEvent, canvas_scale: int) -> bool:
	if not visible or _monsters.is_empty():
		return false
	_pointer = _canvas_point(event as InputEventMouse, canvas_scale) if event is InputEventMouse else StatusTip.NOWHERE
	if _card != -1:
		var used := _card_input(event, canvas_scale)
		if used or _card != -1:
			return used
	if event is InputEventMouse:
		var point := _canvas_point(event as InputEventMouse, canvas_scale)
		var slot := slot_at(point)
		var over_start := start_rect().has_point(point)
		if event is InputEventMouseMotion:
			if slot != -1:
				_point_at(slot)
			elif over_start:
				_focus_start()
			return slot != -1 or over_start
		var button := event as InputEventMouseButton
		if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
			return false
		var spell := spell_at(point)
		if spell != -1:
			_open_card(spell)
			return true
		if slot != -1:
			_point_at(slot)
			_toggle()
		elif over_start:
			_focus_start()
			_start()
		return slot != -1 or over_start
	if event.is_action_pressed("ui_left", true):
		_move(-1, 0)
	elif event.is_action_pressed("ui_right", true):
		_move(1, 0)
	elif event.is_action_pressed("ui_up", true):
		_move(0, -1)
	elif event.is_action_pressed("ui_down", true):
		_move(0, 1)
	elif event.is_action_pressed("ui_accept"):
		if _on_start:
			_start()
		else:
			_toggle()
	else:
		return false
	return true


## Input while the spell's window is open. A click or Esc that closes it is used
## up; a key press closes it and goes on to do what it does.
func _card_input(event: InputEvent, canvas_scale: int) -> bool:
	if event is InputEventMouseMotion:
		return true
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed:
			return false
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_close_card()
			return true
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		var point := _canvas_point(button, canvas_scale)
		var spell := spell_at(point)
		if spell != -1 and spell != _card:
			_open_card(spell)
		elif not card_rect().has_point(point):
			_close_card()
		return true
	if event.is_action_pressed("ui_cancel"):
		_close_card()
		return true
	if event.is_pressed() and not event.is_echo():
		_close_card()
	return false


static func _canvas_point(event: InputEventMouse, canvas_scale: int) -> Vector2i:
	return Vector2i((event.position / float(canvas_scale)).floor())


## Moves by whole cells and stops at the edges. Down from the last row reaches
## Start, and up from Start returns to the cell it came from.
func _move(dx: int, dy: int) -> void:
	if _on_start:
		if dy < 0:
			_point_at(_cursor)
		return
	var col := _cursor % COLUMNS
	var row := _cursor / COLUMNS
	var last_row := (_monsters.size() - 1) / COLUMNS
	if dy > 0 and row == last_row:
		_focus_start()
		return
	var next := clampi(row + dy, 0, last_row) * COLUMNS + clampi(col + dx, 0, COLUMNS - 1)
	if next >= _monsters.size():
		next = _monsters.size() - 1
	_point_at(next)


func _point_at(slot: int) -> void:
	_on_start = false
	if slot != _cursor:
		_cursor = slot
		_fade_t = 0.0
		_scroll_t = 0.0
		_card = -1
	queue_redraw()


func _focus_start() -> void:
	_on_start = true
	queue_redraw()


func _toggle() -> void:
	if _chosen.has(_cursor):
		_chosen.erase(_cursor)
	elif _chosen.size() >= _limit:
		_refuse(WORD_FULL)
		return
	else:
		_chosen.append(_cursor)
	_refuse_t = REFUSE_TIME
	queue_redraw()


func _start() -> void:
	if _chosen.is_empty():
		_refuse(WORD_EMPTY)
		return
	confirmed.emit(_chosen.duplicate())


func _refuse(reason: String) -> void:
	_refusal = reason
	_refuse_t = 0.0
	queue_redraw()


func _open_card(index: int) -> void:
	_card = index
	_card_t = 0.0
	queue_redraw()


func _close_card() -> void:
	_card = -1
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_scroll_t += delta
	_card_t += delta
	_fade_t = minf(FADE, _fade_t + delta)
	_refuse_t = minf(REFUSE_TIME, _refuse_t + delta)
	queue_redraw()
	_card_layer.queue_redraw()
	_tip.look(_card_painter.statuses if _card != -1 else [], _pointer, Vector2i(size), delta)


# --- Layout -------------------------------------------------------------------


func block_rect() -> Rect2i:
	return Rect2i((Vector2i(size) - BLOCK) / 2, BLOCK)


func plate_rect() -> Rect2i:
	return Rect2i(block_rect().position, Vector2i(LEFT_W, PLATE_H))


func stats_rect() -> Rect2i:
	var plate := plate_rect()
	return Rect2i(plate.position.x, plate.end.y - FRAME_BORDER, STATS_W, PANE_H)


func spells_rect() -> Rect2i:
	var stats := stats_rect()
	return Rect2i(stats.end.x - FRAME_BORDER, stats.position.y, SPELLS_W, PANE_H)


func pool_rect() -> Rect2i:
	var block := block_rect()
	return Rect2i(block.end.x - RIGHT_W, block.position.y, RIGHT_W, BLOCK.y)


func cell_rect(slot: int) -> Rect2i:
	var inner := pool_rect().grow(-(FRAME_BORDER + PAD))
	return Rect2i(inner.position.x + slot % COLUMNS * CELL_W,
		inner.position.y + HEADER_H + slot / COLUMNS * CELL_H, CELL_W, CELL_H)


func start_rect() -> Rect2i:
	var inner := pool_rect().grow(-(FRAME_BORDER + PAD))
	return Rect2i(inner.position.x, inner.end.y - START_H, inner.size.x, START_H)


## The slot under a canvas point, or -1.
func slot_at(point: Vector2i) -> int:
	for slot in _monsters.size():
		if cell_rect(slot).has_point(point):
			return slot
	return -1


## The described monster's spells, in list order, passives left out.
func _spell_list() -> Array:
	var out: Array = []
	if _monsters.is_empty():
		return out
	for spell_set: Dictionary in _monsters[_cursor]["sets"]:
		out.append_array(spell_set["spells"])
	return out


## The spell list's lines, top to bottom: `{"kind", "y"}` plus `element` for a
## set's heading, `spell` and `index` for a spell, `value` for a passive. Kinds
## are "set", "spell", "passives" (the heading) and "passive".
func _spell_lines() -> Array:
	var out: Array = []
	var window := spells_rect()
	var monster: Dictionary = _monsters[_cursor]
	var sets: Array = monster["sets"]
	var passives: Array = monster["passives"]
	var pitch := _spell_pitch()
	var y := window.position.y + FRAME_BORDER + 3
	var index := 0
	for spell_set: Dictionary in sets:
		out.append({"kind": "set", "y": y, "element": str(spell_set["element"])})
		y += pitch
		for spell: Dictionary in spell_set["spells"]:
			out.append({"kind": "spell", "y": y, "spell": spell, "index": index})
			index += 1
			y += pitch
		y += SET_GAP
	if passives.is_empty():
		return out
	out.append({"kind": "passives", "y": y})
	y += pitch
	for passive in passives:
		out.append({"kind": "passive", "y": y, "value": str(passive)})
		y += pitch
	return out


## Line pitch of the spell list: as roomy as the described monster's list allows.
func _spell_pitch() -> int:
	var monster: Dictionary = _monsters[_cursor]
	var sets: Array = monster["sets"]
	var passives: Array = monster["passives"]
	var rows := 0
	for spell_set: Dictionary in sets:
		rows += 1 + (spell_set["spells"] as Array).size()
	var groups := sets.size()
	if not passives.is_empty():
		rows += 1 + passives.size()
		groups += 1
	var room := spells_rect().size.y - FRAME_BORDER * 2 - 5 - SET_GAP * (groups - 1)
	return clampi(room / maxi(1, rows), SPELL_PITCH_MIN, SPELL_PITCH_MAX)


## Where a click picks spell `index`, and where its selection bar is drawn: the
## list's whole inside width, one line tall.
func spell_rect(index: int) -> Rect2i:
	var window := spells_rect()
	for line: Dictionary in _spell_lines():
		if line["kind"] == "spell" and int(line["index"]) == index:
			return Rect2i(window.position.x + FRAME_BORDER + 1, int(line["y"]) - 1,
				window.size.x - FRAME_BORDER * 2 - 2, _spell_pitch())
	return Rect2i()


## The spell under a canvas point, as an index into the list, or -1.
func spell_at(point: Vector2i) -> int:
	if _monsters.is_empty():
		return -1
	for index in _spell_list().size():
		if spell_rect(index).has_point(point):
			return index
	return -1


## The spell's window: joined to the spell list's right border, its first line
## level with the spell, moved up as far as it must to keep the screen margin.
## An empty rect when it is closed.
func card_rect() -> Rect2i:
	if _card == -1:
		return Rect2i()
	var panes := card_panes()
	return panes[0].merge(panes[1])


## Its two panes: the details, and the area under them.
func card_panes() -> Array[Rect2i]:
	var safe := Rect2i(Vector2i.ZERO, Vector2i(size)).grow(-SCREEN_MARGIN)
	var at := Vector2i(mini(spells_rect().end.x - FRAME_BORDER, safe.end.x - CARD_W), 0)
	var panes := Details.select_panes(card_spell(), at, CARD_W)
	var y := clampi(spell_rect(_card).position.y + 1 - FRAME_BORDER - Details.TOP, safe.position.y,
		safe.end.y - panes[0].merge(panes[1]).size.y)
	return Details.select_panes(card_spell(), Vector2i(at.x, y), CARD_W)


## The light blue outlines on the chosen monsters: `{"slot", "rect", "tint"}`.
## The drawing reads this list too.
func chosen_marks() -> Array:
	var out: Array = []
	for slot in _chosen:
		out.append({"slot": slot, "rect": cell_rect(slot), "tint": MARK_FILL})
	return out


## Everything written on the screen right now, and the cubes and icons beside
## it, as `FormationPainter.gd` items. The drawing and the probe both read this
## list, so what is checked is what is drawn. An item with `card` belongs to the
## spell's window; one with `fades` fades in when the monster changes.
func items() -> Array:
	var out: Array = []
	if _monsters.is_empty():
		return out
	var monster: Dictionary = _monsters[_cursor]
	_plate_items(out, monster)
	_stat_items(out, monster)
	_spell_items(out)
	_pool_items(out)
	if _card != -1:
		for item: Dictionary in Details.items(card_spell(), card_panes(), Details.Place.SELECT, _card_t):
			item["card"] = true
			out.append(item)
	return out


func _plate_items(out: Array, monster: Dictionary) -> void:
	var window := plate_rect()
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var y := window.position.y + FRAME_BORDER + 3
	var level := "Lv %d" % int(monster["level"])
	_text_item(out, window, Vector2i(x, y), level, INK, TERMINAL, TERMINAL_SIZE)
	x += text_width(level) + 12
	for element in monster["elements"]:
		_cube_item(out, window, Vector2i(x, y), [str(element)], 0)
		var code := SpellWindow.ElementCode.code(str(element))
		_text_item(out, window, Vector2i(x + Details.NAME_X, y), code, SOFT, TERMINAL, TERMINAL_SIZE)
		x += Details.NAME_X + text_width(code) + 9
	x = window.position.x + FRAME_BORDER + TEXT_PAD
	_text_item(out, window, Vector2i(x, y + 18), "HP", SOFT, TERMINAL, TERMINAL_SIZE)
	_text_item(out, window, Vector2i(x + 24, y + 18), str(monster["hp"]), INK, TERMINAL, TERMINAL_SIZE)
	var portrait_x := window.end.x - FRAME_BORDER - PORTRAIT_W
	_text_item(out, window, Vector2i(x, y + 39), str(monster["monster"]), INK, name_font, name_font_size,
		{"room": portrait_x - TEXT_PAD - x})


func _stat_items(out: Array, monster: Dictionary) -> void:
	var window := stats_rect()
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var right := window.end.x - FRAME_BORDER - TEXT_PAD
	var top := window.position.y + FRAME_BORDER + 3
	var column_w := (right - x - STAT_COLUMN_GAP * (STAT_COLUMNS - 1)) / STAT_COLUMNS
	for place in STAT_KEYS.size():
		var key: String = STAT_KEYS[place]
		if key == "":
			continue
		var at := Vector2i(x + place % STAT_COLUMNS * (column_w + STAT_COLUMN_GAP), top + place / STAT_COLUMNS * STAT_LINE)
		_text_item(out, window, at, STAT_WORDS[key], SOFT, TERMINAL, TERMINAL_SIZE)
		var value := str(monster[key])
		_text_item(out, window, Vector2i(at.x + column_w - text_width(value), at.y), value, INK, TERMINAL,
			TERMINAL_SIZE)
	var y := _stats_floor() + 5
	for key in ["race", "family"]:
		_text_item(out, window, Vector2i(x, y), str(key).capitalize(), DIM, name_font, name_font_size,
			{"room": right - x})
		y += LINE
		_text_item(out, window, Vector2i(x, y), str(monster[key]), INK, name_font, name_font_size,
			{"room": right - x})
		y += LINE + 4


## The bottom of the stat places, where the rule under them is drawn.
func _stats_floor() -> int:
	var rows := ceili(float(STAT_KEYS.size()) / STAT_COLUMNS)
	return stats_rect().position.y + FRAME_BORDER + 3 + rows * STAT_LINE + 1


func _spell_items(out: Array) -> void:
	var window := spells_rect()
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var right := window.end.x - FRAME_BORDER - TEXT_PAD
	for line: Dictionary in _spell_lines():
		var y := int(line["y"])
		match str(line["kind"]):
			"set":
				var element := str(line["element"])
				_cube_item(out, window, Vector2i(x, y), [element], 0)
				_text_item(out, window, Vector2i(x + Details.NAME_X, y), element.capitalize(), DIM, name_font, name_font_size,
					{"room": right - x - Details.NAME_X})
			"spell":
				var spell: Dictionary = line["spell"]
				var cubes_x := right - SpellWindow.CLUSTER_W
				var cubes: Array = SpellWindow.CLUSTER_LAYOUT[maxi(1, SpellWindow.pip_count(int(spell["level"])))]
				_text_item(out, window, Vector2i(x, y), str(spell["name"]), INK, name_font, name_font_size,
					{"room": cubes_x + cubes[0].x - NAME_GAP - x})
				_cube_item(out, window, Vector2i(cubes_x, y), spell["elements"], int(spell["level"]), true)
			"passives":
				_text_item(out, window, Vector2i(x, y), WORD_PASSIVES, DIM, name_font, name_font_size,
					{"room": right - x})
			"passive":
				_text_item(out, window, Vector2i(x, y), str(line["value"]), INK, name_font, name_font_size,
					{"room": right - x})


func _pool_items(out: Array) -> void:
	var window := pool_rect()
	var inner := window.grow(-(FRAME_BORDER + PAD))
	var refusing := refusal() != ""
	_text_item(out, window, inner.position + Vector2i(2, 0), refusal() if refusing else WORD_TEAM,
		REFUSED if refusing else SOFT, name_font, name_font_size, {"fades": false})
	var count := "%d/%d" % [_chosen.size(), _limit]
	var shake := 0
	if _refuse_t < TREMBLE_TIME:
		shake = roundi(sin(_refuse_t * TAU * TREMBLE_HZ) * TREMBLE_PIXELS * (1.0 - _refuse_t / TREMBLE_TIME))
	_text_item(out, window, Vector2i(inner.end.x - 4 - text_width(count) + shake, inner.position.y),
		count, REFUSED if refusing else INK, TERMINAL, TERMINAL_SIZE, {"fades": false})
	var start := start_rect()
	_text_item(out, window, Vector2i(start.position.x + (start.size.x - text_width(WORD_START)) / 2,
		start.position.y + 3), WORD_START, DIM if _chosen.is_empty() else INK, TERMINAL, TERMINAL_SIZE,
		{"fades": false})


## A text item. `options` may hold `room` (the width it may take: a longer text
## is cut, then scrolls) and `fades` (default true).
func _text_item(out: Array, window: Rect2i, at: Vector2i, value: String, color: Color, font: Font,
		font_size: int, options: Dictionary = {}) -> void:
	var item := Painter.text_item(window, at, value, color, font, font_size, _scroll_t, options)
	item.merge({"fades": true, "card": false})
	out.append(item)


## A lit cube for a bare element, or with `is_spell` the cubes a spell's Level
## calls for. They are centred on the capitals of the text line whose top is `at`.
func _cube_item(out: Array, window: Rect2i, at: Vector2i, elements: Array, level: int,
		is_spell: bool = false) -> void:
	var options := {"fades": true, "card": false}
	out.append(Painter.cluster_item(window, at, elements, level, options) if is_spell
		else Painter.cubes_item(window, at, elements, SpellWindow.TAB_CUBE_STEP, Painter.Icons.SOLID, options))


# --- Drawing ------------------------------------------------------------------


func _draw() -> void:
	_painter.begin()
	# The frame's outermost two pixels are round corners: what is there stays.
	var under := card_rect().grow(-2) if _card != -1 else Rect2i()
	_hole.set_shader_parameter("hole", Vector4(under.position.x, under.position.y, under.size.x, under.size.y))
	if _monsters.is_empty():
		return
	for window: Rect2i in [stats_rect(), spells_rect(), plate_rect(), pool_rect()]:
		frame(window)
	var fade := _fade_t / FADE
	_draw_portrait(fade)
	var plate := plate_rect()
	fill(Rect2i(plate.position.x + FRAME_BORDER + TEXT_PAD, plate.position.y + 41,
		plate.size.x - FRAME_BORDER * 2 - TEXT_PAD * 3 - PORTRAIT_W, 1), RULE)
	var stats := stats_rect()
	fill(Rect2i(stats.position.x + FRAME_BORDER + TEXT_PAD, _stats_floor(),
		STATS_W - (FRAME_BORDER + TEXT_PAD) * 2, 1), RULE)
	if _card != -1:
		_highlight(spell_rect(_card))
	for slot in _monsters.size():
		_draw_cell(slot)
	for mark: Dictionary in chosen_marks():
		_outline(mark["rect"], mark["tint"])
	if _on_start:
		_highlight(start_rect())
	for item: Dictionary in items():
		if not bool(item["card"]):
			_painter.paint(item, fade if bool(item["fades"]) else 1.0)


## The spell's window, on its own layer above the screen's hole.
func _draw_card() -> void:
	_card_painter.begin()
	if _card == -1 or _monsters.is_empty():
		return
	for pane in card_panes():
		_card_painter.frame(pane)
	for item: Dictionary in items():
		if bool(item["card"]):
			_card_painter.paint(item, clampf(_card_t / Details.FADE, 0.0, 1.0))


func _draw_cell(slot: int) -> void:
	var cell := cell_rect(slot)
	if slot == _cursor and not _on_start:
		# Inside a chosen cell's outline, so its square corners do not show past
		# the outline's round ones.
		_highlight(cell.grow(-2) if _chosen.has(slot) else cell)
	elif _chosen.has(slot):
		fill(cell.grow(-1), CHOSEN_FILL)
	var art := Vector2i(_sprites[slot].get_size())
	var bob := 1 if slot == _cursor and not _on_start and fmod(_clock * BOB_HZ, 1.0) >= 0.5 else 0
	draw_texture(_sprites[slot], Vector2(cell.position.x + (CELL_W - art.x) / 2, cell.end.y - 3 - art.y - bob))


## The window frame's border alone, tinted, over whatever is inside it.
func _outline(rect: Rect2i, tint: Color) -> void:
	if _outline_box == null:
		_outline_box = Painter.frame_style(false)
	_outline_box.modulate_color = tint
	draw_style_box(_outline_box, Rect2(rect))


## The sprite enlarged and cut at the chest, filling the plate's right end.
func _draw_portrait(fade: float) -> void:
	var inner := plate_rect().grow(-FRAME_BORDER)
	var box := Rect2i(inner.end.x - PORTRAIT_W, inner.position.y, PORTRAIT_W, inner.size.y)
	var art := Vector2i(_portraits[_cursor].get_size())
	var crop := Vector2i(mini(art.x, box.size.x / PORTRAIT_SCALE), mini(art.y, box.size.y / PORTRAIT_SCALE))
	var shown := crop * PORTRAIT_SCALE
	draw_texture_rect_region(_portraits[_cursor],
		Rect2(Vector2(box.position.x + (box.size.x - shown.x) / 2, box.end.y - shown.y), shown),
		Rect2(Vector2((art.x - crop.x) / 2, 0), crop), Color(Color.WHITE, fade))


## The action menu's selection bar, over any rect.
func _highlight(bar: Rect2i) -> void:
	fill(bar.grow(-1), Menu.HIGHLIGHT_FILL)
	fill(Rect2i(bar.position.x, bar.position.y, bar.size.x - 1, 1), Menu.HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x, bar.position.y, 1, bar.size.y - 1), Menu.HIGHLIGHT_LIGHT)
	fill(Rect2i(bar.position.x + 1, bar.end.y - 1, bar.size.x - 1, 1), Menu.HIGHLIGHT_DARK)
	fill(Rect2i(bar.end.x - 1, bar.position.y + 1, 1, bar.size.y - 1), Menu.HIGHLIGHT_DARK)


static func _load_image(path: String) -> Image:
	var texture := load(path) as Texture2D
	var image := texture.get_image() if texture != null else null
	if image == null:
		image = Image.load_from_file(path)
	if image.is_compressed():
		image.decompress()
	return image


## The opaque part of `region`.
static func _used_art(image: Image, region: Rect2i) -> Image:
	var cell := image.get_region(region)
	var used := cell.get_used_rect()
	return cell.get_region(used) if used.size != Vector2i.ZERO else cell


## Shrunk with nearest-neighbour to a SPRITE_BOX square when bigger, as the
## arena does it, so a monster looks the same here and on its tile.
static func _fit(art: Image) -> Image:
	var longest := maxi(art.get_width(), art.get_height())
	if longest <= SPRITE_BOX:
		return art
	var out := art.duplicate() as Image
	var ratio := float(SPRITE_BOX) / float(longest)
	out.resize(maxi(1, roundi(art.get_width() * ratio)), maxi(1, roundi(art.get_height() * ratio)),
		Image.INTERPOLATE_NEAREST)
	return out
