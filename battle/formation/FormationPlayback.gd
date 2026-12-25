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

const RulesScript = preload("res://battle/formation/FormationRules.gd")
const SpellEffectsScript = preload("res://battle/formation/FormationSpellEffects.gd")
const HopNumberScript = preload("res://effects/HopDamageNumber.gd")
const BillboardScript = preload("res://effects/DamageNumberBillboard.gd")
const NoggThemeScript = preload("res://ui/NoggTheme.gd")

const FLASH_COLOR := Color(1.0, 0.92, 0.55)

## Motion, in seconds and world units.
const STEP_FORWARD := 0.3
const STEP_TIME := 0.14
const WALK_TIME := 0.22
const LUNGE := 0.3
const LUNGE_TIME := 0.10
## The caster's flash. What a spell does starts no sooner than it is over.
const CAST_TIME := 0.32
const TARGET_STAGGER := 0.09
## Between two strikes of one action, and between two hits of one spell on one unit.
const STRIKE_GAP := 0.3
const LINE_GAP := 0.2
const DODGE_DISTANCE := 0.35
const DODGE_HEIGHT := 0.18
const DODGE_OUT := 0.14
const DODGE_HOLD := 0.12
const DODGE_BACK := 0.18
const KNOCK_DISTANCE := 0.1
const KNOCK_HOLD := 0.16
const PUSH_TIME := 0.16
const DOWN_DELAY := 0.35
const DOWN_FADE := 0.45
const APPEAR_TIME := 0.4
## How long an action without a number stays up, so its line can be read.
const READ_TIME := 0.5
## Gap between the top of the sprite and the bottom of its number.
const NUMBER_CLEARANCE := 0.12
## Numbers in one action take turns above the head and this far below, in glyph
## heights: a hop is one glyph high, so neither a unit's next number nor its
## neighbour's prints over one still showing.
const NUMBER_DROP := 2.1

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


## Stands a unit on its tile, or stepped forward from it as on its own turn. It needs the
## keys `id`, `team` and `tile` of a `FormationRules` entry, `behaviour` for a turret, and
## whatever `build` reads.
func put(entry: Dictionary, ahead: bool = false) -> void:
	var id := int(entry["id"])
	var unit: Dictionary = _build.call(entry)
	unit.merge({"entry": entry, "tile": entry["tile"], "motion": null})
	units[id] = unit
	unit["rest"] = forward(id) if ahead else home(id)
	root(id).position = unit["rest"]
	_arena.add_child(root(id))


func root(id: int) -> Node3D:
	return units[id]["root"] as Node3D


## Where the unit stands between turns.
func home(id: int) -> Vector3:
	return _stage.tile_position(_team(id), units[id]["tile"])


## Where the unit stands on its own turn: a little toward the enemy. A turret
## stays put.
func forward(id: int) -> Vector3:
	if _is_turret(id):
		return home(id)
	return home(id) + _stage.toward_enemy(_team(id)) * STEP_FORWARD


## Steps the unit up for its turn, or back after it, and waits for it.
func step(id: int, ahead: bool) -> void:
	_slide(id, forward(id) if ahead else home(id), STEP_TIME)
	await _pause(STEP_TIME)


## The point just above a unit's head, in screen pixels.
func head_screen_position(id: int) -> Vector2:
	return _stage.camera().unproject_position(root(id).global_position
		+ Vector3(0.0, float(units[id]["height"]) + NUMBER_CLEARANCE, 0.0))


func _team(id: int) -> int:
	return int(units[id]["entry"]["team"])


func _is_turret(id: int) -> bool:
	return str((units[id]["entry"] as Dictionary).get("behaviour", "")) == RulesScript.BEHAVIOUR_TURRET


# --- Playing -----------------------------------------------------------------

## Plays one action's events and waits until the last of them is over. Strikes
## follow each other, the units of a shape react one after another, and a unit
## falls once its last number has had a moment on screen.
##
##   actor     whose action it is
##   action    an elementless action: a lunge goes with every strike. Defend, Wait
##             or "": nothing goes before the events. Any other name is a spell: the
##             caster flashes, its effect starts with that, and the events follow on the
##             effect's impact. A name without an effect has them follow CAST_TIME later.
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
	if events.any(func(event: Dictionary) -> bool: return event["kind"] in [RulesScript.EVENT_HIT, RulesScript.EVENT_MISS]) \
			and action != "" and units[actor].has("animation"):
		units[actor]["animation"].attack()
	if strikes:
		var foes := {}
		for event: Dictionary in events:
			if event["kind"] in [RulesScript.EVENT_HIT, RulesScript.EVENT_MISS]:
				foes[int(event["strike"])] = int(event["target"])
		for blow: int in foes:
			_later(blow * STRIKE_GAP, _attack.bind(actor, foes[blow]))
	elif not action in [RulesScript.ACTION_DEFEND, RulesScript.ACTION_WAIT, ""]:
		_flash(actor)
		await _pause(maxf(CAST_TIME, effects.cast(action, actor, units, landing)))
		if run != _run:
			return

	# Unit -> its place in the order of reaction, how many numbers it has shown,
	# and when its last one comes.
	var slots := {}
	var counts := {}
	var last := {}
	var latest := 0.0
	var end := 0.0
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
				at = int(event["strike"]) * STRIKE_GAP + LUNGE_TIME if strikes \
					else int(slots[target]) * TARGET_STAGGER + int(counts[target]) * LINE_GAP
				if kind != RulesScript.EVENT_EFFECT:
					lasts = HopNumberScript.lifetime(HopNumberScript.STYLE_WAVE, _number_text(event).length())
				nth = int(slots[target]) + int(counts[target])
				counts[target] = int(counts[target]) + 1
				last[target] = at
			RulesScript.EVENT_DOWN:
				at = float(last.get(target, 0.0)) + DOWN_DELAY
				lasts = DOWN_FADE
			RulesScript.EVENT_LEAVE:
				# Goes with its summoner, whose fall is the latest thing before it.
				at = latest
				lasts = DOWN_FADE
			RulesScript.EVENT_PUSH:
				at = float(last.get(target, 0.0)) + KNOCK_HOLD
				lasts = PUSH_TIME
			RulesScript.EVENT_MOVE:
				lasts = WALK_TIME
			RulesScript.EVENT_SUMMON:
				lasts = APPEAR_TIME + READ_TIME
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
			_slide(target, home(target), PUSH_TIME)
		RulesScript.EVENT_MOVE:
			units[target]["tile"] = event["to"]
			_slide(target, forward(target), WALK_TIME)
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
	HopNumberScript.spawn(_number_layer, anchor, text, color, HopNumberScript.STYLE_WAVE)


