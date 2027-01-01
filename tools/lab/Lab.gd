## Lab - look at one reaction, spell, window or moment of the formation battle, as often as
## you like, paused, slowed or one frame at a time. Start it with `tools/lab/lab.ps1`.
##
## The Lab knows nothing about battles. A station (`LabStation`) builds what is seen and
## plays it with the battle's own code; a case (`LabCase`) is a station and its setup, as a
## file. The Lab opens cases, keeps the clock (`LabTime`) and shows a panel made from the
## station's fields.
##
## The view is a viewport of the case's own size, shown beside the panel as large as fits.
##
## Nothing can play backwards. Instead every play starts from a new opening: the station is
## freed and made again, the shaders' clock goes back to 0, and frames are of equal length,
## so the same case looks the same every time.
##
## While it is open, a change saved to one of the DATA files is read again in place, and the
## open case opened again with it. A file with a mistake changes nothing until it is mended.
## The icon sheet is the battle's own business (`FormationSheetReload`).

extends Control

const LabTime = preload("res://tools/lab/LabTime.gd")
const LabCase = preload("res://tools/lab/LabCase.gd")
const LabShots = preload("res://tools/lab/LabShots.gd")
const FormationGrid = preload("res://battle/formation/FormationGrid.gd")
const FormationPool = preload("res://battle/formation/FormationPool.gd")
const SpellCatalog = preload("res://content/SpellReferences.gd")

const SPELLS := "res://data/spells.json"
const SHAPES := "res://data/formation_spells.json"
const POOL := "res://data/formation_pool.json"
const DATA := [SPELLS, SHAPES, POOL]
## Seconds between two looks at them.
const DATA_EVERY := 0.5

## The window shows a view of 1280 x 720 at its own size.
const PANEL_WIDTH := 330
const WINDOW := Vector2i(1280 + PANEL_WIDTH + 4, 910)
const PANEL_FONT_SIZE := 13
const LABEL_WIDTH := 110
const LIST_HEIGHT := 170
const NUMBER_WIDTH := 84
const GROUP_COLOR := Color(0.75, 0.85, 1.0)
## Battle time between the end of a play and the next, while looping.
const LOOP_REST := 0.5
const OVER := "over"
const PROBLEM_COLOR := Color(1.0, 0.55, 0.45)

## Set before it enters the tree: no panel, no window of its own, nothing opened or written
## by itself. For the check; the pictures do the same.
var quiet := false

var clock: LabTime
## The open station, or null.
var station
## What started since the open case was opened: {"at", "what", "detail"}.
var beats: Array[Dictionary] = []
var playing := false

var _viewport: SubViewport
var _stations := {}
## Counts the openings. Whatever waits checks it when it wakes.
var _opening := 0

## The case on view, its setup holding only what a file or the panel has set.
var _case := {}
var _played := false
var _looping := false
var _seen := {}
var _look_at := 0
## What is wrong with the open case, and with data files, by path, until they are mended.
var _problems: Array = []
var _data_problems := {}

var _view: View
var _holder: Control
var _picker: OptionButton
var _station_buttons := {}
var _speed_buttons: Array[Button] = []
var _loop_button: Button
var _play_button: Button
var _state_line: Label
var _problem_line: Label
var _field_rows: VBoxContainer
var _shown_fields := ""
## The fields' controls by key, for a station that changes its own fields.
var _controls := {}
## Whether the setup was changed in place since it was last written.
var _unwritten := false
var _says_line: Label
var _list: Tree
var _cases: Array[String] = []


func _ready() -> void:
	clock = LabTime.new()
	clock.name = "Time"
	add_child(clock)
	_viewport = SubViewport.new()
	_viewport.name = "Screen"
	_viewport.own_world_3d = true
	# As the game's own window has it.
	_viewport.canvas_item_default_texture_filter = get_window().canvas_item_default_texture_filter
	add_child(_viewport)
	_stations = LabCase.stations()
	if quiet:
		clock.live = false
		return

	var wanted := ""
	var words := OS.get_cmdline_user_args()
	for word in words:
		if word.begins_with("--case="):
			wanted = word.trim_prefix("--case=")
	var found := LabCase.find(wanted)
	if found.is_empty() and wanted != "":
		printerr("LAB: there is no case '%s'. lab.ps1 -List tells them all." % wanted)
		get_tree().quit(1)
	elif words.has("--shots"):
		_take_pictures(found)
	else:
		_build_panel(words.has("--from-command"))
		_pick(found[0] if not found.is_empty() else "")


