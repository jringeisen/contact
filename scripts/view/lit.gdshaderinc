// Soldiers, guns and what they carry: looks like the StandardMaterial3D it stands in for, and
// takes the baked light of the place it is in. Materials.light makes a shader of it for each
// kind of material, with these defined: TRIPLANAR, PAINTED (colours in the mesh),
// FILE_COLOURS (those are linear, from a model file), NEAR (drawn in front of walls), FINISH
// (a gun painted over, see Materials.finished), PLAIN_LIGHT (no baked light, as in the armory).

#ifndef PLAIN_LIGHT  // OpenGL draws nothing if it is left without a volume to read
#include "res://scripts/view/bounce.gdshaderinc"
#endif

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D colour_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rough_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float bump = 1.0;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float metal_mapped = 0.0;  // 1 when the blue of rough_map says where the metal is
uniform float shine = 0.5;
uniform vec3 uv_scale = vec3(1.0);

#ifdef FINISH
uniform sampler2D pattern : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 coat : source_color = vec4(1.0);
uniform float pattern_scale = 5.0;  // repeats in a metre
uniform float coat_metal = 0.0;
uniform float coat_rough = 0.7;
varying vec3 on_gun;
varying vec3 facing;
#endif

varying vec3 place;
#ifdef TRIPLANAR
varying vec3 weight;
varying vec3 spot;
#endif

void vertex() {
#ifdef FINISH
	on_gun = VERTEX;
	facing = NORMAL;
#endif
#ifdef TRIPLANAR
	vec3 a = abs(NORMAL);
	TANGENT = normalize(vec3(a.y + a.z, 0.0, -a.x));
	BINORMAL = normalize(vec3(0.0, a.x + a.z, -a.y));
	weight = a / (a.x + a.y + a.z);
	spot = VERTEX * uv_scale * vec3(1.0, -1.0, 1.0);
#endif
#ifdef FILE_COLOURS
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR.rgb = mix(COLOR.rgb * 12.92, 1.055 * pow(COLOR.rgb, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, COLOR.rgb));
#endif
#endif
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef NEAR
	Z_CLIP_SCALE = 0.12;
#endif
}

#ifdef TRIPLANAR
vec4 read(sampler2D map, vec2 uv, vec3 w, vec3 p) {
	return texture(map, p.xy) * w.z + texture(map, p.xz) * w.y + texture(map, p.zy * vec2(-1.0, 1.0)) * w.x;
}
#define READ(map) read(map, UV, weight, spot)
#else
#define READ(map) texture(map, UV * uv_scale.xy)
#endif

void fragment() {
	ALBEDO = albedo.rgb * READ(colour_map).rgb;
#ifdef PAINTED
	ALBEDO *= COLOR.rgb;
#endif
	vec4 surface = READ(rough_map);
	ROUGHNESS = dot(surface, rough_channel) * roughness;
	METALLIC = metallic * mix(1.0, surface.b, metal_mapped);
#ifdef FINISH
	// The coat keeps the lighter and darker places of what is under it, against how light it is round there.
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 at = on_gun * pattern_scale;
	vec3 paint = coat.rgb * (texture(pattern, at.yz).rgb * w.x + texture(pattern, at.xz).rgb * w.y + texture(pattern, at.yx).rgb * w.z);
	const vec3 EYE = vec3(0.3, 0.6, 0.1);
	float near_by = dot(textureLod(colour_map, UV, 5.0).rgb, EYE) + 0.01;
	float shade = clamp((dot(texture(colour_map, UV).rgb, EYE) + 0.01) / near_by, 0.45, 1.5);
	ALBEDO = paint * mix(1.0, shade, 0.55 - 0.35 * coat_metal);
	METALLIC = coat_metal;
	ROUGHNESS = clamp(coat_rough + (dot(surface, rough_channel) - 0.5) * 0.25, 0.05, 1.0);
#endif
	NORMAL_MAP = READ(normal_map).rgb;
	NORMAL_MAP_DEPTH = bump;

#ifndef PLAIN_LIGHT
	vec3 fine = vec3(NORMAL_MAP.xy * 2.0 - 1.0, 0.0);
	fine.z = sqrt(max(0.0, 1.0 - dot(fine.xy, fine.xy)));
	vec3 faces = normalize(mix(NORMAL, TANGENT * fine.x + BINORMAL * fine.y + NORMAL * fine.z, bump));
	vec3 off = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 light = light_at(place, off, normalize((INV_VIEW_MATRIX * vec4(faces, 0.0)).xyz));
	float known = known_at(place, off);
	IRRADIANCE = vec4(light, known);
	// Dark places have little sky in sight to shine back; metal shows the room there instead.
	float open = mix(1.0, smoothstep(0.0, 0.16, light.g), known);
	SPECULAR = shine * open;
	RADIANCE = vec4(light, 1.0 - open);
#else
	SPECULAR = shine;
#endif
}
