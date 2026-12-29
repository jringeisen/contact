shader_type spatial;
// The sea round Gannet Island. Two layers of ripples cross each other.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;

#include "res://scripts/view/colours.gdshaderinc"

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 a = texture(ripples, at / 9.0 + TIME * vec2(0.021, 0.013)).rgb;
	vec3 b = texture(ripples, at / 31.0 - TIME * vec2(0.007, 0.011)).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.7;
	ALBEDO = from_linear(vec3(0.035, 0.115, 0.135));
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
