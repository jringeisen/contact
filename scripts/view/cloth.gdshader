shader_type spatial;
render_mode cull_disabled;
// Flags, windsocks and washing. The mesh says where a piece hangs from; the wind that moves the plants does the rest.
// COLOR.a: 1 for a flag, 0 for washing. UV: along it in metres, and down. UV2: round a windsock.

#include "res://scripts/view/growth.gdshaderinc"
#include "res://scripts/view/colours.gdshaderinc"

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float own = chance(floor(root.xz)) * 6.3;
	float t = gusts.w;
	vec3 way = vec3(gusts.x, 0.0, gusts.y);
	vec3 side = vec3(-gusts.y, 0.0, gusts.x);
	float blow = gust(floor(root.xz));
	if (COLOR.a > 0.5) {
		float far = UV.x;
		float lift = mix(1.15, 0.12, smoothstep(0.05, 0.55, blow));  // how far it hangs down
		VERTEX += (way * cos(lift) - vec3(0.0, sin(lift), 0.0)) * far;
		float ripple = sin(far * 4.2 - t * (5.0 + 5.0 * blow) + own + UV.y * 0.8);
		VERTEX += side * ripple * 0.13 * min(far, 1.0) * (0.4 + blow);
		VERTEX += side * UV2.x + vec3(0.0, UV2.y, 0.0);
	} else {
		float low = UV.y;
		VERTEX += way * low * (0.03 + 0.34 * blow) * (0.8 + 0.2 * sin(t * 2.3 + own));
		VERTEX += side * sin(t * 3.1 + UV.x * 3.0 + low * 4.0 + own) * low * 0.07;
		VERTEX.y += low * blow * 0.10;
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ALBEDO = COLOR.rgb * 0.75;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = COLOR.rgb * 0.25;
}
