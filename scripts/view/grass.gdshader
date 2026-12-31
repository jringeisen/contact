shader_type spatial;
render_mode cull_disabled;
// Grass round the player. The same few squares of tufts are laid out again and again around the eye: each tuft finds
// out by itself how high the ground is where it stands, what grows there, and whether anything does. See Growth.

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D heights : filter_nearest, repeat_disable;  // as IslandGround.heights
uniform sampler2D map : filter_linear, repeat_disable;  // roads and yards, as the ground has it
uniform sampler2D cover : filter_linear, repeat_disable;  // what covers the ground, as the ground has it
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform float across = 800.0;
uniform float step_ = 2.0;
uniform float reach = 44.0;  // metres to the last of it
uniform float tall = 0.6;  // any higher and it would hide people who lie down, from players only and not with every setting

#include "res://scripts/view/growth.gdshaderinc"
#include "res://scripts/view/colours.gdshaderinc"
#include "res://scripts/view/clouds.gdshaderinc"

varying vec3 tone;
varying float up_;  // how far up its strip of the sheet, 0 to 1
varying flat float gone;

// The height of the ground, and how it slopes there.
float height_at(vec2 p, out vec3 up) {
	vec2 at = (p + across * 0.5) / step_;
	ivec2 k = ivec2(floor(at));
	vec2 f = at - vec2(k);
	float a = texelFetch(heights, k, 0).r;
	float d = texelFetch(heights, k + ivec2(1, 1), 0).r;
	vec2 rise;
	if (f.x > f.y) {
		float b = texelFetch(heights, k + ivec2(1, 0), 0).r;
		rise = vec2(b - a, d - b);
	} else {
		float c = texelFetch(heights, k + ivec2(0, 1), 0).r;
		rise = vec2(d - c, c - a);
	}
	up = normalize(vec3(-rise.x, step_, -rise.y));
	return a + dot(rise, f);
}

void vertex() {
	vec2 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz;
	float luck = chance(root);
	float other = fract(luck * 57.3);
	vec4 covered = textureLod(cover, root / across + 0.5, 0.0);
	vec2 known = textureLod(map, root / across + 0.5, 0.0).rg;
	vec3 patches = textureLod(wear, root / 61.0, 0.0).rgb;
	float edge = (known.r - 0.5) * 8.0;
	// None on roads, little on gravel, needles and trodden earth.
	float grows = smoothstep(0.05, 1.1, edge) * (1.0 - smoothstep(0.1, 0.5, covered.a));
	grows *= 1.0 - 0.93 * smoothstep(0.25, 0.65, covered.r);
	grows *= 1.0 - smoothstep(0.2, 0.6, covered.g);
	grows *= 1.0 - smoothstep(0.25, 0.6, known.g);
	if (grows > 0.02 && grows < 0.95) {  // where little grows it grows in patches, not evenly thinner
		grows = smoothstep(0.30, 0.75, grows + (textureLod(wear, root / 9.0, 0.0).g - 0.5) * 1.1);
	}
	float far = distance(eye.xz, root);
	gone = smoothstep(reach * 0.6, reach, far);
	vec3 ground;
	float y = height_at(root, ground);
	grows *= smoothstep(1.5, 2.6, y + (patches.g - 0.5) * 1.6);  // bare sand near the water
	if (grows < 0.04 + luck * 0.9 || gone >= 1.0) {
		VERTEX = vec3(0.0, -100.0, 0.0);
		tone = vec3(0.0);
	} else {
		// Which strip of the sheet: short turf on lawns, tall where nobody mows, dry on the dunes; now and then a weed.
		float kind = covered.b + (patches.r - 0.5) * 0.5 + (other - 0.5) * 0.25;
		float size = mix(0.55, 1.0, smoothstep(0.15, 0.6, covered.b)) * mix(0.75, 1.2, fract(luck * 91.7));
		vec2 cell = kind < 0.62 ? vec2(0.0, 0.0) : kind < 0.9 ? vec2(4.0, 0.0) : vec2(4.0, 1.0);
		if (other > 0.93) {
			cell = vec2(fract(luck * 31.0) > 0.5 ? 2.0 : 0.0, 2.0);
			size *= 0.8;
			luck = -1.0;
		}
		up_ = 1.0 - UV.y * 4.0;
		UV = (UV * vec2(8.0, 4.0) + cell) / vec2(8.0, 4.0);
		size *= 0.55 + 0.45 * smoothstep(0.1, 0.5, grows - max(luck, 0.0) * 0.5);  // small where little grows
		// Short grass is tall grass that stands deeper in the ground: only the tips show, not the dense foot, which looks like a star.
		float short_ = 1.0 - min(1.0, size);
		VERTEX.xz *= (0.60 + 0.40 * min(1.0, size)) * 0.82 * (1.0 + 0.5 * smoothstep(12.0, reach, far));
		VERTEX.y = (VERTEX.y * max(size, 0.85) - short_ * 0.26 - 0.04) * tall * (1.0 - 0.5 * gone);
		float high = max(0.0, VERTEX.y);
		vec3 by = sway(root, high, 0.16 * COLOR.g * size, 0.012 * COLOR.b);
		if (pushing > 0) {
			by += aside(vec3(root.x, y, root.y), root, high);
		}
		VERTEX += by * mat3(MODEL_MATRIX);
		VERTEX.y += y;
		NORMAL = ground * mat3(MODEL_MATRIX);
		tone = mix(vec3(1.0, 0.98, 0.78), vec3(0.74, 0.95, 0.68), smoothstep(0.35, 0.65, patches.r)) * mix(0.8, 1.15, patches.b) * mix(0.82, 1.18, other) * mix(1.05, 1.0, COLOR.g) * (luck < 0.0 ? 1.7 : 1.22) * sunlit(root);
		tone *= cell.x > 3.0 ? vec3(0.74, 0.74, 0.66) : vec3(1.0);  // dry grass is not white
	}
}

void fragment() {
	float share = grain(FRAGCOORD.xy);
	if (share >= 1.0 - gone) {
		discard;
	}
	vec4 c = texture(sheet, UV);
	vec2 lod = fwidth(UV) * vec2(2048.0, 1024.0);
	c.a *= 1.0 + 0.25 * max(0.0, log2(max(lod.x, lod.y) + 0.001));
	// The foot of a strip is one dense mass; it melts into the ground, or each strip shows as a line there.
	float foot = 1.0 - smoothstep(0.0, 0.34, up_);
	if (c.a < 0.4 || share < foot * 0.9) {
		discard;
	}
	vec3 blade = to_linear(c.rgb) * tone * mix(0.50, 1.08, smoothstep(0.1, 0.55, up_));  // dark at the foot, where the others shade it
	ALBEDO = from_linear(blade);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = blade * 0.6;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
