## The team selection screen that opens a formation battle: the owned monsters
## in a grid on the right, the one under the cursor described on the left.
##
## Left half, arranged like a status screen: a plate across the top (Level,
## elements, HP, name, portrait) and two panes under it, the stats with race,
## family and archetype, and the spells by element set with the passives last.
## The three share their borders, like the action window and its ledger. Right
## half: four columns of sprites, the pick order on every chosen monster, the
## count, and Start.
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

const INK := Menu.INK
const DIM := Menu.DIM
const SHADOW := Menu.SHADOW
const SOFT := SpellWindow.SOFT
const REFUSED := Color8(255, 115, 99)
const RULE := Color8(60, 66, 68)
const CHOSEN_FILL := Color8(30, 42, 52)
const MARK_FILL := Color8(110, 170, 255)

const COLUMNS := 4
const CELL_W := 36
const CELL_H := 48
## A sprite is drawn at its own pixel size, shrunk only when it is bigger than
## this, as on the arena.
const SPRITE_BOX := 32
const PAD := 3
const GAP := 3

## The whole screen: the 427x240 canvas less its margins.
const BLOCK := Vector2i(411, 224)
const RIGHT_W := (FRAME_BORDER + PAD) * 2 + COLUMNS * CELL_W
const LEFT_W := BLOCK.x - GAP - RIGHT_W
## The longest spell name is 130 wide and needs its cube cluster beside it.
const SPELLS_W := 164
const STATS_W := LEFT_W - SPELLS_W + FRAME_BORDER
const PLATE_H := 69
const PANE_H := BLOCK.y - PLATE_H + FRAME_BORDER
const TEXT_PAD := 4
## Wide enough for the widest sprite (47) at the portrait's scale, so only the
## height is ever cut.
const PORTRAIT_W := 94
const PORTRAIT_SCALE := 2

const LINE := 13
const SPELL_PITCH_MAX := 14
const SPELL_PITCH_MIN := 12
const SET_GAP := 4
const START_H := 18
const HEADER_H := 17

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
		_sprites.append(ImageTexture.create_from_image(_fit(art)))
	_chosen.clear()
	for slot in chosen:
		_chosen.append(int(slot))
	_cursor = _chosen[0] if not _chosen.is_empty() else 0
	_on_start = false
	_refuse_t = REFUSE_TIME
	_fade_t = FADE
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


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


## Takes one input event, with mouse positions in screen pixels; `canvas_scale` is
## `ArcPixelDraw.scale_for` of the view. True when the event was used.
func handle_input(event: InputEvent, canvas_scale: int) -> bool:
	if not visible or _monsters.is_empty():
		return false
	if event is InputEventMouse:
		var point := Vector2i(((event as InputEventMouse).position / float(canvas_scale)).floor())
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


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_fade_t = minf(FADE, _fade_t + delta)
	_refuse_t = minf(REFUSE_TIME, _refuse_t + delta)
	queue_redraw()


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


## Everything written on the screen right now, and the cubes beside it. The
## drawing and the probe both read this list, so what is checked is what is
## drawn. Each item has `window` (the pane it belongs to) and `rect`; a text has
## `text`, `color` and `font`, a cube group `cubes` (see `_cube_item`).
func items() -> Array:
	var out: Array = []
	if _monsters.is_empty():
		return out
	var monster: Dictionary = _monsters[_cursor]
	_plate_items(out, monster)
	_stat_items(out, monster)
	_spell_items(out, monster)
	_pool_items(out)
	return out


func _plate_items(out: Array, monster: Dictionary) -> void:
	var window := plate_rect()
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var y := window.position.y + FRAME_BORDER + 3
	var level := "Lv %d" % int(monster["level"])
	_text_item(out, window, Vector2i(x, y), level, INK, TERMINAL)
	x += text_width(level) + 12
	for element in monster["elements"]:
		_cube_item(out, window, Vector2i(x, y + 3), [str(element)], 0)
		var code := SpellWindow.ElementCode.code(str(element))
		_text_item(out, window, Vector2i(x + 11, y), code, SOFT, TERMINAL)
		x += 11 + text_width(code) + 9
	x = window.position.x + FRAME_BORDER + TEXT_PAD
	_text_item(out, window, Vector2i(x, y + 18), "HP", SOFT, TERMINAL)
	_text_item(out, window, Vector2i(x + 24, y + 18), str(monster["hp"]), INK, TERMINAL)
	_text_item(out, window, Vector2i(x, y + 39), str(monster["monster"]), INK, HERALD)


