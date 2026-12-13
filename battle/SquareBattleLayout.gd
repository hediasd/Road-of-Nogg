## Value mapper from the map's stored cells, played as a square lattice, to 3D world space.
##
## A SUBCLASS OF `HexBattleLayout`, NOT A SIBLING. Every presentation consumer already holds its
## layout typed as `HexBattleLayout` -- the adapter's `layout`, the board view, the camera's
## `frameMap`, the controller's picking -- and asks it only `cellCenter` and `cellPolygon`. A
## subclass that overrides exactly those two slots in without a single signature changing, while
## the hex class itself is not edited at all, so a hex battle's positions are the same numbers by
## construction rather than by care.
##
## THE SAME STORED CELLS. Column `x`, row `y`, exactly as `SquareLattice` reads them: no
## conversion, so a hex-authored map plays on square cell for cell. The square's side is the hex's
## row pitch (`cellHeight`), so rows sit where they sit on hex and a unit keeps the same clearance
## to its north and south neighbours; columns spread from the hex's three-quarter pitch to a whole
## side, which is what makes the cells square. Cell (0, 0) keeps its half-cell offset from the
## origin, as on hex.

extends "res://battle/HexBattleLayout.gd"

## Four corners, and a camera detent of a quarter turn: one detent lands the board back on an
## orientation where the four directions sit exactly where they did one detent ago.
const CORNER_COUNT := 4
const YAW_DETENT_DEGREES := 90.0


func gridKind() -> String:
	return "square"


## The camera's orbit detent for this lattice. Duck-typed: a hex layout has no such method and the
## camera keeps its own sixty degrees.
func yawDetentDegrees() -> float:
	return YAW_DETENT_DEGREES


## Side length of one square cell, in world units.
func cellSide() -> float:
	return _map.cellHeight


## World-space centre of `cell`'s square. Y steps by the cell's authored height exactly as on hex.
func cellCenter(cell: Vector2i) -> Vector3:
	var side := cellSide()
	var x := side * float(cell.x) + side * 0.5
	var z := side * float(cell.y) + side * 0.5
	var y := float(_map.heightAt(cell)) * _map.heightStep
	return Vector3(x, y, z)


## The four corners of `cell`'s square, at the cell's own height, wound the way the hex polygon is
## (increasing angle in XZ, from the east side), so `HexBattleMeshFactory`'s fans, bands, pick
## prisms and region contours face up exactly as they do for hex. Orthogonal neighbours share two
## corners exactly in X/Z.
func cellPolygon(cell: Vector2i) -> PackedVector3Array:
	var center := cellCenter(cell)
	var half := cellSide() * 0.5
	var offsets: Array[Vector2] = [
		Vector2(half, -half),
		Vector2(half, half),
		Vector2(-half, half),
		Vector2(-half, -half),
	]
	var polygon := PackedVector3Array()
	for offset: Vector2 in offsets:
		polygon.append(center + Vector3(offset.x, 0.0, offset.y))
	return polygon
