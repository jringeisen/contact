shader_type spatial;
// The sea round Gannet Island: swell, ripples that cross each other, waves that run up the beaches and break there,
// foam round whatever stands in the water, and the sand showing through where it is shallow.

uniform vec4 haze : source_color = vec4(0.68, 0.75, 0.82, 1.0);  // of the sky at the horizon, which the far sea fades into
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D lace : filter_linear_mipmap, repeat_enable;  // the pattern of foam
uniform sampler2D heights : filter_linear, repeat_disable;  // as IslandGround.heights
uniform sampler2D washed : hint_default_black, filter_linear, repeat_disable;  // 1 at rocks and the pier, 0 from some metres away
uniform sampler2D sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform float across = 800.0;

global uniform vec4 gusts;
#include "res://scripts/view/colours.gdshaderinc"
#include "res://scripts/view/clouds.gdshaderinc"

varying vec2 at;

void vertex() {
	VERTEX.y += 0.045 * sin(TIME * 0.7);  // the water creeps up the sand and back
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float far = length(VERTEX);
	bool close = far < 260.0;  // further out only the long waves show
	vec3 b = texture(ripples, at / 31.0 - TIME * vec2(0.007, 0.011)).rgb;
	vec3 a = close ? textureLod(ripples, at / 9.0 + TIME * vec2(0.021, 0.013), log2(1.0 + far * 0.02)).rgb : b;
	vec3 wide = texture(ripples, at / 140.0 + TIME * vec2(0.004, -0.006)).rgb;
	vec3 bumps = a * 0.32 + b * 0.36 + wide * 0.32;
	// The swell: long waves out of the west.
	float roll = dot(at, vec2(0.90, 0.42)) * 0.17 - TIME * 0.75 + (wide.r - 0.5) * 9.0;
	bumps.xy += vec2(0.90, -0.42) * cos(roll) * 0.055;
	float depth = 2.4;
	vec2 uv = at / across + 0.5;
	bool by_land = max(abs(at.x), abs(at.y)) < across * 0.49;
	if (by_land) {
		depth = clamp(-textureLod(heights, (uv * 400.0 + 0.5) / 401.0, 0.0).r, 0.0, 2.4);
	}
	vec3 patches = textureLod(wear, at / 90.0, 0.0).rgb;
	vec3 deep = mix(vec3(0.016, 0.070, 0.092), vec3(0.030, 0.105, 0.120), smoothstep(0.35, 0.65, patches.r));
	vec3 c = mix(vec3(0.060, 0.200, 0.190), deep, smoothstep(0.2, 2.3, depth));
	float foam = 0.0;
	if (depth < 2.39) {
		if (depth < 1.2) {
			vec3 bed = to_linear(texture(sand, at / 2.6 + (a.xy - 0.5) * 0.10).rgb) * vec3(0.52, 0.55, 0.46);
			c = mix(c, bed, exp(-depth * 3.2) * 0.9);
		}
		// Waves run in: `out_` is about how many metres it is to the sand. They rise, break where it is shallow, and slide up it as foam.
		float out_ = depth / 0.075 + (patches.g - 0.5) * 9.0;
		float wave = out_ * 0.42 + TIME * 0.85;
		float one = floor(wave / 6.2832);
		float strong = 0.45 + 0.55 * fract(sin(one * 12.99) * 437.5);
		float crest = pow(0.5 + 0.5 * cos(wave), 5.0);
		float shallow = 1.0 - smoothstep(0.35, 1.5, depth);
		bumps.xy += vec2(0.0, 0.12) * sin(wave) * shallow;
		float web = textureLod(lace, at / 5.5 + (b.xy - 0.5) * 0.25 + TIME * vec2(0.012, 0.008), clamp(log2(far * 0.012), 0.0, 6.0)).r;
		float torn = web + (textureLod(wear, at / 17.0, 0.0).r - 0.5) * 0.9;
		foam = smoothstep(0.62, 0.95, crest * strong * (0.55 + 0.75 * torn)) * shallow;
		float trail = pow(0.5 + 0.5 * cos(wave - 0.9), 2.0) * shallow * strong;  // left behind the crest
		foam = max(foam, smoothstep(0.55, 0.9, trail * (0.3 + torn)) * 0.65);
		foam = max(foam, (1.0 - smoothstep(0.02, 0.12, depth)) * smoothstep(0.30, 0.65, torn));
	}
	if (by_land) {
		float at_rocks = textureLod(washed, uv, 0.0).r;
		if (at_rocks > 0.01) {
			float web = texture(lace, at / 4.0 + TIME * vec2(-0.010, 0.014)).r;
			foam = max(foam, smoothstep(0.55, 0.85, at_rocks * (0.55 + 0.7 * web) * (0.85 + 0.25 * sin(TIME * 0.9 + at.x * 0.2))));
		}
	}
	// White horses, further out.
	float white = !close ? 0.0 : smoothstep(0.985, 1.0, sin(roll) * 0.5 + 0.5) * smoothstep(0.60, 0.72, textureLod(wear, at / 37.0 + TIME * 0.004, 0.0).g) * smoothstep(1.8, 2.4, depth);
	foam = max(foam, white * 0.55 * (1.0 - smoothstep(120.0, 260.0, far)));
	float sunny = sunlit(at);
	c = mix(c, vec3(0.62, 0.66, 0.66), foam) * sunny;
	NORMAL_MAP = mix(bumps, vec3(0.5, 0.5, 1.0), 0.6 * foam);
	NORMAL_MAP_DEPTH = 0.9;
	ALBEDO = from_linear(c);
	ROUGHNESS = mix(0.11, 0.75, foam);
	SPECULAR = mix(0.5, 0.2, foam) * mix(0.75, 1.0, sunny);
	vec3 air = haze.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	air *= 0.80;  // OpenGL draws the same colour brighter here than in the sky
#endif
	FOG = vec4(air, max(1.0 - exp(-far * 0.0009), smoothstep(180.0, 900.0, far)));
}
