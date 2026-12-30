shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Gulls and gannets that circle over the coast. One mesh with spread wings; where each bird is, and how it beats its
// wings, follows from the clock. Instance: where it circles. INSTANCE_CUSTOM: its share of the round, metres a second
// (below 0 the other way round), how wide the circle is, and 1 for a gannet.

global uniform vec4 gusts;

varying float gannet;
varying vec3 place;

void vertex() {
	float share = INSTANCE_CUSTOM.x * 6.2832;
	float wide = INSTANCE_CUSTOM.z;
	float t = gusts.w;
	gannet = INSTANCE_CUSTOM.w;
	float a = share + t * INSTANCE_CUSTOM.y / wide;
	float round_ = wide * (1.0 + 0.22 * sin(a * 2.0 + share * 3.0));
	vec3 at = vec3(cos(a) * round_, sin(t * 0.21 + share * 5.0) * 3.0, sin(a) * round_);
	float way = sign(INSTANCE_CUSTOM.y);
	vec3 ahead = normalize(vec3(-sin(a), 0.03 * cos(t * 0.21 + share * 5.0), cos(a)) * way);
	vec3 up = normalize(vec3(-cos(a), 2.4, -sin(a)));  // it leans into the turn
	vec3 right = normalize(cross(ahead, up));
	up = cross(right, ahead);
	// A few beats, then a long glide.
	float busy = smoothstep(0.25, 0.7, sin(t * 0.55 + share * 7.0));
	float beat = sin(t * (gannet > 0.5 ? 13.0 : 17.0) + share * 9.0) * 0.55 * busy + 0.10;
	place = VERTEX;
	float out_ = abs(VERTEX.x);
	VERTEX.y += out_ * beat + out_ * out_ * -0.12 * (1.0 + beat);
	VERTEX = at + right * VERTEX.x + up * VERTEX.y - ahead * VERTEX.z;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	float out_ = abs(place.x);
	vec3 c = vec3(0.78, 0.78, 0.76);
	c = mix(c, vec3(0.34, 0.36, 0.38), (1.0 - gannet) * smoothstep(0.08, 0.12, out_));  // grey wings
	c = mix(c, vec3(0.03), step(mix(0.52, 0.58, gannet), out_));  // black tips
	c = mix(c, vec3(0.62, 0.46, 0.20), gannet * step(place.z, -0.30) * step(out_, 0.1));  // a gannet's yellow head
	ALBEDO = c;
	EMISSION = c * 0.12;  // light through the feathers
	ROUGHNESS = 0.9;
}