func _stat_items(out: Array, monster: Dictionary) -> void:
	var window := stats_rect()
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var right := window.end.x - FRAME_BORDER - TEXT_PAD
	var y := window.position.y + FRAME_BORDER + 3
	for key in ["atk", "def", "spd", "luck"]:
		_text_item(out, window, Vector2i(x, y), str(key).to_upper(), SOFT, TERMINAL)
		var value := str(monster[key])
		_text_item(out, window, Vector2i(right - text_width(value), y), value, INK, TERMINAL)
		y += LINE
	y += 6
	for key in ["race", "family", "archetype"]:
		_text_item(out, window, Vector2i(x, y), str(key).capitalize(), DIM, HERALD)
		y += 11
		var value := str(monster[key])
		if key == "archetype" and value == value.to_lower():
			value = value.capitalize()
		for line in _wrap(value, right - x):
			_text_item(out, window, Vector2i(x, y), line, INK, HERALD)
			y += 11
		y += 4


func _spell_items(out: Array, monster: Dictionary) -> void:
	var window := spells_rect()
	var sets: Array = monster["sets"]
	var passives: Array = monster["passives"]
	var rows := 0
	for spell_set: Dictionary in sets:
		rows += 1 + (spell_set["spells"] as Array).size()
	var groups := sets.size()
	if not passives.is_empty():
		rows += 1 + passives.size()
		groups += 1
	var room := window.size.y - FRAME_BORDER * 2 - 5 - SET_GAP * (groups - 1)
	var pitch := clampi(room / maxi(1, rows), SPELL_PITCH_MIN, SPELL_PITCH_MAX)
	var x := window.position.x + FRAME_BORDER + TEXT_PAD
	var right := window.end.x - FRAME_BORDER - TEXT_PAD
	var y := window.position.y + FRAME_BORDER + 3
	for spell_set: Dictionary in sets:
		var element := str(spell_set["element"])
		_cube_item(out, window, Vector2i(x, y + 3), [element], 0)
		_text_item(out, window, Vector2i(x + 11, y), element.capitalize(), DIM, HERALD)
		y += pitch
		for spell: Dictionary in spell_set["spells"]:
			_text_item(out, window, Vector2i(x, y), str(spell["name"]), INK, HERALD)
			_cube_item(out, window, Vector2i(right - SpellWindow.CLUSTER_W, y), spell["elements"],
				int(spell["level"]), true)
			y += pitch
		y += SET_GAP
	if passives.is_empty():
		return
	_text_item(out, window, Vector2i(x, y), WORD_PASSIVES, DIM, HERALD)
	y += pitch
	for passive in passives:
		_text_item(out, window, Vector2i(x, y), str(passive), INK, HERALD)
		y += pitch


func _pool_items(out: Array) -> void:
	var window := pool_rect()
	var inner := window.grow(-(FRAME_BORDER + PAD))
	var refusing := refusal() != ""
	_text_item(out, window, inner.position + Vector2i(2, 0), refusal() if refusing else WORD_TEAM,
		REFUSED if refusing else SOFT, HERALD, false)
	var count := "%d/%d" % [_chosen.size(), _limit]
	var shake := 0
	if _refuse_t < TREMBLE_TIME:
		shake = roundi(sin(_refuse_t * TAU * TREMBLE_HZ) * TREMBLE_PIXELS * (1.0 - _refuse_t / TREMBLE_TIME))
	_text_item(out, window, Vector2i(inner.end.x - 4 - text_width(count) + shake, inner.position.y),
		count, REFUSED if refusing else INK, TERMINAL, false)
	var start := start_rect()
	_text_item(out, window, Vector2i(start.position.x + (start.size.x - text_width(WORD_START)) / 2,
		start.position.y + 3), WORD_START, DIM if _chosen.is_empty() else INK, TERMINAL, false)


func _text_item(out: Array, window: Rect2i, at: Vector2i, value: String, color: Color, font: Font,
		fades: bool = true) -> void:
	var font_size := HERALD_SIZE if font == HERALD else TERMINAL_SIZE
	out.append({"window": window, "text": value, "color": color, "font": font, "fades": fades,
		"rect": Rect2i(at, Vector2i(text_width(value, font, font_size), int(font.get_height(font_size))))})


