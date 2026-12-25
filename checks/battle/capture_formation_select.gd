## Renders the formation battle's team selection screen alone, over a flat
## backdrop, so its layout can be looked at without playing.
##
##   walker.png        Walker of the Woods, two sets and seven spells, nothing
##                     chosen; the long names rest cut
##   walker_scroll.png the same 1.5 s later: the long names scrolling
##   card.png          Walker's last spell clicked: its window beside the list
##   card_kraken.png   Kraken Summoner's area spell, with its shape
##   card_cat.png      Paper Cat's burning blow, with its status
##   snowzilla.png     Snowzilla, a short list and a passive, two chosen
##   healer.png        Healer Mage, the widest sprite
##   lilypad.png       Lilypad Tender, two short sets
##   bigua.png         Lesser Bigua, a 16-pixel stand-in sprite
##   team.png          a full team, the cursor on Start
##   refused.png       a fifth pick being refused
##   full_hd.png       the full team at 1920x1080, Walker's window open
##
## And in `fonts/`, Walker with his last spell's window open, once per
## candidate font for the words now set in Nogg Herald (names, spell names,
## race, family, headings), plus `sheet.png` putting them side by side, each
## labelled with its font file and size. The screen's own font does not change;
## see FONTS for why each one is there and at that size.
##
## Images land in `battle_output/formation_select/` (gitignored). Needs a
## renderer, so it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_select.gd

extends SceneTree

const PoolScript = preload("res://battle/formation/FormationPool.gd")
const SelectScript = preload("res://battle/formation/FormationTeamSelect.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Canvas = preload("res://battle/formation/FormationCanvas.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const OUT_DIR := "res://battle_output/formation_select"
const FONT_DIR := "res://assets/Fonts/"
const VIEW := Vector2i(1280, 720)
const VIEW_HD := Vector2i(1920, 1080)
## The sheet's tiles are drawn at x2, where a 427-wide canvas is 854 pixels.
const VIEW_SHEET := Vector2i(854, 480)
const SHEET_COLUMNS := 2
const SHEET_LABEL_H := 30
const SHEET_GAP := 10

## Candidate fonts: file and the one whole size at which every glyph lands on
## whole pixels (measured: no part-covered pixel in A-z), which is also the
## size closest to the screen's 13-pixel line. The first is the font in use.
const FONTS := [
	["NoggHerald_NoggHerald.res", 13],
	["NoggTerminal_NoggTerminal.res", 12],
	["animal-crossing-wild-world.ttf", 16],
	["basis33.ttf", 16],
	["advanced_pixel-7.ttf", 20],
	["xenotext.otf", 16],
	["MANASPC.TTF", 12],
	["SYNCHRONIZER_NBP.TTF", 8],
	["PressStart2P-Regular.ttf", 8],
	["shining-force-ii-small.otf", 8],
]

const WALKER := 0
const CAT := 2
const KRAKEN := 5

var _screen
var _monsters: Array = []
var _team_size := 0
var _viewport: SubViewport
var _host: SubViewportContainer


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR + "/fonts"))
	var pool = PoolScript.new()
	if not pool.load_file():
		quit(1)
		return
	_team_size = pool.team_size
	for slot in pool.size():
		_monsters.append(pool.info(slot))
	# Its own viewport, so a screen smaller than 1920x1080 does not cut the image.
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var back := ColorRect.new()
	back.color = Color8(52, 74, 58)
	back.size = VIEW_HD
	_viewport.add_child(back)
	_screen = SelectScript.new()
	_host = Canvas.build(_screen, VIEW)
	_viewport.add_child(_host)
	_resize(VIEW)

	_screen.open(_monsters, _team_size, [])
	await _save("walker")
	_screen._scroll_t = Marquee.HOLD + 1.0
	await _save("walker_scroll", 0.0)
	_screen.open(_monsters, _team_size, [])
	_click_spell(_last_spell())
	await _save("card")
	_screen.open(_monsters, _team_size, [KRAKEN])
	_click_spell(1)
	await _save("card_kraken")
	_screen.open(_monsters, _team_size, [CAT])
	_click_spell(1)
	await _save("card_cat")
	_screen.open(_monsters, _team_size, [7, 1])
	await _save("snowzilla")
	_screen.open(_monsters, _team_size, [3])
	await _save("healer")
	_screen.open(_monsters, _team_size, [9])
	await _save("lilypad")
	_screen.open(_monsters, _team_size, [1, 5, 8])
	await _save("bigua")
	_screen.open(_monsters, _team_size, pool.default_team)
	for step in 3:
		_press("ui_down")
	await _save("team")
	_press("ui_up")
	_press("ui_accept")
	await _save("refused", 0.14)
	_resize(VIEW_HD)
	_screen.open(_monsters, _team_size, pool.default_team)
	_click_spell(1)
	await _save("full_hd")

	var tiles: Array = []
	for candidate: Array in FONTS:
		var font := _candidate(str(candidate[0]))
		_screen.name_font = font
		_screen.name_font_size = int(candidate[1])
		var label := "%s  %d" % [candidate[0], candidate[1]]
		_resize(VIEW)
		await _font_shot("fonts/%s" % str(candidate[0]).get_basename())
		_resize(VIEW_SHEET)
		await _font_shot("")
		var shot := _viewport.get_texture().get_image()
		var block: Rect2i = _screen.block_rect()
		var crop := shot.get_region(Rect2i(block.position * 2, block.size * 2))
		tiles.append({"image": crop, "label": label})
	await _save_sheet(tiles)
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


