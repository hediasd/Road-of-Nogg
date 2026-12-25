## FormationSpellEffects - the effects of spells on the formation battle's board.
##
## Which effect a spell has, and how it adapts to a cast, is the answer of
## `SpellVfxCatalog.specForSpell`; what the effects look like is `effects/`'s business. Here
## they are put on this board: told who casts, where it lands and which way is forward,
## started, and taken down.
##
## The effects were made for a board that lies along the world's axes with cells of
## CELL units, and none of them can be told otherwise. This one is turned, with tiles of one
## unit. So an effect plays in a space of its own: it is told of a board with its axes
## straight and its distances enlarged about the caster, and hangs under a node on the
## caster's spot that is turned and made smaller by the same amounts. That works because an
## effect draws relative to itself. Those in ON_SCREEN are the exception: they project world
## points onto the screen on their own, so they are told where things really are.

extends Node

const Cells = preload("res://effects/cube_placeholders/CubePlaceholderProfile.gd")
const Context = preload("res://effects/VfxCastContext.gd")
const Footprint = preload("res://effects/HexVfxFootprint.gd")
const Playback = preload("res://effects/VfxPlayback.gd")
const Spec = preload("res://effects/SpellVfxSpec.gd")
const Catalog = preload("res://effects/SpellVfxCatalog.gd")
const Spells = preload("res://content/SpellReferences.gd")
const Colors = preload("res://battle/BattleMeshFactory.gd")
const TEAM_A := 0

## By profile, not by script: naming the sparkles' script here as well as through the catalog
## makes Godot 4.4 crash when it quits.
const ON_SCREEN := ["cross_filter_sparkles"]
## How large the effects are drawn. One half puts one of their cells on one tile.
const SIZE := 0.5
## A sprite of 32 px, in tiles: the most an effect round a body grows with it.
const LARGEST_BODY := 0.96

## SIZE, except where a check renders others.
var size := SIZE

var _stage
var _arena: Node3D
## The effects playing now, the oldest first: see `playing`.
var _live: Array[Dictionary] = []


## `arena` holds the units, in the stage's space.
func setup(stage, arena: Node3D) -> void:
	_stage = stage
	_arena = arena


## Starts the effect of a spell and returns the seconds until its impact; 0 for a name that
## is not in the spell file, which has no effect.
##   caster   the id of who casts it
##   units    `FormationPlayback.units`
##   landing  where it lands, as `FormationRules.affected` tells it. The effect gets every
##            tile, the empty ones too. Without tiles it stays on the caster.
## The same cast by the same unit always looks the same.
func cast(spell: String, caster: int, units: Dictionary, landing: Dictionary) -> float:
	if not Spells.hasReference(spell):
		return 0.0
	var spec := Catalog.specForSpell(Spells.getReference(spell))
	var profile := spec.profileID()
	_make_room(profile)

	var tiles: Array = landing.get("tiles", [])
	var targets: Array = landing.get("targets", [])
	var source: Vector3 = units[caster]["rest"]
	var centres: Array[Vector3] = []
	var impact := Vector3.ZERO
	for tile: Vector2i in tiles:
		centres.append(_stage.tile_position(int(landing["team"]), tile))
		impact += centres[-1] / float(tiles.size())
	if tiles.is_empty():
		impact = source
	elif tiles.size() == 1 and targets.size() == 1:
		# A caster has stepped off the middle of its own tile.
		impact = units[targets[0]]["rest"]

	var holder := Node3D.new()
	holder.name = "Effect"
	var forward: Vector3 = _stage.toward_enemy(TEAM_A)
	holder.transform = Transform3D(
		Basis(forward, Vector3.UP, forward.cross(Vector3.UP)) * Basis.from_scale(Vector3.ONE * size), source)
	_arena.add_child(holder)
	var effect: Playback = Catalog.create(profile, holder, holder.global_position,
		Colors.elementColor(spec.elements()[0]))

	# From the arena to where the effect is told things are.
	var real := ON_SCREEN.has(profile)
	var told := _arena.global_transform if real else \
		Transform3D(Basis.IDENTITY, holder.global_position) * holder.global_transform.affine_inverse() \
		* _arena.global_transform
	var ids: Array[int] = []
	ids.assign(targets)
	var places: Array[Vector3] = []
	var bodies: Array[AABB] = []
	var fronts: Array[Vector3] = []
	for id in ids:
		var place: Vector3 = units[id]["rest"]
		places.append(told * place)
		bodies.append(_body(units[id], real))
		fronts.append(told.basis * _front(id, units, place - source))
	effect.configure_cast_context(Context.create(caster, told * source, told * impact, ids, places, bodies))
	var footprint := _footprint(tiles, centres, told)
	if effect.has_method("setHexFootprint") and not footprint.isEmpty():
		effect.call("setHexFootprint", footprint)
	if effect.has_method("configure_spell_spec"):
		effect.call("configure_spell_spec", spec)
	if effect.has_method("configure_facing"):
		effect.call("configure_facing", told.basis * _front(caster, units, impact - source), fronts)
	effect.play(hash([spell, caster, landing.get("team", -1), tiles]), Playback.MODE_BATTLE)

	var hold: float = effect.call("get_action_hold_seconds") if effect.has_method("get_action_hold_seconds") \
		else effect.get_total_duration() * Catalog.actionHoldFraction(profile)
	_live.append({"spell": spell, "profile": profile, "effect": effect, "holder": holder,
		"footprint": footprint, "told": told, "hold": hold})
	return hold


