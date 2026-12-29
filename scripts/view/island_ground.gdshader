shader_type spatial;
// Gannet Island's ground: grass, sand by the sea, rock where it is steep, gravel in yards and asphalt on roads.
// It reads only the photographs that show at a spot, which is one or two of the five.

uniform sampler2D map : filter_linear, repeat_disable;  // red: how far the edge of a road is, green: gravel
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform float across = 800.0;

#include "res://scripts/view/colours.gdshaderinc"

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = place.xz;
	vec2 dx = dFdx(at);
	vec2 dy = dFdy(at);
	vec2 known = textureLod(map, at / across + 0.5, 0.0).rg;
	vec3 patches = texture(wear, at / 61.0).rgb;
	float edge = (known.r - 0.5) * 8.0 + (patches.g - 0.5) * 0.5;
	float road = 1.0 - smoothstep(-0.12, 0.12, edge);
	float yard = smoothstep(0.35, 0.6, known.g + (patches.r - 0.5) * 0.6);
	yard = max(yard, 0.8 * (1.0 - smoothstep(0.1, 1.1, edge)));  // the verge
	float beach = 1.0 - smoothstep(1.3, 2.1, place.y + (patches.r - 0.5));
	float steep = 1.0 - smoothstep(0.80, 0.90, normalize(facing).y + (patches.g - 0.5) * 0.06);

	vec3 c = vec3(0.0);
	float left = 1.0;
	float rough = 0.95;
	if (road > 0.01) {
		c += to_linear(textureGrad(asphalt, at / 4.0, dx / 4.0, dy / 4.0).rgb) * 0.42 * road;
		left -= road;
	}
	float share = steep * left;
	if (share > 0.01) {
		vec2 uv = vec2(at.x + at.y, place.y * 1.3 + at.y * 0.4) / 6.0;
		c += to_linear(textureGrad(rock, uv, dx / 6.0, dy / 6.0).rgb) * share;
		left -= share;
	}
	share = beach * left;
	if (share > 0.01) {
		c += to_linear(textureGrad(sand, at / 2.6, dx / 2.6, dy / 2.6).rgb) * vec3(0.88, 0.80, 0.66) * share;
		left -= share;
	}
	share = yard * left;
	if (share > 0.01) {
		c += to_linear(textureGrad(gravel, at / 2.0, dx / 2.0, dy / 2.0).rgb) * 0.46 * share;
		left -= share;
	}
	vec3 bumps = vec3(0.5, 0.5, 1.0);
	if (left > 0.01) {
		// Large patches of dry and fresh grass hide that the photograph repeats.
		vec3 tone = mix(vec3(0.72, 0.78, 0.46), vec3(0.42, 0.62, 0.36), smoothstep(0.35, 0.65, patches.r));
		c += to_linear(textureGrad(grass, at / 3.0, dx / 3.0, dy / 3.0).rgb) * tone * left;
		bumps = mix(bumps, textureGrad(grass_bumps, at / 3.0, dx / 3.0, dy / 3.0).rgb, left);
	}
	c *= mix(0.8, 1.15, patches.b);
	float wet = 1.0 - smoothstep(0.05, 0.45, place.y);  // where the waves reach
	c *= 1.0 - 0.45 * wet;
	ALBEDO = from_linear(c);
	NORMAL_MAP = bumps;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(rough, 0.35, wet);
	SPECULAR = 0.3;
}
