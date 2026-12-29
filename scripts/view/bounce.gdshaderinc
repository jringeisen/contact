// The level's baked volume of bounced light (see README, "Realistic surfaces").

uniform sampler3D bounce : filter_linear, repeat_disable;  // six blocks along x, one for each way a surface can face
uniform vec3 area_from;
uniform vec3 area_size = vec3(0.001);
uniform vec3 cells = vec3(1.0);
global uniform float lightning;  // 0 to 1, from scripts/level/storm.gd: light from the whole sky, so that the shade is no hiding place

// Light from one of the six directions, at a place given in 0..1 of the volume.
vec3 from_side(vec3 at, float side) {
	at.x = (clamp(at.x, 0.5 / cells.x, 1.0 - 0.5 / cells.x) + side) / 6.0;
	return textureLod(bounce, at, 0.0).rgb;
}

// The light that reaches a surface there which faces `n`. Half a cell off it, so that light from inside a wall does not count.
vec3 light_at(vec3 place, vec3 off, vec3 n) {
	vec3 at = (place + off * area_size / cells * 0.55 - area_from) / area_size;
	vec3 share = n * n;
	// Most of a level faces squarely one way and needs only one of the three reads.
	vec3 light = vec3(0.0);
	if (share.x > 0.002) {
		light += from_side(at, n.x > 0.0 ? 0.0 : 1.0) * share.x;
	}
	if (share.y > 0.002) {
		light += from_side(at, n.y > 0.0 ? 2.0 : 3.0) * share.y;
	}
	if (share.z > 0.002) {
		light += from_side(at, n.z > 0.0 ? 4.0 : 5.0) * share.z;
	}
	return light * (1.0 + 4.0 * lightning * smoothstep(-0.5, 0.0, place.y));  // none of it below deck
}

// 1 where the volume holds, fading to 0 at its edge.
float known_at(vec3 place) {
	vec2 edge = min(place.xz - area_from.xz, area_from.xz + area_size.xz - place.xz);
	return smoothstep(0.0, 2.0, min(edge.x, edge.y));
}
