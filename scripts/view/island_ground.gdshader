shader_type spatial;
// Gannet Island's ground: grass, sand by the sea, rock where it is steep, gravel in yards and asphalt on roads.
// It reads only the photographs that show at a spot, which is one or two of the five.

uniform sampler2D map : filter_linear, repeat_disable;  // red: how far the edge of a road is, green: gravel
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform float across = 800.0;
uniform sampler2D cover : hint_default_transparent, filter_linear, repeat_disable;  // red: needles, green: bare earth, blue: the kind of grass, alpha: ploughed soil. See scripts/level/island_cover.gd
uniform float furrows = 0.15;  // the way they run
uniform sampler2D needles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shade : filter_linear, repeat_disable;  // where buildings and trees keep the sun out, for the ground too far away to have real shadows

// OpenGL has room for 16 textures in a shader, some of them the engine's own, and one that is only declared takes
// room too. With more, the whole ground turns white. So there it goes without the bumps and the road damage.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define FEW
#define grass_bumps wear
#define needles_bumps wear
#define mud_bumps wear
#define asphalt_bumps wear
#define shingle_bumps wear
#define damage wear
#else
uniform sampler2D grass_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D needles_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D shingle_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D damage : filter_linear_mipmap, repeat_disable;  // cracks, holes and patches: see scripts/level/wear.gd
#endif

global uniform vec4 gusts;
#include "res://scripts/view/colours.gdshaderinc"
#include "res://scripts/view/clouds.gdshaderinc"

// One piece of damage or none in each square of road, turned and moved about in it.
vec4 broken(vec2 at, vec2 dx, vec2 dy) {
	const float SQUARE = 3.3;
	vec2 cell = floor(at / SQUARE);
	vec3 dice = fract(sin(vec3(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.13)), dot(cell, vec2(73.16, 52.24)))) * 4375.85);
	vec4 part;  // of the sheet: from, size
	float size;
	if (dice.x < 0.30) {
		part = vec4(0.0, 0.0, 0.5, 0.5);
		size = 3.2;
	} else if (dice.x < 0.44) {
		part = vec4(0.5, 0.75, 0.25, 0.25);  // a hole
		size = 1.1 + dice.y;
	} else if (dice.x < 0.56) {
		part = vec4(0.75, 0.75, 0.25, 0.25);  // mended
		size = 1.5 + dice.y;
	} else if (dice.x < 0.66) {
		part = vec4(0.5, 0.5, 0.25, 0.25);  // oil
		size = 0.9 + 0.8 * dice.y;
	} else if (dice.x < 0.82) {
		part = vec4(0.75, 0.0, 0.25, 0.5);
		size = 2.6;
	} else {
		return vec4(0.5, 0.5, 0.5, 0.0);
	}
	float turn = dice.z * 6.283;
	mat2 by = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	float slack = max(0.0, SQUARE - size * 1.41) * 0.5;
	vec2 uv = by * (at - (cell + 0.5) * SQUARE - (dice.yz - 0.5) * 2.0 * slack) / size + 0.5;
	if (uv.x < 0.01 || uv.y < 0.01 || uv.x > 0.99 || uv.y > 0.99) {
		return vec4(0.5, 0.5, 0.5, 0.0);
	}
	return textureGrad(damage, part.xy + uv * part.zw, by * dx / size * part.zw, by * dy / size * part.zw);
}

varying vec3 place;
varying float sunny;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	sunny = sunlit(VERTEX.xz);
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = place.xz;
	vec2 dx = dFdx(at);
	vec2 dy = dFdy(at);
	// Further away than these nobody sees the bumps, the damage and the second reading of a photograph.
	// PLAIN is for Low: see GannetIsland.ground_for.
#ifdef PLAIN
	const bool close = false;
	const float DAMAGE = 0.0;
	const float TWICE = 0.0;
	const float FINE = 45.0;
#else
#ifdef FEW
	const bool close = false;
	const float DAMAGE = 0.0;
#else
	bool close = VERTEX.z > -32.0;
	const float DAMAGE = 50.0;
#endif
	const float TWICE = 60.0;
	const float FINE = 110.0;
