## The fighter cards as boards in the 3D world: one per fighter, standing beside and above it
## on its team's outer side, with a thin tether line in the team colour down to it. A board
## shows only while its fighter matters:
##
##   - the pointer is over the fighter;
##   - it is the fighter's turn;
##   - the fighter is the selected target;
##   - the fighter was just hit or healed (for NEWS_TIME).
##
## Otherwise it fades out.
##
## Placement is screen-aware. A board tries four spots in order: above the fighter on its
## team's side (team A left, team B right, as seen by the camera), level with the sprite on
## that side, then the same two on the other side. It takes the first spot whose screen box
## stays on screen and clears the keep-out boxes the scene gives (prompt, open menus) and the
## boards already placed; the spot sticks while it stays free, so boards do not hop around.
## The scene also gives soft boxes, the fighters' feet bars: a board prefers a spot that
## clears them too, and covers a bar only when no spot does.
##
## The board's face is a card drawn at art resolution in a
## SubViewport (ArcBoardCard) and shown on a camera-facing Sprite3D.
##
## It reads the units the scene built and never touches the rules.

extends Node3D

const CardScript = preload("res://battle/arc_prototype/world/ArcBoardCard.gd")

## A board is sized every frame so one card art pixel covers a whole number of screen pixels
## (2 at 720p, one step under the HUD's 3), and snapped to whole screen pixels, so its text is as crisp as the menus'
## and does not shimmer while the camera orbits. It faces the camera fully (not Y-only) so
## its plane stays parallel to the screen, which is what makes that mapping exact.
## Where a board stands relative to its fighter: BOARD_SIDE sideways (camera-right),
## BOARD_RISE above the sprite's top for the spots above, BOARD_GAP between sprite and board
## for the spots level with it.
const BOARD_SIDE := 1.1
const BOARD_RISE := 0.35
const BOARD_GAP := 0.25
## Screen pixels a board keeps from the screen edge and from other boxes.
const SCREEN_GAP := 8.0
## Fade in and out, and how long a hit or heal keeps a board up.
const APPEAR_TIME := 0.10
const VANISH_TIME := 0.12
const NEWS_TIME := 0.9
## Countdown of the shown HP toward the real HP.
const COUNT_TIME := 0.15
## Board shake on a hit: a short, fast tremble, like the cards had.
const TREMBLE_TIME := 0.12
const TREMBLE_WORLD := 0.05
const TREMBLE_HZ := 32.0
## Pointer hover: the fighter's screen box is at least this wide, in screen pixels.
const HOVER_MIN_WIDTH := 36.0

const TEAM_COLORS := [Color8(110, 170, 255), Color8(255, 120, 110)]

var _camera: Camera3D
var _units := {}
## id -> {board, card, viewport, tether, mesh, material, team, alpha, news_t, tremble_t,
##        hp, shown, max, alive}
var _boards := {}
var _active := -1
var _target := -1
var _hovered := -1
var _pointer := Vector2(-1.0, -1.0)
var _keep_out: Array[Rect2] = []
## Boxes a board avoids when it can: the feet bars.
var _soft: Array[Rect2] = []


## Screen boxes boards must not cover (the prompt, open menus), in screen pixels.
func set_keep_out(rects: Array[Rect2]) -> void:
	_keep_out = rects


## Screen boxes a board should rather not cover (the feet bars), in screen pixels.
func set_soft_keep_out(rects: Array[Rect2]) -> void:
	_soft = rects


## `units` is the scene's id -> {root, sprite, home, height}; `sprites` id -> Texture2D.
func setup(camera: Camera3D, units: Dictionary, fighters: Array, sprites: Dictionary) -> void:
	for id in _boards:
		(_boards[id]["board"] as Node).queue_free()
		(_boards[id]["tether"] as Node).queue_free()
	_boards.clear()
	_camera = camera
	_units = units
	_active = -1
	_target = -1
	_hovered = -1
	for f: Dictionary in fighters:
		var id := int(f["id"])
		_boards[id] = _make_board(f, sprites.get(id))
	sync(fighters)


