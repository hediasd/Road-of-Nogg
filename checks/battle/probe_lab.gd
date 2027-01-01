## The Lab (`tools/lab/`), without its window.
##
## 1. CASES. Every file in `tools/lab/cases/` is a case of a station there is, named after
##    it, whose setup says only what the station's fields allow. It opens, plays to its end
##    and closes without a problem, and leaves no node behind. The reactions show every kind
##    of event there is.
## 2. CLOCK. Paused, nothing moves; one frame forward is always 1/60 s, and one event of a
##    play starts at the same time however it is stepped or slowed.
## 3. LEAVING. A case closed in the middle of a play, or for another one, leaves nothing.
## 4. DATA. Each file the Lab watches can be read again.
##
## An error printed by anything on the way is a failure too. A script cannot see those, so
## this one runs itself a second time with `--inner` for the four above, and reads what that
## run printed.

extends SceneTree

const Lab = preload("res://tools/lab/Lab.gd")
const LabCase = preload("res://tools/lab/LabCase.gd")
const LabTime = preload("res://tools/lab/LabTime.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")

const MARKER_OK := "LAB_OK"
const MARKER_FAIL := "LAB_FAILURE"
const INNER := "--inner"
const INNER_DONE := "LAB_INNER_DONE"
## Seconds the inner run may take; the manifest allows a little more.
const INNER_LIMIT := 110
const FRAME := 1.0 / 60.0
## Played in 2 and 3: a hit long enough into the play to be stepped to.
const SAMPLE := "res://tools/lab/cases/reactions_hit.json"

var failures: Array[String] = []
var _lab


func _init() -> void:
	process_frame.connect(_run_inner if OS.get_cmdline_user_args().has(INNER) else _run_outer, CONNECT_ONE_SHOT)


# --- Outside -----------------------------------------------------------------

func _run_outer() -> void:
	var log_path := ProjectSettings.globalize_path(Paths.pathFor(Paths.LAB, "probe_%d.log" % OS.get_process_id()))
	Paths.ensureParent(log_path)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--fixed-fps", "60", "--log-file", log_path, "--script", "res://checks/battle/probe_lab.gd", "--", INNER])
	var waited := 0
	while OS.is_process_running(pid) and waited < INNER_LIMIT * 10:
		waited += 1
		OS.delay_msec(100)
	if OS.is_process_running(pid):
		OS.kill(pid)
		failures.append("the inner run took more than %d s" % INNER_LIMIT)
	var told := FileAccess.get_file_as_string(log_path)
	DirAccess.remove_absolute(log_path)
	_require(told.contains(INNER_DONE), "the inner run did not get to its end")
	for line in told.split("\n"):
		if line.begins_with(MARKER_FAIL):
			failures.append(line.trim_prefix(MARKER_FAIL + ": ").strip_edges())
		elif line.contains("ERROR:"):
			failures.append("it printed %s" % line.strip_edges())
		elif line.begins_with("LAB "):
			print(line.strip_edges())
	if failures.is_empty():
		print(MARKER_OK)
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(0 if failures.is_empty() else 1)


# --- Inside ------------------------------------------------------------------

func _run_inner() -> void:
	_lab = (load("res://tools/lab/Lab.tscn") as PackedScene).instantiate()
	_lab.quiet = true
	root.add_child(_lab)
	await process_frame
	await _check_cases()
	await _check_clock()
	await _check_leaving()
	for path: String in Lab.DATA:
		var problem: String = _lab.read_again(path)
		_require(problem == "", problem)
	for failure in failures:
		print("%s: %s" % [MARKER_FAIL, failure])
	print(INNER_DONE)
	quit()


func _check_cases() -> void:
	var stations := LabCase.stations()
	_require(not stations.has(""), "a station has no id")
	var paths := LabCase.kept()
	_require(not paths.is_empty(), "there is no case")
	_require(LabCase.find("").size() == 1, "started without a case, the Lab finds nothing to open")
	var kinds := {}
	var nodes := _nodes()
	for path in paths:
		var case := LabCase.read(path)
		var name: String = case["name"]
		_require(name.begins_with(case["station"] + "_"), "%s does not start with its station's id" % name)
		_require(case["title"] != "", "%s has no title" % name)
		for problem: String in await _lab.open_case(case):
			failures.append("%s: %s" % [name, problem])
		if _lab.station != null:
			await _lab.play_case()
			_require(not _lab.playing and _lab.beats[-1]["what"] == Lab.OVER, "%s does not play to its end" % name)
			_require(_lab.station.problem == "", "%s: %s" % [name, _lab.station.problem])
			if case["station"] == "reactions":
				for beat: Dictionary in _lab.beats:
					kinds[beat["what"]] = true
		await _lab.close_case()
		_require(_nodes() == nodes, "%s leaves %d nodes behind" % [name, _nodes() - nodes])
		nodes = _nodes()
	for kind: String in Rules.EVENT_KINDS:
		_require(kinds.has(kind), "no case of the reactions shows a %s" % kind)
	print("LAB %d cases of %d stations" % [paths.size(), stations.size()])


func _check_clock() -> void:
	var case := LabCase.read(SAMPLE)
	await _lab.open_case(case)
	await _lab.play_case()
	var hit: Dictionary = _lab.beats[0]
	var clock: LabTime = _lab.clock

	# The first one is asked for before the case is open, as the panel's key does.
	clock.step()
	await _lab.open_case(case)
	_lab.play_case()
	var frames := roundi(hit["at"] / FRAME)
	for frame in range(1, frames + 1):
		if frame > 1:
			clock.step()
		for idle in 4:
			await process_frame
		_require(absf(clock.elapsed - frame * FRAME) < 0.0001, "after %d frames forward it is %.4f s" % [frame, clock.elapsed])
		_require(_lab.beats.size() == (1 if frame == frames else 0), "a frame forward shows %d events after %d frames"
			% [_lab.beats.size(), frame])
	_require(str(_lab.beats) == str([hit]), "stepped, the hit is %s, not %s" % [_lab.beats, hit])

	await _lab.open_case(case)
	clock.paused = false
	clock.speed = LabTime.SPEEDS[0]
	await _lab.play_case()
	_require(_lab.beats[0]["what"] == hit["what"] and absf(_lab.beats[0]["at"] - hit["at"]) < FRAME + 0.0001,
		"slowed, the hit is %s, not %s" % [_lab.beats[0], hit])
	clock.speed = 1.0
	await _lab.close_case()


func _check_leaving() -> void:
	var case := LabCase.read(SAMPLE)
	var nodes := _nodes()
	await _lab.open_case(case)
	_lab.play_case()
	while _lab.beats.is_empty():
		await process_frame
	# Another opening takes over in the middle of the play, and a third in the middle of that.
	_lab.open_case(case)
	for frame in 5:
		await process_frame
	await _lab.open_case(case)
	_require(_lab.station != null and not _lab.playing, "an opening does not take over from a play")
	_lab.play_case()
	for frame in 10:
		await process_frame
	await _lab.close_case()
	# Long enough for whatever still waits to wake.
	_lab.clock.mode = LabTime.Mode.RUN
	await create_timer(3.0).timeout
	_require(_nodes() == nodes, "leaving in the middle leaves %d nodes" % (_nodes() - nodes))


func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		+ Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _require(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)