func _take_pictures(paths: Array[String]) -> void:
	quiet = true
	clock.live = false
	if DisplayServer.get_name() == "headless":
		printerr("LAB: pictures need a window")
		get_tree().quit(1)
		return
	var well := not paths.is_empty()
	for path in paths:
		well = await LabShots.take(self, path) and well
	await close_case()
	get_tree().quit(0 if well else 1)


# --- Opening, playing, closing -----------------------------------------------

## Closes what is open and opens a case, up to its station standing still, with the clock on
## hold. Returns what is wrong with it, in words. When another opening or closing comes in
## between, this one stops where it is.
func open_case(case: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	# The last picture stays up meanwhile.
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var mine := _opening + 1
	await close_case()
	if mine != _opening:
		return problems
	beats.clear()
	_show_beats()
	await clock.restart_shaders()
	if mine != _opening:
		return problems
	if case.has("problem"):
		problems.append(case["problem"])
	if not _stations.has(case["station"]):
		problems.append("there is no station '%s'" % case["station"])
		return problems
	var opened = (_stations[case["station"]] as Script).new()
	problems.append_array(LabCase.fit(opened, case["setup"]))
	_viewport.size = Vector2i(case["view"][0], case["view"][1])
	station = opened
	_viewport.add_child(station)
	clock.mode = LabTime.Mode.HURRY
	await get_tree().process_frame
	if mine != _opening:
		return problems
	await station.open(station.setup)
	if mine != _opening:
		return problems
	# Only now: what a battle does on the way to the opened state is not told.
	station.beat.connect(_on_beat)
	station.adjusted.connect(_on_adjusted)
	clock.mode = LabTime.Mode.HOLD
	# What was laid out last finds its place.
	await get_tree().process_frame
	await get_tree().process_frame
	if mine != _opening:
		return problems
	clock.elapsed = 0.0
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if station.problem != "":
		problems.append(station.problem)
	return problems


## Plays the open case and returns when it is over, or not at all when it is closed first.
func play_case() -> void:
	var mine := _opening
	clock.mode = LabTime.Mode.RUN
	# Its first frame is a whole one.
	await get_tree().process_frame
	if mine != _opening:
		return
	clock.elapsed = 0.0
	playing = true
	await station.play()
	if mine != _opening:
		return
	playing = false
	_on_beat(OVER, "")
	_show_problems([station.problem] if station.problem != "" else [])


## Takes the open station down, also in the middle of a play.
func close_case() -> void:
	_opening += 1
	playing = false
	clock.mode = LabTime.Mode.HOLD
	if station != null:
		station.close()
		station.queue_free()
		station = null
	await get_tree().process_frame
	await get_tree().process_frame


func picture() -> Image:
	var out := _viewport.get_texture().get_image()
	out.convert(Image.FORMAT_RGB8)
	return out


func _on_beat(what: String, detail: String) -> void:
	beats.append({"at": clock.elapsed, "what": what, "detail": detail})
	_show_beats()


# --- By hand -----------------------------------------------------------------

## Opens the case on view, and plays it or lets it stand.
func _go(plays: bool, tells_problems: bool = true) -> void:
	var mine := _opening + 1
	var problems := await open_case(_case)
	if mine != _opening:
		return
	_played = plays
	if station != null:
		_show_fields()
		LabCase.write(LabCase.last_path(), _to_file())
	_show_problems(problems if tells_problems or station == null or station.problem != "" else [])
	if station == null or station.problem != "" or not plays:
		clock.mode = LabTime.Mode.RUN
	else:
		await play_case()
		while _looping and mine == _opening and clock.elapsed < float(beats[-1]["at"]) + LOOP_REST:
			await get_tree().process_frame
		if _looping and mine == _opening:
			_go(true, false)


## Opens a case file, or the first station as it comes for "".
func _pick(path: String) -> void:
	_case = LabCase.read(path) if path != "" else _plain(_stations.keys()[0])
	_picker.select(_cases.find(path) + 1)
	clock.paused = false
	_go(_looping)


func _plain(station_id: String) -> Dictionary:
	return {"station": station_id, "title": "", "view": LabCase.VIEW, "setup": {}, "shots": [0.0]}


func _pick_station(station_id: String) -> void:
	_case = _plain(station_id)
	_picker.select(0)
	_go(_looping)


## The next case or the one before, in the list's order.
func _pick_beside(step: int) -> void:
	if not _cases.is_empty():
		_pick(_cases[posmod(_picker.selected - 1 + step, _cases.size()) if _picker.selected > 0 else 0])


func _set_field(key: String, value: Variant) -> void:
	_case["setup"][key] = value
	_case["title"] = ""
	_picker.select(0)
	if station != null:
		station.setup[key] = value
		if station.adjust(key, value):
			_shown_fields = _fields_text(station.fields())
			_unwritten = true
			return
	# A field that no longer fits this one goes back to its default without a word.
	_go(_looping, false)


## The view changed its own fields: the controls follow, and the setup keeps it.
func _on_adjusted(values: Dictionary) -> void:
	if quiet:
		return
	for key: String in values:
		station.setup[key] = values[key]
		_case["setup"][key] = values[key]
		if _controls.has(key):
			(_controls[key] as Range).set_value_no_signal(values[key])
	_case["title"] = ""
	_picker.select(0)
	_shown_fields = _fields_text(station.fields())
	_unwritten = true


func _write_changes() -> void:
	if _unwritten and station != null:
		_unwritten = false
		LabCase.write(LabCase.last_path(), _to_file())


func _exit_tree() -> void:
	_write_changes()


## The case as it stands, without what was set for fields it no longer has.
func _to_file() -> Dictionary:
	var out := _case.duplicate()
	out["setup"] = {}
	for key: String in _case["setup"]:
		if station.setup.get(key) == _case["setup"][key]:
			out["setup"][key] = _case["setup"][key]
	if out["title"] == "":
		out["title"] = "The last setup used"
	return out


func _play_or_pause() -> void:
	if playing:
		clock.paused = not clock.paused
	else:
		_play_again()


func _play_again() -> void:
	clock.paused = false
	_go(true, false)


## One frame forward; the first of the play when it has not begun.
func _one_frame() -> void:
	clock.step()
	if not _played:
		_go(true, false)


func _to_start() -> void:
	clock.paused = true
	_go(false, false)


func _set_speed(index: int) -> void:
	clock.speed = LabTime.SPEEDS[index]
	clock.paused = false
	_speed_buttons[index].button_pressed = true


func _set_looping(on: bool) -> void:
	_looping = on
	_loop_button.set_pressed_no_signal(on)
	if on and not playing:
		_play_again()


## Keys the station's scene never sees while the Lab takes them. True when it did.
func _take_key(event: InputEventKey) -> bool:
	if not event.pressed:
		return false
	match event.keycode:
		KEY_PERIOD:
			_one_frame()
			return true
	if event.echo:
		return false
	match event.keycode:
		KEY_SPACE:
			_play_or_pause()
		KEY_P:
			_play_again()
		KEY_BACKSPACE:
			_to_start()
		KEY_1, KEY_2, KEY_3:
			_set_speed(event.keycode - KEY_1)
		KEY_L:
			_set_looping(not _looping)
		KEY_PAGEUP:
			_pick_beside(-1)
		KEY_PAGEDOWN:
			_pick_beside(1)
		_:
			return false
	return true


## After the panel had its chance, so typing in a field reaches neither the Lab nor the view.
func _unhandled_key_input(event: InputEvent) -> void:
	if quiet:
		return
	if not _take_key(event as InputEventKey):
		_viewport.push_input(event, true)
	get_viewport().set_input_as_handled()


# --- Changed data ------------------------------------------------------------

func _process(_delta: float) -> void:
	if quiet or _state_line == null:
		return
	_state_line.text = "%.3f s   %s" % [clock.elapsed, "paused" if clock.paused else _speed_name(clock.speed)]
	_play_button.text = "Pause  (Space)" if playing and not clock.paused else "Play  (Space)"
	_says_line.text = station.says() if station != null else ""
	_says_line.visible = _says_line.text != ""
	# By the wall clock, so it goes on while the battle's stands still.
	if Time.get_ticks_msec() >= _look_at:
		_write_changes()
		_look_at = Time.get_ticks_msec() + int(DATA_EVERY * 1000.0)
		_look_at_data()


func _look_at_data() -> void:
	var changed := false
	for path: String in DATA:
		var sum := FileAccess.get_md5(path)
		if sum == "" or sum == _seen.get(path):
			continue
		var first := not _seen.has(path)
		_seen[path] = sum
		if first:
			continue
		changed = true
		_data_problems.erase(path)
		var problem := read_again(path)
		if problem != "":
			_data_problems[path] = problem
	if changed:
		_show_problems(_problems)
		if _data_problems.is_empty():
			_go(_played)


## Reads a data file again in place of what is loaded, or, where every battle reads the file
## itself, only checks it. Returns what is wrong with it, "" when it was taken.
func read_again(path: String) -> String:
	var name := path.trim_prefix("res://")
	match path:
		SPELLS:
			return "" if SpellCatalog.reloadCatalog() else "%s has a mistake; the console tells which" % name
		SHAPES:
			return "" if not FormationGrid.load_spells().is_empty() else "%s has a mistake" % name
		POOL:
			var wrong := FormationPool.validate(JSON.parse_string(FileAccess.get_file_as_string(path)))
			return "" if wrong == "" else "%s: %s" % [name, wrong]
	return "%s is no file the Lab reads" % name


# --- Panel -------------------------------------------------------------------

func _build_panel(from_command: bool) -> void:
	var window := get_window()
	window.title = "Lab"
	var room := DisplayServer.screen_get_usable_rect(window.current_screen)
	window.size = WINDOW.min(room.size - Vector2i(20, 60))
	window.move_to_center()
	# The clock keeps the pace; the screen's would slow down the openings.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var back := ColorRect.new()
	back.color = Color(0.2, 0.2, 0.23)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var sides := HBoxContainer.new()
	sides.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sides)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sides.add_child(left)
	_holder = Control.new()
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.clip_contents = true
	_holder.resized.connect(_place_view)
	left.add_child(_holder)
	_view = View.new()
	_view.screen = _viewport
	_view.texture = _viewport.get_texture()
	_holder.add_child(_view)
	_viewport.size_changed.connect(_place_view)
	left.add_child(_build_list())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = PANEL_WIDTH
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sides.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.theme = Theme.new()
	panel.theme.default_font_size = PANEL_FONT_SIZE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)
	_build_cases(panel)
	_build_clock(panel)
	_problem_line = Label.new()
	_problem_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem_line.add_theme_color_override("font_color", PROBLEM_COLOR)
	panel.add_child(_problem_line)
	_says_line = Label.new()
	_says_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_says_line)
	_field_rows = VBoxContainer.new()
	panel.add_child(_field_rows)
	if not from_command:
		var note := Label.new()
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.text = "Not started with tools/lab/lab.ps1: frames are not of equal length."
		panel.add_child(note)


