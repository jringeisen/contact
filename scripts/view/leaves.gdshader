shader_type spatial;
render_mode cull_disabled;
// Sprays of leaves on a tree. They are lit as the round crown they make up, not as the flat cards they are.

uniform sampler2D spray : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.0;

#include "res://scripts/view/colours.gdshaderinc"

varying float hue;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	hue = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 437.5);
	float bend = sway * max(0.0, VERTEX.y - 1.5) * 0.012;
	VERTEX.x += sin(TIME * 1.1 + root.x * 0.13 + VERTEX.y * 0.4) * bend;
	VERTEX.z += cos(TIME * 0.9 + root.z * 0.11 + VERTEX.x * 0.4) * bend;
}

void fragment() {
	vec4 c = texture(spray, UV);
	ALBEDO = from_linear(to_linear(c.rgb) * mix(vec3(0.80, 0.95, 0.75), vec3(1.25, 1.10, 0.70), hue) * COLOR.r);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the engine turned it round for the back; the crown faces the same way on both
	}
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
