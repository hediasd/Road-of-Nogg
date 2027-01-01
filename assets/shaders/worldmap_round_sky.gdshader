// The sky over the world map's round horizon: a picture wrapped round the globe, so that its rows
// follow the edge of the ground wherever the camera looks, and cloud sprites standing over it.
//
// Every colour is a pixel of a picture in assets/. The code only says where it goes.
//
// Drawn on one huge quad far in front of the camera, behind everything. See worldmap/WorldMapRoundSky.gd.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/worldmap_bend.gdshaderinc"

uniform sampler2D sky : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
// The picture's row that touches the ground's edge, and how many rows one radian upwards takes.
uniform float horizon_row = 136.0;
uniform float rows_per_radian = 620.0;
// The picture's middle, with its sun, stands at this heading. Without the sun its left edge goes all round.
uniform bool with_sun = false;
uniform float sun_heading = 0.0;
// What shows below the ground's edge where the ground has ended: the haze it ended in.
uniform vec4 below : source_color = vec4(1.0);

uniform float curvature_k = 0.0;
uniform float curve_round = 1.0;

// The clouds stand in this arrangement, repeated all round: heading, height over the ground's edge
// and width, in radians.
const int MOST_CLOUDS = 16;
uniform sampler2D clouds : source_color, filter_nearest, repeat_disable;
uniform vec4 cloud_frame = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 cloud_at[16];
uniform int cloud_count = 0;
uniform float cloud_every = 1.5707963;
uniform float cloud_size = 1.0;
uniform float cloud_squash = 0.5;
uniform float cloud_lift = 0.0;
uniform float cloud_drift = 0.0;

varying vec3 sight;

void vertex() {
	sight = mat3(INV_VIEW_MATRIX) * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The way from `from` to `to`, by the shorter side of a circle `circle` long.
float turn_to(float from, float to, float circle) {
	return mod(to - from + circle * 0.5, circle) - circle * 0.5;
}

void fragment() {
	vec3 d = normalize(sight);
	float heading = atan(d.x, -d.z);
	float over = asin(d.y) + bend_dip(d.xz / max(length(d.xz), 1e-6), -INV_VIEW_MATRIX[2].xyz,
		CAMERA_POSITION_WORLD.y, curvature_k, curve_round);

	vec2 size = vec2(textureSize(sky, 0));
	vec2 at = vec2(0.5, clamp(horizon_row - over * rows_per_radian, 0.5, size.y - 0.5));
	if (with_sun) {
		at.x = clamp(size.x * 0.5 + turn_to(sun_heading, heading, TAU) * rows_per_radian, 0.5, size.x - 0.5);
	}
	vec3 colour = textureLod(sky, at / size, 0.0).rgb;

	vec2 sheet = vec2(textureSize(clouds, 0));
	for (int i = 0; i < min(cloud_count, MOST_CLOUDS); i++) {
		float width = cloud_at[i].z * cloud_size;
		vec2 half_size = vec2(width, width * cloud_frame.w / cloud_frame.z * cloud_squash) * 0.5;
		vec2 p = vec2(turn_to(cloud_at[i].x + TIME * cloud_drift, heading, cloud_every),
			cloud_at[i].y + cloud_lift - over) / half_size;
		if (abs(p.x) < 1.0 && abs(p.y) < 1.0) {
			vec4 texel = textureLod(clouds, (cloud_frame.xy + (p * 0.5 + 0.5) * cloud_frame.zw) / sheet, 0.0);
			if (texel.a >= 0.5) { colour = texel.rgb; }
		}
	}
	ALBEDO = over < 0.0 ? below.rgb : colour * tint.rgb;
}
