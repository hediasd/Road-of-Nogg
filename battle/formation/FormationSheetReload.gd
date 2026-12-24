## Shows changes to the icon sheet in the running game. The sheet,
## `assets/ui/arc_spell_icons.png`, is the one source of the spell windows' icons:
## the user paints it, and nothing else draws or makes them. While the game runs
## from the project, this reads the file itself, once at the start and again
## whenever it is saved, and puts it in place of the imported copy, which only the
## editor refreshes. An exported game has no such file and keeps the imported copy.

extends Node

const SHEET := preload("res://assets/ui/arc_spell_icons.png")
## Seconds between two looks at the file.
const EVERY := 0.5

## The file being watched; the probe points it at one of its own.
var path := ProjectSettings.globalize_path(SHEET.resource_path)
var _seen := -1
var _wait := 0.0


func _ready() -> void:
	set_process(OS.has_feature("editor"))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		look()


## Loads the file if it was saved since the last look. True when it was. A file
## caught half written is left for the next look.
func look() -> bool:
	if not FileAccess.file_exists(path):
		return false
	var saved := FileAccess.get_modified_time(path)
	if saved == _seen:
		return false
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return false
	if image.get_size() != Vector2i(SHEET.get_size()):
		push_warning("The icon sheet is %s, not %s: its tiles are read at the old places" % [
			image.get_size(), SHEET.get_size()])
	_seen = saved
	image.convert(Image.FORMAT_RGBA8)
	RenderingServer.texture_replace(SHEET.get_rid(), RenderingServer.texture_2d_create(image))
	return true
