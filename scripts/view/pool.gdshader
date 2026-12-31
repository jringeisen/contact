shader_type spatial;
// Water that stands still in a pool or a trough, with rain in it and leaves on it.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.10, 0.22, 0.20, 1.0);

#include "res://scripts/view/growth.gdshaderinc"

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 a = texture(ripples, at / 1.9 + gusts.xy * gusts.w * 0.05).rgb;
	vec3 b = texture(ripples, at / 3.1 - gusts.yx * gusts.w * 0.03).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.25;
	float steep = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = tint.rgb * mix(1.0, 0.45, steep);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = mix(0.80, 0.97, steep);
}