# --- Motion ------------------------------------------------------------------

## A new tween for the unit, in place of the one moving it now. It belongs to the
## unit's node, so it goes with it.
func _motion(id: int) -> Tween:
	var running := units[id]["motion"] as Tween
	if running != null:
		running.kill()
	var tween := root(id).create_tween()
	units[id]["motion"] = tween
	return tween


## Slides the unit to stand at `point`.
func _slide(id: int, point: Vector3, seconds: float) -> void:
	units[id]["rest"] = point
	_motion(id).tween_property(root(id), "position", point, seconds)


## One blow: a lunge at the target, or a flash from a turret.
func _attack(id: int, target: int) -> void:
	if _is_turret(id):
		_flash(id, LUNGE_TIME * 2.0)
		return
	var rest: Vector3 = units[id]["rest"]
	var toward := (units[target]["rest"] as Vector3 - rest).normalized()
	var tween := _motion(id)
	tween.tween_property(root(id), "position", rest + toward * LUNGE, LUNGE_TIME)
	tween.tween_property(root(id), "position", rest, LUNGE_TIME)


func _flash(id: int, seconds: float = CAST_TIME) -> void:
	var sprite := units[id]["sprite"] as Sprite3D
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "modulate", FLASH_COLOR, seconds * 0.5)
	tween.tween_property(sprite, "modulate", Color.WHITE, seconds * 0.5)


## Taking a hit: one abrupt step away from the attackers, a short stay, and an
## abrupt step back. No easing, no shake, no blink.
func _knock(id: int) -> void:
	var rest: Vector3 = units[id]["rest"]
	var tween := _motion(id)
	root(id).position = rest - _stage.toward_enemy(_team(id)) * KNOCK_DISTANCE
	tween.tween_interval(KNOCK_HOLD)
	tween.tween_property(root(id), "position", rest, 0.0)


## The miss: a quick hop away from the attackers, a short hold, and a smaller hop
## home.
func _dodge(id: int) -> void:
	var body := root(id)
	var rest: Vector3 = units[id]["rest"]
	var away: Vector3 = -_stage.toward_enemy(_team(id))
	var total := DODGE_OUT + DODGE_HOLD + DODGE_BACK
	_motion(id).tween_method(func(t: float) -> void:
		body.position = rest + dodge_offset(t, away)
	, 0.0, total, total)


static func dodge_offset(t: float, away: Vector3) -> Vector3:
	if t <= 0.0:
		return Vector3.ZERO
	if t < DODGE_OUT:
		var p := t / DODGE_OUT
		return away * DODGE_DISTANCE * p + Vector3.UP * 4.0 * DODGE_HEIGHT * p * (1.0 - p)
	if t < DODGE_OUT + DODGE_HOLD:
		return away * DODGE_DISTANCE
	var q := clampf((t - DODGE_OUT - DODGE_HOLD) / DODGE_BACK, 0.0, 1.0)
	return away * DODGE_DISTANCE * (1.0 - q) + Vector3.UP * 2.0 * DODGE_HEIGHT * q * (1.0 - q)


## A unit that fell or left fades out. Its node stays, unseen, until the battle is
## over.
func _vanish(id: int) -> void:
	var sprite := units[id]["sprite"] as Sprite3D
	(units[id]["shadow"] as MeshInstance3D).visible = false
	_boards.lay_down(id)
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, DOWN_FADE)
	tween.tween_callback(root(id).hide)


## A summon joins: its sprite, its feet bar and its board.
func _appear(entry: Dictionary) -> void:
	put(entry)
	var sprite := units[int(entry["id"])]["sprite"] as Sprite3D
	_boards.join(entry, sprite.texture)
	sprite.modulate = Color(FLASH_COLOR, 0.0)
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "modulate:a", 1.0, APPEAR_TIME * 0.6)
	tween.tween_property(sprite, "modulate", Color.WHITE, APPEAR_TIME * 0.4)