func _build_cases(panel: Container) -> void:
	_cases = LabCase.kept() + LabCase.saved()
	var top := HBoxContainer.new()
	panel.add_child(top)
	_picker = OptionButton.new()
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.clip_text = true
	_picker.fit_to_longest_item = false
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.add_item("(a setup of your own)")
	for path in _cases:
		var case := LabCase.read(path)
		_picker.add_item(case["title"] if path.begins_with(LabCase.CASES) else "%s: %s" % [case["name"], case["title"]])
	_picker.item_selected.connect(func(index: int) -> void:
		if index > 0:
			_pick(_cases[index - 1]))
	top.add_child(_picker)
	for step: int in [-1, 1]:
		var button := _button(top, "PgUp" if step < 0 else "PgDn", _pick_beside.bind(step))
		button.size_flags_horizontal = Control.SIZE_FILL
		button.tooltip_text = "The case before" if step < 0 else "The next case"
	var row := HFlowContainer.new()
	panel.add_child(row)
	for station_id: String in _stations:
		var station_script: Script = _stations[station_id]
		var made: Node = station_script.new()
		var button := _button(row, made.title(), _pick_station.bind(station_id))
		button.toggle_mode = true
		_station_buttons[station_id] = button
		made.free()


func _build_clock(panel: Container) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	_play_button = _button(grid, "Play  (Space)", _play_or_pause)
	_button(grid, "Again  (P)", _play_again)
	_button(grid, "One frame  (.)", _one_frame)
	_button(grid, "To the start  (Backspace)", _to_start)
	var row := HBoxContainer.new()
	panel.add_child(row)
	var group := ButtonGroup.new()
	for index in LabTime.SPEEDS.size():
		var button := _button(row, "%s  (%d)" % [_speed_name(LabTime.SPEEDS[index]), index + 1], _set_speed.bind(index))
		button.toggle_mode = true
		button.button_group = group
		_speed_buttons.append(button)
	_loop_button = _button(row, "Loop  (L)", Callable())
	_loop_button.toggle_mode = true
	_loop_button.toggled.connect(_set_looping)
	_speed_buttons[-1].button_pressed = true
	_state_line = Label.new()
	panel.add_child(_state_line)


