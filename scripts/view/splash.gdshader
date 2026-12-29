shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Where rain hits: small rings on whatever is on top there. See rain.gdshader.

uniform sampler2D roofs : filter_nearest, repeat_disable;
uniform vec2 half;
uniform float flash = 0.0;
const float REACH = 20.0;  // metres across, round the camera

varying float age;
varying float strong;

void vertex() {
	float clock = TIME * 3.2 + VERTEX.y * 7.0;
	age = fract(clock);
	vec2 place = fract(VERTEX.xz + fract(floor(clock) * vec2(0.7548777, 0.5698403)));
	vec2 off = (fract(place - CAMERA_POSITION_WORLD.xz / REACH) - 0.5) * REACH;
	vec2 at = CAMERA_POSITION_WORLD.xz + off;
	float top = textureLod(roofs, (at + half) / (half * 2.0), 0.0).r;
	float there = any(greaterThan(abs(at), half - 0.3)) || top > CAMERA_POSITION_WORLD.y + 0.5 ? 0.0 : 1.0;
	strong = there * (1.0 - smoothstep(6.0, 10.0, length(off)));
	vec2 corner = (UV - 0.5) * mix(0.03, 0.17, age) * there;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at.x + corner.x, top + 0.02, at.y + corner.y, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float ring = smoothstep(0.55, 0.8, r) * smoothstep(1.0, 0.85, r);
	ALBEDO = mix(vec3(0.5, 0.54, 0.58), vec3(1.0), flash);
	ALPHA = strong * ring * (1.0 - age) * mix(0.4, 0.7, flash);
}
