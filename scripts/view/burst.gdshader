shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// One big picture of an explosion or of dust, standing on the ground and facing the viewer.
// `Effects` moves `moment` on.

#include "res://scripts/view/fire.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float moment = 0.0;
uniform float mirrored = 1.0;
uniform float strength = 1.0;
uniform vec3 tint = vec3(0.3);

void vertex() {
	float wide = length(MODEL_MATRIX[0].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	// Upright, but for a viewer high above or below.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.5));
	side = normalize(side - up * dot(side, up));
	Picture p = prepare(at + vec3(0.0, wide * 0.25, 0.0), side, up, moment, mirrored, 63.0);
	SHOW(p)
	UV.x = mirrored > 0.0 ? UV.x : 1.0 - UV.x;
	VERTEX = at + (side * VERTEX.x + up * VERTEX.y) * wide;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec4 m = moment_at(UV);
	float soft = softly(VERTEX.z, textureLod(depth_map, SCREEN_UV, 0.0).r, SCREEN_UV, INV_PROJECTION_MATRIX, 2.0);
	soft *= smoothstep(0.3, 1.6, -VERTEX.z);  // nor right in front of the eye
	float hides = m.a * strength * soft;
	m.b *= sqrt(soft);
	ALBEDO = for_renderer(lit_smoke(m, tint, hides), hides);
	ALPHA = hides;
}
