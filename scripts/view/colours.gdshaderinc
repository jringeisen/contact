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
