shader_type spatial;
render_mode depth_draw_never;
// Standing flood water (see README, "Water"). Murky, so that one sees the bottom only when looking down at it.

#include "res://scripts/view/bounce.gdshaderinc"

uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D blotches : filter_linear_mipmap, repeat_enable;
uniform vec3 murk : source_color = vec3(0.17, 0.20, 0.16);
uniform float clear = 0.42;  // how much of the bottom shows, looking straight down

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 to_linear(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
#endif
	return c;
}

vec3 from_linear(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
#endif
	return c;
}

void fragment() {
	vec2 at = place.xz;
	vec2 a = texture(waves, at / 3.7 + TIME * vec2(0.011, 0.007)).rg * 2.0 - 1.0;
	vec2 b = texture(waves, at.yx / 1.9 + TIME * vec2(-0.013, 0.016)).rg * 2.0 - 1.0;
	vec2 slope = (a + b * 0.6) * 0.075;
	vec3 blot = texture(blotches, at / 11.0 + slope * 0.05 + TIME * 0.0006).rgb;
	float scum = smoothstep(0.68, 0.80, blot.r) * smoothstep(0.35, 0.65, texture(blotches, at / 2.3).g);
	NORMAL = normalize((VIEW_MATRIX * vec4(slope.x, 1.0, slope.y, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = to_linear(murk) * mix(0.8, 1.2, blot.g);
	c = mix(c, vec3(0.16, 0.15, 0.10), scum * 0.55);
	ALBEDO = from_linear(c);
	ROUGHNESS = mix(0.07, 0.5, scum);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 light = light_at(place, up, up);
	float known = known_at(place, up);
	IRRADIANCE = vec4(light, known);
	// Under a roof there is little sky to shine back.
	SPECULAR = 0.5 * mix(1.0, smoothstep(0.0, 0.3, light.g), known);
	ALPHA = 1.0 - clear * facing * facing * (1.0 - scum * 0.7);
}
