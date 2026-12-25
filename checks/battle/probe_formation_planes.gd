## Every plane of `data/formation_planes.json` can stand under a formation battle.
##
##  1. FITS. The slab is as large as the stage's board, and its battle tiles lie where the
##     stage's do.
##  2. BUILT. Each plane builds: no problem in the file, a mesh over the whole board with its
##     top at y = 0, nothing standing on a battle tile or in the gap, and only the sheet as
##     texture, though never the imported one itself, which the editor would then compress. The stage takes it, and takes another in its place.
##  3. STACKED. Everything a stack stands as shows that stack's own sheet, one quad per layer,
##     with its foot on the ground.
##  4. REFUSED. A plane or a stack with a mistake is told apart, by name of the mistake.
##
## Prints FORMATION_PLANES_OK; failures print FORMATION_PLANES_FAILURE and exit 1.
##
##   ./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_formation_planes.gd --rendering-method gl_compatibility --audio-driver Dummy

extends SceneTree

const Plane3x5 = preload("res://battle/formation/FormationPlane.gd")
const Stage = preload("res://battle/formation/FormationStage.gd")

var failures: Array[String] = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Plane3x5.FILE))
	var sheet: Texture2D = load(data["SHEET"])
	var pixels := sheet.get_image().get_data()
	var stage := Stage.new()
	root.add_child(stage)
	_check(Plane3x5.SIZE == Stage.BOARD_SIZE, "a plane is %s, the board %s" % [Plane3x5.SIZE, Stage.BOARD_SIZE])
	for team in 2:
		for depth in Stage.DEPTH:
			for lane in Stage.LANES:
				var column: int = Stage.DEPTH - 1 - depth if team == 0 else depth
				var middle: Vector2 = Vector2(Plane3x5.FIELDS[team]) + Vector2(column + 0.5, lane + 0.5) * Plane3x5.TILE
				var at: Vector3 = stage._tile_centre(team, Vector2i(depth, lane))
				_check((middle * Plane3x5.PIXEL - Plane3x5.SIZE * 0.5).is_equal_approx(Vector2(at.x, at.z)),
					"tile %d, %d of team %d is not where the plane draws it" % [depth, lane, team])
	_check(Plane3x5.names().has(Plane3x5.DEFAULT), "there is no default plane")
	for plane: String in Plane3x5.names():
		_check(Plane3x5.problems(data["PLANES"][plane], sheet.get_size()).is_empty(), "%s has problems" % plane)
		stage.plane = plane
		var built: Node3D = stage.get_node("Board/Plane")
		_check(stage.get_node("Board").find_children("Plane*", "", false, false).size() == 1, "%s: two planes" % plane)
		if not built.has_node("Slab"):
			failures.append("%s was not built" % plane)
			continue
		var box: AABB = (built.get_node("Slab") as MeshInstance3D).mesh.get_aabb()
		_check(Vector2(box.size.x, box.size.z).is_equal_approx(Plane3x5.SIZE) and is_zero_approx(box.end.y),
			"%s covers %s" % [plane, box])
		var props := 0
		for part in built.get_children():
			if part.has_meta("stack"):
				props += 1
				_check_stack(plane, part)
			elif part is Sprite3D:
				props += 1
				_check(part.texture != sheet and part.texture.get_image().get_data() == pixels, "%s: %s is not from the sheet" % [plane, part.name])
				_check_place(plane, part)
			else:
				var shown: Texture2D = part.material_override.albedo_texture
				_check(shown != sheet and shown.get_image().get_data() == pixels,
					"%s: %s is not from the sheet" % [plane, part.name])
		_check(props == (data["PLANES"][plane].get("PROPS", []) as Array).size(), "%s has %d props" % [plane, props])
		print("%s: %d props" % [plane, props])

	var mistakes := [
		["not on the sheet", func(p): p["TILES"]["."] = [120, 0, 16, 16]],
		["not on the sheet", func(p): p["TILES"]["."] = [0, 0, 5, 16]],
		["GROUND has 11 rows", func(p): p["GROUND"].pop_back()],
		["row 2 has 3 cells", func(p): p["GROUND"][2] = "..."],
		["'?' is used", func(p): p["GROUND"][0] = "?..............."],
		["SIDE is missing", func(p): p["SIDE"] = ""],
		["no stack 'none'", func(p): p["PROPS"] = [{"STACK": "none", "AT": [8, 8]}]],
	]
	for mistake: Array in mistakes:
		var plane: Dictionary = data["PLANES"]["grass"].duplicate(true)
		mistake[1].call(plane)
		var told := "\n".join(Plane3x5.problems(plane, sheet.get_size()))
		_check(told.contains(mistake[0]), "a plane where %s passes: '%s'" % [mistake[0], told])

	_check("\n".join(Plane3x5.stack_problems({"LAYERS": [{"FRAME": [120, 0, 16, 16], "AT": [0, 0]}]},
		Vector2i(128, 128))).contains("not on the sheet"), "a stack's layer off the sheet passes")
	_check("\n".join(Plane3x5.stack_problems({}, Vector2i(128, 128))).contains("LAYERS is missing"),
		"a stack without layers passes")

	for failure in failures:
		print("FORMATION_PLANES_FAILURE: ", failure)
	if failures.is_empty():
		print("FORMATION_PLANES_OK")
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _check_place(plane: String, part: Node3D) -> void:
	var inner := Rect2(-Plane3x5.SIZE * 0.5, Plane3x5.SIZE).grow(-Stage.RIM + 0.01)
	_check(not inner.has_point(Vector2(part.position.x, part.position.z)),
		"%s: %s stands where fighters do" % [plane, part.name])


func _check_stack(plane: String, part: MeshInstance3D) -> void:
	_check_place(plane, part)
	var stack: Dictionary = Plane3x5.stacks()[part.get_meta("stack")]
	var own: Texture2D = load(stack["SHEET"])
	var shown: Texture2D = part.material_override.albedo_texture
	_check(shown != own and shown.get_image().get_data() == own.get_image().get_data(),
		"%s: %s is not from its sheet" % [plane, part.name])
	var corners: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(corners.size() == (stack["LAYERS"] as Array).size() * 6, "%s: %s lacks a layer" % [plane, part.name])
	_check(is_zero_approx(part.mesh.get_aabb().position.y) and is_zero_approx(part.position.y),
		"%s: %s does not stand on the ground" % [plane, part.name])
