// The light crossing a spell's area picture. Every tile has a twin on the same
// sheet, painted fully lit; where the painted light lies over a pixel, the twin's
// shows instead, or part of it where the light is painted see-through. Nothing
// here has a colour or a shape of its own.
shader_type canvas_item;

// From a tile to its lit twin, and the light's place on the sheet (x, y, width,
// height), in the sheet's pixels.
uniform ivec2 twin;
uniform ivec4 light;
// Where the picture is on the canvas, how much larger than painted it is shown, and
// how far in the light is, in painted pixels.
uniform vec2 picture_at;
uniform float scale = 1.0;
uniform int light_x;

varying vec2 place;
varying vec4 tint;

void vertex() {
	place = (VERTEX - picture_at) / scale;
	tint = COLOR;
}

void fragment() {
	ivec2 texel = ivec2(UV / TEXTURE_PIXEL_SIZE);
	ivec2 spot = ivec2(floor(place)) - ivec2(light_x, 0);
	float lit = 0.0;
	if (all(greaterThanEqual(spot, ivec2(0))) && all(lessThan(spot, light.zw))) {
		lit = texelFetch(TEXTURE, light.xy + spot, 0).a;
	}
	COLOR = mix(texelFetch(TEXTURE, texel, 0), texelFetch(TEXTURE, texel + twin, 0), lit) * tint;
}
