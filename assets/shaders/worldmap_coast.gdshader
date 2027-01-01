// The waves along the world map's coast: a 16 px piece of an animated sheet, laid flat over the line
// where the land meets the sea by worldmap/WorldMapCoast.gd.
//
// UV is in PIXELS OF THE PIECE, not in parts of the sheet. The sheet is cut into columns of 8 px
// tiles, and `frames` says which two stand side by side in each frame. UV2.x is how many frames this
// part of the coast is behind. Where UV2.y is 1 lies still water, and UV counts the sheet's pixels.
//
// FOG, DAY TINT, CURVE AND CLOUD SHADOWS ARE THE GROUND'S, transcribed from worldmap_piece.gdshader,
// which has them from worldmap_ground.gdshader. If the ground's change, these must change too.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
const int TILE = 8;
uniform vec2 frames[64];
uniform int frame_count = 1;
uniform int frame = 0;

uniform float fog_start = 21.0;
uniform float fog_end = 116.0;
uniform float fog_curve : hint_range(0.2, 4.0) = 1.4;
uniform vec4 fog_color : source_color = vec4(0.812, 0.914, 0.961, 1.0);
uniform vec2 fog_ahead = vec2(0.0, -1.0);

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
		float view_depth = mix(-(VIEW_MATRIX * vec4(world_position.x, 0.0, world_position.z, 1.0)).z,
			length(world_position.xz - INV_VIEW_MATRIX[3].xz), curve_round);
		VERTEX.y -= curvature_k * view_depth * view_depth;
	}
}

void fragment() {
	bool still = UV2.y > 0.5;
	ivec2 texel_at = still ? ivec2(floor(UV)) : clamp(ivec2(floor(UV)), ivec2(0), ivec2(TILE * 2 - 1));
	int behind = int(round(UV2.x)) % frame_count;
	ivec2 columns = ivec2(frames[(frame + frame_count - behind) % frame_count]);
	if (!still) {
		texel_at.x = texel_at.x < TILE ? columns.x * TILE + texel_at.x : columns.y * TILE + texel_at.x - TILE;
	}
	vec3 colour = texelFetch(sheet, texel_at, 0).rgb;
	vec2 on_map = (world_position.xz - region_origin) / region_size;
	// Half of the outer coast lies past the map, where the ground takes no shadow.
	bool inside = on_map == clamp(on_map, vec2(0.0), vec2(1.0));
	if (inside && cloud_shadow_strength * texture(cloud_mask, on_map).r >= SHADOW_PARTNER_FROM) {
		vec4 partner = texelFetch(shadow_partner, texel_at, 0);
		colour = partner.a > 0.5 ? partner.rgb : colour;
	}
	// Distance along the ground, not view depth. See the ground shader.
	vec2 away = world_position.xz - CAMERA_POSITION_WORLD.xz;
	float depth = mix(dot(away, fog_ahead), length(away), curve_round);
	float fog = pow(clamp((depth - fog_start) / max(fog_end - fog_start, 0.001), 0.0, 1.0), fog_curve);
	ALBEDO = to_linear(mix(to_gamma(colour * light_tint), to_gamma(fog_color.rgb * light_tint), fog));
}
