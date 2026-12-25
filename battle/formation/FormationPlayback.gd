## FormationPlayback - what a formation battle's events look like.
##
## It turns one action's events into lunges, knocks, dodges, flashes, numbers, steps,
## pushes, falls and summons, and starts a spell's effect. How a hit or a cast looks, and
## when it lands, is decided here and nowhere else; the effects on the board are
## `FormationSpellEffects`'.
##
## It owns the units on the board, since a summon joins and the fallen fade in the middle
## of an action. `FormationBattle` puts them up, says what to play, and reads the table
## for the camera, the bars and the marks.
##
## How long a movement takes and how it goes from its start to its end are
## `FormationCurves`'; how far it goes, and what waits for what, is decided here.
##
## It never asks the rules anything. A unit is the entry it was put up with, and it stands
## on the tile it was last shown on. So a list of events may just as well be written by
## hand, whether or not a rule would allow it.
##
## Whatever waits checks when it wakes that the board was not cleared meanwhile, so leaving
## in the middle of an action is always safe.

extends Node

## An event began to show, `seconds` of battle time after `play` was called. An event that
## only the prompt tells of (Defend, Wait, a spell that caught nobody) is signalled too.
signal started(event: Dictionary, seconds: float)

## A movement begins: {"owner", "name", "label", "unit": the unit's id, "from": seconds of
## battle time after `play` was called, "seconds": how long it takes, "usual": how long
## without its LENGTH, "rows": its usual curve, "free": whether its ends may be at any height,
## "bent": whether its own LENGTH counts here}. For the Lab.
signal moved(movement: Dictionary)

const RulesScript = preload("res://battle/formation/FormationRules.gd")
const SpellEffectsScript = preload("res://battle/formation/FormationSpellEffects.gd")
const HopNumberScript = preload("res://battle/formation/FormationHopNumber.gd")
const CurvesScript = preload("res://battle/formation/FormationCurves.gd")
const MotionCurveScript = preload("res://effects/MotionCurve.gd")
const BillboardScript = preload("res://effects/DamageNumberBillboard.gd")
const NoggThemeScript = preload("res://ui/NoggTheme.gd")

const FLASH_COLOR := Color(1.0, 0.92, 0.55)

## Distances in world units; delays and gaps in seconds. The movements' own times are in
## `FormationCurves.MOVEMENTS`.
const LUNGE := 0.3
const DODGE_DISTANCE := 0.35
const DODGE_HEIGHT := 0.18
const KNOCK_DISTANCE := 0.1
const TARGET_STAGGER := 0.09
## Between two strikes of one action, and between two hits of one spell on one unit.
const STRIKE_GAP := 0.3
const LINE_GAP := 0.2
const DOWN_DELAY := 0.35
## How long an action without a number stays up, so its line can be read.
const READ_TIME := 0.5
## Gap between the top of the sprite and the bottom of its number.
const NUMBER_CLEARANCE := 0.12
## Numbers in one action take turns above the head and this far below, in glyph
## heights: a hop is one glyph high, so neither a unit's next number nor its
## neighbour's prints over one still showing.
const NUMBER_DROP := 2.1

## The movements a unit makes at an event that comes with a number, or just has to be read.
const REACTIONS := {
	RulesScript.EVENT_HIT: ["knock"],
	RulesScript.EVENT_MISS: ["dodge", "dodge_hop"],
	RulesScript.EVENT_HEAL: [],
	RulesScript.EVENT_EFFECT: ["flash"],
}

## id -> {entry, tile, root, sprite, shadow, height, rest, motion} and, for one drawn in
## several pictures, `animation`. `tile` is the one the
## unit is shown on, `rest` where it stands when nothing moves it, and `motion` the tween
## moving it now. Others only read it.
var units := {}
## The screen height the numbers stay below, in pixels: the prompt's lower edge.
var number_ceiling := 0.0
var effects := SpellEffectsScript.new()

var _stage
## Holds the units, in the stage's space.
var _arena: Node3D
var _boards
var _number_layer: Control
var _build: Callable
## Counts the boards cleared so far.
var _run := 0
## Battle time since the action now playing began.
var _seconds := 0.0


