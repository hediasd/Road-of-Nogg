## The one-line prompt, drawn straight over the scene with an outline and no
## window, just under the actor's header panel (where Hoshigami puts its
## "1 / 7 Max" line). A new line replaces the old one at once.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const StatusScript = preload("res://battle/arc_prototype/hud/ArcStatusPanels.gd")

var line := ""


func set_line(value: String) -> void:
	line = value
	queue_redraw()


func _draw() -> void:
	if line == "":
		return
	var header := StatusScript.header_rect_for(Vector2i(size), 0)
	outlined_text(Vector2i(header.position.x + 4, header.end.y + 4), line, INK)
