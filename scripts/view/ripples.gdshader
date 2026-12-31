shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Rings on the water. INSTANCE_CUSTOM: when it began, how long it lasts, how strong it is, a number of its own.

#include "res://scripts/view/bounce.gdshaderinc"

uniform float now = 0.0;
varying float age;
varying float strong;
varying vec3 place;

void vertex() {
	age = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	strong = INSTANCE_CUSTOM.z;
	if (age > 1.0 || age < 0.0) {
		VERTEX = vec3(0.0);
	}
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	// Not quite round, and torn: water that is stirred up already.
	float turn = atan(at.y, at.x);
	float rough = sin(turn * 5.0 + place.x * 3.0) + sin(turn * 9.0 - place.z * 4.0 + age * 3.0);
	float r = length(at) * (1.0 + 0.022 * rough);
	float front = 0.12 + 0.86 * sqrt(clamp(age, 0.0, 1.0));
	// Two or three waves behind the front, which flatten as they spread.
	float behind = (front - r) / 0.16;
	float wave = sin(behind * 6.2832) * smoothstep(0.0, 0.25, behind) * (1.0 - smoothstep(1.4, 2.6, behind));
	float fade = strong * (1.0 - age) * (1.0 - smoothstep(0.92, 1.0, r));
	float foam = (1.0 - smoothstep(0.0, 0.45, r / front)) * (1.0 - smoothstep(0.1, 0.55, age));
	vec2 out_ = at / max(r, 0.001) * wave * 0.32;
	NORMAL = normalize((VIEW_MATRIX * vec4(out_.x, 1.0, out_.y, 0.0)).xyz);
	ALBEDO = mix(vec3(0.10, 0.115, 0.10), vec3(0.55, 0.58, 0.55), foam);
	ROUGHNESS = 0.12;
	vec3 light = light_at(place, vec3(0.0, 1.0, 0.0), vec3(0.0, 1.0, 0.0));
	float known = known_at(place, vec3(0.0, 1.0, 0.0));
	IRRADIANCE = vec4(light, known);
	SPECULAR = 0.5 * mix(1.0, smoothstep(0.0, 0.3, light.g), known);
	ALPHA = fade * clamp(abs(wave) * (0.36 + 0.10 * rough) + foam * 0.40, 0.0, 0.6);
}
