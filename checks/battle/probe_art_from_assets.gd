## All art comes from files under `assets/` (AGENTS.md, "Art comes from assets").
##
## 1. No picture, font or model file lies in a game folder outside `assets/`, and
##    no game file loads one from there.
## 2. No game script makes a picture: painting pixels, gradient and noise textures,
##    drawing shapes, or a bitmap typed as text.
##
## The scripts that did when the rule was set are in KNOWN with how often. The
## list only shrinks: a script that is not in it fails, and so does one that does
## it more often. When one does it less, lower its number here. Never raise a
## number or add a file without the user's word.
##
## What it cannot see is a shader that draws a shape by formula: that is on the
## reader.
##
## Prints ART_FROM_ASSETS_OK; failures print ART_FROM_ASSETS_FAILURE and exit 1.
##
##   ./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_art_from_assets.gd --rendering-method gl_compatibility --audio-driver Dummy

extends SceneTree

const FOLDERS := ["ai", "battle", "content", "data", "effects", "map_editor", "scenes", "simulation", "ui",
	"worldmap"]
const ART := "png|jpg|jpeg|webp|svg|bmp|tga|exr|hdr|ase|aseprite|ttf|otf|fnt|glb|gltf|obj"
const TEXT := ["gd", "tscn", "tres", "gdshader", "gdshaderinc", "json"]
const MADE := "set_pixelv?\\(|Image\\.create(_empty)?\\(|GradientTexture|NoiseTexture|PlaceholderTexture" \
	+ "|draw_(colored_polygon|polygon|circle|arc|polyline)\\(" \
	+ "|\"[.#0-9]*[.#][.#0-9]{4,}\"|\"(?!(.)\\3+\")[012]{5,}\""
const KNOWN := {
	"battle/arc_prototype/hud/ArcPixelDraw.gd": 7,
	"battle/arc_prototype/hud/ArcSpellWindow.gd": 4,
	"battle/arc_prototype/ui_sketches/UiSketchBase.gd": 7,
	"battle/arc_prototype/ArcBattlePrototype.gd": 4,
	"battle/formation/FormationBattle.gd": 5,
	"battle/formation/FormationPainter.gd": 2,
	"effects/cube_placeholders/CubePlaceholderAtlas.gd": 5,
	"effects/ElementalCubeRitualEffect.gd": 5,
	"effects/HexVfxGroundWash.gd": 3,
	"effects/VfxDebugCapture.gd": 1,
	"effects/VfxTextures.gd": 19,
	"map_editor/WorldMapBaker.gd": 2,
	"map_editor/WorldMapEditorFoundationStage.gd": 2,
	"map_editor/WorldMapTilesetCatalog.gd": 2,
	"map_editor/WorldMapTilesetPicker.gd": 2,
	"ui/ActionIcons.gd": 11,
	"ui/MenuCursor.gd": 1,
	"ui/NoggBitmapFont.gd": 3,
	"ui/NoggHeraldFont.gd": 3,
	"ui/NoggTheme.gd": 6,
	"ui/PagerArrow.gd": 1,
	"ui/StatusEffectIcons.gd": 10,
	"worldmap/WorldMapCloudShadows.gd": 2,
	"worldmap/WorldMapProps.gd": 8,
	"worldmap/WorldMapShadowMask.gd": 1,
	"worldmap/WorldMapShadowPartners.gd": 2,
	# The user allowed this one on 2026-12-25: it copies pieces of the sheet into the ground, in memory.
	"worldmap/WorldMapSheetLayout.gd": 1,
}

var failures: Array[String] = []
var _files := 0


func _init() -> void:
	var made := RegEx.create_from_string(MADE)
	var loads := RegEx.create_from_string("res://(?!assets/|\\.godot/)[^\"'\\n]*\\.(%s)\\b" % ART)
	var found := {}
	for folder: String in FOLDERS:
		_walk("res://" + folder, made, loads, found)
	for path: String in found:
		var most := int(KNOWN.get(path, 0))
		if int(found[path]) > most:
			failures.append("%s makes art in code %d times, %d allowed: put it in a file under assets/" % [path, found[path], most])
	for path: String in KNOWN:
		if int(found.get(path, 0)) < int(KNOWN[path]):
			print("ART_FROM_ASSETS better: %s is down to %d from %d, lower it in KNOWN" % [path, found.get(path, 0), KNOWN[path]])
	if OS.get_cmdline_user_args().has("--list"):
		for path: String in found:
			print("\t\"%s\": %d," % [path, found[path]])
	if _files < 100:
		failures.append("only %d files were read" % _files)
	if failures.is_empty():
		print("%d files, %d still on the list" % [_files, KNOWN.size()])
		print("ART_FROM_ASSETS_OK")
	for failure in failures:
		print("ART_FROM_ASSETS_FAILURE: ", failure)
	quit(0 if failures.is_empty() else 1)


func _walk(folder: String, made: RegEx, loads: RegEx, found: Dictionary) -> void:
	for inner in DirAccess.get_directories_at(folder):
		_walk(folder.path_join(inner), made, loads, found)
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		var kind := file.get_extension().to_lower()
		if kind in ART.split("|"):
			failures.append("%s lies outside assets/" % path)
		if not kind in TEXT:
			continue
		_files += 1
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if kind == "gd" and line.strip_edges().begins_with("#"):
				continue
			var outside := loads.search(line)
			if outside != null:
				failures.append("%s loads %s, outside assets/" % [path, outside.get_string()])
			if kind == "gd":
				var times := made.search_all(line).size()
				if times > 0:
					found[path.trim_prefix("res://")] = int(found.get(path.trim_prefix("res://"), 0)) + times
