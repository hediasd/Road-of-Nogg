## World map - the game's world map, with a control for everything about how it is looked at: the
## camera, the round earth, the sky, the haze, the light and the blur.
##
## The controls are `WorldMapView.SETTINGS` and begin at the game's own values, those of
## `data/worldmap/view.json`. A change shows at once, without opening the case again, and the mouse
## moves the camera as in the game, its controls following.
##
## Nothing is played: the waves, and the clouds over the map, go by the Lab's clock.

extends "res://tools/lab/LabStation.gd"

const View = preload("res://worldmap/WorldMapView.gd")
const SCREEN := "res://scenes/WorldMapScreen.tscn"

var _screen: Node


func id() -> String:
	return "worldmap"


func title() -> String:
	return "World map"


func fields() -> Array[Dictionary]:
	var game := View.game()
	var out: Array[Dictionary] = []
	for setting in View.SETTINGS:
		var field := setting.duplicate()
		field["default"] = game.get(setting["key"])
		out.append(field)
	return out


func open(_setup: Dictionary) -> void:
	var screen := (load(SCREEN) as PackedScene).instantiate()
	add_child(screen)
	if screen.pieces == null:
		problem = "the world map did not load; the console tells why"
		return
	screen.setView(setup.duplicate())
	screen.looked.connect(_on_looked)
	_screen = screen
	await get_tree().process_frame


func adjust(_key: String, _value: Variant) -> bool:
	if _screen == null:
		return false
	_screen.setView(setup.duplicate())
	return true


func says() -> String:
	if _screen == null:
		return ""
	var bend = _screen.bend()
	if bend.k <= 0.0:
		return "Flat map. The camera is %.1f tiles up." % bend.eye.y
	return "Round: the horizon is %.1f tiles away and %.1f degrees below level. The camera is %.1f tiles up." % [
		bend.edgeDistance(), rad_to_deg(bend.edgeDip()), bend.eye.y]


## In the steps of the controls, so that a control shows just what is kept.
func _on_looked() -> void:
	var now: Dictionary = _screen.cameraSettings()
	for setting in View.SETTINGS:
		if now.has(setting["key"]):
			var limits: Array = setting["options"]
			now[setting["key"]] = clampf(snappedf(now[setting["key"]], limits[2]), limits[0], limits[1])
	adjusted.emit(now)