static func _speed_name(speed: float) -> String:
	return "x" + str(speed).trim_suffix(".0")


func _button(parent: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_list() -> Tree:
	_list = Tree.new()
	_list.custom_minimum_size.y = LIST_HEIGHT
	_list.focus_mode = Control.FOCUS_NONE
	_list.columns = 3
	_list.hide_root = true
	_list.column_titles_visible = true
	for column in 3:
		_list.set_column_title(column, ["Seconds", "Event", ""][column])
		_list.set_column_title_alignment(column, HORIZONTAL_ALIGNMENT_LEFT)
		_list.set_column_expand(column, column == 2)
		_list.set_column_custom_minimum_width(column, 90)
	return _list


## The view in the middle of its room: enlarged by whole pixels only, or shrunk to fit.
func _place_view() -> void:
	var size := Vector2(_viewport.size)
	var scale := minf(_holder.size.x / size.x, _holder.size.y / size.y)
	if scale >= 1.0:
		scale = floorf(scale)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if scale >= 1.0 else CanvasItem.TEXTURE_FILTER_LINEAR
	_view.size = size * scale
	_view.position = ((_holder.size - _view.size) * 0.5).floor()


func _show_beats() -> void:
	if _list == null:
		return
	_list.clear()
	var root := _list.create_item()
	var last: TreeItem
	for beat in beats:
		last = _list.create_item(root)
		last.set_text(0, "%.3f" % beat["at"])
		last.set_text(1, beat["what"])
		last.set_text(2, beat["detail"])
	if last != null:
		_list.scroll_to_item(last)


func _show_problems(problems: Array) -> void:
	_problems = problems
	if _problem_line != null:
		_problem_line.text = "\n".join(_data_problems.values() + problems)
		_problem_line.visible = _problem_line.text != ""


## Makes the fields' controls anew, unless they already show just this.
func _show_fields() -> void:
	for station_id: String in _station_buttons:
		_station_buttons[station_id].set_pressed_no_signal(station_id == _case["station"])
	var fields: Array[Dictionary] = station.fields()
	var shown := _fields_text(fields)
	if shown == _shown_fields:
		return
	_shown_fields = shown
	_controls.clear()
	for child in _field_rows.get_children():
		child.queue_free()
	for field in fields:
		if field.has("group"):
			var heading := Label.new()
			heading.text = field["group"]
			heading.add_theme_color_override("font_color", GROUP_COLOR)
			_field_rows.add_child(heading)
		var several := LabCase.is_several(field)
		var row: BoxContainer = VBoxContainer.new() if several else HBoxContainer.new()
		_field_rows.add_child(row)
		var label := Label.new()
		label.text = field["label"]
		label.custom_minimum_size.x = LABEL_WIDTH
		label.tooltip_text = field.get("tip", "")
		label.mouse_filter = Control.MOUSE_FILTER_STOP if field.has("tip") else Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
		var control := _control(field, station.setup[field["key"]])
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(control)


func _control(field: Dictionary, value: Variant) -> Control:
	var key: String = field["key"]
	match field["kind"]:
		"choice":
			return _several(field, value) if LabCase.is_several(field) else _one(field, value)
		"number":
			var number := SpinBox.new()
			number.min_value = field["options"][0]
			number.max_value = field["options"][1]
			number.value = value
			number.value_changed.connect(func(to: float) -> void: _set_field(key, int(to)))
			number.get_line_edit().text_submitted.connect(func(_text: String) -> void:
				number.get_line_edit().release_focus())
			return number
		"slider":
			return _slider(field, value)
		"color":
			var picker := ColorPickerButton.new()
			picker.focus_mode = Control.FOCUS_NONE
			picker.edit_alpha = false
			picker.color = Color(value)
			picker.custom_minimum_size.y = 24
			picker.color_changed.connect(func(to: Color) -> void: _set_field(key, to.to_html(false)))
			return picker
		"toggle":
			var toggle := CheckBox.new()
			toggle.focus_mode = Control.FOCUS_NONE
			toggle.button_pressed = value
			toggle.toggled.connect(func(on: bool) -> void: _set_field(key, on))
			return toggle
	var line := LineEdit.new()
	line.text = value
	line.text_submitted.connect(func(text: String) -> void:
		line.release_focus()
		_set_field(key, text))
	return line


func _fields_text(fields: Array[Dictionary]) -> String:
	return var_to_str([_case["station"], fields, station.setup])


## A slider and its number, which can be typed. A right click goes back to the default.
func _slider(field: Dictionary, value: float) -> Container:
	var row := HBoxContainer.new()
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	# The wheel scrolls the panel.
	slider.scrollable = false
	slider.min_value = field["options"][0]
	slider.max_value = field["options"][1]
	slider.step = field["options"][2]
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_FILL
	slider.tooltip_text = "%s\nRight click: back to %s" % [field.get("tip", field["label"]), field["default"]]
	slider.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			slider.value = field["default"])
	row.add_child(slider)
	var number := SpinBox.new()
	number.custom_minimum_size.x = NUMBER_WIDTH
	slider.share(number)
	number.get_line_edit().text_submitted.connect(func(_text: String) -> void: number.get_line_edit().release_focus())
	row.add_child(number)
	slider.value_changed.connect(func(to: float) -> void: _set_field(field["key"], to))
	_controls[field["key"]] = slider
	return row


