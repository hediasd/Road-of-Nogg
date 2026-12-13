shader_type canvas_item;
render_mode unshaded, blend_add, skip_vertex_transform;

// Cross-filter sparkle aura, owned by CrossFilterSparkleEffect.
//
// One MultiMesh quad per sparkle slot, sparkles_per_body slots per body. Every
// value is a pure function of INSTANCE_ID, seed and playback_time, so the
// effect seeks exactly in either direction. playback_time arrives already
// floored to the profile's frame rate; that floor is what makes each sparkle
// hold between ticks like a drawing shot on twos. Do not read TIME here.
//
// Stars are never computed here: each lit slot picks one tile of the sheet
// (column from its brightness, row drawn once per sparkle) and copies it to
// the screen texel for texel. The texels sit on a virtual pixel grid
// design_height rows tall laid over the viewport: the quad's corners land on
// that grid's lines and the fragment reads the texel under it with
// texelFetch. No filtering, no blending inside a tile.
//
// This is a canvas_item shader drawn on the 3D viewport's own canvas, above
// the rendered world, so that blend_add sums the sheet's bytes with the
// finished picture's sRGB bytes and clips at 255, exactly as the approved
// preview composited. A spatial shader adds in linear light instead, and its
// screen texture lacks the canvas background (the sky), so it cannot do the
// byte-wise sum there. The 3D placement is projected here with the camera
// matrices the effect pushes before every frame is drawn.
//
// Every number comes from CrossFilterSparkleProfile through a uniform.

// Raw sheet bytes; the 2D canvas works in sRGB bytes, as the preview did.
uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform int tile_size = 20;
uniform int tile_centre = 10;
uniform int sheet_columns = 7;
uniform int sheet_rows = 6;
uniform float design_height = 240.0;
uniform float levels[7];
// Running sums of the row weights; the last is 1.
uniform float row_cumulative[6];
uniform float min_brightness = 0.03;

uniform float playback_time = 0.0;
uniform float total_duration = 2.6;
uniform float settle_seconds = 0.5;
uniform int seed = 0;

uniform int sparkles_per_body = 115;
uniform int entrance_count = 34;
uniform float entrance_window = 0.35;
uniform float entrance_peak_boost = 0.25;
uniform float peak_exponent = 1.4;
uniform float rest_start = 0.2;
uniform float rest_end_margin = 0.6;
// Idle slots are reborn once per pass; one pass in battle mode.
uniform int rest_passes = 1;
uniform float life_min = 0.45;
uniform float life_max = 1.2;
uniform float rise_seconds = 0.08;
uniform float fall_exponent = 1.3;
uniform float flicker_base = 0.85;
uniform float flicker_depth = 0.15;
uniform float flicker_rate = 40.0;

uniform float ring_radius = 1.3;
uniform float ring_spread = 0.55;
uniform float inner_chance = 0.1;
uniform float inner_min = 0.3;
uniform float inner_max = 1.0;
uniform float raise = 0.15;
uniform float drift_up = 0.18;

uniform int body_count = 1;
uniform vec3 body_centers[8];
// x: horizontal half-extent, y: vertical half-extent, world units.
uniform vec2 body_halves[8];

uniform bool layer_visible = true;

// The 3D camera of the viewport this canvas belongs to, and that viewport's
// size in pixels.
uniform mat4 view_matrix;
uniform mat4 projection_matrix;
uniform mat4 camera_matrix;
uniform vec2 viewport_size = vec2(1152.0, 648.0);
uniform bool has_camera = false;

// Texel coordinate inside the tile, 0..tile_size, x right and y down.
varying vec2 v_local;
// The tile's top-left texel in the sheet.
varying flat ivec2 v_tile_origin;

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

// Uniform 0..1 from a seed, a slot, a pass and a channel.
float h01(uint s, uint slot, uint pass, uint channel) {
	uint h = hash_u(s ^ hash_u(slot + 0x9e3779b9u * hash_u(pass ^ hash_u(channel))));
	return float(h >> 8u) / 16777216.0;
}

