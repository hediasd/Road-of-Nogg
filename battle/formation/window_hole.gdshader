// Leaves out whatever a canvas item draws inside `hole` (x, y, width, height in
// the item's own pixels), so a see-through window laid over it there shows the
// scene behind, as the windows around it do.
shader_type canvas_item;

uniform vec4 hole = vec4(0.0);

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	if (all(greaterThanEqual(at, hole.xy)) && all(lessThan(at, hole.xy + hole.zw))) {
		discard;
	}
}