## `build` makes a unit's nodes from its entry, as {root, sprite, shadow, height}, without
## placing them.
func setup(stage, arena: Node3D, boards, number_layer: Control, build: Callable) -> void:
	_stage = stage
	_arena = arena
	_boards = boards
	_number_layer = number_layer
	_build = build
	effects.name = "SpellEffects"
	effects.setup(stage, arena)
	add_child(effects)


func _process(delta: float) -> void:
	_seconds += delta


# --- Units -------------------------------------------------------------------

## Takes everything off the board and stops what is playing.
func clear() -> void:
	_run += 1
	effects.clear()
	for id: int in units:
		root(id).queue_free()
	units.clear()
	for number in _number_layer.get_children():
		number.queue_free()


## Stands a unit on the middle of its tile. It needs the
## keys `id`, `team` and `tile` of a `FormationRules` entry, `behaviour` for a turret, and
## whatever `build` reads.
func put(entry: Dictionary) -> void:
	var id := int(entry["id"])
	var unit: Dictionary = _build.call(entry)
	unit.merge({"entry": entry, "tile": entry["tile"], "motion": null})
	units[id] = unit
	unit["rest"] = home(id)
	root(id).position = unit["rest"]
	_arena.add_child(root(id))


func root(id: int) -> Node3D:
	return units[id]["root"] as Node3D


## Where the unit stands, on its own turn too: the marks tell whose turn it is.
func home(id: int) -> Vector3:
	return _stage.tile_position(_team(id), units[id]["tile"])


## The point just above a unit's head, in screen pixels.
func head_screen_position(id: int) -> Vector2:
	return _stage.camera().unproject_position(root(id).global_position
		+ Vector3(0.0, float(units[id]["height"]) + NUMBER_CLEARANCE, 0.0))


func _team(id: int) -> int:
	return int(units[id]["entry"]["team"])


func _is_turret(id: int) -> bool:
	return str((units[id]["entry"] as Dictionary).get("behaviour", "")) == RulesScript.BEHAVIOUR_TURRET


# --- Playing -----------------------------------------------------------------