func _one(field: Dictionary, value: Variant) -> OptionButton:
	var list := OptionButton.new()
	list.focus_mode = Control.FOCUS_NONE
	list.clip_text = true
	list.fit_to_longest_item = false
	var options := LabCase.options(field)
	for option: Dictionary in options:
		list.add_item(option["label"])
		if option["value"] == value:
			list.select(list.item_count - 1)
	list.item_selected.connect(func(index: int) -> void: _set_field(field["key"], options[index]["value"]))
	return list


func _several(field: Dictionary, value: Array) -> Container:
	var boxes := GridContainer.new()
	boxes.columns = 2
	boxes.add_theme_constant_override("v_separation", -4)
	var options := LabCase.options(field)
	for option: Dictionary in options:
		var box := CheckBox.new()
		box.text = option["label"]
		box.tooltip_text = option["label"]
		box.clip_text = true
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.focus_mode = Control.FOCUS_NONE
		box.button_pressed = value.has(option["value"])
		box.toggled.connect(func(_on: bool) -> void:
			var chosen: Array = []
			for index in options.size():
				if (boxes.get_child(index) as CheckBox).button_pressed:
					chosen.append(options[index]["value"])
			_set_field(field["key"], chosen))
		boxes.add_child(box)
	return boxes


## The viewport's picture, passing the mouse on to it.
class View:
	extends TextureRect

	var screen: SubViewport

	func _init() -> void:
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mouse_exited.connect(_point_nowhere)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			get_viewport().gui_release_focus()
		screen.push_input(event.xformed_by(Transform2D.IDENTITY.scaled(Vector2(screen.size) / size)), true)

	func _point_nowhere() -> void:
		var event := InputEventMouseMotion.new()
		event.position = Vector2(-1.0, -1.0)
		screen.push_input(event, true)
