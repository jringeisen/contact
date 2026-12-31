shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Power lines. Each is turned to the eye and never drawn thinner than a pixel or so: further away it fades instead, or
// it would break up into dots. NORMAL runs along the wire; UV.x is the side, UV.y how far it hangs free.

#include "res://scripts/view/growth.gdshaderinc"

varying float thin;

void vertex() {
	vec3 to = CAMERA_POSITION_WORLD - VERTEX;
	float far = length(to);
	float wide = max(0.011, far * 0.00085);
	thin = 0.011 / wide;
	float blow = gust(VERTEX.xz * 0.2);
	VERTEX.xz += gusts.xy * UV.y * (0.04 + 0.10 * blow) * sin(gusts.w * 1.4 + VERTEX.x * 0.02);
	VERTEX += normalize(cross(NORMAL, to)) * UV.x * wide;
}

void fragment() {
	ALBEDO = vec3(0.012);
	ALPHA = clamp(thin * 1.5, 0.18, 0.95);
}
