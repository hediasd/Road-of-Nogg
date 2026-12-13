## The battle's cell geometry, chosen by grid kind.
##
## Simulation and AI never ask `HexGrid` (or any other grid) directly for battle
## geometry; they ask the lattice of the state they are working on,
## `BattleState.lattice()`. Two lattices exist: `"hex_flat"` delegates to
## `HexGrid` unchanged, and `"square"` reads the same stored cells as a
## four-neighbour square grid. Both use the map's storage coordinates
## (`Vector2i` column, row), so a map is authored once and played either way.
##
## A lattice is stateless and shared: `forKind()` hands out one instance per
## kind. Hot loops fetch it once before the loop and call it on a local; the
## methods below allocate no more than the `HexGrid` statics they replace.
##
## This base class is abstract. Every method fails loudly here, so a lattice
## that forgets one cannot fall back to another grid's answer.

class_name GridLattice
extends RefCounted

const KIND_HEX := "hex_flat"
const KIND_SQUARE := "square"

const _SCRIPT_PATHS := {
	KIND_HEX: "res://simulation/HexLattice.gd",
	KIND_SQUARE: "res://simulation/SquareLattice.gd",
}

static var _instances: Dictionary = {}


## The shared lattice for `kind`. An unknown kind is a desynchronised state, not
## a reason to guess, so it fails loudly.
static func forKind(kind: String) -> GridLattice:
	var cached = _instances.get(kind)
	if cached != null:
		return cached
	assert(_SCRIPT_PATHS.has(kind), "Unknown battle grid kind '%s'." % kind)
	if not _SCRIPT_PATHS.has(kind):
		push_error("Unknown battle grid kind '%s'." % kind)
		return null
	## Loaded, not preloaded: the lattices extend this script, and a preload here
	## would make the two scripts depend on each other at parse time.
	var lattice: GridLattice = load(_SCRIPT_PATHS[kind]).new()
	assert(lattice.kind() == kind, "Lattice script for '%s' reports another kind." % kind)
	_instances[kind] = lattice
	return lattice


# --- The fixed interface -----------------------------------------------------

func kind() -> String:
	return _abstract("kind")


## Every cell one step away, in this lattice's fixed deterministic order.
func neighbours(_cell: Vector2i) -> Array[Vector2i]:
	_abstract("neighbours")
	return []


## Steps between two cells along this lattice's neighbour graph, ignoring terrain.
func distance(_a: Vector2i, _b: Vector2i) -> int:
	_abstract("distance")
	return -1


## Every cell at most `radius` steps from `center`, sorted by storage row then
## column. A negative radius has no footprint.
func disc(_center: Vector2i, _radius: int) -> Array[Vector2i]:
	_abstract("disc")
	return []


## The cells a straight line from `from` to `to` walks, endpoints included.
## Consecutive cells are neighbours, so the walk has `distance(from, to) + 1`
## cells. Presentation uses it for ground-bound trails; it is not line of sight.
func lineCells(_from: Vector2i, _to: Vector2i) -> Array[Vector2i]:
	_abstract("lineCells")
	return []


# --- Adjacency and directions ------------------------------------------------

## Whether two cells are neighbours. Same answer as `neighbours(a).has(b)`
## without building the array; movement asks this for every edge it relaxes.
func isAdjacent(_a: Vector2i, _b: Vector2i) -> bool:
	_abstract("isAdjacent")
	return false


## How many straight directions leave a cell; directions are indexed
## `0 .. directionCount() - 1` in the same order as `neighbours()`.
func directionCount() -> int:
	_abstract("directionCount")
	return 0


## The cell `steps` cells from `cell` along direction `direction`.
func step(_cell: Vector2i, _direction: int, _steps: int) -> Vector2i:
	_abstract("step")
	return Vector2i.ZERO


## The direction index from `origin` that best points at `target` (which differs
## from `origin`). Spell lines follow it.
func directionToward(_origin: Vector2i, _target: Vector2i) -> int:
	_abstract("directionToward")
	return 0


# --- Line-of-sight geometry ---------------------------------------------------
## Each cell is a convex polygon centred on `cellCenter()`, bounded by the lines
## at distance `cellApothem()` along every `cellNormals()` direction. Line of
## sight clips the centre-to-centre segment against those polygons.

func cellCenter(_cell: Vector2i) -> Vector2:
	_abstract("cellCenter")
	return Vector2.ZERO


func cellNormals() -> Array[Vector2]:
	_abstract("cellNormals")
	return []


func cellApothem() -> float:
	_abstract("cellApothem")
	return 0.0


## A key for which rays share one translated shape. Two rays with the same key
## touch the same cells relative to their source, in the same order.
func rayTemplateKey(_from: Vector2i, _to: Vector2i) -> Vector3i:
	_abstract("rayTemplateKey")
	return Vector3i.ZERO


## The canonical `[source, target]` pair a key's template is built from.
func rayTemplateEnds(_key: Vector3i) -> Array[Vector2i]:
	_abstract("rayTemplateEnds")
	return []


func _abstract(method: String) -> String:
	var message := "GridLattice.%s() is not implemented by this lattice." % method
	push_error(message)
	assert(false, message)
	return ""
