shader_type spatial;
// Photographed surfaces lit by a baked volume of bounced light (see README, "Realistic surfaces").
// UV is in metres, laid by LevelBuilder.

// Only the colour is kept sharp at a slant (anisotropic); doing so for all three costs about a tenth of a frame.
uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_map : hint_default_white, filter_linear_mipmap, repeat_enable;  // shade, roughness, metal
uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;  // large blotches, streaks that run down, damp
uniform vec3 tint : source_color = vec3(1.0);
uniform float coated = 0.0;  // 1 gives grey parts of the photograph the tint, and leaves the rust or brick under it
uniform float tile = 2.0;  // metres that one repeat covers
uniform float bump = 1.0;
uniform float lowest = 0.0;  // height of the floor below the ground, if there is one
uniform float wet_through = 0.0;  // 1 out in the rain
uniform float damp = 0.0;  // how far the damp patches on the ground show

#include "res://scripts/view/bounce.gdshaderinc"

varying vec3 place;
varying vec3 facing;
#ifdef ROOMS  // Gannet Island, where clouds pass
global uniform vec4 gusts;
#include "res://scripts/view/clouds.gdshaderinc"
varying float sunny;
#endif

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = MODEL_NORMAL_MATRIX * NORMAL;
#ifdef ROOMS
	sunny = sunlit(place.xz);
#endif
}

// OpenGL (Intel Macs) hands over colours as sRGB and expects ALBEDO that way; the others are linear.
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
	vec2 uv = UV / tile;
	vec3 colour = to_linear(texture(colour_map, uv).rgb);
	vec3 shade = to_linear(tint);
	vec3 arm = texture(arm_map, uv).rgb;
	vec3 n = normalize(facing);
	float upright = 1.0 - smoothstep(0.4, 0.8, abs(n.y));
	vec3 wear = texture(wear_map, UV / 13.0).rgb;

	float grey = dot(colour, vec3(0.3, 0.55, 0.15));
	// Where the rust is comes from a smaller copy of the photograph: close by, the full one shows the blocks it was packed in.
	vec2 texels = uv * vec2(textureSize(colour_map, 0));
	float away = 0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels))) + 1e-8);
	vec3 soft = to_linear(textureLod(colour_map, uv, max(away, 2.0)).rgb);
	vec3 fine = texture(wear_map, UV.yx / 1.7).rgb;
	float rust = smoothstep(0.12, 0.35, (soft.r - soft.b) / (soft.r + 0.02) + 0.22 * (fine.r - 0.5) * coated);
	float coat = grey;
	float above = place.y < -0.3 ? place.y - lowest : place.y;
	// Rust or brick breaks out in some places and not in others, or the pattern would show: most near the ground, where it stays wet.
	float weak = mix(wear.r, fine.b, 0.3) + upright * mix(0.10, -0.05, smoothstep(0.1, 1.4, above));
	float sound = (1.0 - smoothstep(0.34, 0.48, weak)) * rust;
	coat = mix(coat, 0.4, sound);
	rust -= sound;
	vec3 painted = mix(shade * coat * 2.2, colour, rust);
	vec3 c = mix(colour * shade, painted, coated);
	// No two metres alike: slow changes of tone, streaks down walls, and dirt at their foot.
	c *= mix(0.78, 1.18, wear.r);
	float grime = upright * (0.7 * smoothstep(0.5, 0.8, wear.g) + 0.55 * (1.0 - smoothstep(0.0, 0.7, above + 0.35 * wear.r)));
	c = mix(c, vec3(0.055, 0.047, 0.038), min(grime, 1.0) * 0.65);
	float wet = damp * smoothstep(0.58, 0.70, wear.b) * smoothstep(0.8, 0.95, n.y);
	wet = max(wet, wet_through * mix(0.35, 1.0, smoothstep(0.35, 0.6, wear.b)) * mix(0.45, 1.0, smoothstep(0.2, 0.9, n.y)));
	c *= 1.0 - 0.45 * wet;

	ALBEDO = from_linear(c);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = bump * (1.0 - 0.7 * wet) * (1.0 - 0.8 * sound * coated);
	ROUGHNESS = mix(clamp(arm.g + 0.15 * grime, 0.0, 1.0), 0.22, wet);
	METALLIC = arm.b * (1.0 - grime);

	vec3 light = light_at(place, n, n);
	float known = known_at(place, n);
	IRRADIANCE = vec4(light * arm.r, known);
#ifdef ROOMS
	ALBEDO *= mix(sunny, 1.0, known);
#endif
	// Dark places have little sky in sight to shine back.
	SPECULAR = 0.5 * mix(1.0, smoothstep(0.0, 0.16, light.g), known) * arm.r;
}
