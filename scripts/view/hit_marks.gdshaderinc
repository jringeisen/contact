// Bullet holes and scorches, all drawn in one go by HitMarks. Each instance says which part of
// the sheet it shows (INSTANCE_CUSTOM: corner and size) and what colour the broken surface is
// (COLOR, linear). PLAIN_LIGHT leaves out the baked light, for a level without it.

render_mode blend_mix, depth_draw_never, cull_back, skip_vertex_transform;

#ifndef PLAIN_LIGHT  // OpenGL draws nothing if it is left without a volume to read
#include "res://scripts/view/bounce.gdshaderinc"
#endif

uniform sampler2D colour_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D shape_map : filter_linear_mipmap, repeat_disable;  // slope in red and green, bare metal in blue

varying vec3 place;
varying vec3 facing;
varying flat float shown;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	place = at;
	facing = normalize(MODEL_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0));
	UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;

	// How many pixels high it is, so that a scope brings back what the bare eye no longer sees.
	vec3 middle = MODEL_MATRIX[3].xyz;
	float pixels = length(MODEL_MATRIX[1].xyz) * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(distance(middle, CAMERA_POSITION_WORLD), 0.01);
	shown = smoothstep(3.0, 7.0, pixels);

	at += to_eye * 0.0006;  // clear of the wall from afar, where depth is known less well
	VERTEX = shown > 0.0 ? (VIEW_MATRIX * vec4(at, 1.0)).xyz : vec3(0.0);  // all corners in one place: nothing to draw
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(MODEL_MATRIX[0].xyz, 0.0)).xyz);
	BINORMAL = cross(NORMAL, TANGENT);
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
	vec4 colour = texture(colour_map, UV);
	if (colour.a * shown < 0.02) {
		discard;  // most of each picture is empty, and needs no light
	}
	vec3 shape = texture(shape_map, UV).rgb;
	ALBEDO = from_linear(to_linear(colour.rgb) * COLOR.rgb);
	ALPHA = colour.a * COLOR.a * shown;
	NORMAL_MAP = vec3(shape.rg, 1.0);
	ROUGHNESS = 1.0 - 0.6 * shape.b;
	METALLIC = shape.b;
	SPECULAR = 0.3;
#ifndef PLAIN_LIGHT
	vec3 n = normalize(facing);
	vec3 light = light_at(place, n, n);
	float known = known_at(place, n);
	IRRADIANCE = vec4(light, known);
	SPECULAR *= mix(1.0, smoothstep(0.0, 0.16, light.g), known);
#endif
}