## Walker with his last spell's window open, the long names resting cut.
func _font_shot(file_name: String) -> void:
	_screen.open(_monsters, _team_size, [WALKER])
	_click_spell(_last_spell())
	if file_name != "":
		await _save(file_name)
	else:
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw


## A font file as the screen would set it: a bitmap face as baked, an outline
## face without smoothing or sub-pixel placement, so it keeps its pixel grid.
func _candidate(file_name: String) -> Font:
	if file_name.get_extension() == "res":
		return load(FONT_DIR + file_name) as Font
	var font := FontFile.new()
	font.data = FileAccess.get_file_as_bytes(FONT_DIR + file_name)
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.oversampling = 1.0
	font.generate_mipmaps = false
	# MANASPC joins "..." into one blank ligature, so the cut texts lost their
	# dots; ligatures are off for every outline face alike.
	var plain := FontVariation.new()
	plain.base_font = font
	plain.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
	return plain


func _last_spell() -> int:
	return _screen._spell_list().size() - 1


func _resize(view: Vector2i) -> void:
	_viewport.size = view
	Canvas.fit(_host, view)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_screen.handle_input(event, 1)


## A left click on spell `index`, through the screen's own input.
func _click_spell(index: int) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2((_screen.spell_rect(index) as Rect2i).get_center())
	_screen.handle_input(event, 1)


## Waits out the left half's fade unless told otherwise.
func _save(file_name: String, seconds: float = 0.25) -> void:
	if seconds > 0.0:
		await create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), file_name])


func _save_sheet(tiles: Array) -> void:
	var tile_size: Vector2i = (tiles[0]["image"] as Image).get_size()
	var rows := ceili(float(tiles.size()) / SHEET_COLUMNS)
	var cell := tile_size + Vector2i(SHEET_GAP, SHEET_LABEL_H + SHEET_GAP)
	var sheet_size := Vector2i(SHEET_COLUMNS * cell.x + SHEET_GAP, rows * cell.y + SHEET_GAP)
	var sheet := SubViewport.new()
	sheet.size = sheet_size
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sheet.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(sheet)
	var canvas := SheetCanvas.new()
	canvas.size = sheet_size
	for index in tiles.size():
		var at := Vector2i(SHEET_GAP + index % SHEET_COLUMNS * cell.x, SHEET_GAP + index / SHEET_COLUMNS * cell.y)
		canvas.tiles.append({"texture": ImageTexture.create_from_image(tiles[index]["image"]),
			"at": at, "label": tiles[index]["label"]})
	sheet.add_child(canvas)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	sheet.get_texture().get_image().save_png("%s/fonts/sheet.png" % ProjectSettings.globalize_path(OUT_DIR))
	sheet.queue_free()


## Draws the sheet: each tile under its label, in the game's terminal face.
class SheetCanvas:
	extends Control

	var tiles: Array = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color8(24, 28, 30))
		for tile: Dictionary in tiles:
			var at: Vector2i = tile["at"]
			draw_string(PixelDraw.TERMINAL, Vector2(at.x, at.y + 20), tile["label"], HORIZONTAL_ALIGNMENT_LEFT, -1,
				PixelDraw.TERMINAL_SIZE * 2, Color.WHITE)
			draw_texture(tile["texture"], Vector2(at.x, at.y + SHEET_LABEL_H))
