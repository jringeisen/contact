shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, fog_disabled;
// A cloud of smoke, followed step by step along the line of sight, so that how much it hides
// depends on how much of it is in the way, from outside and from inside alike. SmokeView
// keeps the numbers in step with the rules (Smoke).

#include "res://scripts/view/bounce.gdshaderinc"

const int STEPS = 14;

uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D curls : filter_linear, repeat_enable;
uniform sampler2D sheet : filter_linear, repeat_disable;  // textures/fire/puff.png, not a colour
uniform vec3 middle;
uniform vec3 low;
uniform vec3 high;
uniform float radius = 1.0;
uniform float thick = 1.0;
uniform float age = 0.0;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light = vec3(1.0);  // no colour hint: the number is right as it is
uniform float baked = 0.0;  // 1 where the level's light is known
uniform vec3 plain_light = vec3(0.6);

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// One moment of the simulated puff (tools/make_fire.py): how much light reaches each part of it.
vec2 puff_at(vec2 uv, float moment) {
	return textureLod(sheet, (vec2(mod(moment, 8.0), floor(moment / 8.0)) + uv) / 8.0, 0.0).rg;
}

float density(vec3 p) {
	float d = distance(p, middle) / radius;
	vec3 q = p * 0.16 + vec3(0.0, -age * 0.022, age * 0.010);
	float curl = texture(curls, q).r * 0.65 + texture(curls, q * 2.7 + 0.3).r * 0.35;
	float body = 1.0 - smoothstep(0.62, 1.0, d + (curl - 0.5) * 0.65);
	vec3 in_low = smoothstep(vec3(-0.05), vec3(0.15), p - low);
	vec3 in_high = smoothstep(vec3(-0.05), vec3(0.15), high - p);
	return body * in_low.x * in_low.y * in_low.z * in_high.x * in_high.y * in_high.z * (0.55 + 0.9 * curl);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 dir = normalize(spot - eye);
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 seen = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, raw) * 2.0 - 1.0, 1.0);
#else
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
#endif
	float wall = length(seen.xyz / seen.w);

	vec3 rel = eye - middle;
	float b = dot(rel, dir);
	float under = b * b - dot(rel, rel) + radius * radius * 1.12;
	if (under <= 0.0) {
		discard;
	}
	float from = max(0.0, -b - sqrt(under));
	float to = min(wall, -b + sqrt(under));
	if (to <= from) {
		discard;
	}
	float len = (to - from) / float(STEPS);
	// Starting each line a little further along hides the steps.
	float t = from + len * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// The room's light a little above the can, from around it: at the floor there is next to none.
	vec3 lamp = middle + vec3(0.0, min(1.6, max(0.4, (high.y - middle.y) * 0.5)), 0.0);
	vec3 side = normalize(vec3(-dir.x, 0.001, -dir.z));
	vec3 around = light_at(lamp, vec3(0.0), vec3(0.0, 1.0, 0.0)) + light_at(lamp, vec3(0.0), side) + light_at(lamp, vec3(0.0), vec3(-side.z, 0.0, side.x));
	vec3 round_light = mix(plain_light, around * 0.6 + 0.01, baked);
	float clear = 1.0;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + dir * t;
		float d = density(p) * thick;
		if (d > 0.01) {
			float stop = 1.0 - exp(-d * len * 2.6);
			// Lit where there is less smoke towards the sun.
			float lit = clamp(0.62 + 0.38 * dot(p - middle, sun_way) / radius - (density(p + sun_way * 0.55) - d) * 0.5, 0.12, 1.0);
			sum += clear * stop * (round_light + sun_light * lit);
			clear *= 1.0 - stop;
		}
		t += len;
	}
	ALPHA = 1.0 - clear;
	vec3 colour = 0.62 * sum / max(ALPHA, 0.001);
	// The light and shade of a simulated puff, laid over it for the look alone. It goes by the line of
	// sight and not by what is behind the smoke: anything taken from the steps above could show the
	// outline of someone it hides. From inside there is none.
	vec3 off = (rel - b * dir) / radius;
	vec2 uv = 0.5 + vec2(dot(off, INV_VIEW_MATRIX[0].xyz), -dot(off, INV_VIEW_MATRIX[1].xyz)) * 0.36;
	float moment = 18.0 + min(age * 3.0, 44.0);
	vec2 reach = mix(puff_at(uv, floor(moment)), puff_at(uv, floor(moment) + 1.0), fract(moment));
	float shade = reach.r * 0.65 + mix(1.15 - reach.g, reach.g, step(0.0, dot(sun_way, INV_VIEW_MATRIX[0].xyz))) * 0.35;
	colour *= mix(1.0, clamp(1.0 + (shade - 0.8) * 2.0, 0.5, 1.15), smoothstep(0.3, 2.5, length(rel) - radius));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL (Intel Macs) expects ALBEDO as sRGB, the others linear.
	colour = mix(colour * 12.92, 1.055 * pow(max(colour, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), colour));
#endif
	ALBEDO = colour;
}