## Plays one action's events and waits until the last of them, and the last movement, is
## over. Strikes follow each other, the units of a shape react one after another, and a unit
## falls once its last number has had a moment on screen.
##
##   actor     whose action it is
##   action    an elementless action: a lunge goes with every strike, which lands when
##             the lunge is first at its farthest. Defend, Wait or "": nothing goes
##             before the events. Any other name is a spell: the caster flashes, its
##             effect starts with that, and the events follow on the effect's impact,
##             but no sooner than the flash is over.
##             An actor with attack pictures plays them as an action that can hit begins.
##   events    as `FormationRules.act` returns them. Read are `kind`, `target`,
##             `amount`, `crit`, `strike` and, for a move or a push, `to`.
##   landing   where it lands, as `FormationRules.affected` tells it before the
##             action, or {}
##   fighters  the entries a summoned unit is found in, by its id
func play(actor: int, action: String, events: Array, landing: Dictionary = {}, fighters: Array = []) -> void:
	var run := _run
	_seconds = 0.0
	_boards.quiet = (landing.get("targets", []) as Array).size() > 1
	var strikes := RulesScript.is_basic(action)
	# When a blow lands, and when the last thing of the action is over.
	var lands := 0.0
	var end := 0.0
	if events.any(func(event: Dictionary) -> bool: return event["kind"] in [RulesScript.EVENT_HIT, RulesScript.EVENT_MISS]) \
			and action != "" and units[actor].has("animation"):
		units[actor]["animation"].attack()
	if strikes:
		var foes := {}
		for event: Dictionary in events:
			if event["kind"] in [RulesScript.EVENT_HIT, RulesScript.EVENT_MISS]:
				foes[int(event["strike"])] = int(event["target"])
		lands = seconds_of("lunge") * peak_of(curve_of("flash" if _is_turret(actor) else "lunge"))
		for blow: int in foes:
			_later(blow * STRIKE_GAP, _attack.bind(actor, foes[blow]))
			end = maxf(end, blow * STRIKE_GAP + seconds_of("lunge"))
	elif not action in [RulesScript.ACTION_DEFEND, RulesScript.ACTION_WAIT, ""]:
		_flash(actor)
		await _pause(maxf(seconds_of("flash"), effects.cast(action, actor, units, landing)))
		if run != _run:
			return

	# Unit -> its place in the order of reaction, how many numbers it has shown,
	# and when its last one comes.
	var slots := {}
	var counts := {}
	var last := {}
	var latest := 0.0
	for event: Dictionary in events:
		var kind := str(event["kind"])
		var target := int(event["target"])
		var at := 0.0
		var lasts := READ_TIME
		var nth := 0
		match kind:
			RulesScript.EVENT_HIT, RulesScript.EVENT_MISS, RulesScript.EVENT_HEAL, RulesScript.EVENT_EFFECT:
				if not slots.has(target):
					slots[target] = slots.size()
					counts[target] = 0
				at = int(event["strike"]) * STRIKE_GAP + lands if strikes \
					else int(slots[target]) * TARGET_STAGGER + int(counts[target]) * LINE_GAP
				if kind != RulesScript.EVENT_EFFECT:
					lasts = HopNumberScript.seconds_up(_number_text(event).length(), seconds_of("hop"))
				for movement: String in REACTIONS[kind]:
					lasts = maxf(lasts, seconds_of(movement))
				nth = int(slots[target]) + int(counts[target])
				counts[target] = int(counts[target]) + 1
				last[target] = at
			RulesScript.EVENT_DOWN:
				at = float(last.get(target, 0.0)) + DOWN_DELAY
				lasts = seconds_of("fall")
			RulesScript.EVENT_LEAVE:
				# Goes with its summoner, whose fall is the latest thing before it.
				at = latest
				lasts = seconds_of("fall")
			RulesScript.EVENT_PUSH:
				at = float(last.get(target, 0.0)) + seconds_of("knock")
				lasts = seconds_of("push")
			RulesScript.EVENT_MOVE:
				lasts = seconds_of("walk")
			RulesScript.EVENT_SUMMON:
				lasts = seconds_of("appear") + seconds_of("appear_glow") + READ_TIME
		_later(at, _show.bind(event, nth, fighters))
		latest = maxf(latest, at)
		end = maxf(end, at + lasts)
	await _pause(end)


## Shows one event; whether `nth` is even or odd places its number.
func _show(event: Dictionary, nth: int, fighters: Array) -> void:
	var target := int(event["target"])
	match str(event["kind"]):
		RulesScript.EVENT_HIT:
			_knock(target)
			_boards.hit(target, int(event["amount"]))
			_spawn_number(target, _number_text(event), nth,
				NoggThemeScript.TEXT_ACCENT if bool(event["crit"]) else NoggThemeScript.TEXT_PRIMARY)
		RulesScript.EVENT_MISS:
			_dodge(target)
			_spawn_number(target, _number_text(event), nth, NoggThemeScript.TEXT_PRIMARY)
		RulesScript.EVENT_HEAL:
			_boards.heal(target, int(event["amount"]))
			_spawn_number(target, _number_text(event), nth, NoggThemeScript.TEXT_HEAL)
		RulesScript.EVENT_EFFECT:
			_flash(target)
		RulesScript.EVENT_DOWN, RulesScript.EVENT_LEAVE:
			_vanish(target)
		RulesScript.EVENT_PUSH:
			units[target]["tile"] = event["to"]
			_slide(target, "push")
		RulesScript.EVENT_MOVE:
			units[target]["tile"] = event["to"]
			_slide(target, "walk")
		RulesScript.EVENT_SUMMON:
			for entry: Dictionary in fighters:
				if int(entry["id"]) == target:
					_appear(entry)
			if not units.has(target):
				push_error("FormationPlayback: no entry for the summoned unit %d" % target)
	started.emit(event, _seconds)


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Runs `what` in `seconds`, unless the board is cleared by then.
func _later(seconds: float, what: Callable) -> void:
	if seconds <= 0.0:
		what.call()
		return
	var run := _run
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if run == _run:
			what.call()
	, CONNECT_ONE_SHOT)


static func _number_text(event: Dictionary) -> String:
	return "MISS" if event["kind"] == RulesScript.EVENT_MISS else str(event["amount"])


