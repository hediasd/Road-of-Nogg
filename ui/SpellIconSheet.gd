## Where every icon is on `assets/ui/arc_spell_icons.png`, in the sheet's pixels.
## The user paints the sheet; nothing draws or makes any of it. When an icon moves
## there, its place changes here and nowhere else.
##
## The top three rows are on a grid of STEP pixels, each icon at its cell's top
## left:
##
##   y 0    the three target balls, the hourglass, the statuses
##   y 10   the solid element cubes, in the order of ELEMENTS
##   y 20   the hollow ones, in the same order as far as "none"
##
## From y 32 on are the area tiles, which `FormationAreaTiles.gd` describes.

extends RefCounted

const TEXTURE := preload("res://assets/ui/arc_spell_icons.png")
const STEP := 10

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

const CUBE := Vector2i(8, 9)
## Where a row of cubes starts. The solid row ends with the grey "ghost", a cube not
## yet charged, which the hollow row lacks.
const SOLID := Vector2i(0, 10)
const HOLLOW := Vector2i(0, 20)
const ELEMENTS := ["wind", "fire", "ice", "water", "wood", "earth", "steel", "darkness", "light",
	"thunder", "none", "ghost"]

## The area tiles, the same tiles fully lit, and the light that crosses them.
const AREA := Vector2i(0, 32)
const AREA_LIT := Vector2i(64, 32)
const AREA_LIGHT := Rect2i(64, 72, 32, 24)


## The cube of `element` in `row`, SOLID or HOLLOW; the elementless one when there is
## none of that name.
static func cube(element: String, row: Vector2i = SOLID) -> Rect2i:
	var col := ELEMENTS.find(element.to_lower())
	if col == -1 or (row == HOLLOW and col > ELEMENTS.find("none")):
		col = ELEMENTS.find("none")
	return Rect2i(row + Vector2i(col * STEP, 0), CUBE)


## The icon's name for a status: its own, or the arrow for better or worse.
static func status_key(status: String, negative: bool) -> String:
	if STATUSES.has(status):
		return status
	return "down" if negative else "up"
