shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// What floats in the air close to the eye: leaves that come down under trees, and insects and dust that catch the sun.
// They fill a box that moves with the eye; one that leaves it on one side comes in on the other.
// INSTANCE_CUSTOM: where in the box, and below 0.5 for a leaf.

#include "res://scripts/view/growth.gdshaderinc"

uniform float leaves = 0.0;  // how many trees are about, 0 to 1
uniform float specks = 1.0;
const vec3 BOX = vec3(22.0, 9.0, 22.0);

varying float leaf;
varying float shine;

void vertex() {
	float t = gusts.w;
	float own = INSTANCE_CUSTOM.w;
	leaf = 1.0 - step(0.5, own);
	float dice = fract(own * 37.7);
	vec3 at = INSTANCE_CUSTOM.xyz * BOX;
	vec3 wind = vec3(gusts.x, 0.0, gusts.y) * gusts.z;
	if (leaf > 0.5) {
		at += wind * t * (1.1 + dice) - vec3(0.0, t * (0.45 + 0.4 * dice), 0.0);
		at.xz += 0.5 * vec2(sin(t * 1.3 + dice * 40.0), cos(t * 1.1 + dice * 31.0));
	} else {
		at += wind * t * 0.25 + 0.6 * vec3(sin(t * (0.5 + dice) + dice * 50.0), sin(t * 0.7 + dice * 23.0) * 0.6, cos(t * (0.6 + dice) + dice * 17.0));
		at += 0.05 * vec3(sin(t * 9.0 + dice * 70.0), cos(t * 11.0 + dice * 9.0), sin(t * 8.0 + dice * 33.0));
	}
	vec3 off = mod(at - eye, BOX) - BOX * 0.5;
	float edge = 1.0 - smoothstep(0.75, 1.0, max(max(abs(off.x), abs(off.z)) / (BOX.x * 0.5), abs(off.y) / (BOX.y * 0.5)));
	float near = smoothstep(0.8, 1.6, length(off));
	float size = (leaf > 0.5 ? 0.030 + 0.025 * dice : 0.0045 + 0.003 * dice) * edge * near;
	size *= leaf > 0.5 ? step(dice, leaves) : specks;
	float turn = t * (2.0 + 3.0 * dice) + dice * 60.0;
	mat3 spin = mat3(vec3(cos(turn), 0.0, sin(turn)), vec3(0.0, 1.0, 0.0), vec3(-sin(turn), 0.0, cos(turn)));
	mat3 tip = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(turn * 0.7), sin(turn * 0.7)), vec3(0.0, -sin(turn * 0.7), cos(turn * 0.7)));
	shine = dice;
	VERTEX = eye + off + (leaf > 0.5 ? spin * tip * (VERTEX * vec3(0.6, 1.0, 1.0)) : (INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz) * size;
}

void fragment() {
	if (length(UV - 0.5) > 0.5) discard;
	vec3 brown = mix(vec3(0.20, 0.12, 0.035), vec3(0.17, 0.17, 0.045), shine);
	ALBEDO = leaf > 0.5 ? brown : vec3(0.55, 0.52, 0.42);
	EMISSION = leaf > 0.5 ? vec3(0.0) : vec3(0.16, 0.14, 0.09);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
