shader_type spatial;
// The beam of the lighthouse while someone has lit it: two faint cones of light that turn. They add a little to what is
// behind them and never cover it, so nobody can hide in one.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.88, 0.62, 1.0);
uniform float strength = 0.5;
varying float along;

void vertex() {
	along = clamp(UV.y * 2.0, 0.0, 1.0); // 0 at the lamp; the side of a CylinderMesh has half of UV.y
}

void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW))); // soft at the edges of the cone
	float near = smoothstep(1.0, 12.0, length(VERTEX));
	ALBEDO = tint.rgb * strength * pow(1.0 - along, 1.4) * face * near;
}