## The effects playing now, for checks. Each is {"spell", "profile", "effect", "holder",
## "footprint", "told": from the arena to where the effect was told things are, "hold": the
## seconds until its impact}.
func playing() -> Array[Dictionary]:
	return _live.duplicate()


## Takes every effect off the board at once.
func clear() -> void:
	while not _live.is_empty():
		_take_down(_live[0])


func _process(_delta: float) -> void:
	for live in playing():
		if (live["effect"] as Playback).is_finished():
			_take_down(live)


## No more of one effect play at once than its catalog row allows: the oldest goes.
func _make_room(profile: String) -> void:
	var same := _live.filter(func(live: Dictionary) -> bool: return live["profile"] == profile)
	while not same.is_empty() and same.size() >= Catalog.maxLive(profile):
		_take_down(same.pop_front())


func _take_down(live: Dictionary) -> void:
	_live.erase(live)
	(live["effect"] as Playback).dispose()
	(live["holder"] as Node3D).queue_free()


## The tiles, as the effects take them: square cells along the axes.
func _footprint(tiles: Array, centres: Array[Vector3], told: Transform3D) -> Footprint:
	var out := Footprint.new()
	var side := told.basis.x.length()
	out.cell_shape = Footprint.CELL_SHAPE_SQUARE
	out.cell_width = side
	out.cell_height = side
	out.cells.assign(tiles)
	for centre in centres:
		var place := told * centre
		var cell := AABB(place, Vector3.ZERO).grow(side * 0.5)
		cell.position.y = place.y
		cell.size.y = 0.0
		out.bounds = cell if out.world_positions.is_empty() else out.bounds.merge(cell)
		out.world_positions.append(place)
	return out


## The box a unit fills around its feet. The effects that go round a body grow with it from
## a standard one, and at that size they take up a cell. So here a sprite one tile large
## counts as a standard body and a smaller one as less. One over LARGEST_BODY, either way,
## counts as that: told of all its size, a cage would stand on the tiles beside.
func _body(unit: Dictionary, real: bool) -> AABB:
	var sprite := unit["sprite"] as Sprite3D
	var width := sprite.texture.get_width() * sprite.pixel_size
	var height := float(unit["height"])
	if not real:
		width = minf(width, LARGEST_BODY) * Cells.STANDARD_BODY_WIDTH_U
		height = minf(height, LARGEST_BODY) * Cells.STANDARD_BODY_TOP_U
	return AABB(Vector3(-width * 0.5, 0.0, -width * 0.5), Vector3(width, height, width))


## Which way is ahead of a unit: to the nearest standing foe, or `otherwise`.
func _front(id: int, units: Dictionary, otherwise: Vector3) -> Vector3:
	var places: Array[Vector3] = []
	var ids: Array[int] = []
	for other: int in units:
		if units[other]["entry"]["team"] != units[id]["entry"]["team"] and (units[other]["root"] as Node3D).visible:
			places.append(units[other]["rest"])
			ids.append(other)
	return Spec.frontToward(units[id]["rest"], places, ids, otherwise)
