class_name Rocket
extends Node3D
## A rocket on its way: straight ahead, gathering speed, until it meets something. It is
## only live after `arm_m`; nearer than that it breaks up without going off. The Match
## steps it and works out the damage. Its numbers are under "rocket" in the weapon table.

enum End { BLAST, DUD, GONE }  ## went off, hit too soon to be live, or flew out of the level

const LEVEL_EDGE := 250.0  ## metres flown after which it is long gone

var by: Soldier
var key := 0  ## the shooter's count of shots, the same on every computer
var gun: WeaponStats
var way := Vector3.FORWARD
var speed := 0.0
var flown := 0.0
var behind := 0.0  ## ticks ago that the shooter saw everyone else
var met := false  ## on a computer that joined: it has hit something, and the host will say what comes of it


func _init(p_by: Soldier, p_gun: WeaponStats, p_key: int, p_way: Vector3) -> void:
	by = p_by
	gun = p_gun
	key = p_key
	way = p_way
	speed = gun.rocket.speed_mps
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


func live() -> bool:
	return flown >= gun.rocket.arm_m


## Moves on by one tick. Returns {} or what it met: {at, normal, soldier, support}.
func step(m: Match, delta: float) -> Dictionary:
	speed = minf(speed + float(gun.rocket.thrust_mps2) * delta, gun.rocket.top_mps)
	var from := global_position
	var go := speed * delta
	var tick := m.now() - behind
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * go, Soldier.LAYER_WORLD))
	var out := {}
	if hit:
		go = from.distance_to(hit.position)
		out = {"normal": hit.normal, "soldier": null, "support": null}
	for s: Soldier in m.soldiers:
		if s == by or not s.state.on_foot() or s.sheltered():
			continue
		var was: Array = m.where(s, tick if behind > 0.0 else -1.0)
		var d := Soldier._meet_body(from, way, was[0], was[1], was[2], 0.0, was[3])
		if d < go:
			go = d
			out = {"normal": -way, "soldier": s, "support": null}
	for sup: Support in m.supports:
		if sup.owner.state.team == by.state.team:
			continue
		var d := sup.meet(from, way, tick)
		if d < go:
			go = d
			out = {"normal": -way, "soldier": null, "support": sup}
	if m.royale:
		for c: Car in m.royale.cars:
			var d := c.meet(from, way)
			if d < go and flown + d > 3.0:
				go = d
				out = {"normal": -way, "soldier": null, "support": null}
	flown += go
	global_position = from + way * go
	if out:
		out.at = global_position
	return out
