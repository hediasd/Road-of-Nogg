## How the world map is looked at: the camera it opens with, the round earth, the sky, the haze, the
## light and the blur. `data/worldmap/view.json` holds the game's values, one for each of `SETTINGS`.
##
## THE ROUND EARTH COMES WITH THE TILT. Looked at from high up the map lies flat, with no sky, as a map
## does. As the camera tilts down the ground bends away, the lens widens and the haze takes the
## horizon's colours. `flat_from` and `round_from` say between which tilts, `roundness` how far along.
## Example: with 50 and 34, a camera 60 degrees below level sees the flat map, one at 32 the whole globe.
##
## The Lab makes a control of every entry here, so a new setting needs its entry, its value in the file
## and the line that uses it. A setup from the Lab has the same keys and can be copied into the file.

extends RefCounted

const FILE := "res://data/worldmap/view.json"

const KIND_SLIDER := "slider"
const KIND_CHOICE := "choice"
const KIND_TOGGLE := "toggle"
const KIND_COLOR := "color"

const WHEN_TILTED := "tilted"
const WHEN_ALWAYS := "always"
const WHEN_NEVER := "never"

## `bend` is told in thousandths, to be readable.
const BEND_UNIT := 0.001

## In the Lab's order: key, what it is called, its kind, and for a slider [least, most, step] or for a
## choice its options. `tip` is the longer explanation. A `group` begins a new heading.
const SETTINGS: Array[Dictionary] = [
	{"group": "Camera", "key": "tilt", "label": "Tilt", "kind": KIND_SLIDER, "options": [2.0, 89.0, 0.5],
		"tip": "Degrees the camera looks down. 89 is straight from above, 60 the old flat view, 32 shows the horizon."},
	{"key": "turn", "label": "Turn", "kind": KIND_SLIDER, "options": [-180.0, 180.0, 1.0],
		"tip": "Degrees the camera is turned round the point it looks at. 0 faces north."},
	{"key": "lean", "label": "Lean", "kind": KIND_SLIDER, "options": [-45.0, 45.0, 0.5],
		"tip": "Degrees the camera leans to one side, as an airship does in a turn."},
	{"key": "distance", "label": "Distance", "kind": KIND_SLIDER, "options": [4.0, 120.0, 0.1],
		"tip": "Tiles from the camera to the point it looks at, as far as the flat view's lens would need to be."},
	{"key": "focus_x", "label": "Look at, east", "kind": KIND_SLIDER, "options": [0.0, 16.0, 0.05],
		"tip": "The point of the map in the middle of the picture, in tiles from the west."},
	{"key": "focus_y", "label": "Look at, south", "kind": KIND_SLIDER, "options": [0.0, 11.0, 0.05],
		"tip": "The point of the map in the middle of the picture, in tiles from the north."},
	{"key": "lens", "label": "Lens, round", "kind": KIND_SLIDER, "options": [10.0, 110.0, 0.5],
		"tip": "Degrees seen from the top to the bottom of the picture on the round earth. Wider bends the horizon more."},
	{"key": "flat_lens", "label": "Lens, flat", "kind": KIND_SLIDER, "options": [10.0, 110.0, 0.5],
		"tip": "The same for the flat view from above."},
	{"key": "lowest_tilt", "label": "Mouse, lowest", "kind": KIND_SLIDER, "options": [2.0, 89.0, 0.5],
		"tip": "The lowest tilt the mouse reaches."},
	{"key": "highest_tilt", "label": "Mouse, highest", "kind": KIND_SLIDER, "options": [2.0, 89.0, 0.5],
		"tip": "The highest tilt the mouse reaches."},
	{"key": "render_scale", "label": "Picture size", "kind": KIND_SLIDER, "options": [0.1, 1.0, 0.01],
		"tip": "The map is drawn this much smaller than the window and enlarged. Less gives bigger pixels."},

	{"group": "Round earth", "key": "when", "label": "Is round", "kind": KIND_CHOICE, "options": [
			{"value": WHEN_TILTED, "label": "When tilted down"}, {"value": WHEN_ALWAYS, "label": "Always"},
			{"value": WHEN_NEVER, "label": "Never"}],
		"tip": "Whether the bend, the wide lens and the horizon's haze come with the tilt, are always there, or never."},
	{"key": "bend", "label": "Roundness", "kind": KIND_SLIDER, "options": [0.0, 20.0, 0.01],
		"tip": "How fast the ground sinks with distance. More is a smaller globe, with a nearer and lower horizon. 0 is flat."},
	{"key": "arc", "label": "Arc", "kind": KIND_SLIDER, "options": [0.0, 1.0, 0.01],
		"tip": "1 bends to all sides, so the horizon is an arc. 0 bends only straight ahead, so it is a straight line."},
	{"key": "flat_from", "label": "Flat from tilt", "kind": KIND_SLIDER, "options": [2.0, 89.0, 0.5],
		"tip": "From this tilt upwards the map is flat."},
	{"key": "round_from", "label": "Round from tilt", "kind": KIND_SLIDER, "options": [2.0, 89.0, 0.5],
		"tip": "From this tilt downwards it is fully round. Keep it below the tilt the map is flat from."},

	{"group": "Sky", "key": "sky", "label": "Picture", "kind": KIND_CHOICE, "options": [
			{"value": "off", "label": "None, only haze"}, {"value": "skies", "label": "Skies (day)"},
			{"value": "skies2", "label": "Skies2 (sunset)"}, {"value": "skies3", "label": "Skies3 (night)"},
			{"value": "temp2_sunset", "label": "Sunset, teal"}],
		"tip": "The picture that is wrapped round the globe."},
	{"key": "sky_row", "label": "Row at horizon", "kind": KIND_SLIDER, "options": [0.0, 200.0, 1.0],
		"tip": "Which row of the picture, from its top, touches the horizon."},
	{"key": "sky_rows", "label": "Band thinness", "kind": KIND_SLIDER, "options": [0.5, 40.0, 0.1],
		"tip": "Rows of the picture for one degree upwards. More makes its bands thinner."},
	{"key": "sky_tint", "label": "Tint", "kind": KIND_COLOR, "tip": "Colours the picture. White leaves it as painted."},
	{"key": "sun", "label": "Sun or moon", "kind": KIND_TOGGLE, "tip": "Shows the one in the picture, in one place of the sky."},
	{"key": "sun_heading", "label": "Its direction", "kind": KIND_SLIDER, "options": [-180.0, 180.0, 1.0],
		"tip": "Degrees from north, to the east."},

	{"group": "Clouds in the sky", "key": "clouds", "label": "How many", "kind": KIND_SLIDER, "options": [0.0, 7.0, 1.0],
		"tip": "In each quarter of the sky."},
	{"key": "cloud_piece", "label": "Sprite", "kind": KIND_CHOICE, "options": [
			{"value": "white", "label": "White"}, {"value": "white_2", "label": "White, second"},
			{"value": "teal", "label": "Teal"}, {"value": "orange", "label": "Orange"}],
		"tip": "Which drawing of temp2_clouds.png."},
	{"key": "cloud_size", "label": "Size", "kind": KIND_SLIDER, "options": [0.1, 4.0, 0.05], "tip": "1 is as first arranged."},
	{"key": "cloud_flatness", "label": "Height of each", "kind": KIND_SLIDER, "options": [0.1, 2.0, 0.05],
		"tip": "1 keeps the drawing's shape, less presses it flat."},
	{"key": "cloud_lift", "label": "Lift", "kind": KIND_SLIDER, "options": [-20.0, 40.0, 0.5],
		"tip": "Degrees all of them stand higher than first arranged."},
	{"key": "cloud_drift", "label": "Drift", "kind": KIND_SLIDER, "options": [-5.0, 5.0, 0.05],
		"tip": "Degrees they move in a second."},

	{"group": "Haze", "key": "haze_color", "label": "Colour, round", "kind": KIND_COLOR,
		"tip": "What the ground fades into at the horizon, before the time of day colours it."},
	{"key": "haze_start", "label": "From", "kind": KIND_SLIDER, "options": [0.0, 1.5, 0.01],
		"tip": "Where it begins, as a part of the way to the horizon."},
	{"key": "haze_end", "label": "To", "kind": KIND_SLIDER, "options": [0.05, 4.0, 0.01],
		"tip": "Where it is complete, as a part of the way to the horizon. Over 1 it never is."},
	{"key": "haze_curve", "label": "Late or early", "kind": KIND_SLIDER, "options": [0.2, 4.0, 0.05],
		"tip": "More keeps the ground clear for longer."},
	{"key": "flat_haze_start", "label": "Flat view, from", "kind": KIND_SLIDER, "options": [0.0, 200.0, 1.0],
		"tip": "Tiles ahead where the flat view's haze begins. It has the map's own colour."},
	{"key": "flat_haze_end", "label": "Flat view, to", "kind": KIND_SLIDER, "options": [1.0, 400.0, 1.0],
		"tip": "Tiles ahead where the flat view's haze is complete."},

	{"group": "Light and weather", "key": "time", "label": "Time of day", "kind": KIND_SLIDER, "options": [0.0, 24.0, 0.05],
		"tip": "Colours the map like that hour. The sky's picture is chosen by itself."},
	{"key": "light", "label": "Its strength", "kind": KIND_SLIDER, "options": [0.0, 1.0, 0.02],
		"tip": "0 leaves the map in its painted colours at any hour."},
	{"key": "map_clouds", "label": "Clouds over map", "kind": KIND_SLIDER, "options": [0.0, 1.0, 0.05],
		"tip": "How solid the clouds above the map are, seen flat. They always thin out when the camera comes down to them."},
	{"key": "map_clouds_round", "label": "Same, round", "kind": KIND_SLIDER, "options": [0.0, 1.0, 0.05],
		"tip": "How solid they are over the round earth, where the far ones float in front of the horizon."},
	{"key": "cloud_shadows", "label": "Their shadows", "kind": KIND_SLIDER, "options": [0.0, 1.0, 0.05],
		"tip": "From about 0.25 on, a colour turns into its shadow colour. By day only."},

	{"group": "Blur", "key": "blur", "label": "Strength", "kind": KIND_SLIDER, "options": [0.0, 40.0, 0.5],
		"tip": "How far the distance and the sky are smeared, in pixels of a window 720 high. 0 is sharp."},
	{"key": "blur_start", "label": "From", "kind": KIND_SLIDER, "options": [0.0, 1.5, 0.01],
		"tip": "Where it begins, as a part of the way to the horizon."},
	{"key": "blur_end", "label": "To", "kind": KIND_SLIDER, "options": [0.05, 3.0, 0.01],
		"tip": "Where it is strongest, as a part of the way to the horizon."},
	{"key": "blur_glow", "label": "Glow", "kind": KIND_SLIDER, "options": [0.0, 8.0, 0.1],
		"tip": "How much more bright pixels spread than dark ones."},
]


