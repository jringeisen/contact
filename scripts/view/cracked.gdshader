shader_type spatial;
// The panes of a jeep's windshield. UV is in metres. `cracks` 0 is whole and 1 white with cracks.
render_mode cull_disabled, depth_draw_never;

uniform float cracks = 0.0;
uniform vec2 centre = vec2(.2, -1.2);  // where it was struck

float hash(float x) {
	return fract(sin(x * 91.7) * 4375.85);
}

void fragment() {
	vec2 to = UV - centre;
	float far = length(to);
	float turn = atan(to.y, to.x) / TAU + .5;
	float wide = fwidth(far) * 1.2 + .0012;
	// Rays out from the blow, each bent a little, and rings between them.
	float n = 17.0;
	float bent = turn + .012 * sin(far * 34.0) + .006 * sin(far * 91.0);
	float k = floor(bent * n);
	float ray = abs(fract(bent * n) - .5 - .3 * (hash(k) - .5)) / n * TAU * max(far, .02);
	float line = (1.0 - smoothstep(0.0, wide, ray)) * step(far, .25 + 1.1 * cracks * hash(k + 3.0));
	float ring_at = far * 13.0 + 1.4 * hash(k + 7.0);
	float ring = abs(fract(ring_at) - .5) / 13.0;
	line = max(line, (1.0 - smoothstep(0.0, wide, ring)) * step(hash(k + floor(ring_at) * 5.0), .55) * step(far, .55 * cracks));
	line = max(line, 1.0 - smoothstep(.015, .05 * cracks + .016, far));
	line *= step(.01, cracks);
	ALBEDO = mix(vec3(.035, .045, .05), vec3(.80, .84, .85), line);
	ALPHA = mix(.34 + .14 * cracks, .85, line);
	ROUGHNESS = mix(.06, .5, line);
	SPECULAR = .8;
}
