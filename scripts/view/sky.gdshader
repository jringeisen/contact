shader_type sky;
// A photographed sky (tools/make_skies.py), turned so that its sun stands over the level's own.
// The picture holds only what is above the horizon; below it are the haze and the ground.

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec2 to_sun = vec2(0.0, 1.0); // along the ground, x and z
uniform float rise = 1.0; // above 1 the clouds near the horizon are pressed down, below 1 they tower
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform vec4 haze : source_color = vec4(0.7, 0.7, 0.68, 1.0);
uniform float haze_top = 0.2; // how far up the haze reaches, as the sine of the angle
uniform vec4 ground : source_color = vec4(0.28, 0.26, 0.23, 1.0);
uniform float sea = 0.0; // 1 where one looks down on a sea that fades into the haze: that goes on below the horizon

void sky() {
	vec2 way = EYEDIR.xz;
	float u = 0.5 + atan(way.y * to_sun.x - way.x * to_sun.y, dot(way, to_sun)) / TAU;
	float up = asin(clamp(EYEDIR.y, 0.0, 1.0)) * 2.0 / PI;
	up = mix(up * up, up, rise);
	// The level is given, as the picture's two ends meet behind the sun and would leave a line.
	vec3 c = textureLod(picture, vec2(u, 0.999 - up * 0.998), AT_CUBEMAP_PASS ? 3.0 : 0.0).rgb * tint.rgb * energy;
	float thick = 1.0 - smoothstep(0.0, haze_top, EYEDIR.y);
	c = mix(c, haze.rgb, thick * thick * haze.a);
	COLOR = mix(c, AT_CUBEMAP_PASS ? ground.rgb : mix(ground.rgb, haze.rgb, sea), smoothstep(0.0, 0.35, -EYEDIR.y));
}
