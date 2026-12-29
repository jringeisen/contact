shader_type spatial;
// The edge of the area in Closing Ground: a wall of thin haze with bands drifting up it. It is one tall
// ring, scaled to the area, so everything here is laid out in the world's own metres.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.98, 0.52, 0.22, 1.0);
uniform float radius = 100.0;
varying vec3 at;
varying float around;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	around = UV.x * radius * 6.2831853;
}

float wave(float x) {
	return 0.5 + 0.5 * sin(x);
}

void fragment() {
	float away = distance(at, CAMERA_POSITION_WORLD);
	float up = clamp(UV.y * 2.0, 0.0, 1.0); // 0 at the top; the side of a CylinderMesh has half of UV.y
	float low = smoothstep(30.0, -4.0, at.y - CAMERA_POSITION_WORLD.y); // thicker where people run through it
	float haze = 0.12 + 0.17 * low + 0.10 * wave(around * 0.09 + TIME * 0.35 + sin(at.y * 0.11 + TIME * 0.3) * 1.7) * wave(around * 0.031 - TIME * 0.2);
	float bands = smoothstep(0.90, 1.0, wave(at.y * 0.9 - TIME * 1.6 + sin(around * 0.05) * 2.0)) * 0.16 * smoothstep(140.0, 20.0, away);
	float posts = smoothstep(0.985, 1.0, wave(around * 0.25)) * 0.20 * smoothstep(260.0, 60.0, away);
	ALBEDO = tint.rgb * (0.85 + bands * 2.0);
	ALPHA = clamp((haze + bands + posts) * pow(up, 1.2) * 1.9, 0.0, 0.62) * smoothstep(0.3, 3.0, away);
}