## The game's view, or {} and an error for each thing wrong with the file.
static func game() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not data is Dictionary:
		push_error("WorldMapView: %s cannot be read" % FILE)
		return {}
	var wrong := problems(data)
	for problem in wrong:
		push_error("WorldMapView: %s: %s" % [FILE, problem])
	return data if wrong.is_empty() else {}


## What is wrong with a view, in words: a setting missing, unknown, of another kind or out of its range.
static func problems(view: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var known := {}
	for setting in SETTINGS:
		var key: String = setting["key"]
		known[key] = true
		if not view.has(key):
			out.append("'%s' is missing" % key)
		elif not _fits(setting, view[key]):
			out.append("'%s' cannot be %s" % [key, view[key]])
	for key: String in view:
		if not known.has(key):
			out.append("there is no setting '%s'" % key)
	return out


static func _fits(setting: Dictionary, value: Variant) -> bool:
	match setting["kind"]:
		KIND_SLIDER:
			return (value is float or value is int) and value >= setting["options"][0] and value <= setting["options"][1]
		KIND_TOGGLE:
			return value is bool
		KIND_COLOR:
			return value is String and Color.html_is_valid(value)
	return (setting["options"] as Array).any(func(option: Dictionary) -> bool: return option["value"] == value)


## How round the earth is at a tilt, from 0, the flat map, to 1.
static func roundness(view: Dictionary, tilt: float) -> float:
	match view["when"]:
		WHEN_ALWAYS:
			return 1.0
		WHEN_NEVER:
			return 0.0
	var flat := float(view["flat_from"])
	var full := minf(float(view["round_from"]), flat - 0.01)
	return 1.0 - smoothstep(full, flat, tilt)