void vertex() {
	float brightness = 0.0;
	vec3 world = vec3(0.0);
	int column = 0;
	int row = 0;
	int perBody = max(sparkles_per_body, 1);
	int body = INSTANCE_ID / perBody;
	int index = INSTANCE_ID - body * perBody;
	uint s = uint(seed);
	uint slot = uint(INSTANCE_ID);
	float t = playback_time;

	if (has_camera && layer_visible && body < min(body_count, 8)) {
		bool entrance = index < entrance_count;
		float windowStart = 0.0;
		float windowLength = entrance_window;
		int pass = 0;
		if (!entrance) {
			int passes = max(rest_passes, 1);
			windowLength = (total_duration - rest_end_margin - rest_start) / float(passes);
			pass = clamp(int(floor((t - rest_start) / max(windowLength, 0.001))), 0, passes - 1);
			windowStart = rest_start + float(pass) * windowLength;
			// Not yet reborn in this pass: the previous pass's sparkle may
			// still be fading.
			if (pass > 0 && t < windowStart + windowLength * h01(s, slot, uint(pass), 1u)) {
				pass -= 1;
				windowStart -= windowLength;
			}
		}
		uint p = uint(pass);
		float born = windowStart + windowLength * h01(s, slot, p, 1u);
		float life = mix(life_min, life_max, h01(s, slot, p, 3u));
		float age = t - born;
		if (windowLength > 0.0 && age >= 0.0 && age < life) {
			float peak = pow(h01(s, slot, p, 2u), peak_exponent);
			if (entrance) {
				peak = min(1.0, peak + entrance_peak_boost);
			}
			float phase = 6.2831853 * h01(s, slot, p, 4u);
			float settle = clamp((total_duration - t) / max(settle_seconds, 0.001), 0.0, 1.0);
			brightness = peak * min(1.0, age / rise_seconds)
					* pow(1.0 - age / life, fall_exponent)
					* (flicker_base + flicker_depth * cos(phase + flicker_rate * t))
					* settle;

			for (int k = 0; k < 7; k++) {
				if (levels[k] <= brightness) {
					column = k;
				}
			}
			float rowPick = h01(s, slot, p, 5u);
			for (int k = 0; k < 5; k++) {
				if (rowPick >= row_cumulative[k]) {
					row = k + 1;
				}
			}

			// Placement: round the body in the camera's plane. The vertical
			// half-extent is the body's projected screen height, not its
			// world height.
			vec3 right = normalize(camera_matrix[0].xyz);
			vec3 up = normalize(camera_matrix[1].xyz);
			float upY = clamp(abs(up.y), 0.0, 1.0);
			vec2 bodyHalf = body_halves[body];
			float hw = bodyHalf.x;
			float hh = bodyHalf.y * upY + bodyHalf.x * sqrt(1.0 - upY * upY);
			float theta = 6.2831853 * h01(s, slot, p, 6u);
			float radius;
			if (h01(s, slot, p, 7u) < inner_chance) {
				radius = mix(inner_min, inner_max, h01(s, slot, p, 8u));
			} else {
				float gauss = sqrt(-2.0 * log(1.0 - h01(s, slot, p, 9u)))
						* cos(6.2831853 * h01(s, slot, p, 10u));
				radius = ring_radius + abs(gauss) * ring_spread;
			}
			vec2 offset = vec2(cos(theta) * radius * hw,
					sin(theta) * radius * hh + raise * hh + drift_up * hh * age);
			world = body_centers[body] + right * offset.x + up * offset.y;
		}
	}

	vec4 clip = projection_matrix * (view_matrix * vec4(world, 1.0));
	v_tile_origin = ivec2(clamp(column, 0, sheet_columns - 1) * tile_size,
			clamp(row, 0, sheet_rows - 1) * tile_size);
	if (brightness <= min_brightness || clip.w <= 0.0) {
		VERTEX = vec2(-1.0);
		v_local = vec2(0.0);
	} else {
		// Viewport pixels, y down. The viewport is exactly design_height
		// cells tall, so the grid's lines are multiples of `cell` from the
		// top-left corner.
		vec2 ndc = clip.xy / clip.w;
		vec2 pixel = vec2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5) * viewport_size;
		float cell = viewport_size.y / design_height;
		vec2 centreCell = floor(pixel / cell);
		// UV (0, 0) is the quad's top-left corner whichever way the mesh's
		// own y points; texel x runs right and y runs down.
		vec2 local = UV * float(tile_size);
		vec2 outPixel = (centreCell - float(tile_centre) + local) * cell;
		VERTEX = (inverse(CANVAS_MATRIX) * vec4(outPixel, 0.0, 1.0)).xy;
		v_local = local;
	}
}

void fragment() {
	ivec2 texel = clamp(ivec2(floor(v_local)), ivec2(0), ivec2(tile_size - 1));
	COLOR = vec4(texelFetch(sheet, v_tile_origin + texel, 0).rgb, 1.0);
}
