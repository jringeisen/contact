shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// A fire that burns on, turned about the upright axis to face the viewer.

#include "res://scripts/view/fire.gdshaderinc"

void vertex() {
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	float own = fract(at.x * 3.7 + at.z * 1.9);  // so that no two burn alike
	if (own > 0.5) {
		UV.x = 1.0 - UV.x;
	}
	Picture p = prepare(at + vec3(0.0, tall * 0.3, 0.0), side, vec3(0.0, 1.0, 0.0), 0.0, 1.0, 63.0);
	SHOW(p)
	// It repeats, so the moment after the last is the first.
	float now = mod(TIME * (26.0 + own * 6.0) + own * 64.0, 64.0);
	float a = floor(now);
	float b = mod(a + 1.0, 64.0);
	between = now - a;
	squares = corners(a, b);
	VERTEX = at + side * VERTEX.x * wide + vec3(0.0, VERTEX.y * tall, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec4 m = moment_at(UV);
	ALBEDO = for_renderer(lit_smoke(m, vec3(0.05), m.a), m.a);
	ALPHA = m.a;
}