func sync(fighters: Array) -> void:
	for f: Dictionary in fighters:
		var id := int(f["id"])
		if not _boards.has(id):
			continue
		var b: Dictionary = _boards[id]
		b["hp"] = int(f["hp"])
		b["max"] = maxi(1, int(f["max_hp"]))
		b["alive"] = int(f["hp"]) > 0
		b["defending"] = bool(f.get("defending", false))


func set_active(id: int) -> void:
	_active = id


func set_target(id: int) -> void:
	_target = id


## Candidates do not raise boards on their own; only the selected target does.
func set_candidates(_ids: Array) -> void:
	pass


func hit(id: int, amount: int) -> void:
	if not _boards.has(id):
		return
	var b: Dictionary = _boards[id]
	b["hp"] = maxi(0, int(b["hp"]) - amount)
	b["news_t"] = 0.0
	b["tremble_t"] = 0.0


func heal(id: int, amount: int) -> void:
	if not _boards.has(id):
		return
	var b: Dictionary = _boards[id]
	b["hp"] = mini(int(b["max"]), int(b["hp"]) + amount)
	b["news_t"] = 0.0


func tremble(id: int) -> void:
	if _boards.has(id):
		_boards[id]["tremble_t"] = 0.0
		_boards[id]["news_t"] = 0.0


## The pointer in screen pixels; a negative point means no pointer.
func set_pointer(point: Vector2) -> void:
	_pointer = point
	_hovered = unit_at(point)


## The fighter whose sprite box is under a screen point, nearest the camera first, or -1.
func unit_at(point: Vector2) -> int:
	if _camera == null or point.x < 0.0:
		return -1
	var best := -1
	var best_depth := INF
	for id in _units:
		var box := unit_screen_box(int(id))
		if box.has_point(point):
			var depth := _camera.global_position.distance_to((_units[id]["root"] as Node3D).global_position)
			if depth < best_depth:
				best = int(id)
				best_depth = depth
	return best


## A fighter's sprite box on screen, from its feet up to its head.
func unit_screen_box(id: int) -> Rect2:
	var unit: Dictionary = _units[id]
	var root := unit["root"] as Node3D
	var feet := _camera.unproject_position(root.global_position)
	var head := _camera.unproject_position(root.global_position + Vector3(0.0, float(unit["height"]), 0.0))
	var h := maxf(feet.y - head.y, 1.0)
	var w := maxf(h * 0.8, HOVER_MIN_WIDTH)
	return Rect2(feet.x - w * 0.5, head.y, w, h)


func wants(id: int) -> bool:
	var b: Dictionary = _boards[id]
	if id == _hovered:
		return true
	if not bool(b["alive"]) and float(b["news_t"]) >= NEWS_TIME:
		return false
	return id == _active or id == _target or float(b["news_t"]) < NEWS_TIME


## Where a shown board sits on screen, in screen pixels.
func board_screen_box(id: int) -> Rect2:
	return _screen_box((_boards[id]["board"] as Node3D).global_position)


func is_shown(id: int) -> bool:
	return _boards.has(id) and float(_boards[id]["alpha"]) > 0.5


func board_alpha(id: int) -> float:
	return float(_boards[id]["alpha"]) if _boards.has(id) else 0.0


func board_node(id: int) -> Sprite3D:
	return _boards[id]["board"] as Sprite3D if _boards.has(id) else null


func shown_hp(id: int) -> int:
	return int(round(float(_boards[id]["shown"])))