#endif
	vec4 covered = textureLod(cover, at / across + 0.5, 0.0);
	vec2 known = textureLod(map, at / across + 0.5, 0.0).rg;
	vec3 patches = textureLod(wear, at / 61.0, 0.0).rgb;
	float edge = (known.r - 0.5) * 8.0 + (patches.g - 0.5) * 0.5;
	vec3 fine = patches.brg;
	if (VERTEX.z > -FINE) {
		fine = textureGrad(wear, at / 9.0, dx / 9.0, dy / 9.0).rgb;
	}
	if (abs(edge) < 1.2) {  // the road crumbles at its sides
		edge += (fine.r - 0.5) * 1.1 + (close ? textureLod(wear, at / 2.3, 1.0).b - 0.5 : 0.0) * 0.35;
	}
	float road = 1.0 - smoothstep(-0.12, 0.12, edge);
	float yard = smoothstep(0.35, 0.6, known.g + (patches.r - 0.5) * 0.6);
	yard = max(yard, 0.8 * (1.0 - smoothstep(0.1, 1.1, edge)));  // the verge
	float beach = 1.0 - smoothstep(1.3, 2.1, place.y + (patches.r - 0.5));
	float steep = 1.0 - smoothstep(0.78, 0.86, normalize(facing).y + (patches.g - 0.5) * 0.10 + (fine.r - 0.5) * 0.08);

	vec3 c = vec3(0.0);
	vec3 bumps = vec3(0.5, 0.5, 1.0);
	float pool = 0.0;
	float left = 1.0;
	float rough = 0.95;
	if (road > 0.01) {
		vec3 tar = to_linear(textureGrad(asphalt, at / 4.0, dx / 4.0, dy / 4.0).rgb) * 0.42;
		// Grit gathers at its sides and between the wheels, and rain stands where it has sunk.
		float worn = smoothstep(-1.3, 0.0, edge) * 0.6 + smoothstep(0.52, 0.75, fine.r) * 0.35;
		tar = mix(tar, vec3(0.105, 0.092, 0.075) * (0.6 + 0.8 * fine.b), worn) * (0.72 + 0.5 * patches.r);
		if (VERTEX.z > -DAMAGE) {
			vec4 hurt = broken(at, dx, dy);
			tar *= mix(vec3(1.0), hurt.rgb * 2.0, hurt.a * 0.85 * smoothstep(-50.0, -38.0, VERTEX.z));
		}
		pool = road * smoothstep(0.70, 0.75, textureLod(wear, at / 23.0 + 0.37, 0.0).b) * smoothstep(0.0, 1.0, -edge);
		if (close) bumps = mix(bumps, textureGrad(asphalt_bumps, at / 4.0, dx / 4.0, dy / 4.0).rgb, road);
		c += tar * road;
		left -= road;
	}
	float share = steep * left;
	if (share > 0.01) {
		// Laid on from the side that it faces most, dark and lichened, with ledges where turf holds on.
		vec3 way = normalize(facing);
		vec2 uv = (abs(way.x) > abs(way.z) ? vec2(at.y, -place.y) : vec2(at.x, -place.y)) / 5.0 + vec2(patches.g, 0.0) * 0.1;
		vec3 stone = to_linear(textureGrad(rock, uv, (dx + dy).yx / 5.0, vec2(0.0, 0.2) * length(dy) ).rgb);
		stone = mix(vec3(dot(stone, vec3(0.3, 0.55, 0.15))), stone, 0.6) * vec3(0.30, 0.30, 0.29);
		float lie = textureLod(wear, vec2(at.x + at.y, place.y * 4.0) / 19.0, 0.0).r;
		stone *= 0.55 + 0.9 * lie;
		stone = mix(stone, vec3(0.085, 0.10, 0.04), 0.75 * smoothstep(0.52, 0.66, fine.g) * smoothstep(0.35, 0.6, way.y));
		c += stone * share;
		left -= share;
	}
	share = beach * left;
	if (share > 0.01) {
		vec3 grains = to_linear(textureGrad(sand, at / 2.6, dx / 2.6, dy / 2.6).rgb) * mix(vec3(0.66, 0.60, 0.49), vec3(0.82, 0.76, 0.62), patches.r);
		// Banks of pebbles in some bays, thrown up by storms.
		float broad = textureLod(wear, at / 230.0 + 0.6, 0.0).r;
		float bank = smoothstep(0.50, 0.56, broad + (fine.g - 0.5) * 0.30) * smoothstep(0.10, 0.30, place.y) * (1.0 - smoothstep(1.1, 1.6, place.y + (fine.r - 0.5) * 0.8));
		if (bank > 0.01) {
			vec3 round_ = to_linear(textureGrad(shingle, at / 1.7, dx / 1.7, dy / 1.7).rgb);
			round_ = mix(vec3(dot(round_, vec3(0.3, 0.55, 0.15))), round_, 0.45) * vec3(0.62, 0.64, 0.66);
			grains = mix(grains, round_, bank);
			if (close) bumps = mix(bumps, textureGrad(shingle_bumps, at / 1.7, dx / 1.7, dy / 1.7).rgb, bank * share);
		}
		// What the last tide left: a line of seaweed, thick in one place and gone in the next.
		float line = abs(place.y - 0.36 - (patches.b - 0.5) * 0.25 - (fine.b - 0.5) * 0.10);
		float weed = (1.0 - smoothstep(0.015, 0.07, line)) * smoothstep(0.44, 0.60, fine.g + (patches.g - 0.5) * 0.7);
		weed = max(weed, smoothstep(0.66, 0.72, fine.r) * smoothstep(0.7, 0.4, place.y) * 0.8);
		grains = mix(grains, vec3(0.030, 0.026, 0.012) * (0.5 + 1.6 * fine.b), weed);
		// Water stays behind in hollows.
		pool = max(pool, share * smoothstep(0.60, 0.66, textureLod(wear, at / 13.0 + 0.2, 0.0).g) * smoothstep(0.05, 0.10, place.y) * (1.0 - smoothstep(0.22, 0.32, place.y)));
		c += grains * share;
		left -= share;
	}
	share = yard * left;
	if (share > 0.01) {
		c += to_linear(textureGrad(gravel, at / 2.0, dx / 2.0, dy / 2.0).rgb) * mix(vec3(0.34, 0.33, 0.31), vec3(0.24, 0.22, 0.18), patches.g) * share * mix(1.0, 0.55, 1.0 - known.g);
		left -= share;
	}
	share = left * smoothstep(0.3, 0.7, covered.a + (fine.b - 0.5) * 0.3);
	if (share > 0.01) {
		// Turned over in rows, long enough ago for weeds and for the rain to have softened them.
		float over = dot(at, vec2(-sin(furrows), cos(furrows))) / 0.72 + (fine.r - 0.5) * 0.25;
		float ridge = 0.5 + 0.5 * cos(over * 6.2832);
		float seen = clamp(1.6 - (length(dx) + length(dy)) * 4.2, 0.0, 1.0);
		vec3 earth = to_linear(textureGrad(mud, at / 1.9, dx / 1.9, dy / 1.9).rgb) * vec3(0.60, 0.46, 0.34);
		earth *= mix(1.0, 0.55 + 0.75 * ridge, seen);
		earth = mix(earth, vec3(0.075, 0.095, 0.035), 0.55 * smoothstep(0.55, 0.7, fine.g) * smoothstep(0.4, 0.8, ridge));
		c += earth * share;
		if (close) {
			vec3 rough_ = textureGrad(mud_bumps, at / 1.9, dx / 1.9, dy / 1.9).rgb;
			rough_.xy += vec2(-sin(furrows), -cos(furrows)) * sin(over * 6.2832) * 0.22 * seen;
			bumps = mix(bumps, rough_, share);
		}
		left -= share;
	}
	// Under the trees, and where people and wheels go. Each breaks up into the grass by how high its own bits lie.
	share = left * smoothstep(0.35, 0.65, covered.g + (fine.g - 0.5) * 0.35 + (patches.b - 0.5) * 0.2);
	if (share > 0.01) {
		vec3 earth = to_linear(textureGrad(mud, at / 2.2, dx / 2.2, dy / 2.2).rgb) * vec3(0.72, 0.60, 0.46);
		pool = max(pool, share * smoothstep(0.90, 0.97, covered.g) * smoothstep(0.50, 0.60, textureLod(wear, at / 17.0, 0.0).b));
		c += earth * share;
		if (close) bumps = mix(bumps, textureGrad(mud_bumps, at / 2.2, dx / 2.2, dy / 2.2).rgb, share);
		left -= share;
	}
	share = left * smoothstep(0.12, 0.80, covered.r + (fine.r - 0.5) * 0.75 + (patches.g - 0.5) * 0.4);
	if (share > 0.01) {
		float other = VERTEX.z > -TWICE ? smoothstep(0.44, 0.56, fine.b) : 0.0;
		vec3 fallen = vec3(0.0);
		if (other < 1.0) fallen = to_linear(textureGrad(needles, at / 2.7, dx / 2.7, dy / 2.7).rgb) * (1.0 - other);
		if (other > 0.0) fallen += to_linear(textureGrad(needles, vec2(at.y, -at.x) / 4.1, dx / 4.1, dy / 4.1).rgb) * other;
		fallen *= vec3(0.30, 0.33, 0.31);
		fallen = mix(vec3(dot(fallen, vec3(0.3, 0.55, 0.15))), fallen, 0.72);
		float moss = smoothstep(0.55, 0.70, fine.r) * smoothstep(0.45, 0.6, patches.b);
		fallen = mix(fallen, vec3(0.075, 0.095, 0.028) * (0.5 + 3.0 * fallen.g), moss * 0.85);
		c += fallen * share;
		if (close) bumps = mix(bumps, textureGrad(needles_bumps, at / 2.7, dx / 2.7, dy / 2.7).rgb, share);
		left -= share;
	}
	if (left > 0.01) {
		// Large patches of dry and fresh grass hide that the photograph repeats.
		vec3 tone = mix(vec3(0.60, 0.66, 0.38), vec3(0.34, 0.52, 0.28), smoothstep(0.35, 0.65, patches.r));
		vec3 wide = textureLod(wear, at / 190.0 + 0.2, 0.0).rgb;  // and larger ones still, for the view from the air
		tone *= mix(vec3(0.78, 0.86, 0.80), vec3(1.16, 1.08, 0.92), smoothstep(0.35, 0.65, wide.g));
		tone = mix(tone, tone * vec3(0.72, 0.60, 0.62), 0.6 * smoothstep(0.55, 0.72, wide.b) * smoothstep(0.4, 0.7, covered.b));  // heather
		// The photograph twice, at two sizes and turned; most places need to read only one.
		float other = VERTEX.z > -TWICE ? smoothstep(0.47, 0.53, fine.b) : 0.0;
		vec3 turf = vec3(0.0);
		if (VERTEX.z < -110.0) turf = to_linear(textureLod(grass, vec2(0.5), 9.0).rgb);  // from there it is one colour
		else if (other < 1.0) turf = to_linear(textureGrad(grass, at / 3.0, dx / 3.0, dy / 3.0).rgb) * (1.0 - other);
		if (other > 0.0) turf += to_linear(textureGrad(grass, vec2(-at.y, at.x) / 4.7, dx / 4.7, dy / 4.7).rgb) * other;
		turf *= mix(0.95, 0.74, covered.b);
		c += turf * tone * left;
		if (close) bumps = mix(bumps, textureGrad(grass_bumps, at / 3.0, dx / 3.0, dy / 3.0).rgb, left);
	}
	c *= mix(0.8, 1.15, patches.b);
	float wet = 1.0 - smoothstep(0.10, 0.42, place.y + (patches.b - 0.5) * 0.2);  // where the waves reach
	c *= 1.0 - 0.45 * wet;
	c = mix(c, c * 0.35, pool);
	c *= sunny;
	if (VERTEX.z < -75.0) {
		c *= 1.0 - 0.58 * textureLod(shade, at / across + 0.5, 0.0).r * smoothstep(75.0, 108.0, -VERTEX.z);
	}
	bumps = mix(bumps, vec3(0.5, 0.5, 1.0), pool);
	wet = max(wet, pool * 1.45);
	ALBEDO = from_linear(c);
	NORMAL_MAP = bumps;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(rough, 0.35, wet);
	SPECULAR = mix(0.3, 0.5, pool);
}
