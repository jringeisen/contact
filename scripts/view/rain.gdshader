shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Rain round the camera (scripts/level/storm.gd). Each square of the mesh is one drop: VERTEX is a
// place in 0..1, and UV its corner. A drop that is under something is not drawn.

uniform sampler2D roofs : filter_nearest, repeat_disable;  // how high the highest thing is, in metres
uniform vec2 half;  // of the level
uniform float flash = 0.0;
const vec3 BOX = vec3(26.0, 14.0, 26.0);
const vec3 FALL = vec3(3.4, -15.0, 1.9);

varying float strong;

void vertex() {
	vec3 at = fract(VERTEX + (FALL * TIME - CAMERA_POSITION_WORLD) / BOX) - 0.5;
	vec3 off = at * BOX;
	vec3 drop = CAMERA_POSITION_WORLD + off;
	float roof = textureLod(roofs, (drop.xz + half) / (half * 2.0), 0.0).r;
	bool out_at_sea = any(greaterThan(abs(drop.xz), half));
	float far = length(off);
	vec3 along = normalize(FALL);
	vec3 side = normalize(cross(along, off + vec3(0.001)));
	float size = drop.y > roof || out_at_sea ? 1.0 : 0.0;
	strong = size * smoothstep(0.6, 2.0, far) * (1.0 - smoothstep(9.0, 13.0, far));
	// Never thinner than about a pixel, or it flickers; it gets fainter instead.
	float wide = 0.0035 + far * 0.0009;
	vec3 p = drop + (side * (UV.x - 0.5) * wide + along * (UV.y - 0.5) * 0.55) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	ALBEDO = mix(vec3(0.42, 0.47, 0.52), vec3(0.9, 0.95, 1.0), flash);
	ALPHA = strong * mix(0.20, 0.34, flash) * (1.0 - abs(UV.x - 0.5) * 1.6) * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
}
