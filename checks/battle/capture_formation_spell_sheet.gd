## One picture of every spell the owned monsters know, and the basic actions, as
## both places show it: at the left the battle's spell window, at the right the
## window of the team selection screen (none for a basic action, which that screen
## does not list). Look at it after changing how spells are described.
##
## Writes `battle_output/formation_spell_sheet/sheet.png` (gitignored), and
## `sheet_scroll.png`, the same a moment later, with the long texts scrolling.
## Needs a window.
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script res://checks/battle/capture_formation_spell_sheet.gd

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Details = preload("res://battle/formation/FormationSpellDetails.gd")
const Painter = preload("res://battle/formation/FormationPainter.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Select = preload("res://battle/formation/FormationTeamSelect.gd")
const SpellWindow = preload("res://battle/formation/FormationSpellWindow.gd")

const OUT_DIR := "res://battle_output/formation_spell_sheet"
## The pixel canvas of a 1280 x 720 screen.
const CANVAS := Vector2i(427, 240)
const CELL := Vector2i(590, 166)
const COLUMNS := 2
const SCALE := 2


## The selection screen's window for one spell.
class Card:
	extends Node2D
	var spell: Dictionary
	var seconds := 0.0
	var _painter := Painter.new(self)

	func _draw() -> void:
		_painter.begin()
		var panes := Details.select_panes(spell, Vector2i.ZERO, Select.CARD_W)
		for pane in panes:
			_painter.frame(pane)
		for item: Dictionary in Details.items(spell, panes, Details.Place.SELECT, seconds):
			_painter.paint(item, 1.0)


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var pool := Pool.new()
	pool.load_file()
	var found := {}
	for slot in pool.size():
		var rules := Rules.new()
		rules.setup(pool.roster([slot]) + Battle.ENEMIES, 1)
		for spell_set: Dictionary in [rules.basic_set(0)] + rules.spell_sets(0):
			for spell: Dictionary in spell_set["spells"]:
				if not found.has(spell["name"]):
					found[spell["name"]] = [spell_set, spell]
	var viewport := SubViewport.new()
	viewport.size = Vector2i(COLUMNS * CELL.x, ceili(found.size() / float(COLUMNS)) * CELL.y) * SCALE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(viewport)
	var back := ColorRect.new()
	back.color = Color8(52, 74, 58)
	back.size = viewport.size
	viewport.add_child(back)
	var sheet := Node2D.new()
	sheet.scale = Vector2.ONE * SCALE
	viewport.add_child(sheet)
	var windows: Array = []
	var cards: Array = []
	for index in found.size():
		var at := Vector2i(index % COLUMNS, index / COLUMNS) * CELL
		var spell_set: Dictionary = (found.values()[index][0] as Dictionary).duplicate()
		var spell: Dictionary = found.values()[index][1]
		spell_set["spells"] = [spell]
		var window := SpellWindow.new()
		window.pitch = Battle.MENU_PITCH
		window.cell_width = Battle.MENU_CELL_WIDTH
		window.column_gap = Battle.MENU_COLUMN_GAP
		window.pad = Battle.MENU_PAD
		sheet.add_child(window)
		window.size = CANVAS
		window.position = at + Vector2i(-4, CELL.y - CANVAS.y)
		window.open_sets([spell_set], 0, 0)
		windows.append(window)
		if spell["elements"] != ["none"] or spell["desc"] != "":
			var card := Card.new()
			card.spell = spell
			card.position = at + Vector2i(CANVAS.x - 8, 6)
			sheet.add_child(card)
			cards.append(card)
	await create_timer(0.3).timeout
	await _save(viewport, "sheet")
	for window in windows:
		window._scroll_t = Marquee.HOLD + 1.0
	for card: Card in cards:
		card.seconds = Marquee.HOLD + 1.0
		card.queue_redraw()
	await process_frame
	await _save(viewport, "sheet_scroll")
	print("CAPTURED %d spells to %s" % [found.size(), ProjectSettings.globalize_path(OUT_DIR)])
	quit(0)


func _save(viewport: SubViewport, file_name: String) -> void:
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, file_name])
