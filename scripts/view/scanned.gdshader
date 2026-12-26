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
uniform float damp = 0.0;  // how far the damp patches on the ground show

uniform sampler3D bounce : filter_linear, repeat_disable;  // six blocks along x, one for each way a surface can face
uniform vec3 area_from;
uniform vec3 area_size;
uniform vec3 cells;

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = MODEL_NORMAL_MATRIX * NORMAL;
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

// Light from one of the six directions, at a place given in 0..1 of the volume.
vec3 from_side(vec3 at, float side) {
	at.x = (clamp(at.x, 0.5 / cells.x, 1.0 - 0.5 / cells.x) + side) / 6.0;
	return textureLod(bounce, at, 0.0).rgb;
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
	float rust = smoothstep(0.12, 0.35, (colour.r - colour.b) / (colour.r + 0.02));
	float coat = grey;
	// Rust or brick breaks out in some places and not in others, or the pattern would show.
	float sound = (1.0 - smoothstep(0.34, 0.48, wear.r)) * rust;
	coat = mix(coat, 0.4, sound);
	rust -= sound;
	vec3 painted = mix(shade * coat * 2.2, colour, rust);
	vec3 c = mix(colour * shade, painted, coated);
	// No two metres alike: slow changes of tone, streaks down walls, and dirt at their foot.
	c *= mix(0.78, 1.18, wear.r);
	float grime = upright * (0.7 * smoothstep(0.5, 0.8, wear.g) + 0.55 * (1.0 - smoothstep(0.0, 0.7, place.y + 0.35 * wear.r)));
	c = mix(c, vec3(0.055, 0.047, 0.038), min(grime, 1.0) * 0.65);
	float wet = damp * smoothstep(0.58, 0.70, wear.b) * smoothstep(0.8, 0.95, n.y);
	c *= 1.0 - 0.45 * wet;

	ALBEDO = from_linear(c);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = bump * (1.0 - 0.7 * wet) * (1.0 - 0.8 * sound * coated);
	ROUGHNESS = mix(clamp(arm.g + 0.15 * grime, 0.0, 1.0), 0.22, wet);
	METALLIC = arm.b * (1.0 - grime);

	// Half a cell off the surface, so that light from inside a wall does not count.
	vec3 at = (place + n * area_size / cells * 0.55 - area_from) / area_size;
	vec3 share = n * n;
	// Most surfaces face squarely one way and need only one of the three reads.
	vec3 light = vec3(0.0);
	if (share.x > 0.002) {
		light += from_side(at, n.x > 0.0 ? 0.0 : 1.0) * share.x;
	}
	if (share.y > 0.002) {
		light += from_side(at, n.y > 0.0 ? 2.0 : 3.0) * share.y;
	}
	if (share.z > 0.002) {
		light += from_side(at, n.z > 0.0 ? 4.0 : 5.0) * share.z;
	}
	vec2 edge = min(place.xz - area_from.xz, area_from.xz + area_size.xz - place.xz);
	float known = smoothstep(0.0, 2.0, min(edge.x, edge.y));
	IRRADIANCE = vec4(light * arm.r, known);
	// Dark places have little sky in sight to shine back.
	SPECULAR = 0.5 * mix(1.0, smoothstep(0.0, 0.16, light.g), known) * arm.r;
}
