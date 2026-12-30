// The level's baked volume of bounced light (see README, "Realistic surfaces").

// With ROOMS defined there is not one volume for the whole level but a small one for each house of a large one
// (see README, "Light inside the houses"); outside them the sky lights everything.

#ifdef ROOMS
const int MOST_ROOMS = 48;
uniform sampler3D rooms : filter_linear, repeat_disable;  // one house behind the other along z, each with six blocks along x
uniform sampler2D room_map : filter_nearest, repeat_disable;  // the level from above: which house, counted from 1
uniform float rooms_across = 800.0;  // metres
uniform vec4 room_place[MOST_ROOMS];  // a corner of the inside, in the house's own axes, and how it is turned
uniform vec4 room_size[MOST_ROOMS];  // metres, and the first layer of it
uniform vec4 room_cells[MOST_ROOMS];

int room_at(vec3 p) {
	return int(round(textureLod(room_map, p.xz / rooms_across + 0.5, 0.0).r * 255.0)) - 1;
}

// From the level's axes to those of a house, whose front faces z.
vec3 turned(vec3 v, float yaw) {
	float c = cos(yaw);
	float s = sin(yaw);
	return vec3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
}

vec3 from_room(int i, vec3 at, float side) {
	vec3 cells = room_cells[i].xyz;
	at = clamp(at * cells, vec3(0.5), cells - 0.5);
	at.x += side * cells.x;
	at.z += room_size[i].w;
	return textureLod(rooms, at / vec3(textureSize(rooms, 0)), 0.0).rgb;
}

vec3 light_at(vec3 place, vec3 off, vec3 n) {
	vec3 p = place + off * 0.28;
	int i = room_at(p);
	if (i < 0) {
		return vec3(0.0);
	}
	vec3 at = (turned(p, room_place[i].w) - room_place[i].xyz) / room_size[i].xyz;
	n = turned(n, room_place[i].w);
	vec3 share = n * n;
	return from_room(i, at, n.x > 0.0 ? 0.0 : 1.0) * share.x + from_room(i, at, n.y > 0.0 ? 2.0 : 3.0) * share.y + from_room(i, at, n.z > 0.0 ? 4.0 : 5.0) * share.z;
}

// 1 inside a house, 0 outside.
float known_at(vec3 place, vec3 off) {
	vec3 p = place + off * 0.28;
	int i = room_at(p);
	if (i < 0) {
		return 0.0;
	}
	vec3 at = turned(p, room_place[i].w) - room_place[i].xyz;
	vec3 edge = min(at, room_size[i].xyz - at);
	return smoothstep(-0.22, -0.03, min(edge.x, min(edge.y, edge.z)));  // changes within the thickness of a wall
}
#else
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
float known_at(vec3 place, vec3 off) {
	vec2 edge = min(place.xz - area_from.xz, area_from.xz + area_size.xz - place.xz);
	return smoothstep(0.0, 2.0, min(edge.x, edge.y));
}
#endif
