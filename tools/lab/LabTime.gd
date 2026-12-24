## LabTime - the Lab's clock: pause, one frame, slow motion, and the battle time that events
## and pictures are told in.
##
## Everything goes through `Engine.time_scale`, which slows the battle's tweens, its waits
## and its shaders alike, and which nothing in the battle reads. The Lab runs with
## `--fixed-fps 60`, so a frame is exactly 1/60 s of battle time however long it took to
## draw. One frame forward is then one frame at full speed between two at a standstill, and
## always the same amount. In return nothing keeps the frames to the wall clock, so this
## does, unless `live` is off.

extends Node

const SPEEDS := [0.1, 0.25, 1.0]
const FRAME_USEC := 16667
const SHADER_ROLLOVER := "rendering/limits/time/time_rollover_secs"

## RUN goes by `speed` and `paused`. HURRY, for the opening nobody watches, is full speed
## without waiting for the wall clock. HOLD stands still.
enum Mode {RUN, HURRY, HOLD}

var mode := Mode.RUN:
	set(value):
		mode = value
		_apply()
var speed := 1.0:
	set(value):
		speed = value
		_apply()
var paused := false:
	set(value):
		paused = value
		_stepping = false
		_apply()
## Whether frames wait for the wall clock. Off for pictures and checks.
var live := true
## Battle time in seconds since it was last set to 0.
var elapsed := 0.0

var _stepping := false
## When the next frame may begin, on the wall clock.
var _due := 0
var _rollover: float = ProjectSettings.get_setting(SHADER_ROLLOVER)


func _init() -> void:
	# Before anything a station has, so `elapsed` is right for whatever happens in a frame.
	process_priority = -1000


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## One frame forward, then paused.
func step() -> void:
	paused = true
	_stepping = true
	_apply()


func _process(delta: float) -> void:
	elapsed += delta
	# Not the frames of an opening: a step asked for before it is the play's first.
	if _stepping and mode == Mode.RUN and delta > 0.0:
		_stepping = false
		_apply()
	if live and mode != Mode.HURRY:
		var now := Time.get_ticks_usec()
		if now < _due:
			OS.delay_usec(_due - now)
		_due = maxi(_due, now) + FRAME_USEC


## Takes effect with the next frame.
func _apply() -> void:
	match mode:
		Mode.HURRY:
			Engine.time_scale = 1.0
		Mode.HOLD:
			Engine.time_scale = 0.0
		_:
			Engine.time_scale = 1.0 if _stepping else 0.0 if paused else speed


## Sends the shaders' TIME back to 0, so the sky's clouds are the same in every opening.
## TIME cannot be set. But it wraps, and here it wraps at next to nothing while one frame is
## drawn. Keep the clock on hold meanwhile.
func restart_shaders() -> void:
	ProjectSettings.set_setting(SHADER_ROLLOVER, 1e-300)
	# Two, since the first may begin before anything more is drawn. Waiting for the drawing
	# itself would never end without a window, or with a minimized one.
	await get_tree().process_frame
	await get_tree().process_frame
	ProjectSettings.set_setting(SHADER_ROLLOVER, _rollover)
