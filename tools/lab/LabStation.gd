## LabStation - one kind of thing the Lab can show. A station is a script in
## `tools/lab/stations/`; the Lab lists that folder, so a new one is found by itself.
##
## It decides what to show, never how that looks or when it lands: it puts up the battle's
## own scene, or a piece of it, and drives it through its public functions.
##
## The Lab makes a new station for every opening and frees it afterwards. It calls
## `fields`, as often as it likes and before the station is in the tree, then `open`,
## `play` at most once, and `close`, which may come in the middle of either.

extends Node

const NoggThemeScript = preload("res://ui/NoggTheme.gd")
const BattleRules = preload("res://battle/formation/FormationRules.gd")
const BATTLE := "res://scenes/FormationBattle.tscn"
const ROW_NAMES := ["front", "middle", "back"]

## One thing visible started, for the Lab's event list.
signal beat(what: String, detail: String)
## Fields changed by something in the view, like a camera the mouse moves: their values, by key.
signal adjusted(values: Dictionary)

## The value of every field, by its key. The Lab fills it in field by field, so `fields` can
## go by it: it holds every field listed before the one being asked for.
var setup := {}
## Why it could not open or play, in words; "" while nothing is wrong. The Lab shows it, and
## the check and the pictures fail on it.
var problem := ""


## A name for cases to call it by, "reactions". Their file names start with it.
func id() -> String:
	return ""


## The text on its button.
func title() -> String:
	return ""


## The controls, in order: {"key", "label", "kind", "options", "default"}.
##   choice  one of `options`, each a value or {"value", "label"} when it should read
##           otherwise. When `default` is a list, any number of them, as a list.
##   number  a whole number within `options`, [least, most]
##   slider  a number within `options`, [least, most, step]
##   color   a colour, as a text like "8a5a3c"
##   toggle  true or false
##   text    a line of text
## Which fields there are, what they offer and their defaults may all go by `setup`. A value
## is a text, a number, a bool or a list of those, since a case is JSON.
##
## A field may also have a `group`, a heading over it and those after it, and a `tip`, which
## shows while the mouse rests on it.
func fields() -> Array[Dictionary]:
	return []


## Awaited. Builds the state and returns once it stands still.
func open(_setup: Dictionary) -> void:
	pass


## Awaited. Plays once, from the opened state, and returns when the last of it is over; at
## once for a state that only stands still.
func play() -> void:
	pass


## Shows a field's new value, which `setup` already holds, in what is open. Returns false when
## it cannot; then the Lab opens the case again with it.
func adjust(_key: String, _value: Variant) -> bool:
	return false


## A line for the panel about what is seen now. Asked for every frame.
func says() -> String:
	return ""


## Frees everything it built. Here, whatever was added as its child.
func close() -> void:
	for child in get_children():
		child.queue_free()


## Puts up a formation battle of its own, on the team selection, and returns it. Every event
## it shows becomes a `beat`.
func add_battle() -> Node:
	var battle := (load(BATTLE) as PackedScene).instantiate()
	add_child(battle)
	# The battle takes the size of its numbers from the window's height. Its screen is the
	# case's view here, whatever the window's size.
	NoggThemeScript.configure_for_window_height(int(get_viewport().get_visible_rect().size.y))
	battle.playback.started.connect(func(event: Dictionary, _seconds: float) -> void: _tell(battle, event))
	return battle


## The event list's line for an event of `battle`.
func _tell(battle: Node, event: Dictionary) -> void:
	var words: Array[String] = []
	if int(event["target"]) != -1:
		var entry: Dictionary = battle.playback.units[int(event["target"])]["entry"]
		words.append("%s %s" % [entry["label"], entry["monster"]])
	if event["kind"] in [BattleRules.EVENT_HIT, BattleRules.EVENT_HEAL]:
		words.append(str(event["amount"]))
	if event["crit"]:
		words.append("critical")
	if event["to"] != BattleRules.HERE:
		words.append("to " + place_name(event["to"]))
	beat.emit(event["kind"], ", ".join(words))


static func place_name(tile: Vector2i) -> String:
	return "the %s row, lane %d" % [ROW_NAMES[tile.x], tile.y + 1]
