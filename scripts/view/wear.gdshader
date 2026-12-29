shader_type spatial;
// Cracks, stains and road damage (see README, "Worn walls and streets"). Multiplied over what is already
// drawn, so the light on it is right without being worked out again.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
render_mode blend_mix, unshaded, shadows_disabled, depth_draw_never, fog_disabled;
#else
render_mode blend_mul, unshaded, shadows_disabled, depth_draw_never, fog_disabled;
#endif

// Not anisotropic: over this much of the picture that cost up to half a frame. The bias below keeps cracks sharp enough.
uniform sampler2D map : filter_linear_mipmap, repeat_disable;  // a colour of a half changes nothing

void vertex() {
	// A hair nearer the further away it is, along the line of sight, or it would flicker with the wall.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 - 0.0002;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec4 worn = texture(map, UV, -0.8);
	vec3 left = mix(vec3(1.0), worn.rgb * 2.0, worn.a * COLOR.a);  // how much of the light is left
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL puts this colour through the camera's exposure too, so white would not leave things as they
	// are. Black that is partly clear does the same. Only a hue such as rust needs a little light added.
	left = pow(left, vec3(1.0 / 2.2));  // it also blends as sRGB
	float least = min(min(left.r, left.g), min(left.b, 1.0));
	ALBEDO = (left - least) / max(1.0 - least, 0.001) * 0.3;
	ALPHA = 1.0 - least;
#else
	ALBEDO = left;
#endif
}
