## Moment - a battle that was really played, put up again in the middle.
##
## F9 in a formation battle saves one as a case (`FormationBattle.save_moment`). The rules
## replay its commands up to the stopping point, by default the last action, since what one
## saves a moment for is usually on view or just over by then. From there the action plays
## again with the numbers it had, or the battle goes on by hand.
##
## A replay is only worth something while it is the battle that was saved. So the station
## compares it with the traces the battle left in the text, command by command, and does not
## open where it has become another one, because a spell, a monster or the rules changed. It
## does open up to there: a changed spell can be seen again if only the last action used it.
## A text without traces opens as long as the rules take its commands.
##
## Going on by hand restores the orders, which the player's summons go by, but not Auto.

extends "res://tools/lab/LabStation.gd"

const Battle = preload("res://battle/formation/FormationBattle.gd")
const LabCase = preload("res://tools/lab/LabCase.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")

const ACTION := "action"
const BOTH := "both"
const BY_HAND := "hand"
const ROWS := ["front", "middle", "back"]
## Seconds until the acting unit's board has faded in and nothing moves any more.
const SETTLE := 0.25

## The text last read, and what was found in it: {} when it is no moment.
var _text := ""
var _moment := {}
## What each command is called, in the list of stopping points.
var _names: Array[String] = []
## The first command that the rules now refuse, or that now leads elsewhere, or -1.
var _wrong := -1
var _refused := false
## Whether not even the battle's beginning can be set up.
var _unplayable := false
var _newest: Variant = null
var _battle


func id() -> String:
	return "moment"


func title() -> String:
	return "Moments"


# --- Fields ------------------------------------------------------------------

func fields() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"key": "moment", "label": "Moment", "kind": "text", "default": _newest_moment()}]
	if not setup.has("moment"):
		return out
	_read(setup["moment"])
	if _moment.is_empty():
		return out
	var stops: Array = [{"value": _names.size(), "label": "Nothing: as it was saved"}]
	for index in range(_names.size() - 1, -1, -1):
		stops.append({"value": index, "label": _names[index]})
	out.append({"key": "before", "label": "Stop before", "kind": "choice", "options": stops, "default": _last_action()})
	out.append({"key": "then", "label": "Then play", "kind": "choice", "default": ACTION, "options": [
		{"value": ACTION, "label": "The action"}, {"value": BOTH, "label": "The action, then on by hand"},
		{"value": BY_HAND, "label": "On by hand from here"}]})
	return out


## The text of the moment saved last, or "" when there is none.
func _newest_moment() -> String:
	if _newest != null:
		return _newest
	_newest = ""
	var folder := Paths.pathFor(Paths.LAB, LabCase.MOMENTS)
	var latest := -1
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			var saved := FileAccess.get_modified_time(folder.path_join(file))
			if file.get_extension() == "json" and saved > latest:
				latest = saved
				_newest = str(LabCase.read(folder.path_join(file))["setup"].get("moment", ""))
	return _newest


# --- Reading a moment --------------------------------------------------------

## Goes through the whole battle in the rules alone.
func _read(text: String) -> void:
	if text == _text:
		return
	_text = text
	_moment = {}
	_names.clear()
	_wrong = -1
	_refused = false
	var data: Variant = str_to_var(text)
	if not (data is Dictionary and data.get("history") is Array):
		return
	_moment = data
	var rules := Rules.new()
	_unplayable = not rules.replay(text, 0)
	var traces: Array = data.get("traces", [])
	for index in _commands().size():
		if _wrong == -1 and not _unplayable:
			_refused = not rules._replay_command(_commands()[index])
			if _refused or (index + 1 < traces.size() and traces[index + 1] != Battle.trace(rules)):
				_wrong = index
		_names.append(_name(rules, _commands()[index]))


func _commands() -> Array:
	return _moment["history"]


