## The formation battle's pixel canvas: the arc prototype's, with the same design
## pixels, drawn at the screen's own resolution instead of drawn small and then
## enlarged. A design pixel is still a whole number of screen pixels and looks the
## same; but art shown larger than one to one, such as `FormationAreaTiles.SCALE`,
## is enlarged straight onto the screen and keeps every pixel it was painted with.

extends RefCounted

const PixelDraw = preload("res://battle/arc_prototype/hud/ArcPixelDraw.gd")


static func build(canvas: Control, view: Vector2i) -> SubViewportContainer:
	var host := PixelDraw.build_host(canvas, view)
	fit(host, view)
	return host


static func fit(host: SubViewportContainer, view: Vector2i) -> void:
	PixelDraw.fit_host(host, view)
	host.stretch_shrink = 1
	var viewport := host.get_child(0) as SubViewport
	viewport.size_2d_override = Vector2i(host.size) / PixelDraw.scale_for(view)
	viewport.size_2d_override_stretch = true
	# `fit_host` sized what is in it against the size it had before this one.
	for child in viewport.get_children():
		if child is Control:
			(child as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
