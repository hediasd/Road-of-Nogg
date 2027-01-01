// Blurs what is far away on the world map, the sky most of all, and leaves what is near in sharp pixels.
//
// Works on the finished picture. How far a pixel is comes from the round ground alone, so something
// tall is as blurred as the ground behind it. Only used while the blur is above 0.

shader_type canvas_item;

#include "res://assets/shaders/worldmap_bend.gdshaderinc"

// The camera: its axes, and the tangent of half its view, across and up.
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
uniform vec2 half_view = vec2(1.0);
uniform float eye_height = 1.0;
uniform float curvature_k = 0.0;
uniform float curve_round = 1.0;
// Sharp up to x tiles away, as blurred as it gets from y on.
uniform vec2 from_to = vec2(14.0, 34.0);
// The blur's greatest radius, in pixels of the window.
uniform float radius = 0.0;
// How much more bright pixels weigh, so they spread like lights.
uniform float glow = 0.0;

const int TAPS = 56;
const float GOLDEN_ANGLE = 2.399963;

float farness(vec2 uv) {
	vec2 at = vec2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0) * half_view;
	float reach = bend_reach(normalize(ahead + side * at.x + up * at.y), ahead, eye_height, curvature_k, curve_round);
	return reach < 0.0 ? 1.0 : smoothstep(from_to.x, max(from_to.y, from_to.x + 0.001), reach);
}

void fragment() {
	vec2 texel = TEXTURE_PIXEL_SIZE;
	vec2 pixel = fwidth(UV);
	float mine = farness(UV) * radius;
	vec3 sum = pow(texture(TEXTURE, UV).rgb, vec3(2.2));
	float total = 1.0;
	if (mine > 0.4) {
		for (int i = 0; i < TAPS; i++) {
			float off = sqrt((float(i) + 0.5) / float(TAPS)) * mine;
			float angle = float(i) * GOLDEN_ANGLE;
			vec2 at = clamp(UV + vec2(cos(angle), sin(angle)) * off * pixel, texel, 1.0 - texel);
			vec3 colour = pow(texture(TEXTURE, at).rgb, vec3(2.2));
			// A sharp neighbour may not bleed into the blur.
			float weight = clamp(farness(at) * radius - off + 1.0, 0.0, 1.0)
				* (1.0 + glow * dot(colour, vec3(0.3, 0.5, 0.2)));
			sum += colour * weight;
			total += weight;
		}
	}
	COLOR = vec4(pow(sum / total, vec3(1.0 / 2.2)), 1.0);
}
