// The shadows of the clouds, which drift over Gannet Island with the wind: 1 in the sun, less in a shadow. Asked for
// each corner of what is drawn, not for each pixel. Soldiers and trucks are left out, so nobody is harder to make out.
// Needs `gusts` (see growth.gdshaderinc).

float sunlit(vec2 at) {
	vec2 p = (at - gusts.xy * gusts.w * 3.2) * 0.0105;
	p += 0.55 * vec2(sin(p.y * 1.7 + 0.8), sin(p.x * 1.3 + 2.1));
	float thick = sin(p.x * 1.05 + 0.4) * sin(p.y * 1.25 + 1.9) + 0.45 * sin(p.x * 2.6 - p.y * 1.9) + 0.25 * sin(p.y * 4.3 + p.x * 1.1);
	return 1.0 - 0.42 * smoothstep(0.38, 0.72, thick);
}