func _process(delta: float) -> void:
	if _camera == null:
		return
	# The pointer stays put while fighters move, so re-test what it is over.
	_hovered = unit_at(_pointer)
	var taken: Array[Rect2] = _keep_out.duplicate()
	for id in _boards:
		var b: Dictionary = _boards[id]
		b["news_t"] = float(b["news_t"]) + delta
		b["tremble_t"] = float(b["tremble_t"]) + delta
		var goal := 1.0 if wants(int(id)) else 0.0
		var rate := delta / (APPEAR_TIME if goal > float(b["alpha"]) else VANISH_TIME)
		b["alpha"] = move_toward(float(b["alpha"]), goal, rate)
		var target_hp := float(b["hp"])
		var step := maxf(1.0, float(b["max"]) * delta / COUNT_TIME)
		var before := int(round(float(b["shown"])))
		b["shown"] = move_toward(float(b["shown"]), target_hp, step)
		var card = b["card"]
		if int(round(float(b["shown"]))) != before or card.defending != bool(b.get("defending", false)) \
				or card.alive != bool(b["alive"]):
			card.shown = int(round(float(b["shown"])))
			card.max_hp = int(b["max"])
			card.defending = bool(b.get("defending", false))
			card.alive = bool(b["alive"])
			card.queue_redraw()
		_place(int(id), b, taken)


func _place(id: int, b: Dictionary, taken: Array[Rect2]) -> void:
	var board := b["board"] as Sprite3D
	var alpha := float(b["alpha"])
	board.visible = alpha > 0.0
	(b["tether"] as Node3D).visible = alpha > 0.0
	if alpha <= 0.0:
		b["spot"] = -1
		return
	var unit: Dictionary = _units[id]
	var root := unit["root"] as Node3D
	var height := float(unit["height"])
	var top := root.global_position + Vector3(0.0, height, 0.0)
	var right := _camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var pixel := _pixel_at(top)
	board.pixel_size = pixel
	var spots := _spots(root.global_position, height, right, int(b["team"]), pixel)
	var spot := int(b.get("spot", -1))
	var clear := taken + _soft
	if spot < 0 or not _free(_screen_box(spots[spot]), clear):
		spot = _first_free(spots, clear)
		if spot < 0:
			# No spot clears the feet bars: cover one rather than a board.
			spot = _first_free(spots, taken)
		if spot < 0:
			# Crowded: overlapping another board is allowed, covering the prompt or a menu is not.
			spot = maxi(0, _first_free(spots, _keep_out))
	b["spot"] = spot
	# Only a board that is coming or staying up claims room; one fading out does not.
	if wants(id):
		taken.append(_screen_box(spots[spot]).grow(SCREEN_GAP))
	var shake := 0.0
	if float(b["tremble_t"]) < TREMBLE_TIME:
		var fade := 1.0 - float(b["tremble_t"]) / TREMBLE_TIME
		shake = sin(float(b["tremble_t"]) * TAU * TREMBLE_HZ) * TREMBLE_WORLD * fade
	board.global_position = _snapped(spots[spot] + right * shake)
	board.modulate = Color(1.0, 1.0, 1.0, alpha)
	# Tether: from the point of the board nearest the fighter's head, down to the head.
	var half_w := float(CardScript.SIZE.x) * pixel * 0.5
	var half_h := float(CardScript.SIZE.y) * pixel * 0.5
	var head := top + Vector3(0.0, 0.08, 0.0)
	var to_head := head - board.global_position
	var up := _camera.global_transform.basis.y
	var corner := board.global_position + right * clampf(to_head.dot(right), -half_w, half_w) \
		+ up * clampf(to_head.dot(up), -half_h, half_h)
	var mesh := b["mesh"] as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(corner)
	mesh.surface_add_vertex(head)
	mesh.surface_end()
	var material := b["material"] as StandardMaterial3D
	var color: Color = TEAM_COLORS[int(b["team"])]
	material.albedo_color = Color(color.r, color.g, color.b, alpha)


