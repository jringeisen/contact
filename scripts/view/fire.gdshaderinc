// Draws one moment of a simulated explosion, flame or puff of smoke from a sheet made by
// tools/make_fire.py, lit by the level's sun and baked light. See README, "Explosions, fire and smoke".
// Included by the shaders that say where each picture stands and how old it is.

#include "res://scripts/view/bounce.gdshaderinc"

const float CELLS = 8.0;  // moments along each side of a sheet

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;  // not a colour: see make_fire.py
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light = vec3(0.0);  // no colour hint: the number is right as it is
uniform float baked = 0.0;  // 1 where the level's light is known
uniform vec3 plain_light = vec3(0.6);
uniform float glow = 0.0;  // how brightly the fire in it shines

varying flat vec3 round_light;
varying flat vec3 sun_side;  // the sun seen from the picture: right, up, towards the viewer
varying flat vec4 squares;  // corners of this moment and the next on the sheet
varying flat float between;

struct Picture {
	vec3 light;
	vec3 sun;
	vec4 squares;
	float between;
};

// Hands it on to fragment(). Only vertex() may set these.
#define SHOW(p) round_light = p.light; sun_side = p.sun; squares = p.squares; between = p.between;

// The two moments either side of `moment`: corners on the sheet.
vec4 corners(float a, float b) {
	return vec4(mod(a, CELLS), floor(a / CELLS), mod(b, CELLS), floor(b / CELLS)) / CELLS;
}

// Works out the light for a picture standing at `at` with these sides. `mirrored` is -1 where it is flipped.
Picture prepare(vec3 at, vec3 side, vec3 up, float moment, float mirrored, float last) {
	vec3 around = vec3(0.0);
	if (baked > 0.5) {
		vec3 lamp = at + vec3(0.0, 0.5, 0.0);
		vec3 off = vec3(side.x, 0.001, side.z);
		around = light_at(lamp, vec3(0.0), vec3(0.0, 1.0, 0.0)) + light_at(lamp, vec3(0.0), normalize(off)) + light_at(lamp, vec3(0.0), normalize(-off));
	}
	Picture p;
	p.light = mix(plain_light, around * 0.6 + 0.01, baked);
	p.sun = vec3(dot(sun_way, side) * mirrored, dot(sun_way, up), dot(sun_way, cross(side, up)));
	float now = clamp(moment, 0.0, last);
	float a = floor(now);
	float b = min(a + 1.0, last);
	p.between = now - a;
	p.squares = corners(a, b);
	return p;
}

vec4 moment_at(vec2 uv) {
	vec2 at = clamp(uv, 0.004, 0.996) / CELLS;
	return mix(texture(sheet, squares.xy + at), texture(sheet, squares.zw + at), between);
}

// The colour already multiplied by how much it hides, for blend_premul_alpha.
vec3 lit_smoke(vec4 m, vec3 tint, float hides) {
	// What the sun reaches: from above and from the right it is in the sheet, and the left is about the reverse of the right.
	vec3 way = abs(sun_side);
	float across = sun_side.x > 0.0 ? m.g : 1.15 - m.g;
	float toward = 0.5 + 0.4 * sun_side.z;
	float sun = dot(way * way, vec3(across, sun_side.y > 0.0 ? m.r : 0.25, toward));
	vec3 colour = tint * (round_light * (0.45 + 0.65 * m.r) + sun_light * sun) * hides;
	float heat = m.b * m.b;
	// Cooler gas is redder, as with anything that glows from its own heat.
	colour += glow * vec3(heat, pow(heat, 1.2) * 0.42, pow(heat, 2.4) * 0.05);
	return colour;
}

// Where a picture meets a wall or the ground it fades out, instead of ending in a line.
// `z` is the picture's own depth and `raw` the depth map's, both at `uv` on the screen.
float softly(float z, float raw, vec2 uv, mat4 back, float sharp) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 seen = back * vec4(vec3(uv, raw) * 2.0 - 1.0, 1.0);
#else
	vec4 seen = back * vec4(uv * 2.0 - 1.0, raw, 1.0);
#endif
	return clamp((z - seen.z / seen.w) * sharp, 0.0, 1.0);
}

vec3 for_renderer(vec3 colour, float hides) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL (Intel Macs) expects ALBEDO as sRGB, the others linear.
	vec3 c = colour / max(hides, 0.02);
	c = mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
	return c * max(hides, 0.02);
#else
	return colour;
#endif
}
