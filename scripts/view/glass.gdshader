shader_type spatial;
// Windows that nobody can see through. They mirror the sky, or the room where there is a reflection probe, each pane
// a little askew as real ones are, so that no two show the same. Dust lies on them in streaks.

uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;
uniform vec3 pane : source_color = vec3(0.09, 0.12, 0.14);  // what is behind the glass

#include "res://scripts/view/bounce.gdshaderinc"

varying vec3 place;
varying vec3 facing;
varying vec3 own;  // in the mesh's own axes, so that the dust rides along on a train

void vertex() {
	own = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(facing);
	// About a pane each: turned by up to three degrees, and not quite flat.
	vec2 along = vec2(own.x + own.z, own.y);
	vec2 cell = floor(along / vec2(1.3, 1.9));
	vec2 askew = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)))) * 4375.85) - 0.5;
	askew = askew * 0.09 + 0.012 * sin(along.yx * vec2(3.1, 4.7) + askew * 9.0);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001, 0.0, 0.0));
	vec3 bent = normalize(n + side * askew.x + vec3(0.0, askew.y, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);

	vec3 wear = texture(wear_map, along / 3.1).rgb;
	float dust = 0.35 * smoothstep(0.55, 0.9, wear.g) + 0.15 * smoothstep(0.55, 0.8, wear.r);
	// Seen at a slant, glass is nearly a mirror.
	float slant = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0);
	// Only the sky and the haze are there to be mirrored. What stands round about would hide the lowest part of it, so a
	// dark skyline does, which moves as one walks past.
	vec3 from = normalize(place - CAMERA_POSITION_WORLD);
	vec3 to = reflect(from, bent);
	float round_about = atan(to.z, to.x) / TAU;
	float roofs = 0.05 + 0.10 * texture(wear_map, vec2(floor(round_about * 46.0) / 46.0, 0.37)).b + 0.09 * texture(wear_map, vec2(round_about * 2.0, 0.81)).r;
	float sky = mix(0.16, 1.0, smoothstep(roofs - 0.008, roofs + 0.008, to.y));
	// Dark places have little sky in sight to shine back.
	float open = mix(1.0, smoothstep(0.0, 0.16, light_at(place, n, n).g), known_at(place, n));
	float mirror = mix(0.34, 0.85, slant) * (1.0 - 0.5 * dust) * mix(0.25, 1.0, open) * sky;

	ALBEDO = mix(pane * (0.45 + dust), vec3(0.92, 0.97, 1.0), mirror);
	METALLIC = mirror;
	ROUGHNESS = 0.04 + 0.3 * dust;
}
