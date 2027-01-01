// Leaves, needles and twigs on flat cards. They are lit as the round crown they make up, and let the sun through.

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 fade = vec2(60.0, 72.0);  // metres from the eye over which one kind turns into the other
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
#include "res://scripts/view/clouds.gdshaderinc"

uniform float single = 40.0;  // metres from which fewer pictures of each tree are drawn

varying float hue;
varying flat float sunny;
varying flat float gaps;
varying flat float gone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	hue = chance(root.xz);
	sunny = sunlit(root.xz);
#ifdef FURTHER  // several kinds share a mesh: see Growth._far_mesh
	gaps = UV2.y;
	vec2 between = INSTANCE_CUSTOM.y * fade;  // `fade` is only a share here
	float bends = INSTANCE_CUSTOM.z;
#else
	gaps = airy;
	vec2 between = fade;
	float bends = give;
#endif
	gone = smoothstep(between.x, between.y, distance(eye, root));
#ifdef FURTHER
	float faces = fract(UV2.x);
	vec3 from = eye - root;
	if (UV2.y > 0.5 && faces < 0.92) {  // of a tree's three crossed pictures one or two are enough from far away: those that face the eye
		faces *= 3.14159265 / 0.9;
		vec2 out_ = normalize((MODEL_MATRIX * vec4(cos(faces), 0.0, sin(faces), 0.0)).xz);
		float turned = abs(dot(out_, from.xz) / max(length(from.xz), 0.1));
		gone *= mix(1.0, smoothstep(0.70, 0.86, turned), smoothstep(single, single * 1.5, length(from)));
	}
	bool none = gone <= 0.0 || abs(floor(UV2.x) - INSTANCE_CUSTOM.x) > 0.5;
#else
	bool none = gone >= 1.0;
#endif
	if (none) {
		VERTEX = vec3(0.0);  // all of it in one spot, so that nothing is drawn
	} else {
#ifdef FURTHER
		// Lit on the side that is seen, as the round crown of the kind for near by is: dark against the sun. Otherwise trees
		// would turn pale where they change, which is nearest on Low, and soldiers before them easier to see there.
		// All of a tree's crossed pictures get the same, so that they do not show as planes.
		vec2 seen = normalize(eye.xz - root.xz + vec2(0.001));
		NORMAL = normalize(normalize(vec3(seen.x * 0.8, 1.0, seen.y * 0.8) * mat3(MODEL_MATRIX)) + NORMAL * 0.2);
#endif
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float high = at.y - root.y;
		vec3 by = sway(root.xz, high, bends * COLOR.g, loose * COLOR.b);
		if (pushing > 0) {
			by += aside(root, root.xz, min(high, 1.0)) * COLOR.g;
		}
		float size = dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
		VERTEX += by * mat3(MODEL_MATRIX) / size;
	}
}

void fragment() {
	float share = grain(FRAGCOORD.xy);
#ifdef FURTHER
	if (share < 1.0 - gone) {
		discard;
	}
#else
	if (share >= 1.0 - gone) {
		discard;
	}
#endif
	// A card seen from its side is a bare line; the others round it fill its place.
	vec3 flat_ = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (abs(dot(flat_, VIEW)) < 0.14 + 0.08 * share) {
		discard;
	}
	vec2 step_ = max(abs(dFdx(UV)), abs(dFdy(UV))) * across;
	float small = log2(max(step_.x, step_.y) + 0.001);
	vec4 c;
	float least = 0.42;
	if (gaps > 0.5) {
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
	vec3 leaf = to_linear(c.rgb) * mix(fresh, dry, hue) * mix(0.2, 0.9, COLOR.r) * bright * sunny;
	ALBEDO = from_linear(leaf);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the engine turned it round for the back; the crown faces the same way on both
	}
#ifndef FURTHER
	NORMAL = normalize(NORMAL + faceforward(flat_, -VIEW, flat_) * apart);  // boughs show apart
	BACKLIGHT = leaf * (0.3 + 0.4 * COLOR.r);
#endif
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
}
