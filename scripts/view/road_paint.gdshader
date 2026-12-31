shader_type spatial;
// Paint and other marks on Gannet Island's roads and runway, partly worn away.
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform vec3 colour = vec3(0.34, 0.33, 0.29);
uniform float much = 0.75;

#include "res://scripts/view/colours.gdshaderinc"

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 - 0.0006;  // a hair nearer, or it would flicker with the road
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float left = smoothstep(0.42, 0.62, texture(wear, place.xz / 0.9).r) * smoothstep(0.30, 0.55, texture(wear, place.xz / 13.0).g);
	ALBEDO = from_linear(colour);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	ALPHA = left * much;
}
