## What the game shows in more than one place looks the same in all of them, because one
## script shows it (AGENTS.md, "One thing, one look").
##
## 1. ONE SCRIPT. The scripts in STANDARDS are the only ones that do each thing. Another
##    that does it fails here: let it ask the first script of the list instead. The
##    others were there when the rule was set; the lists only shrink. Never add a script
##    without the user's word.
## 2. CHARGE. The trio stands still below a full charge and turns at one, every element
##    the same, in the team's tabs and in the spell window's.
## 3. TEAM TABS. The battle shows a tab for each element of the player's team, with the
##    charge the rules have once an action has landed; inside the margin, clear of each
##    other and of the menu, for 1 to 10 elements at both screen sizes. They stay on the
##    screen's edges when the window changes size.
##
## What it cannot see is a script that draws something alike in another way, say from a
## new picture: that is on the reader.
##
## Prints UI_STANDARDS_OK; failures print UI_STANDARDS_FAILURE and exit 1.
##
##   ./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_ui_standards.gd --rendering-method gl_compatibility --audio-driver Dummy

extends SceneTree

const Battle = preload("res://battle/formation/FormationBattle.gd")
const TeamBars = preload("res://battle/formation/FormationTeamBars.gd")
const SpellWindow = preload("res://battle/formation/FormationSpellWindow.gd")
const Charges = preload("res://ui/ElementCharges.gd")
const Icons = preload("res://ui/SpellIconSheet.gd")
const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")

const FOLDERS := ["ai", "battle", "content", "effects", "map_editor", "road", "scenes", "simulation", "ui", "worldmap"]
const STANDARDS := {
	"draws an element's cube": ["\\b[A-Z]\\w*\\.cube\\(|\\bturn_frame\\(", [
		"ui/ElementCharges.gd", "ui/SpellIconSheet.gd", "battle/formation/FormationPainter.gd",
		"battle/arc_prototype/hud/ArcSpellWindow.gd"]],
	"shows how charged an element is": ["\"ghost\"", [
		"ui/ElementCharges.gd", "ui/SpellIconSheet.gd", "battle/formation/FormationSpellDetails.gd",
		"battle/arc_prototype/hud/ArcSpellWindow.gd"]],
	"loads the icon sheet": ["load\\(\"res://assets/ui/arc_spell_icons", [
		"ui/SpellIconSheet.gd", "battle/formation/FormationSheetReload.gd"]],
	"tells what a spell does": ["(\\[|get\\()\"desc\"", [
		"battle/formation/FormationSpellDetails.gd", "battle/arc_prototype/hud/ArcSpellWindow.gd"]],
}
## Lines the first check must catch, and one it must not.
const CAUGHT := {
	"draws an element's cube": "	_icon(at, Icons.cube(element))",
	"shows how charged an element is": "	var empty := \"ghost\"",
	"loads the icon sheet": "const SHEET := preload(\"res://assets/ui/arc_spell_icons.png\")",
	"tells what a spell does": "	label.text = spell[\"desc\"]",
}
const VIEWS := [Vector2i(1280, 720), Vector2i(1920, 1080)]

var failures: Array[String] = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_check_one_script()
	_check_charge()
	await _check_team_tabs()
	for failure in failures:
		printerr("UI_STANDARDS_FAILURE: %s" % failure)
	if failures.is_empty():
		print("UI_STANDARDS_OK")
	quit(0 if failures.is_empty() else 1)


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _check_one_script() -> void:
	var scripts: Array[String] = []
	for folder: String in FOLDERS:
		_collect("res://" + folder, scripts)
	_require(scripts.size() > 100, "only %d scripts found" % scripts.size())
	for what: String in STANDARDS:
		var pattern := RegEx.create_from_string(STANDARDS[what][0])
		var allowed: Array = STANDARDS[what][1]
		_require(pattern.search(CAUGHT[what]) != null, "a script that %s would go unseen" % what)
		var seen: Array = []
		for path in scripts:
			var code := FileAccess.get_file_as_string("res://" + path).split("\n")
			for number in code.size():
				if code[number].strip_edges().begins_with("#") or pattern.search(code[number]) == null:
					continue
				if not seen.has(path):
					seen.append(path)
				_require(allowed.has(path), "%s:%d %s by itself; %s does that" % [path, number + 1, what, allowed[0]])
		for path: String in allowed:
			_require(seen.has(path), "%s no longer %s: take it off the list" % [path, what])


func _collect(folder: String, out: Array[String]) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file).trim_prefix("res://"))
	for inner in DirAccess.get_directories_at(folder):
		_collect(folder.path_join(inner), out)


