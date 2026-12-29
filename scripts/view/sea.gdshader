shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// A heavy sea round the ship (scripts/level/storm.gd). It is only for show.

uniform float flash = 0.0;
varying vec2 place;
varying float crest;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// A few long waves that cross each other; sharper at the top than in the trough.
float swell(vec2 p, float t) {
	float h = 0.0;
	h += (1.0 - abs(sin(dot(p, vec2(0.052, 0.021)) + t * 0.62))) * 3.0;
	h += (1.0 - abs(sin(dot(p, vec2(-0.031, 0.083)) + t * 0.85))) * 1.7;
	h += sin(dot(p, vec2(0.17, -0.11)) + t * 1.5) * 0.45;
	h += (noise(p * 0.16 + t * 0.35) - 0.5) * 1.5;
	return h - 2.4;
}

void vertex() {
	place = VERTEX.xz;
	float still = smoothstep(20.0, 30.0, max(abs(place.y), abs(place.x) - 50.0));  // calmer along the hull
	float h = swell(place, TIME);
	vec2 e = vec2(1.5, 0.0);
	NORMAL = normalize(vec3(h - swell(place + e.xy, TIME), 1.5, h - swell(place + e.yx, TIME)));
	VERTEX.y += h * mix(0.6, 1.0, still);
	crest = h;
}

void fragment() {
	vec2 e = vec2(0.12, 0.0);
	vec2 p = place * 1.3 + vec2(TIME * 0.9, TIME * 0.5);
	float n = noise(p) + 0.5 * noise(p * 2.3);
	vec2 slope = vec2(noise(p + e.xy) + 0.5 * noise((p + e.xy) * 2.3) - n, noise(p + e.yx) + 0.5 * noise((p + e.yx) * 2.3) - n) / e.x;
	vec3 up = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 0.22, 1.0, -slope.y * 0.22)), 0.0)).xyz);
	NORMAL = normalize(NORMAL + up * 0.9);
	float streak = noise(place * vec2(0.5, 1.1) + vec2(TIME * 0.4, 0.0)) * 0.6 + noise(place * 2.4) * 0.4;
	float foam = smoothstep(0.7, 2.6, crest) * smoothstep(0.42, 0.66, streak);
	ALBEDO = mix(mix(vec3(0.010, 0.020, 0.024), vec3(0.022, 0.050, 0.052), smoothstep(-2.0, 2.0, crest)), vec3(0.36, 0.41, 0.43), foam);
	ROUGHNESS = mix(0.22, 0.9, foam);
	SPECULAR = 0.5;
}