func _spawn_number(id: int, text: String, nth: int, color: Color) -> void:
	var glyph: float = BillboardScript.ART_PIXELS_PER_GLYPH * BillboardScript.art_pixel()
	var anchor := head_screen_position(id)
	# Its glyphs and their hop stay under the prompt, which the far lane comes near.
	anchor.y = maxf(anchor.y, number_ceiling + glyph * 2.3) + (nth % 2) * NUMBER_DROP * glyph
	HopNumberScript.show_number(_number_layer, anchor, text, color, curve_of("hop"), seconds_of("hop"),
		_tell.bind(id, "hop", "hop"))


# --- Motion ------------------------------------------------------------------

## The curve a movement goes by: the one it was given, or its usual one.
static func curve_of(movement: String) -> MotionCurveScript:
	var given := CurvesScript.curve(CurvesScript.BATTLE, movement)
	return given if given != null else MotionCurveScript.from_rows(CurvesScript.MOVEMENTS[movement]["rows"])


## How long a movement takes now.
static func seconds_of(movement: String) -> float:
	return float(CurvesScript.MOVEMENTS[movement]["seconds"]) * CurvesScript.length(CurvesScript.BATTLE, movement)


## When a curve is first at its highest, as a share of its time. It is looked for at the
## dots too, where a sharp peak is, and not only at equal steps.
static func peak_of(curve: MotionCurveScript) -> float:
	var times: Array[float] = []
	for step in 257:
		times.append(step / 256.0)
	for dot in curve.dots:
		times.append(dot[0])
	times.sort()
	var peak := 0.0
	var highest := curve.at(0.0)
	for time in times:
		# More than a rounding higher, or a flat top would count from anywhere on it.
		if curve.at(time) > highest + 1e-6:
			highest = curve.at(time)
			peak = time
	return peak


## Has `tween` play a movement of the unit, with or without a curve of its own. All are
## played by this but the hop of a number's digits. `look` gets how far along it is, as the
## curve says, and the share of its time that is gone. `clock` is the movement whose time it
## takes, where that is another one's.
##
## A tween steps in the frame it was made in, and hands what a step has left over to what
## follows. So two movements on one tween follow each other without losing a frame.
func _drive(tween: Tween, id: int, movement: String, look: Callable, clock := "") -> void:
	if clock == "":
		clock = movement
	var curve := curve_of(movement)
	var seconds := seconds_of(clock)
	var told := [false]
	tween.tween_method(func(time: float) -> void:
		if not told[0]:
			told[0] = true
			_tell(time * seconds, id, movement, clock)
		look.call(curve.at(time), time)
	, 0.0, 1.0, seconds)


## Signals a movement that began `gone` seconds ago.
func _tell(gone: float, id: int, movement: String, clock: String) -> void:
	var usual: Dictionary = CurvesScript.MOVEMENTS[movement]
	moved.emit({"owner": CurvesScript.BATTLE, "name": movement, "label": usual["label"], "unit": id,
		"from": maxf(_seconds - gone, 0.0), "seconds": seconds_of(clock),
		"usual": float(CurvesScript.MOVEMENTS[clock]["seconds"]), "rows": usual["rows"],
		"free": usual["free"], "bent": movement == clock})


## A new tween for where the unit is, in place of the one moving it now. It belongs to the
## unit's node, so it goes with it. Whoever takes one ends it with the unit at its `rest`.
func _motion(id: int) -> Tween:
	var running := units[id]["motion"] as Tween
	if running != null:
		running.kill()
	var tween := root(id).create_tween()
	units[id]["motion"] = tween
	return tween


## Slides the unit from where it is to its tile.
func _slide(id: int, movement: String) -> void:
	var body := root(id)
	var from := body.position
	var rest := home(id)
	units[id]["rest"] = rest
	var tween := _motion(id)
	_drive(tween, id, movement, func(height: float, _time: float) -> void:
		body.position = from.lerp(rest, height))
	tween.tween_callback(body.set_position.bind(rest))


