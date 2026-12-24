## Renders the formation battle's spell window alone, so the ledger's mini grid
## can be looked at against four spells with hand-written tile lists.
##
##   lane.png      Ice Plow, a whole lane (depth 0-2 of lane 2)
##   cross.png     Holy Cross, a plus
##   square3.png   Bramble Crown, a 3 x 3 square (longest text)
##   single.png    Thornlash, no tiles
##
## Images land in `battle_output/formation_spell_window/` (gitignored). Needs a
## renderer, so it is not registered in a probe manifest:
##
##   ./Godot_v4.4-stable_win64.exe --path . --script checks/battle/capture_formation_spell_window.gd

extends SceneTree

const WindowScript = preload("res://battle/formation/FormationSpellWindow.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const OUT_DIR := "res://battle_output/formation_spell_window"
const VIEW := Vector2i(1280, 720)

var _window
var _catalog := {}


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DisplayServer.window_set_size(VIEW)
	root.size = VIEW
	var back := ColorRect.new()
	back.color = Color8(52, 74, 58)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	_window = WindowScript.new()
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.pitch = 18
	_window.cell_width = 96
	_window.column_gap = 4
	_window.pad = 4
	_window.title = "Spell"
	var hud := Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_window)
	var host := PixelDraw.build_host(hud, VIEW)
	root.add_child(host)
	await process_frame
	var file := FileAccess.open("res://data/spells.json", FileAccess.READ)
	for spell: Dictionary in JSON.parse_string(file.get_as_text()):
		_catalog[spell["NAME"]] = spell
	var rows := [
		_row("Ice Plow", "foes", "Lane", [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]),
		_row("Holy Cross", "foes", "Cross", [Vector2i(1, 2), Vector2i(0, 2), Vector2i(2, 2),
			Vector2i(1, 1), Vector2i(1, 3)]),
		_row("Bramble Crown", "foes", "3 x 3", _square()),
		_row("Thornlash", "foe", "", [Vector2i(1, 2)]),
	]
	var names := ["lane", "cross", "square3", "single"]
	for i in rows.size():
		_window.open_sets([{"element": "wood", "code": "WO", "charge": 2, "spells": [rows[i]]}], 0, 0)
		await create_timer(0.3).timeout
		_save(await _grab(), names[i])
		var grid: Rect2i = _window.mini_grid_rect()
		print("%s grid %s ledger %s reach '%s' desc %s" % [names[i], grid, _window.ledger_rect(),
			_window.ledger_reach(rows[i]), _window.ledger_text(rows[i])])
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _square() -> Array:
	var tiles := []
	for depth in 3:
		for lane in [1, 2, 3]:
			tiles.append(Vector2i(depth, lane))
	return tiles


func _row(spell_name: String, target: String, reach: String, tiles: Array) -> Dictionary:
	var spell: Dictionary = _catalog[spell_name]
	var row := {
		"name": spell_name,
		"elements": [spell["ELEMENT"]],
		"level": int(spell.get("SEQUENCE_LEVEL", 0) if spell.get("SEQUENCE_LEVEL") != null else 0),
		"cooldown": 0,
		"castable": true,
		"desc": str(spell.get("DESC", "")),
		"power": int(spell.get("DAMAGE", 0)),
		"target": target,
		"bar": str(spell["ELEMENT"]),
		"charge_before": 2,
		"charge_after": 3,
		"status": str(spell.get("INFLICTS_STATUS", "")),
		"negative": spell.has("INFLICTS_STATUS"),
		"rest": int(spell.get("COOLDOWN", 0)),
		"matchups": [{"label": "Fire", "mult": 1.5}, {"label": "Water", "mult": 0.5}],
	}
	if reach != "":
		row["reach"] = reach
	if not tiles.is_empty():
		row["tiles"] = tiles
	return row


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _save(image: Image, name: String) -> void:
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
