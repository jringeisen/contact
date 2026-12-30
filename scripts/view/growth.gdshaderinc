// What all plants share: the wind, how they give way to whoever walks through them, and how the kind for near by
// turns into the one for further away. See scripts/level/growth.gd.

global uniform vec3 eye;  // the player's, also while shadows are drawn
global uniform vec4 gusts;  // which way the wind blows, how strong it is, and a clock

const int PUSHERS = 12;
uniform vec4 pushers[PUSHERS];  // where someone or something pushes plants aside, and how far around it
uniform int pushing = 0;

// How hard the wind blows somewhere, 0 to 1. The same as Growth.gust, so that what is heard fits what is seen.
float gust(vec2 at) {
	float along = dot(at, gusts.xy);
	float beside = dot(at, vec2(-gusts.y, gusts.x));
	float wave = 0.5 + 0.5 * sin(along * 0.045 - gusts.w * 0.6 + 1.7 * sin(beside * 0.03 + gusts.w * 0.13));
	return gusts.z * mix(0.3, 1.0, wave * wave);
}

float chance(vec2 at) {
	return fract(sin(dot(at, vec2(12.99, 78.23))) * 437.5);
}

// How far a place on a plant moves, in the world. `bend` is how far it bends, `shiver` how much it trembles.
vec3 sway(vec2 root, float high, float bend, float shiver) {
	float g = gust(root);
	float t = gusts.w;
	float own = chance(root) * 6.3;
	vec3 by = vec3(gusts.x, 0.0, gusts.y) * bend * g * (0.7 + 0.3 * sin(t * 1.7 + own));
	by += vec3(sin(t * 1.3 + own), 0.0, cos(t * 1.1 + own * 1.7)) * bend * 0.16 * (0.3 + g);
	by.xz += vec2(sin(t * 5.3 + high * 7.0 + own), cos(t * 4.7 + high * 6.0 + own)) * shiver * (0.2 + g);
	return by;
}

// Aside, and down, from whoever is close.
vec3 aside(vec3 at, vec2 root, float high) {
	vec3 by = vec3(0.0);
	for (int i = 0; i < pushing; i++) {
		vec2 off = root - pushers[i].xy;
		float wide = pushers[i].w;
		float far = length(off);
		if (far < wide && abs(at.y - pushers[i].z) < 2.5) {
			float hard = 1.0 - far / wide;
			by.xz += off / max(far, 0.05) * hard * high * 0.9;
			by.y -= hard * high * 0.55;
		}
	}
	return by;
}

// Which pixels of something half faded are drawn: the near and the far kind share them out, so that no gap shows.
float grain(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}
