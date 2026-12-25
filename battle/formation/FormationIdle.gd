## FormationIdle - a fighter's idle loop: the drawn frames, one after the other.
##
## It hangs under the unit's Sprite3D and only ever changes which picture that sprite
## shows. Where the unit stands, its flash and its fade stay `FormationPlayback`'s. Every
## picture has the same size, so the feet stay where they are.
##
## It counts battle time, so the Lab's pause, speed and pictures hold for it too.

extends Node

var _sprite: Sprite3D
var _pictures: Array[Texture2D] = []
## [picture, seconds] in the order shown.
var _steps: Array = []
var _length := 0.0
var _t := 0.0


## `steps` is the pool's IDLE: [picture, milliseconds] in the order shown.
func setup(sprite: Sprite3D, pictures: Array[Texture2D], steps: Array) -> void:
	_sprite = sprite
	_pictures = pictures
	for step: Array in steps:
		_steps.append([int(step[0]), float(step[1]) / 1000.0])
		_length += _steps[-1][1]
	_sprite.texture = _pictures[picture_at(0.0)]


func _process(delta: float) -> void:
	_t = fmod(_t + delta, _length)
	var picture := _pictures[picture_at(_t)]
	if _sprite.texture != picture:
		_sprite.texture = picture


## The picture shown `t` seconds into the loop.
func picture_at(t: float) -> int:
	for step: Array in _steps:
		t -= step[1]
		if t < 0.0:
			return step[0]
	return _steps[-1][0]


## The pictures IDLE names, cut from a sheet that holds them side by side from `frame` on.
## All are cut to the same box, the one that holds whatever any of them draws.
static func cut(image: Image, frame: Rect2i, steps: Array) -> Array[Image]:
	var cells: Array[Image] = []
	var used := Rect2i()
	for index in count(steps):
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
