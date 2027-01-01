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
// Which way the camera faces, as in the ground.
uniform vec2 fog_ahead = vec2(0.0, -1.0);

// The clouds' shadows, as the ground takes them: where one falls, a colour turns into its fixed
// partner from the palette. A colour that is its own partner, like the path's, never changes.
uniform sampler2D shadow_partner : source_color, hint_default_transparent, filter_nearest, repeat_disable;
uniform sampler2D cloud_mask : hint_default_black, filter_nearest, repeat_disable;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 region_origin = vec2(0.0);
uniform vec2 region_size = vec2(1.0);
// The ground's own threshold.
const float SHADOW_PARTNER_FROM = 0.25;
uniform vec3 light_tint = vec3(1.0, 1.0, 1.0);
uniform float curvature_k : hint_range(0.0, 0.02) = 0.0;
// How round the curve is, as in the ground.
uniform float curve_round : hint_range(0.0, 1.0) = 0.0;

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
		float view_depth = mix(-(VIEW_MATRIX * vec4(world_position.x, 0.0, world_position.z, 1.0)).z,
			length(world_position.xz - INV_VIEW_MATRIX[3].xz), curve_round);
		VERTEX.y -= curvature_k * view_depth * view_depth;
	}
}

// The sheet's grid, in pixels. No two pieces share a cell.
const float SHEET_CELL = 16.0;

// The sheet at `uv`, but never missing a painted pixel that falls between two screen pixels.
//
// A path dot is ONE sheet pixel. Where the map is drawn smaller than that, a plain sample steps
// over some dots, and which ones changes with every small camera move, so the path blinks. A
// transparent sample therefore looks over the rest of what its screen pixel covers. `reach` is
// half of what lies beyond one sheet pixel: it is zero where the map is drawn at full size or
// larger, and otherwise just enough for a dot to be hit once and not fattened.
vec4 sample_whole(vec2 uv) {
	vec2 sheet_size = vec2(textureSize(sheet, 0));
	vec2 at = uv * sheet_size;
	// Measured before any branch: after one, a GPU may answer anything.
	vec2 reach = clamp((fwidth(at) - 1.0) * 0.5, 0.0, 1.0);
	vec4 centre = texture(sheet, uv);
	if (centre.a >= 0.5) { return centre; }
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 near = at + vec2(float(x), float(y)) * reach;
			// The next cell holds another piece.
			if (floor(near / SHEET_CELL) != floor(at / SHEET_CELL)) { continue; }
			vec4 texel = textureLod(sheet, near / sheet_size, 0.0);
			if (texel.a >= 0.5) { return texel; }
		}
	}
	return centre;
}

void fragment() {
	vec4 texel = sample_whole(UV);
	// Discarded rather than blended: hard edges, and the piece still writes depth.
	if (texel.a < 0.5) { discard; }
	// A back wall, marked in UV2, shows only from behind: never through a window in the roof.
	if (UV2.x > 0.5 && !FRONT_FACING) { discard; }
	vec2 on_map = (world_position.xz - region_origin) / region_size;
	if (cloud_shadow_strength * texture(cloud_mask, on_map).r >= SHADOW_PARTNER_FROM) {
		vec4 partner = texture(shadow_partner, UV);
		texel.rgb = partner.a > 0.5 ? partner.rgb : texel.rgb;
	}
	// Distance along the ground, not view depth. See the ground shader.
	vec2 away = world_position.xz - CAMERA_POSITION_WORLD.xz;
	float depth = mix(dot(away, fog_ahead), length(away), curve_round);
	float fog = pow(clamp((depth - fog_start) / max(fog_end - fog_start, 0.001), 0.0, 1.0), fog_curve);
	ALBEDO = to_linear(mix(to_gamma(texel.rgb * light_tint), to_gamma(fog_color.rgb * light_tint), fog));
}
