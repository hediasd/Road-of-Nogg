## Do props fog on the same curve as the ground they stand on?
##
## This is the defect WMP-3 exists to remove: Sprite3D's own material had nowhere to put fog,
## so the ground hazed with distance and the props did not, and a distant structure sat
## un-hazed on ground that had already faded. It did not show at Curved Close only because
## temp2's structures sit at 13-22 units against a fog start of 21.
##
## The check is a comparison, not an absolute. Each pixel is rendered twice, fog open and fog
## closed, and how far it moved toward the fog colour is its fog fraction. A prop's pixels must
## move as far as the ground directly behind them; a prop that ignores fog stays at zero.
##
## IT USED TO ASSUME THE FOG WAS COMPLETE. The old check wanted the prop-to-ground colour gap
## to at least halve, which holds only if the fog at the props is past 50%. With the "closed"
## settings below it reaches about 47% there (fog start 1, end 26 at height 22), so the gap
## shrank to 0.53 of itself and the check failed while props and ground fogged alike: on
## 2026-12-13 prop pixels moved 0.459 of the way and the ground behind them 0.468. Comparing
## the two fractions is the claim itself, and does not depend on how deep the fog gets.
extends SceneTree

const Uniforms = preload("res://worldmap/WorldMapGroundUniforms.gd")
const FramingCatalog = preload("res://worldmap/WorldMapFramingCatalog.gd")
const RegionCatalog = preload("res://worldmap/WorldMapRegionCatalog.gd")
const WorldMapScene = preload("res://scenes/WorldMap.tscn")

func _initialize() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 500)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var map: Node3D = WorldMapScene.instantiate()
	vp.add_child(map)
	var ground: WorldMapGround = map.get_node("Ground")
	var camera: WorldMapCameraRig = map.get_node("Camera")
	var props: WorldMapProps = map.get_node("Props")
	camera.current = true

	var region := RegionCatalog.loadRegion("temp2")
	var fogColor: Color = region["fog_color"]
	var failures := 0
	var shots := {}

	for closed in [false, true]:
		var framing := Uniforms.completeForRegion(
			FramingCatalog.framingFor(FramingCatalog.CURVED_CLOSE),
			fogColor, region["void_color"]
		)
		framing[Uniforms.K_BILLBOARD] = Uniforms.BILLBOARD_FACE
		framing[Uniforms.K_HEIGHT] = 22.0
		framing[Uniforms.K_CURVATURE] = 0.0
		if closed:
			# Fog closing well inside the frame, so everything visible is deep in it.
			framing[Uniforms.K_FOG_START] = 1.0
			framing[Uniforms.K_FOG_END] = 26.0
		else:
			framing[Uniforms.K_FOG_START] = 900.0
			framing[Uniforms.K_FOG_END] = 1000.0

		var built: Dictionary = props.rebuild(region["texture"], "temp2", Uniforms.BILLBOARD_FACE)
		ground.configure(region["tiles"], built["ground"], framing, fogColor, region["void_color"])
		camera.applyFraming(framing)
		var rect := ground.regionRect()
		camera.panTo(rect.position + rect.size * 0.5)
		props.applyFraming(framing)
		for _f in 10:
			await process_frame

		var withProp := vp.get_texture().get_image()
		# The same frame with the props hidden. Diffing the two isolates the prop's own pixels
		# without a colour key, which matters because fog drags every colour toward the haze
		# and a key tuned on unfogged art stops matching exactly when the test gets interesting.
		for child in props.get_children():
			var quad := child as MeshInstance3D
			if quad != null:
				quad.visible = false
		for _f in 6:
			await process_frame
		var withoutProps := vp.get_texture().get_image()
		shots[closed] = [withProp, withoutProps]
		print("%s  prop-to-ground colour gap: %.3f" % [
			"fog open  " if not closed else "fog closed", _propVsGround(withProp, withoutProps)
		])

	var fractions := _fogFractions(shots[false][0], shots[false][1], shots[true][0], shots[true][1], fogColor)
	print("fog fraction   props %.3f   ground behind them %.3f   over %d px" % [
		fractions["prop"], fractions["ground"], int(fractions["count"])
	])
	if int(fractions["count"]) < 200:
		print("  FAIL too few prop pixels to measure (%d)" % int(fractions["count"]))
		failures += 1
	# Without this the comparison below passes just as well when nothing fogs at all.
	if fractions["ground"] < 0.2:
		print("  FAIL the closed fog barely reached the ground at the props (%.3f)" % fractions["ground"])
		failures += 1
	if absf(fractions["prop"] - fractions["ground"]) > 0.1:
		print("  FAIL props are not fogging with the ground: %.3f vs %.3f" % [
			fractions["prop"], fractions["ground"]
		])
		failures += 1

	print("")
	print("PROP FOG: %s" % ("PASS" if failures == 0 else "%d FAILURE(S)" % failures))
	if failures == 0:
		print("WORLD MAP PROP FOG OK")
	quit(1 if failures > 0 else 0)


## How far a prop's pixels sit from the ground DIRECTLY BEHIND them, averaged. Fog pulls both
## toward the same haze, so if props fog on the ground's curve this gap collapses as fog
## closes; if they ignore fog it stays open while the ground fades around them.
func _propVsGround(withProp: Image, withoutProps: Image) -> float:
	var total := 0.0
	var count := 0
	for y in withProp.get_height():
		for x in withProp.get_width():
			var a := withProp.get_pixel(x, y)
			var b := withoutProps.get_pixel(x, y)
			var d := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			if d <= 0.02:
				continue
			total += d
			count += 1
	return total / float(maxi(1, count))


## Mean fog fraction of the prop's pixels and of the ground directly behind them. A pixel's
## fraction is how far it moved from its fog-open colour toward the fog colour, projected onto
## that line. Pixels already close to the fog colour are skipped: their fraction is undefined.
func _fogFractions(openWith: Image, openWithout: Image, closedWith: Image, closedWithout: Image,
		fog: Color) -> Dictionary:
	var propTotal := 0.0
	var groundTotal := 0.0
	var count := 0
	for y in openWith.get_height():
		for x in openWith.get_width():
			var a := openWith.get_pixel(x, y)
			var b := openWithout.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) <= 0.02:
				continue
			var propFraction := _fraction(a, closedWith.get_pixel(x, y), fog)
			var groundFraction := _fraction(b, closedWithout.get_pixel(x, y), fog)
			if propFraction < -1.0 or groundFraction < -1.0:
				continue
			propTotal += propFraction
			groundTotal += groundFraction
			count += 1
	var n := float(maxi(1, count))
	return {"prop": propTotal / n, "ground": groundTotal / n, "count": count}


## -2.0 when the open colour is too close to the fog colour for the fraction to mean anything.
func _fraction(open: Color, closed: Color, fog: Color) -> float:
	var toFog := Vector3(fog.r - open.r, fog.g - open.g, fog.b - open.b)
	if toFog.length_squared() < 0.005:
		return -2.0
	var moved := Vector3(closed.r - open.r, closed.g - open.g, closed.b - open.b)
	return moved.dot(toFog) / toFog.length_squared()
