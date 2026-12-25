## FormationAnimation - a fighter's drawn frames: its idle loop, and its attack once.
##
## It hangs under the unit's Sprite3D and only ever changes which picture that sprite
## shows. Where the unit stands, its flash and its fade stay `FormationPlayback`'s. Every
## picture has the same size, so the feet stay where they are.
##
## It counts battle time, so the Lab's pause, speed and pictures hold for it too.
##
## Steps are the pool's IDLE and ATTACK: [picture, milliseconds] in the order shown.

extends Node

var _sprite: Sprite3D
var _pictures: Array[Texture2D] = []
var _idle: Array = []
var _attack: Array = []
## What plays now: `_idle`, or `_attack` until it is over.
var _steps: Array = []
var _t := 0.0


func setup(sprite: Sprite3D, pictures: Array[Texture2D], idle: Array, attack: Array = []) -> void:
	_sprite = sprite
	_pictures = pictures
	_idle = idle
	_attack = attack
	_play(_idle)


## Plays the attack once, from its start, then the idle loop from its own. Without attack
## pictures the idle loop goes on.
func attack() -> void:
	if not _attack.is_empty():
		_play(_attack)


func _play(steps: Array) -> void:
	_steps = steps
	_t = 0.0
	_show()


func _process(delta: float) -> void:
	_t += delta
	var length := seconds(_steps)
	if _t >= length:
		_t = fmod(_t - length, seconds(_idle))
		_steps = _idle
	_show()


func _show() -> void:
	var picture := _pictures[picture_at(_steps, _t)]
	if _sprite.texture != picture:
		_sprite.texture = picture


## How long the steps last.
static func seconds(steps: Array) -> float:
	var out := 0.0
	for step: Array in steps:
		out += float(step[1]) / 1000.0
	return out


## The picture shown `t` seconds into the steps.
static func picture_at(steps: Array, t: float) -> int:
	for step: Array in steps:
		t -= float(step[1]) / 1000.0
		if t < 0.0:
			return int(step[0])
	return int(steps[-1][0])


## The first `amount` pictures of a sheet that holds them side by side from `frame` on. All
## are cut to the same box, the one that holds whatever any of them draws.
static func cut(image: Image, frame: Rect2i, amount: int) -> Array[Image]:
	var cells: Array[Image] = []
	var used := Rect2i()
	for index in amount:
		cells.append(image.get_region(Rect2i(frame.position + Vector2i(index * frame.size.x, 0), frame.size)))
		var part := cells[-1].get_used_rect()
		used = part if index == 0 else used.merge(part)
	var out: Array[Image] = []
	for cell in cells:
		out.append(cell.get_region(used))
	return out


## How many pictures the sheet must hold for these steps.
static func count(steps: Array) -> int:
	var last := 0
	for step: Array in steps:
		last = maxi(last, int(step[0]))
	return last + 1