func _check_charge() -> void:
	for element: String in Icons.ELEMENTS.slice(0, Icons.ELEMENTS.find("none")):
		for charge in Charges.FULL + 1:
			var bars := TeamBars.new()
			bars.show_charges({element: charge}, [])
			var window := SpellWindow.new()
			window.size = Vector2(427, 240)
			window.open_sets([{"element": element, "code": "XX", "charge": charge, "spells": []}], 0, 0)
			var frames := {}
			for step in 40:
				bars._process(0.05)
				window._process(0.05)
				var shown := range(Charges.FULL).map(func(k: int) -> int: return bars._cubes.frame(element, k))
				_require(shown == range(Charges.FULL).map(func(k: int) -> int: return window._cubes.frame(element, k)),
					"%s at %d turns differently in the tabs and in the window" % [element, charge])
				frames[shown[0]] = true
			_require(frames.size() == (Icons.TURN_FRAMES if charge == Charges.FULL else 1),
				"%s at %d showed %d frames" % [element, charge, frames.size()])
			bars.free()
			window.free()


func _check_team_tabs() -> void:
	Engine.time_scale = 8.0
	var viewport := SubViewport.new()
	viewport.size = VIEWS[0]
	root.add_child(viewport)
	var scene = load("res://scenes/FormationBattle.tscn").instantiate()
	viewport.add_child(scene)
	await process_frame
	for view: Vector2i in [VIEWS[1], VIEWS[0]]:
		viewport.size = view
		await process_frame
		await process_frame
		var canvas := Vector2i((Vector2(view) / PixelDraw.scale_for(view)).ceil())
		_require(Vector2i(scene._team_bars.size) == canvas,
			"at %s the HUD is %s, not %s" % [view, scene._team_bars.size, canvas])
	var roster: Array = scene.pool.roster([0, 9, 6, 2])
	roster[1]["extra_spells"] = ["Barricade", "Thornlash"]
	_require(scene.stand(roster + Battle.ENEMIES), "the battle does not stand")
	var bars = scene._team_bars
	var elements := {}
	for id in 4:
		for element: String in scene.rules.charges(id):
			elements[element] = 0
	_require(bars.charges == elements and not elements.is_empty(), "the tabs start as %s" % bars.charges)
	# Two fighters climb one bar; the tabs change as the action lands, not before.
	for step: Array in [[0, "Gather", 1], [1, "Thornlash", 2], [0, "Bramble Crown", 3], [0, "Roses at Summers End", 0]]:
		scene.rules._open_turn(step[0])
		scene.rules.fighter(step[0])["hp"] = scene.rules.fighter(step[0])["max_hp"]
		var before: int = bars.charges["wood"]
		scene.act(step[0], step[1], scene.rules.legal_aims(step[0], step[1])[0])
		_require(scene.rules.team_charges(0)["wood"] == step[2] and bars.charges["wood"] == before,
			"%s: the tab changed before it landed" % step[1])
		while not scene._landing.is_empty() or scene.playback.units[step[0]].get("busy", false):
			await process_frame
		await create_timer(1.0).timeout
		_require(bars.charges == scene.rules.team_charges(0) and bars.charges["wood"] == step[2],
			"after %s the tabs say %s and the rules %s" % [step[1], bars.charges, scene.rules.team_charges(0)])
	var names: Array = Icons.ELEMENTS.slice(0, Icons.ELEMENTS.find("none"))
	for view: Vector2i in VIEWS:
		var tabs := TeamBars.new()
		tabs.size = Vector2(view / PixelDraw.scale_for(view))
		var menu := Battle.MenuScript.new()
		menu.size = tabs.size
		menu.columns = 2
		menu.pitch = Battle.MENU_PITCH
		menu.cell_width = Battle.MENU_CELL_WIDTH
		menu.column_gap = Battle.MENU_COLUMN_GAP
		menu.pad = Battle.MENU_PAD
		menu.labels.assign(Battle.MENU)
		var safe := Rect2i(Vector2i.ZERO, Vector2i(tabs.size)).grow(-PixelDraw.SCREEN_MARGIN)
		for count in range(1, names.size() + 1):
			var charges := {}
			for element: String in names.slice(0, count):
				charges[element] = 3
			tabs.show_charges(charges, [])
			var rects: Array[Rect2i] = tabs.tab_rects()
			_require(rects.size() == count, "%d tabs for %d elements" % [rects.size(), count])
			for k in rects.size():
				_require(safe.encloses(rects[k]), "tab %d of %d at %s breaks the margin at %s" % [k, count, rects[k], view])
				_require(not rects[k].intersects(menu.window_rect()), "tab %d of %d is under the menu at %s" % [k, count, view])
				for other in k:
					_require(not rects[k].intersects(rects[other]), "tabs %d and %d of %d overlap" % [other, k, count])
		tabs.free()
		menu.free()
	viewport.queue_free()
	await process_frame
