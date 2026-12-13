## The look of a square board: one mesh with every valid cell's top, its edge line, and the cliff
## walls where a cell stands above its neighbour or the board's edge.
##
## WHY A SQUARE BOARD NEEDS ITS OWN SKIN. A hex battle is drawn by the map's exported scenery, with
## the battle ground shader's hairline over it; the board view's grey fill is only a fallback. A
## square battle hides that scenery (it is painted for hex cells), so the board itself is the
## terrain a player reads, and a flat grey fill cannot show where one cell ends, how high it
## stands, or that it is blocked. This skin says all three with geometry alone:
##
## - a dark edge band inside every cell, so cells can be counted at any preset;
## - a gentle checker, so a row reads as a row even where the bands blur at low resolution;
## - a tone that lightens with height, and walls down to each lower neighbour, so a plateau reads
##   as a plateau from the oblique camera;
## - one dark slate tone for cells no unit may enter.
##
## Owned by the square path alone. It builds through `HexBattleMeshFactory`'s existing
## polygon-generic helpers and the board's existing unshaded vertex-colour material, and changes
## neither. The hex board never builds one.

extends RefCounted

const HexBattleMeshFactoryScript = preload("res://battle/HexBattleMeshFactory.gd")

const SKIN_NODE_NAME := "SquareBoardSkin"

## Fraction of the way from a cell's edge toward its centre that the edge band covers. Two
## neighbours' bands sit side by side, so the visible line is twice this.
const EDGE_BAND := 0.05
const EDGE_COLOR := Color("1c221b")
## Ground tone at the map's lowest and highest cells. Mossy, in the family of the board rim
## (`HexBattleBoardView`'s Mossstone), lighter so units and overlays read against it.
const GROUND_LOW_COLOR := Color("55624b")
const GROUND_HIGH_COLOR := Color("9aa67e")
## How much the checker's light squares are lifted.
const CHECKER_LIGHTEN := 0.06
const BLOCKED_COLOR := Color("2c3034")
## Walls are the top tone darkened. Unshaded, so the facing is shaded here: the two faces the
## default camera sees stay lighter than the two it looks past.
const WALL_DARKEN := 0.42
const WALL_FACE_SHADE := {
	"east": 0.92,
	"south": 1.0,
	"west": 0.72,
	"north": 0.78,
}
## A wall over the board's own edge runs down to the recessed bed the board view lays under the
## cells (`HexBattleBoardView.BOARD_FIELD_Y`).
const BED_Y := -0.035


## The skin for `map`'s valid cells at `layout`'s positions, as one node.
static func build(map: BattleMapDefinition, layout) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var cells := map.validCells()
	var lowest := 0
	var highest := 0
	if not cells.is_empty():
		lowest = map.heightAt(cells[0])
		highest = lowest
	for cell: Vector2i in cells:
		lowest = mini(lowest, map.heightAt(cell))
		highest = maxi(highest, map.heightAt(cell))
	for cell: Vector2i in cells:
		var top := topColor(map, cell, lowest, highest)
		_appendTop(vertices, colors, layout, cell, top)
		_appendWalls(vertices, colors, map, layout, cell, top)
	var skin := MeshInstance3D.new()
	skin.name = SKIN_NODE_NAME
	skin.mesh = HexBattleMeshFactoryScript.createColoredMesh(vertices, colors)
	skin.material_override = HexBattleMeshFactoryScript.createBoardMaterial()
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.set_meta("cell_count", cells.size())
	return skin


## The tone a cell's top is drawn in. Public so the probe can check that blocked and raised cells
## are told apart without sampling pixels.
static func topColor(map: BattleMapDefinition, cell: Vector2i, lowest: int, highest: int) -> Color:
	if not map.isTraversable(cell):
		return BLOCKED_COLOR
	var span := maxi(highest - lowest, 1)
	var weight := float(map.heightAt(cell) - lowest) / float(span)
	var color := GROUND_LOW_COLOR.lerp(GROUND_HIGH_COLOR, weight)
	if posmod(cell.x + cell.y, 2) == 1:
		color = color.lightened(CHECKER_LIGHTEN)
	return color


static func _appendTop(
		vertices: PackedVector3Array, colors: PackedColorArray, layout, cell: Vector2i, color: Color
) -> void:
	var center: Vector3 = layout.cellCenter(cell)
	var polygon: PackedVector3Array = layout.cellPolygon(cell)
	var count := polygon.size()
	for index in range(count):
		var a := polygon[index].lerp(center, EDGE_BAND)
		var b := polygon[(index + 1) % count].lerp(center, EDGE_BAND)
		for point: Vector3 in [center, a, b]:
			vertices.append(point)
			colors.append(color)
	HexBattleMeshFactoryScript.appendRingBand(
		vertices, colors, center, polygon, 0.0, EDGE_BAND, EDGE_COLOR)


## One wall per side whose neighbour is lower or off the board. Polygon side `i` runs from corner
## `i` to `i + 1`; with `SquareBattleLayout`'s winding that is east, south, west, north.
static func _appendWalls(
		vertices: PackedVector3Array, colors: PackedColorArray, map: BattleMapDefinition,
		layout, cell: Vector2i, top: Color
) -> void:
	var polygon: PackedVector3Array = layout.cellPolygon(cell)
	var topY: float = layout.cellCenter(cell).y
	var sides := [
		[Vector2i(1, 0), "east"], [Vector2i(0, 1), "south"],
		[Vector2i(-1, 0), "west"], [Vector2i(0, -1), "north"],
	]
	for index in range(sides.size()):
		var neighbour: Vector2i = cell + (sides[index][0] as Vector2i)
		var bottomY := BED_Y
		if map.containsCell(neighbour):
			bottomY = layout.cellCenter(neighbour).y
		if bottomY >= topY:
			continue
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		var wall := top.darkened(WALL_DARKEN)
		var shade := float(WALL_FACE_SHADE[sides[index][1]])
		wall = Color(wall.r * shade, wall.g * shade, wall.b * shade, 1.0)
		var aLow := Vector3(a.x, bottomY, a.z)
		var bLow := Vector3(b.x, bottomY, b.z)
		for point: Vector3 in [a, aLow, bLow, a, bLow, b]:
			vertices.append(point)
			colors.append(wall)
