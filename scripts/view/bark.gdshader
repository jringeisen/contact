shader_type spatial;
// Trunks and boughs. They go with the wind just as the leaves on them do.

uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 fade = vec2(60.0, 72.0);
uniform float give = 0.3;
uniform vec3 tint = vec3(1.0);
uniform vec3 moss = vec3(0.10, 0.13, 0.045);
uniform float mossy = 0.6;

#include "res://scripts/view/growth.gdshaderinc"
#include "res://scripts/view/colours.gdshaderinc"
#include "res://scripts/view/clouds.gdshaderinc"

varying flat float gone;
varying flat float sunny;
varying flat vec3 up;
varying float high;
varying vec3 facing;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	gone = smoothstep(fade.x, fade.y, distance(eye, root));
	high = 0.0;
	sunny = sunlit(root.xz);
	facing = MODEL_NORMAL_MATRIX * NORMAL;
	if (gone >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - root.y;
		float size = dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
		VERTEX += sway(root.xz, high, give * COLOR.g, 0.0) * mat3(MODEL_MATRIX) / size;
	}
}

void fragment() {
	if (grain(FRAGCOORD.xy) >= 1.0 - gone) {
		discard;
	}
	vec3 c = to_linear(texture(colour_map, UV).rgb);
	float light = dot(c, vec3(0.3, 0.6, 0.1));
	// Moss on the damp side, thickest at the foot.
	float grown = mossy * smoothstep(0.1, 0.9, dot(normalize(facing), vec3(-0.55, 0.25, 0.8)) + 0.7 * (1.0 - smoothstep(0.0, 1.1, high))) * smoothstep(0.02, 0.12, light);
	c = mix(c * tint, moss * (0.5 + 5.0 * light), grown);
	ALBEDO = from_linear(c * COLOR.r * sunny);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