## The rules have just taken the command, unless they stopped before it.
func _name(rules: Rules, command: Dictionary) -> String:
	var line := "Round %d, %s" % [rules.round_number, _label(rules, command.get("id", rules.current_id))]
	match command["do"]:
		"turn":
			return line + "'s turn"
		"move":
			return "%s steps to %s" % [line, _place(command["tile"])]
		"undo":
			return line + " steps back"
	line += ": " + rules.action_label(command["action"])
	if command["aim"] is int:
		return "%s on %s" % [line, _label(rules, command["aim"])]
	return "%s at %s" % [line, _place(command["aim"])] if command["aim"] is Vector2i else line


func _label(rules: Rules, unit: int) -> String:
	return str(rules.fighter(unit)["label"]) if unit >= 0 and unit < rules.fighters.size() else "?"


static func _place(tile: Vector2i) -> String:
	return "the %s row, lane %d" % [ROWS[tile.x], tile.y + 1]


func _last_action() -> int:
	for index in range(_commands().size() - 1, -1, -1):
		if _commands()[index]["do"] == "act":
			return index
	return _commands().size()


## The commands `play` takes: from the stopping point up to the next action, which are more
## than one when it lies before a turn or a step.
func _to_play() -> Array:
	if setup["then"] == BY_HAND:
		return []
	var out := []
	for command: Dictionary in _commands().slice(setup["before"]):
		out.append(command)
		if command["do"] == "act":
			break
	return out


# --- Showing -----------------------------------------------------------------

func open(_setup: Dictionary) -> void:
	problem = _why_not()
	if problem != "":
		return
	var battle = add_battle()
	if not battle.rules.replay(_text, setup["before"]) or not battle.stand([], -1, 1, _clock()):
		problem = "The rules refuse this battle"
		return
	battle.order = _moment.get("order", battle.order)
	battle.playback.started.connect(_on_started)
	_battle = battle
	await get_tree().create_timer(SETTLE).timeout


## Why it does not open at the stopping point, in words, or "".
func _why_not() -> String:
	if _text == "":
		return "No moment is saved yet. Press F9 in a battle."
	if _moment.is_empty():
		return "This text is no saved moment."
	if _unplayable:
		return "This battle cannot begin any more: a monster or a spell in it is gone. The console tells which."
	# The last thing played may go another way, but not anything before it.
	var length := _to_play().size()
	var last: int = setup["before"] + length - 1
	if _wrong == -1 or _wrong > last or (_wrong == last and length > 0 and not _refused):
		return ""
	return "This is no longer the battle that was saved: a spell, a monster or the rules have changed. The first " \
		+ "command that %s is \"%s\". Up to there it still opens." % [
			"they refuse" if _refused else "leads elsewhere", _names[_wrong]]


## Where the orbit goes on, so the last action begins where the camera was in the battle.
func _clock() -> float:
	var clock: float = _moment.get("clock", -1.0)
	return maxf(0.0, clock - SETTLE) if clock >= 0.0 else -1.0


func play() -> void:
	if _battle == null:
		return
	for command: Dictionary in _to_play():
		await _battle.take(command)
	if _wrong != -1 and _wrong == setup["before"] + _to_play().size() - 1:
		beat.emit("differs", "it went differently when it was saved")
	if setup["then"] != ACTION:
		await _battle.go_on()


# --- The event list ----------------------------------------------------------

func _on_started(event: Dictionary, _seconds: float) -> void:
	var words: Array[String] = []
	if int(event["target"]) != -1:
		var entry: Dictionary = _battle.playback.units[int(event["target"])]["entry"]
		words.append("%s %s" % [entry["label"], entry["monster"]])
	if event["kind"] in [Rules.EVENT_HIT, Rules.EVENT_HEAL]:
		words.append(str(event["amount"]))
	if event["crit"]:
		words.append("critical")
	if event["to"] != Rules.HERE:
		words.append("to " + _place(event["to"]))
	beat.emit(event["kind"], ", ".join(words))
