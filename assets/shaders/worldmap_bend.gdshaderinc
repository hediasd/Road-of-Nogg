// The round ground as the camera sees it: where its far edge lies, and where a line of sight meets it.
//
// The ground shaders lower a ground point by `k * m * m`. `m` is its distance from the camera along
// the ground (`arc` 1), or straight ahead (`arc` 0), or a mix. Along one compass heading, at `r`
// tiles from below the camera, that is `m = x * r + y`, and everything here follows from it.
//
// `worldmap/WorldMapBend.gd` has the same sums for the mouse. If one changes, the other must too.

// `heading` is one unit long, X and Z. `ahead` is the way the camera faces. Returns x and y above.
vec2 bend_terms(vec2 heading, vec3 ahead, float eye_height, float arc) {
	return vec2(arc + (1.0 - arc) * max(dot(heading, ahead.xz), 0.0), (1.0 - arc) * eye_height * -ahead.y);
}

// How far below level the ground's edge lies along a heading, in radians.
float bend_dip(vec2 heading, vec3 ahead, float eye_height, float k, float arc) {
	vec2 m = bend_terms(heading, ahead, eye_height, arc);
	return atan(2.0 * m.x * (k * m.y + sqrt(k * (eye_height + k * m.y * m.y))));
}

// How far along the ground a line of sight goes until it meets it, in tiles. -1 when it does not.
float bend_reach(vec3 sight, vec3 ahead, float eye_height, float k, float arc) {
	float along = max(length(sight.xz), 1e-6);
	vec2 m = bend_terms(sight.xz / along, ahead, eye_height, arc);
	float a = k * m.x * m.x * along * along;
	float b = sight.y + 2.0 * k * m.x * m.y * along;
	float c = eye_height + k * m.y * m.y;
	float root = b * b - 4.0 * a * c;
	return b >= 0.0 || root < 0.0 ? -1.0 : 2.0 * c / (sqrt(root) - b) * along;
}
