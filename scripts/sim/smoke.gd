class_name Smoke
extends RefCounted
## A cloud from a smoke grenade: a ball cut off by the walls round it. Where it is and how big
## depends only on the tick it began, so every computer gets the same answer.

const TICKS := 60.0

var at := Vector3.ZERO  ## its middle
var began := 0
var low := Vector3.ZERO  ## the corners of the space it fills, in the world
var high := Vector3.ZERO


func _init(p_at: Vector3, p_began: int) -> void:
	at = p_at
	began = p_began


## Finds the walls, floor and roof that hold it in. A side only counts as closed when nothing
## gets past anywhere near the middle, so that a crate does not cut it in half.
func fit(world: World3D) -> void:
	var space := world.direct_space_state
	var r: float = Shop.grenade("smoke").radius_m
	var reach := [r, r, r, r, r, r]
	for i in 6:
		var way := Vector3.ZERO
		way[i / 2] = -1.0 if i % 2 == 0 else 1.0
		var side := Vector3.ZERO
		side[(i / 2 + 1) % 3] = 1.0
		var other := way.cross(side)
		var furthest := 0.0
		for off: Vector3 in [Vector3.ZERO, side, -side, other, -other]:
			var from := at
			if off != Vector3.ZERO:  # only from places the smoke can get to
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + off, Soldier.LAYER_WORLD)).is_empty():
					continue
				from = at + off
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * r, Soldier.LAYER_WORLD))
			furthest = maxf(furthest, from.distance_to(hit.position) if hit else r)
		reach[i] = furthest
	low = at - Vector3(reach[0], reach[2], reach[4])
	high = at + Vector3(reach[1], reach[3], reach[5])


func age(tick: float) -> float:
	return (tick - began) / TICKS


func over(tick: float) -> bool:
	return age(tick) >= Shop.grenade("smoke").lasts_s


func radius(tick: float) -> float:
	var rule := Shop.grenade("smoke")
	var k := clampf(age(tick) / rule.grow_s, 0.0, 1.0)
	return rule.radius_m * (1.0 - pow(1.0 - k, 3.0))


## 1 while it is thick, falling to 0 as it blows away.
func thick(tick: float) -> float:
	var rule := Shop.grenade("smoke")
	return 1.0 - smoothstep(rule.lasts_s - rule.fade_s, rule.lasts_s, age(tick))


## Whether it hides one place from another.
func hides(from: Vector3, to: Vector3, tick: float) -> bool:
	return thick(tick) > .5 and through(from, to, tick) > Shop.grenade("smoke").hides_m


## How many metres of the way between two places go through it. Its edge is thin, so counts for nothing.
func through(from: Vector3, to: Vector3, tick: float) -> float:
	var r := radius(tick) * .9
	var way := to - from
	var a := way.length_squared()
	if r <= 0.0 or a < 1e-6:
		return 0.0
	var rel := from - at
	var half := rel.dot(way)
	var under := half * half - a * (rel.length_squared() - r * r)
	if under <= 0.0:
		return 0.0
	var start := maxf(0.0, (-half - sqrt(under)) / a)
	var end := minf(1.0, (-half + sqrt(under)) / a)
	for i in 3:
		if absf(way[i]) < 1e-6:
			if from[i] < low[i] or from[i] > high[i]:
				return 0.0
			continue
		var t0 := (low[i] - from[i]) / way[i]
		var t1 := (high[i] - from[i]) / way[i]
		start = maxf(start, minf(t0, t1))
		end = minf(end, maxf(t0, t1))
	return maxf(0.0, end - start) * sqrt(a)
