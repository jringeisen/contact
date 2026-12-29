shader_type spatial;
// The mountains round Highline: snow where it can lie, rock where it is too steep.

uniform sampler2D rock_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(facing);
	vec2 side = abs(n.x) > abs(n.z) ? place.zy : place.xy;
	// Two sizes at once, or the repeats would show on a slope this large.
	vec3 rock = mix(texture(rock_map, side / 31.0).rgb, texture(rock_map, side / 113.0).rgb, 0.6);
	float grey = dot(rock, vec3(0.33));
	float patches = texture(rock_map, place.xz / 190.0).r + grey * 0.8;
	float lies = smoothstep(0.50, 0.70, n.y + (0.35 - patches) * 0.45);
	vec3 snow = texture(snow_map, place.xz / 23.0).rgb * vec3(1.62, 1.68, 1.75);
	ALBEDO = mix(rock * vec3(0.42, 0.48, 0.58), snow, lies);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
