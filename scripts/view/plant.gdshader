shader_type spatial;
render_mode cull_disabled;
// Leaves, needles and twigs on flat cards. They are lit as the round crown they make up, and let the sun through.

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 fade = vec2(60.0, 72.0);  // metres from the eye over which one kind turns into the other
uniform float further = 0.0;  // 1 for the kind for further away
uniform float only = 0.0;  // 1 if there is no other kind: it just goes
uniform float give = 0.3;  // metres that its top moves in the hardest gust
uniform float loose = 0.03;
uniform float bright = 1.0;
uniform vec3 fresh = vec3(0.85, 0.95, 0.80);
uniform vec3 dry = vec3(1.18, 1.06, 0.80);
uniform float airy = 0.0;  // 1 for trees
uniform float apart = 0.15;  // how much each card catches the light on its own
uniform float across = 2048.0;  // pixels

#include "res://scripts/view/growth.gdshaderinc"
#include "res://scripts/view/colours.gdshaderinc"

varying float hue;
varying flat float gone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	hue = chance(root.xz);
	gone = smoothstep(fade.x, fade.y, distance(eye, root));
	if (further > 0.5 ? gone <= 0.0 : gone >= 1.0) {
		VERTEX = vec3(0.0);  // all of it in one spot, so that nothing is drawn
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float high = at.y - root.y;
		vec3 by = sway(root.xz, high, give * COLOR.g, loose * COLOR.b);
		if (pushing > 0) {
			by += aside(root, root.xz, min(high, 1.0)) * COLOR.g;
		}
		float size = dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
		VERTEX += by * mat3(MODEL_MATRIX) / size;
	}
}

void fragment() {
	float share = grain(FRAGCOORD.xy);
	if (further > 0.5 ? share < 1.0 - gone : share >= 1.0 - gone) {
		discard;
	}
	// A card seen from its side is a bare line; the others round it fill its place.
	vec3 flat_ = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (abs(dot(flat_, VIEW)) < 0.14 + 0.08 * share) {
		discard;
	}
	vec2 step_ = max(abs(dFdx(UV)), abs(dFdy(UV))) * across;
	float small = log2(max(step_.x, step_.y) + 0.001);
	vec4 c;
	float least = 0.42;
	if (airy > 0.5) {
		// Close by a sharp edge. Further off a part of the dots, so that the gaps between twigs stay gaps.
		c = texture(sheet, UV, -0.8);
		least = mix(0.45, 0.28 + 0.5 * share, clamp((small - 0.8) * 0.6, 0.0, 1.0));
	} else {
		// Whoever hides behind a bush must be as hidden from far away: its smaller pictures are ever more transparent.
		c = texture(sheet, UV);
		c.a *= 1.0 + 0.22 * max(0.0, small);
	}
	if (c.a < least) {
		discard;
	}
	vec3 leaf = to_linear(c.rgb) * mix(fresh, dry, hue) * mix(0.2, 0.9, COLOR.r) * bright;
	ALBEDO = from_linear(leaf);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the engine turned it round for the back; the crown faces the same way on both
	}
	NORMAL = normalize(NORMAL + faceforward(flat_, -VIEW, flat_) * apart);  // boughs show apart
	BACKLIGHT = leaf * (0.3 + 0.4 * COLOR.r);
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
}
