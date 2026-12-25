## Renders the arc prototype's spell window alone, so its tabs, ladder rows and
## charge pips can be looked at without playing. The sets are Walker of the
## Woods' two, with real names and Levels from `data/spells.json`: the wind-home
## set at charge 0, the wood set at charge 2.
##
##   ladder_wood.png   wood tab selected, charge 2
##   ladder_wind.png   wind tab selected, charge 0
##
## Images land in `battle_output/arc_spell_window/` (gitignored). Needs a
## renderer, so it is not registered in a probe manifest:
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_arc_spell_window.gd

extends SceneTree

const WindowScript = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")
const OUT_DIR := "res://battle_output/arc_spell_window"
const VIEW := Vector2i(1280, 720)

var _window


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
	var sets := _sets()
	_window.open_sets(sets, 1, 3)
	await _settle()
	_save(await _grab(), "ladder_wood")
	_window.open_sets(sets, 0, 1)
	await _settle()
	_save(await _grab(), "ladder_wind")
	var rect: Rect2i = _window.window_rect()
	print("window %s canvas %s margin ok: %s" % [rect, _window.size,
		rect.position.x >= PixelDraw.SCREEN_MARGIN and rect.end.x <= _window.size.x - PixelDraw.SCREEN_MARGIN])
	print("CAPTURED to %s" % ProjectSettings.globalize_path(OUT_DIR))
	quit(0)


func _sets() -> Array:
	var levels := {}
	var elements := {}
	var catalog := {}
	var file := FileAccess.open("res://data/spells.json", FileAccess.READ)
	for spell: Dictionary in JSON.parse_string(file.get_as_text()):
		levels[spell["NAME"]] = int(spell.get("SEQUENCE_LEVEL", 0) if spell.get("SEQUENCE_LEVEL") != null else 0)
		elements[spell["NAME"]] = spell["ELEMENTS"] if spell.has("ELEMENTS") else [spell["ELEMENT"]]
		catalog[spell["NAME"]] = spell
	var wind := _make_set("wind", "WI", 0, ["Stroll", "Flourish", "Insatiable Famine"], levels, elements)
	# One spell on cooldown, to see the number.
	wind["spells"][1]["cooldown"] = 2
	var wood := _make_set("wood", "WO", 2, ["Gather", "Thornlash", "Bramble Crown", "Roses at Summers End"],
		levels, elements)
	# The columns the rules fill in: target, status and rest, read from the catalog.
	for set: Dictionary in [wind, wood]:
		for row: Dictionary in set["spells"]:
			var spell: Dictionary = catalog[row["name"]]
			var aoe := str(spell.get("TARGET_TYPE", "single")) == "area" or str(spell.get("AOE_TARGETS", "")) != ""
			var heals: bool = spell.get("HEALS", false) or spell.has("EFFECTS")
			row["target"] = ("allies" if aoe else "ally") if heals else ("foes" if aoe else "foe")
			if str(spell.get("TARGET_TYPE", "")) == "self" and not spell.has("AOE_TARGETS"):
				row["target"] = "self"
			row["status"] = str(spell.get("INFLICTS_STATUS", ""))
			if row["status"] == "" and spell.has("EFFECTS"):
				row["status"] = str(spell["EFFECTS"][0]["NAME"])
			row["negative"] = spell.has("INFLICTS_STATUS")
			row["rest"] = int(spell.get("COOLDOWN", 0))
	return [wind, wood]


func _make_set(element: String, code: String, charge: int, names: Array, levels: Dictionary,
		elements: Dictionary) -> Dictionary:
	var spells := []
	for spell_name: String in names:
		var level: int = levels[spell_name]
		spells.append({
			"name": spell_name,
			"elements": elements[spell_name],
			"level": level,
			"cooldown": 0,
			"castable": level < 4 or charge >= 3,
		})
	return {"element": element, "code": code, "charge": charge, "spells": spells}


func _settle() -> void:
	await create_timer(0.2).timeout


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _save(image: Image, name: String) -> void:
	image.save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT_DIR), name])