## One blow: a lunge at the target, or a flash from a turret, as long as a lunge. The way
## out begins where the unit is, even if that is not its rest.
func _attack(id: int, target: int) -> void:
	if _is_turret(id):
		_flash(id, "lunge")
		return
	var body := root(id)
	var from := body.position
	var rest: Vector3 = units[id]["rest"]
	var out := rest + (units[target]["rest"] as Vector3 - rest).normalized() * LUNGE
	var peak := peak_of(curve_of("lunge"))
	var tween := _motion(id)
	_drive(tween, id, "lunge", func(height: float, time: float) -> void:
		body.position = (from if time < peak else rest).lerp(out, height))
	tween.tween_callback(body.set_position.bind(rest))


## To FLASH_COLOR and back to white. The way there begins with the colour the sprite has.
## A flash still going is not stopped: the newer one has the last word in every frame.
func _flash(id: int, clock := "flash") -> void:
	var sprite := units[id]["sprite"] as Sprite3D
	var peak := peak_of(curve_of("flash"))
	# Read at the first step, when the one still going has already had its own.
	var from: Array[Color] = []
	_drive(sprite.create_tween(), id, "flash", func(height: float, time: float) -> void:
		if from.is_empty():
			from.append(sprite.modulate)
		var color := (from[0] if time < peak else Color.WHITE).lerp(FLASH_COLOR, clampf(height, 0.0, 1.0))
		sprite.modulate = Color(color, sprite.modulate.a)
	, clock)


## Taking a hit: one abrupt step away from the attackers, a short stay, and an
## abrupt step back. No easing, no shake, no blink.
func _knock(id: int) -> void:
	var body := root(id)
	var rest: Vector3 = units[id]["rest"]
	var away: Vector3 = -_stage.toward_enemy(_team(id)) * KNOCK_DISTANCE
	var tween := _motion(id)
	body.position = rest + away * curve_of("knock").at(0.0)
	_drive(tween, id, "knock", func(height: float, _time: float) -> void:
		body.position = rest + away * height)
	tween.tween_callback(body.set_position.bind(rest))


## The miss: a quick hop away from the attackers, a short hold, and a smaller hop
## home. How far and how high are two movements side by side.
func _dodge(id: int) -> void:
	var body := root(id)
	var rest: Vector3 = units[id]["rest"]
	var away: Vector3 = -_stage.toward_enemy(_team(id)) * DODGE_DISTANCE
	var tween := _motion(id)
	_drive(tween, id, "dodge", func(height: float, _time: float) -> void:
		var place := rest + away * height
		body.position = Vector3(place.x, body.position.y, place.z))
	_drive(tween.parallel(), id, "dodge_hop", func(height: float, _time: float) -> void:
		body.position.y = rest.y + DODGE_HEIGHT * height)
	tween.tween_callback(body.set_position.bind(rest))


## A unit that fell or left fades out. Its node stays, unseen, until the battle is
## over.
func _vanish(id: int) -> void:
	var sprite := units[id]["sprite"] as Sprite3D
	(units[id]["shadow"] as MeshInstance3D).visible = false
	_boards.lay_down(id)
	var from := sprite.modulate.a
	var tween := sprite.create_tween()
	_drive(tween, id, "fall", func(height: float, _time: float) -> void:
		sprite.modulate.a = lerpf(from, 0.0, clampf(height, 0.0, 1.0)))
	tween.tween_callback(root(id).hide)


## A summon joins: its sprite, its feet bar and its board. It fades in all in FLASH_COLOR,
## and then that fades too.
func _appear(entry: Dictionary) -> void:
	put(entry)
	var id := int(entry["id"])
	var sprite := units[id]["sprite"] as Sprite3D
	_boards.join(entry, sprite.texture)
	sprite.modulate = Color(FLASH_COLOR, 0.0)
	var tween := sprite.create_tween()
	_drive(tween, id, "appear", func(height: float, _time: float) -> void:
		sprite.modulate.a = clampf(height, 0.0, 1.0))
	_drive(tween, id, "appear_glow", func(height: float, _time: float) -> void:
		var color := FLASH_COLOR.lerp(Color.WHITE, clampf(height, 0.0, 1.0))
		sprite.modulate = Color(color, sprite.modulate.a))