## A lit cube for a bare element, or with `is_spell` the cubes a spell's Level
## calls for, as the action window draws them: one to three for Levels II to IV,
## one hollow cube for Level I and none.
func _cube_item(out: Array, window: Rect2i, at: Vector2i, elements: Array, level: int,
		is_spell: bool = false) -> void:
	var rect := Rect2i(at, Vector2i.ONE * SpellWindow.CUBE_SIZE)
	if is_spell:
		var layout: Array = SpellWindow.CLUSTER_LAYOUT[maxi(1, SpellWindow.pip_count(level))]
		rect = Rect2i(at + layout[0], rect.size)
		for offset: Vector2i in layout:
			rect = rect.merge(Rect2i(at + offset, Vector2i.ONE * SpellWindow.CUBE_SIZE))
	out.append({"window": window, "cubes": elements, "level": level, "spell": is_spell, "at": at,
		"rect": rect, "fades": true})


## Breaks at spaces to fit `width`; a single longer word is left whole.
func _wrap(value: String, width: int) -> Array[String]:
	var lines: Array[String] = []
	for word in value.split(" ", false):
		if not lines.is_empty() and text_width(lines[-1] + " " + word, HERALD, HERALD_SIZE) <= width:
			lines[-1] += " " + word
		else:
			lines.append(word)
	return lines


# --- Drawing ------------------------------------------------------------------


func _draw() -> void:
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
	fill(Rect2i(stats.position.x + FRAME_BORDER + TEXT_PAD,
		stats.position.y + FRAME_BORDER + 3 + LINE * 4 + 2, STATS_W - (FRAME_BORDER + TEXT_PAD) * 2, 1), RULE)
	for slot in _monsters.size():
		_draw_cell(slot)
	if _on_start:
		_highlight(start_rect())
	for item: Dictionary in items():
		var alpha := fade if bool(item["fades"]) else 1.0
		if item.has("text"):
			var font: Font = item["font"]
			text((item["rect"] as Rect2i).position, item["text"], Color(item["color"], alpha),
				Color(SHADOW, alpha), font, HERALD_SIZE if font == HERALD else TERMINAL_SIZE)
		else:
			_draw_cubes(item, alpha)


func _draw_cell(slot: int) -> void:
	var cell := cell_rect(slot)
	var order := _chosen.find(slot)
	if slot == _cursor and not _on_start:
		_highlight(cell)
	elif order != -1:
		fill(cell.grow(-1), CHOSEN_FILL)
	var art := Vector2i(_sprites[slot].get_size())
	var bob := 1 if slot == _cursor and not _on_start and fmod(_clock * BOB_HZ, 1.0) >= 0.5 else 0
	draw_texture(_sprites[slot], Vector2(cell.position.x + (CELL_W - art.x) / 2, cell.end.y - 3 - art.y - bob))
	if order != -1:
		var mark := Rect2i(cell.position + Vector2i(2, 2), Vector2i(11, 11))
		fill(mark, SHADOW)
		fill(mark.grow(-1), MARK_FILL)
		text(mark.position + Vector2i(2, 0), str(order + 1), SHADOW, Color.TRANSPARENT)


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


func _draw_cubes(item: Dictionary, alpha: float) -> void:
	var elements: Array = item["cubes"]
	var count := SpellWindow.pip_count(int(item["level"]))
	if not bool(item["spell"]):
		_tile(item["at"], elements[0], SpellWindow.ROW_CUBE, alpha)
	elif count == 0:
		_tile(item["at"] + SpellWindow.CLUSTER_LAYOUT[1][0], elements[0], SpellWindow.ROW_HOLLOW, alpha)
	else:
		for k in count:
			_tile(item["at"] + SpellWindow.CLUSTER_LAYOUT[count][k], elements[k % elements.size()],
				SpellWindow.ROW_CUBE, alpha)


func _tile(at: Vector2i, element: String, row: int, alpha: float) -> void:
	var col := SpellWindow.CUBE_TILES.find(element.to_lower())
	if col == -1:
		col = SpellWindow.CUBE_TILES.find("none")
	var tile := Vector2.ONE * SpellWindow.CUBE_SIZE
	draw_texture_rect_region(SpellWindow.ICONS, Rect2(at, tile),
		Rect2(Vector2(col, row) * SpellWindow.ICON_CELL, tile), Color(Color.WHITE, alpha))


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