## Board centres for the four spots: above on the team's side, level on the team's side,
## above on the other side, level on the other side.
func _spots(feet: Vector3, height: float, right: Vector3, team: int, pixel: float) -> Array[Vector3]:
	var side := -1.0 if team == 0 else 1.0
	var half_w := float(CardScript.SIZE.x) * pixel * 0.5
	var half_h := float(CardScript.SIZE.y) * pixel * 0.5
	var sprite_half := height * 0.4
	var above := feet + Vector3(0.0, height + BOARD_RISE + half_h, 0.0)
	var level := feet + Vector3(0.0, height * 0.55, 0.0)
	var out: Array[Vector3] = []
	for s in [side, -side]:
		out.append(above + right * s * BOARD_SIDE)
		out.append(level + right * s * (sprite_half + BOARD_GAP + half_w))
	return out


## Screen pixels per board art pixel: one step below the HUD's (2 at 720p, where the HUD
## uses 3), so boards sit a size under the screen UI and the back row's fit under the prompt.
func _hud_scale() -> float:
	return float(maxi(1, CardScript.scale_for(Vector2i(get_viewport().get_visible_rect().size)) - 1))


## World size of one card art pixel for a board at `point`'s depth.
func _pixel_at(point: Vector3) -> float:
	if _camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return _camera.size / get_viewport().get_visible_rect().size.y * _hud_scale()
	var depth := (point - _camera.global_position).dot(-_camera.global_transform.basis.z)
	var per_screen_px := 2.0 * depth * tan(deg_to_rad(_camera.fov) * 0.5) \
		/ get_viewport().get_visible_rect().size.y
	return per_screen_px * _hud_scale()


## A board's screen size in screen pixels.
func _board_screen_size() -> Vector2:
	return Vector2(CardScript.SIZE) * _hud_scale()


## Moves a board centre so the board's top-left corner lands on a whole screen pixel.
func _snapped(centre: Vector3) -> Vector3:
	var depth := (centre - _camera.global_position).dot(-_camera.global_transform.basis.z)
	var half := _board_screen_size() * 0.5
	var at := (_camera.unproject_position(centre) - half).round() + half
	return _camera.project_position(at, depth)


## A board centred at `centre` as a screen box.
func _screen_box(centre: Vector3) -> Rect2:
	var size := _board_screen_size()
	return Rect2(_camera.unproject_position(centre) - size * 0.5, size)


func _first_free(spots: Array[Vector3], taken: Array[Rect2]) -> int:
	for k in spots.size():
		if _free(_screen_box(spots[k]), taken):
			return k
	return -1


func _free(box: Rect2, taken: Array[Rect2]) -> bool:
	var view := get_viewport().get_visible_rect().grow(-SCREEN_GAP)
	if not view.encloses(box):
		return false
	for t in taken:
		if t.intersects(box):
			return false
	return true


func _make_board(f: Dictionary, sprite: Texture2D) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = CardScript.SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	var card = CardScript.new()
	card.size = Vector2(CardScript.SIZE)
	card.label = str(f["label"])
	card.team = int(f["team"])
	card.sprite = sprite
	card.shown = int(f["hp"])
	card.max_hp = maxi(1, int(f["max_hp"]))
	viewport.add_child(card)

	var board := Sprite3D.new()
	board.name = "Board_%d" % int(f["id"])
	board.add_child(viewport)
	board.texture = viewport.get_texture()
	board.pixel_size = 0.02
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	board.shaded = false
	# Information draws over the fighters, as the side cards did.
	board.no_depth_test = true
	board.render_priority = 10
	board.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	board.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	board.visible = false
	add_child(board)

	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 9
	var tether := MeshInstance3D.new()
	tether.name = "Tether_%d" % int(f["id"])
	tether.mesh = mesh
	tether.material_override = material
	tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tether.visible = false
	add_child(tether)

	return {"board": board, "card": card, "viewport": viewport, "tether": tether, "mesh": mesh,
		"material": material, "team": int(f["team"]), "alpha": 0.0, "news_t": NEWS_TIME,
		"tremble_t": TREMBLE_TIME, "hp": int(f["hp"]), "shown": float(f["hp"]),
		"max": maxi(1, int(f["max_hp"])), "alive": int(f["hp"]) > 0, "defending": false}
