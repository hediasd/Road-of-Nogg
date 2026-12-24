## Where every icon is on `assets/ui/arc_spell_icons.png`, in the sheet's pixels.
## The user paints the sheet; nothing draws or makes any of it. When an icon moves
## there, its place changes here and nowhere else.
##
##   y 0    the three target balls, the hourglass and the statuses, 10 pixels apart
##   y 16   the element cubes, each at the top left of a cell of CUBE_CELL pixels,
##          CUBE_COLUMNS to a line, in the order of ELEMENTS: solid at the left,
##          hollow at the right
##   y 64   the area tiles, which `FormationAreaTiles.gd` describes
##
## Right of these, from x 128, a solid cube's quarter turn: a line for each element, its
## frames after the first in cells of CUBE_CELL. The first is the solid cube at rest.

extends RefCounted

const TEXTURE := preload("res://assets/ui/arc_spell_icons.png")

## Whom a spell reaches: red for foes, green for allies, yellow for the caster alone.
const TARGETS := {
	"foe": Rect2i(0, 0, 8, 8), "foes": Rect2i(0, 0, 8, 8),
	"ally": Rect2i(10, 0, 8, 8), "allies": Rect2i(10, 0, 8, 8),
	"self": Rect2i(20, 0, 8, 8),
}
const HOURGLASS := Rect2i(30, 0, 5, 5)
## A status without an icon of its own shows "up" or "down", for better or worse.
const STATUSES := {
	"poison": Rect2i(40, 0, 9, 9), "burn": Rect2i(50, 0, 9, 9), "petrify": Rect2i(60, 0, 9, 9),
	"up": Rect2i(70, 0, 9, 9), "down": Rect2i(80, 0, 9, 9),
}

const CUBE := Vector2i(12, 12)
const CUBE_CELL := 16
const CUBE_COLUMNS := 4
## Where each set of cubes starts. The solid set ends with the grey "ghost", a cube not
## yet charged, which the hollow set lacks.
const SOLID := Vector2i(0, 16)
const HOLLOW := Vector2i(64, 16)
const ELEMENTS := ["wind", "fire", "ice", "water", "wood", "earth", "steel", "darkness", "light",
	"thunder", "none", "ghost"]

const TURN := Vector2i(128, 0)
const TURN_FRAMES := 12
## Seconds a quarter turn takes; a cube looks the same after each.
const TURN_SECONDS := 1.2
## How many frames a cube is behind the one left of it.
const TURN_LAG := 2

## The area tiles, the same tiles fully lit, and the light that crosses them.
const AREA := Vector2i(0, 64)
const AREA_LIT := Vector2i(64, 64)
const AREA_LIGHT := Rect2i(64, 104, 32, 24)


## The cube of `element` in `cubes`, SOLID or HOLLOW; the elementless one when there is
## none of that name. A solid cube of an element also has the `frame`s of its turn.
static func cube(element: String, cubes: Vector2i = SOLID, frame: int = 0) -> Rect2i:
	var index := ELEMENTS.find(element.to_lower())
	if index == -1 or (cubes == HOLLOW and index > ELEMENTS.find("none")):
		index = ELEMENTS.find("none")
	if frame > 0 and cubes == SOLID and index < ELEMENTS.find("none"):
		return Rect2i(TURN + Vector2i(frame - 1, index) * CUBE_CELL, CUBE)
	return Rect2i(cubes + Vector2i(index % CUBE_COLUMNS, index / CUBE_COLUMNS) * CUBE_CELL, CUBE)


## The frame of a turn that began `seconds` ago, for the cube `place` places from the left
## of its group. Each starts from rest, TURN_LAG frames after the one before it.
static func turn_frame(seconds: float, place: int = 0) -> int:
	return maxi(0, floori(seconds / TURN_SECONDS * TURN_FRAMES) - place * TURN_LAG) % TURN_FRAMES


## The icon's name for a status: its own, or the arrow for better or worse.
static func status_key(status: String, negative: bool) -> String:
	if STATUSES.has(status):
		return status
	return "down" if negative else "up"
