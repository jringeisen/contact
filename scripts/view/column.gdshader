shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// A tall column of smoke that leans with the wind, made of simulated puffs that rise and spread.
// All of its movement is here, so it costs the processor nothing.

#include "res://scripts/view/fire.gdshaderinc"

uniform vec3 tint;
uniform vec3 top;
uniform float count;
uniform float rise;
uniform vec3 wind;
varying flat float age;

void vertex() {
	float seed = fract(float(INSTANCE_ID) * 0.618);
	age = fract(TIME / 15.0 + float(INSTANCE_ID) / count);
	float high = rise * (1.0 - pow(1.0 - age, 1.35));
	vec3 at = MODEL_MATRIX[3].xyz + vec3(0.0, high, 0.0) + wind * age * age;
	at.x += sin(seed * 40.0 + age * 5.0) * (0.25 + age * 1.6);
	at.z += cos(seed * 55.0 + age * 4.0) * (0.25 + age * 1.6);
	float size = mix(2.0, 9.5, pow(age, 0.7)) * (0.8 + seed * 0.4);
	float turn = seed * 6.3 + age * (seed - 0.5) * 2.0;
	vec3 side = INV_VIEW_MATRIX[0].xyz * cos(turn) + INV_VIEW_MATRIX[1].xyz * sin(turn);
	vec3 up = INV_VIEW_MATRIX[1].xyz * cos(turn) - INV_VIEW_MATRIX[0].xyz * sin(turn);
	Picture p = prepare(at, side, up, 8.0 + age * 55.0, 1.0, 63.0);
	SHOW(p)
	VERTEX = at + side * VERTEX.x * size + up * VERTEX.y * size;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec4 m = moment_at(UV);
	float hides = m.a * smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.45, 1.0, age)) * 0.75;
	ALBEDO = for_renderer(lit_smoke(m, mix(tint, top, smoothstep(0.1, 1.0, age)), hides), hides);
	ALPHA = hides;
}
