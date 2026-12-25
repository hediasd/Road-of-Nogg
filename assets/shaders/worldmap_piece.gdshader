// Objects that belong to the world map without being terrain: the dotted path lying on the
// ground, and the round level buttons standing on it. Their pixels come straight from the biome
// sheet; the meshes carry the sheet's own UVs, so one material draws all of them.
//
// FOG, DAY TINT AND CURVE ARE THE GROUND'S, transcribed from worldmap_ground.gdshader (which is
// also where worldmap_prop.gdshader got them). If the ground's change, these must change too.
// Both blend in gamma space with the ground's exact curves, so a piece and the ground under it
// come out alike at every distance.
//
// NO SHADOW OF ANY KIND, on purpose: palette.json lists these as overworld items, which neither a
// cast shadow nor a cloud darkens.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;

uniform float fog_start = 21.0;
uniform float fog_end = 116.0;
uniform float fog_curve : hint_range(0.2, 4.0) = 1.4;
uniform vec4 fog_color : source_color = vec4(0.812, 0.914, 0.961, 1.0);
uniform vec3 light_tint = vec3(1.0, 1.0, 1.0);
uniform float curvature_k : hint_range(0.0, 0.02) = 0.0;

// Before the curve's drop, as in the ground: fog follows where a piece is, not where it is drawn.
varying vec3 world_position;

vec3 to_gamma(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0031308)), vec3(1.0 / 2.4)) - 0.055,
		step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((max(c, vec3(0.04045)) + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), c));
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (curvature_k > 0.0) {
		// The drop of the GROUND POINT below this vertex, so a button sinks with the ground it
		// stands on and keeps its height.
		float view_depth = -(VIEW_MATRIX * vec4(world_position.x, 0.0, world_position.z, 1.0)).z;
		VERTEX.y -= curvature_k * view_depth * view_depth;
	}
}

void fragment() {
	vec4 texel = texture(sheet, UV);
	// Discarded rather than blended: hard edges, and the piece still writes depth.
	if (texel.a < 0.5) { discard; }
	// Distance along the ground, not view depth. See the ground shader.
	float depth = CAMERA_POSITION_WORLD.z - world_position.z;
	float fog = pow(clamp((depth - fog_start) / max(fog_end - fog_start, 0.001), 0.0, 1.0), fog_curve);
	ALBEDO = to_linear(mix(to_gamma(texel.rgb * light_tint), to_gamma(fog_color.rgb * light_tint), fog));
}
