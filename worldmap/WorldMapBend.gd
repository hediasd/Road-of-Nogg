## How the world map's ground bends away from the camera, in numbers: where a ground point is drawn,
## where a line of sight meets the ground, and where its far edge lies.
##
## The ground shaders lower a ground point by `k * m * m`. `m` is its distance from the camera along
## the ground (`arc` 1, an arc for a horizon), or straight ahead (`arc` 0, a straight one), or a mix.
## Example: at k = 0.005 a point 10 tiles away sinks half a tile, one 20 tiles away sinks 2.
##
## Along one compass heading, `r` tiles from below the camera, `m` is `terms.x * r + terms.y`. The
## shaders do these sums in `assets/shaders/worldmap_bend.gdshaderinc`; if one changes, so must the other.
## The ground itself is level, at height 0.

extends RefCounted

## The ground mesh has squares of one tile up to this far past the map, then ever wider ones.
const FINE_UNTIL := 64.0
const COARSER_BY := 1.25

var k := 0.0
var arc := 0.0
var eye := Vector3.ZERO
## The way the camera faces, one unit long.
var ahead := Vector3.FORWARD


func _terms(heading: Vector2) -> Vector2:
	return Vector2(arc + (1.0 - arc) * maxf(heading.dot(Vector2(ahead.x, ahead.z)), 0.0),
		(1.0 - arc) * eye.y * -ahead.y)


## Where a ground point is drawn.
func drawn(ground: Vector2) -> Vector3:
	var away := ground - Vector2(eye.x, eye.z)
	var straight := (Vector3(ground.x, 0.0, ground.y) - eye).dot(ahead)
	var m := lerpf(straight, away.length(), arc)
	return Vector3(ground.x, -k * m * m, ground.y)


## The ground point a line of sight from the camera meets, or `Vector2.INF` when it goes over the edge.
func hit(sight: Vector3) -> Vector2:
	var flat := Vector2(sight.x, sight.z)
	var terms := _terms(flat.normalized())
	var along := flat.length()
	var a := k * terms.x * terms.x * along * along
	var b := sight.y + 2.0 * k * terms.x * terms.y * along
	var c := eye.y + k * terms.y * terms.y
	var root := b * b - 4.0 * a * c
	if b >= 0.0 or root < 0.0:
		return Vector2.INF
	return Vector2(eye.x, eye.z) + flat * (2.0 * c / (sqrt(root) - b))


## How far away the ground's edge is, looking straight ahead. INF on flat ground.
func edgeDistance() -> float:
	var terms := _terms(_heading())
	return sqrt((eye.y + k * terms.y * terms.y) / k) / terms.x if k > 0.0 and terms.x > 0.0 else INF


## How far below level that edge lies, in radians.
func edgeDip() -> float:
	var terms := _terms(_heading())
	return atan(2.0 * terms.x * (k * terms.y + sqrt(k * (eye.y + k * terms.y * terms.y))))


func _heading() -> Vector2:
	var heading := Vector2(ahead.x, ahead.z).normalized()
	return heading if heading != Vector2.ZERO else Vector2(0.0, -1.0)


## Level ground of `size` tiles from the origin on, and `reach` more on every side. Its squares are one
## tile wide around the map, so that it bends as smoothly as what stands on it, and wider far out.
static func groundMesh(size: Vector2, reach: float) -> ArrayMesh:
	var xs := _lines(size.x, reach)
	var zs := _lines(size.y, reach)
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in zs:
		for x in xs:
			vertices.append(Vector3(x, 0.0, z))
	for row in zs.size() - 1:
		for column in xs.size() - 1:
			var at := row * xs.size() + column
			indices.append_array([at, at + 1, at + xs.size(), at + 1, at + xs.size() + 1, at + xs.size()])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _lines(length: float, reach: float) -> PackedFloat32Array:
	var beyond := PackedFloat32Array()
	var step := 1.0
	var at := 0.0
	while at < reach:
		if at >= FINE_UNTIL:
			step *= COARSER_BY
		at = minf(at + step, reach)
		beyond.append(at)
	var lines := PackedFloat32Array()
	for index in range(beyond.size() - 1, -1, -1):
		lines.append(-beyond[index])
	for tile in int(ceilf(length)):
		lines.append(float(tile))
	lines.append(length)
	for distance in beyond:
		lines.append(length + distance)
	return lines
