## Every spell effect of the catalog, the sparkles aside, strikes the same poses as when
## `checks/fixtures/effect_poses.json` was recorded.
##
## Each effect is cast the same way, on its own, and sought to 241 even times of its
## length. Of a cube effect the pose buffer is read, of a ritual its Sprite3D children. The
## fixture holds for each effect a SHA-256 sum of every 40 of those steps (the last sum has
## the 241st too), its duration and the seconds until its impact.
##
## `-- --record` writes the recording instead of comparing with it. Do that only after a
## deliberate change of how an effect looks or is timed, never to silence a failure.

extends SceneTree

const Catalog = preload("res://effects/SpellVfxCatalog.gd")
const Context = preload("res://effects/VfxCastContext.gd")
const Playback = preload("res://effects/VfxPlayback.gd")

const FIXTURE := "res://checks/fixtures/effect_poses.json"
## Loaded only if it is there, since it came after this recording was first made.
const CURVES := "res://battle/formation/FormationCurves.gd"
const MARKER_OK := "EFFECT_POSES_OK"
const MARKER_FAIL := "EFFECT_POSES_FAILURE"
const RECORD := "--record"
## The sparkles draw on the screen, not by poses.
const SKIPPED := ["cross_filter_sparkles"]
const STEPS := 240
const PARTS := 6
const PART := 40
const IMPACT := Vector3(5.5, 0.0, 1.0)

var failures: Array[String] = []
var _curves: Script


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	if ResourceLoader.exists(CURVES):
		_curves = load(CURVES)
		_curves.call("clear")
	var seen := {}
	for row: Dictionary in Catalog.entries():
		var profile: String = row["profile_id"]
		if not SKIPPED.has(profile):
			seen[profile] = _record(profile)
	print("EFFECT_POSES %d effects" % seen.size())
	if OS.get_cmdline_user_args().has(RECORD):
		_write(seen)
	else:
		_compare(seen)
	if failures.is_empty():
		print(MARKER_OK)
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(0 if failures.is_empty() else 1)


func _record(profile: String) -> Dictionary:
	var parent := Node3D.new()
	root.add_child(parent)
	var effect: Playback = Catalog.create(profile, parent, Vector3.ZERO, Color.WHITE)
	effect.configure_cast_context(Context.create(0, Vector3.ZERO, IMPACT, [1], [IMPACT],
		[Context.DEFAULT_TARGET_BODY_BOUNDS]))
	effect.play(7, Playback.MODE_BATTLE)
	effect.set_process(false)

	var sums: Array = []
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for step in STEPS + 1:
		effect.seek_normalized(float(step) / float(STEPS))
		hashing.update(var_to_bytes(_pose(effect)))
		if step == STEPS or ((step + 1) % PART == 0 and sums.size() < PARTS - 1):
			sums.append(hashing.finish().hex_encode())
			if step != STEPS:
				hashing.start(HashingContext.HASH_SHA256)

	var hold: float = effect.call("get_action_hold_seconds") if effect.has_method("get_action_hold_seconds") \
		else effect.get_total_duration() * Catalog.actionHoldFraction(profile)
	var out := {"sums": sums, "duration": _round(effect.get_total_duration()), "hold": _round(hold)}
	effect.dispose()
	parent.free()
	return out


## What the effect shows now.
func _pose(effect: Playback) -> Array:
	var out: Array = []
	if effect.has_method("get_pose_buffer"):
		var buffer = effect.call("get_pose_buffer")
		var count: int = buffer.count
		out = [count, buffer.ids.slice(0, count), buffer.positions.slice(0, count), buffer.sizes.slice(0, count),
			buffer.yaws.slice(0, count), buffer.roles.slice(0, count)]
	else:
		for child: Node in effect.get_children():
			if child is Sprite3D:
				out.append([child.position, child.scale, child.frame, child.visible])
	if out.is_empty():
		failures.append("%s shows nothing that can be recorded" % effect.name)
	return out


func _round(value: float) -> float:
	return snappedf(value, 0.000001)


func _write(seen: Dictionary) -> void:
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	if file == null:
		failures.append("cannot write %s" % FIXTURE)
		return
	file.store_string(JSON.stringify(seen, "\t") + "\n")
	print("EFFECT_POSES recorded %s" % FIXTURE)


func _compare(seen: Dictionary) -> void:
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not recorded is Dictionary:
		failures.append("cannot read %s" % FIXTURE)
		return
	for profile: String in recorded:
		if not seen.has(profile):
			failures.append("%s is recorded and the catalog has no such effect" % profile)
	for profile: String in seen:
		if not recorded.has(profile):
			failures.append("%s is not in the recording" % profile)
			continue
		var now: Dictionary = seen[profile]
		var then: Dictionary = recorded[profile]
		for key in ["duration", "hold"]:
			if absf(float(now[key]) - float(then[key])) > 0.0000005:
				failures.append("%s: its %s is %f s, it was %f" % [profile, key, now[key], then[key]])
		for part in PARTS:
			if now["sums"][part] != then["sums"][part]:
				failures.append("%s: its poses differ in sixth %d of its time" % [profile, part + 1])
