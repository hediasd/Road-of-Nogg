## LabCase - cases as files, and what a station makes of one.
##
## A case is {"station", "title", "view": [width, height], "setup": {}, "shots": [seconds]}.
## The kept ones lie in `tools/lab/cases/`. The last setup used and the moments saved from a
## battle have the same form and lie under `battle_output/lab/`.

extends RefCounted

const Paths = preload("res://battle/BattleOutputPaths.gd")

const STATIONS := "res://tools/lab/stations"
const CASES := "res://tools/lab/cases"
const MOMENTS := "moments"
const LAST := "last.json"
const VIEW := [1280, 720]


## Every station's script by its id, in the order of the file names.
static func stations() -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(STATIONS):
		if file.get_extension() == "gd":
			var script: Script = load(STATIONS.path_join(file))
			var station: Node = script.new()
			out[station.id()] = script
			station.free()
	return out


## The files of every kept case, by name.
static func kept() -> Array[String]:
	return _files(CASES, "*")


## The files of every moment saved from a battle, by name.
static func saved() -> Array[String]:
	return _files(Paths.pathFor(Paths.LAB, MOMENTS), "*")


static func last_path() -> String:
	return Paths.pathFor(Paths.LAB, LAST)


## The files a word given to `-Case` means: a path to one, or the name, with or without
## wildcards, of kept cases, or failing that of saved moments. "" is the last setup used, or
## the first kept case when there is none.
static func find(wanted: String) -> Array[String]:
	if wanted == "":
		# Not as one `a if b else c`: that makes an untyped array, which this may not return.
		if FileAccess.file_exists(last_path()):
			return [last_path()]
		return kept().slice(0, 1)
	if wanted.get_extension() == "json" and FileAccess.file_exists(wanted):
		return [wanted]
	var found := _files(CASES, wanted.trim_suffix(".json"))
	return found if not found.is_empty() else _files(Paths.pathFor(Paths.LAB, MOMENTS), wanted.trim_suffix(".json"))


static func _files(folder: String, pattern: String) -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() == "json" and file.get_basename().match(pattern):
				out.append(folder.path_join(file))
	out.sort()
	return out


## The case in a file, with its `name` added, and `problem` when it is not one.
static func read(path: String) -> Dictionary:
	var case := {"station": "", "title": "", "view": VIEW, "setup": {}, "shots": [0.0]}
	var name := path.get_file().get_basename()
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		case["problem"] = "%s: line %d: %s" % [name, json.get_error_line(), json.get_error_message()]
	elif not json.data is Dictionary:
		case["problem"] = "%s is not a case" % name
	else:
		for key: String in json.data:
			if not case.has(key):
				case["problem"] = "%s: a case has no '%s'" % [name, key]
			elif typeof(json.data[key]) != typeof(case[key]):
				case["problem"] = "%s: '%s' is not of the right kind" % [name, key]
			else:
				case[key] = _whole(json.data[key])
		if case["view"].size() != 2 or case["view"].any(func(side: Variant) -> bool: return not side is int or side < 1):
			case["problem"] = "%s: 'view' is not [width, height]" % name
			case["view"] = VIEW
		if not case["shots"].all(func(seconds: Variant) -> bool: return seconds is int or seconds is float):
			case["problem"] = "%s: 'shots' are not seconds" % name
			case["shots"] = [0]
	case["name"] = name
	return case


static func write(path: String, case: Dictionary) -> void:
	Paths.ensureParent(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("LabCase: cannot write %s" % path)
		return
	var out := {}
	for key: String in ["station", "title", "view", "setup", "shots"]:
		out[key] = case[key]
	file.store_string(JSON.stringify(out, "\t", false) + "\n")


## JSON knows no whole numbers; a setup does.
static func _whole(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_whole)
	if value is Dictionary:
		var out := {}
		for key: String in value:
			out[key] = _whole(value[key])
		return out
	return value


## Fills `station.setup` from a case's setup, with the default for every field it leaves out.
## Returns what does not fit, in words; those fields get their default too.
static func fit(station: Node, given: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var known := {}
	station.setup = {}
	# One at a time, since a later field may go by an earlier one.
	while true:
		var next := {}
		for field: Dictionary in station.fields():
			if not known.has(field["key"]):
				next = field
				break
		if next.is_empty():
			break
		var key: String = next["key"]
		var problem := _misfit(next, given[key]) if given.has(key) else ""
		if problem != "":
			problems.append("%s: %s" % [key, problem])
		station.setup[key] = given[key] if given.has(key) and problem == "" else next["default"]
		known[key] = true
	for key: String in given:
		if not known.has(key):
			problems.append("there is no '%s' to set here" % key)
	return problems


## The options of a choice, each as {"value", "label"}.
static func options(field: Dictionary) -> Array:
	return (field["options"] as Array).map(func(option: Variant) -> Dictionary:
		return option if option is Dictionary else {"value": option, "label": str(option)})


static func is_several(field: Dictionary) -> bool:
	return field["kind"] == "choice" and field["default"] is Array


static func _misfit(field: Dictionary, value: Variant) -> String:
	match field["kind"]:
		"choice":
			if is_several(field) != (value is Array):
				return "%s is not %s" % [value, "a list" if is_several(field) else "one of its options"]
			for one: Variant in value if value is Array else [value]:
				if not options(field).any(func(option: Dictionary) -> bool:
						return typeof(option["value"]) == typeof(one) and option["value"] == one):
					return "%s is not on offer" % [one]
		"number":
			var limits: Array = field["options"]
			if not value is int or value < limits[0] or value > limits[1]:
				return "%s is not a whole number from %d to %d" % [value, limits[0], limits[1]]
		"slider":
			var limits: Array = field["options"]
			if not (value is int or value is float) or value < limits[0] or value > limits[1]:
				return "%s is not a number from %s to %s" % [value, limits[0], limits[1]]
		"color":
			if not value is String or not Color.html_is_valid(value):
				return "%s is not a colour" % [value]
		"toggle":
			if not value is bool:
				return "%s is not true or false" % [value]
		"text":
			if not value is String:
				return "%s is not a text" % [value]
	return ""
