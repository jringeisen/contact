// Many small puffs of smoke or dust: particles, or the instances of a MultiMesh. INSTANCE_CUSTOM
// is as CPUParticles3D fills it: y is how much of its life is over, z is a number of its own, 0 to 1.

#include "res://scripts/view/fire.gdshaderinc"

#ifdef SOFT
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
#endif
const float THIN = 0.5;  // the pictures are thicker than the round spots that callers' numbers were made for
uniform float from_moment = 12.0;
uniform float to_moment = 60.0;

void vertex() {
	float seed = INSTANCE_CUSTOM.z;
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = seed * 6.2832 + INSTANCE_CUSTOM.y * (seed - 0.5);
	vec3 side = INV_VIEW_MATRIX[0].xyz * cos(turn) + INV_VIEW_MATRIX[1].xyz * sin(turn);
	vec3 up = INV_VIEW_MATRIX[1].xyz * cos(turn) - INV_VIEW_MATRIX[0].xyz * sin(turn);
	vec3 at = MODEL_MATRIX[3].xyz;
	Picture p = prepare(at, side, up, mix(from_moment, to_moment, INSTANCE_CUSTOM.y), 1.0, 63.0);
	SHOW(p)
	VERTEX = at + (side * VERTEX.x + up * VERTEX.y) * size;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec4 m = moment_at(UV);
	float hides = m.a * COLOR.a * THIN * smoothstep(0.1, 0.5, -VERTEX.z);
#ifdef SOFT
	hides *= softly(VERTEX.z, textureLod(depth_map, SCREEN_UV, 0.0).r, SCREEN_UV, INV_PROJECTION_MATRIX, 3.0);
#endif
	ALBEDO = for_renderer(lit_smoke(m, COLOR.rgb, hides), hides);
	ALPHA = hides;
}
