shader_type spatial;
// Paint and metal of a truck that crashes have pushed in, see CarView. All of it is in the truck's own space.
render_mode cull_disabled;

uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : hint_default_white, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec4 dents[8];  // where, and how wide
uniform vec4 pushes[8];  // which way and how far
uniform int count = 0;
varying vec3 spot;
varying float worn;

void vertex() {
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	spot = p;
	worn = 0.0;
	for (int i = 0; i < count; i++) {
		vec3 to = p - dents[i].xyz;
		float far = length(to) / dents[i].w;
		if (far < 1.0) {
			float near = 1.0 - far;
			float much = near * near * (3.0 - 2.0 * near);
			vec3 push = pushes[i].xyz;
			float fold = 1.0 + .45 * sin(p.x * 17.0 + float(i)) * sin(p.y * 23.0 + p.z * 11.0);
			VERTEX += push * much * fold;
			// How the surface turns where it is pushed in more on one side than on the other.
			n += normalize(to + vec3(1e-5)) * dot(push, NORMAL) * 6.0 * near * far / dents[i].w;
			worn = max(worn, much * min(1.0, length(push) / .10));
		}
	}
	NORMAL = normalize(n);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 colour = texture(colour_map, UV).rgb * tint;
	vec3 arm = texture(arm_map, UV).rgb;
	// Scratched along its length, down to the metal in places.
	float along = noise(vec2((spot.z + spot.x) * 5.0, spot.y * 85.0)) * .65 + noise(vec2((spot.z + spot.x) * 23.0, spot.y * 30.0)) * .35;
	float bare = smoothstep(1.02 - worn * .62, 1.12 - worn * .62, along);
	ALBEDO = mix(colour * (1.0 - .35 * worn), vec3(.34, .33, .31), bare);
	ROUGHNESS = mix(arm.g, .48, bare);
	METALLIC = mix(arm.b, .75, bare);
	SPECULAR = .4;
	AO = arm.r;
}
