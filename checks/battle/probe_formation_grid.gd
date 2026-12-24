## The formation grid's shapes cover the right tiles, and the shape data file
## names every area and self-centred spell of the catalog exactly once.
extends SceneTree

const Grid = preload("res://battle/formation/FormationGrid.gd")
const AreaTiles = preload("res://battle/formation/FormationAreaTiles.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const SpellRefs = preload("res://content/SpellReferences.gd")
const MARKER_OK := "FORMATION_GRID_OK"
const MARKER_FAIL := "FORMATION_GRID_FAILURE"
const PLACEMENTS := ["aim", "caster_lane", "caster"]

var failures: Array[String] = []


func _init() -> void:
	_check_counts()
	_check_validity()
	_check_data()
	_check_picture()
	_finish()


func _count(shape: String, aim: Vector2i) -> int:
	return Grid.tiles(shape, aim).size()


func _check_counts() -> void:
	var middle := {"lane": 3, "row": 5, "cross": 5, "square2": 4, "square3": 9, "big_cross": 7, "row_pair": 10, "all": 15}
	for shape in middle:
		_require(_count(shape, Vector2i(1, 2)) == middle[shape],
			"%s at (1, 2) covers %d, not %d" % [shape, _count(shape, Vector2i(1, 2)), middle[shape]])
	var corner := {"cross": 3, "square3": 4, "square2": 4, "row_pair": 10}
	for shape in corner:
		_require(_count(shape, Vector2i(2, 4)) == corner[shape],
			"%s at (2, 4) covers %d, not %d" % [shape, _count(shape, Vector2i(2, 4)), corner[shape]])
	_require(Grid.all_tiles().size() == 15, "all_tiles is not 15")
	_require(Grid.neighbours(Vector2i(0, 0)).size() == 2, "corner has not 2 neighbours")
	_require(Grid.neighbours(Vector2i(1, 2)).size() == 4, "middle has not 4 neighbours")


func _check_validity() -> void:
	for shape in Grid.SHAPES:
		_require(Grid.SHARES.has(shape), "%s has no share" % shape)
		for aim in Grid.all_tiles():
			var seen := {}
			var previous := Vector2i(-1, -1)
			for tile in Grid.tiles(shape, aim):
				_require(Grid.contains(tile), "%s at %s left the grid: %s" % [shape, aim, tile])
				_require(not seen.has(tile), "%s at %s repeats %s" % [shape, aim, tile])
				_require(tile.x > previous.x or (tile.x == previous.x and tile.y > previous.y),
					"%s at %s is not sorted at %s" % [shape, aim, tile])
				seen[tile] = true
				previous = tile


func _check_data() -> void:
	var data: Dictionary = Grid.load_spells()
	_require(not data.is_empty(), "formation_spells.json did not load")
	for spell_name in data:
		var entry: Dictionary = data[spell_name]
		_require(SpellRefs.hasReference(spell_name), "%s is not a catalog spell" % spell_name)
		_require(Grid.SHAPES.has(str(entry.get("SHAPE", ""))), "%s has shape %s" % [spell_name, entry.get("SHAPE")])
		_require(PLACEMENTS.has(str(entry.get("PLACED", ""))), "%s has placement %s" % [spell_name, entry.get("PLACED")])
	for spell_name in SpellRefs.getNames():
		var reference: Dictionary = SpellRefs.getReference(spell_name)
		var needs := str(reference.get("TARGET_TYPE", "")) == "area" or int(reference.get("SELF_RADIUS", 0)) > 0
		var has: bool = data.has(spell_name)
		if needs and not has:
			failures.append("%s needs a shape and has none" % spell_name)
		elif has and not needs and not (data[spell_name] as Dictionary).has("SUMMON"):
			failures.append("%s has a shape but is not area or self-centred" % spell_name)


## A spell's picture has the big diamond on the tile it is aimed at and on no other.
func _check_picture() -> void:
	var places: Array = AreaTiles.JOINED.values() + [AreaTiles.AIMED, AreaTiles.EMPTY]
	var sheet: Image = AreaTiles.SHEET.get_image()
	for place: Vector2i in places:
		var region := Rect2i(AreaTiles.ORIGIN + place * AreaTiles.CELL, Vector2i.ONE * AreaTiles.CELL)
		_require(places.count(place) == 1 and Rect2i(Vector2i.ZERO, sheet.get_size()).encloses(region)
			and not sheet.get_region(region).is_invisible(), "the set has no tile of its own at %s" % place)
		var lit := Rect2i(region.position - AreaTiles.ORIGIN + AreaTiles.LIT, region.size)
		_require(sheet.get_region(lit).get_used_rect() == sheet.get_region(region).get_used_rect(),
			"the lit twin of %s has another outline" % place)
	# The light comes in from the left, crosses to the far edge without going back,
	# and is gone in time to rest.
	var light := sheet.get_region(AreaTiles.LIGHT)
	_require(not light.is_invisible(), "the sheet has no light")
	var before := -AreaTiles.LIGHT.size.x
	for step in int(AreaTiles.EVERY * 60.0):
		var x := AreaTiles.light_at(step / 60.0)
		_require(x >= before and x - before <= 2, "the light jumps from %d to %d" % [before, x])
		_require(x == -AreaTiles.LIGHT.size.x or step / 60.0 >= AreaTiles.FIRST, "the light comes too early")
		before = x
	_require(before == AreaTiles.SIZE.x and AreaTiles.light_at(AreaTiles.EVERY) == -AreaTiles.LIGHT.size.x,
		"the light does not leave, or does not start over")
	_require(AreaTiles.JOINED.size() == 16, "the set has %d of 16 joined tiles" % AreaTiles.JOINED.size())
	_require(AreaTiles.CENTRE == Rules.SAMPLE_AIM, "the picture's centre is not where the rules aim")
	for shape: String in Grid.SHAPES + [""]:
		var tiles: Array = [AreaTiles.CENTRE] if shape == "" else Grid.tiles(shape, AreaTiles.CENTRE)
		var aimed: Array = AreaTiles.parts(tiles).filter(func(part: Dictionary) -> bool:
			return part["tile"] == AreaTiles.AIMED)
		_require(aimed.size() == 1 and aimed[0]["at"] == Vector2i(2, 1) * AreaTiles.CELL,
			"'%s' shows its aimed tile at %s" % [shape, aimed])


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print(MARKER_OK)
		quit(0)
		return
	for failure in failures:
		printerr("%s: %s" % [MARKER_FAIL, failure])
	quit(1)
