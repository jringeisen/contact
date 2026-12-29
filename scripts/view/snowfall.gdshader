shader_type spatial;
// Falling snow. Each flake is a corner of a box of air that is laid round the camera again and again,
// so the snow stands still in the level while the camera moves, and there is never less of it.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

const vec3 AIR = vec3(34.0, 20.0, 34.0);
uniform vec4 roofs[8]; // x from, x to, z from, z to
uniform vec3 wind = vec3(0.55, -1.25, 0.28); // metres a second
uniform vec4 tint : source_color = vec4(0.93, 0.95, 1.0, 1.0);

varying float shown;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	vec3 at = seed * AIR + wind * TIME * (0.75 + 0.5 * seed.y);
	at.xz += sin(TIME * (0.6 + seed.x) + seed.zx * 40.0) * 0.35;
	at = CAMERA_POSITION_WORLD + (fract((at - CAMERA_POSITION_WORLD) / AIR) - 0.5) * AIR;
	float far = distance(at, CAMERA_POSITION_WORLD);
	shown = smoothstep(0.5, 1.6, far) * (1.0 - smoothstep(13.0, 17.0, far)) * 0.8;
	for (int i = 0; i < 8; i++) {
		if (at.x > roofs[i].x && at.x < roofs[i].y && at.z > roofs[i].z && at.z < roofs[i].w) {
			shown = 0.0;
		}
	}
	float size = (0.016 + 0.016 * seed.x) * (shown > 0.0 ? 1.0 : 0.0);
	at += (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = shown * (1.0 - smoothstep(0.2, 0.5, length(UV - 0.5)));
}
