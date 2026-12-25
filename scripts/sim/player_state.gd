class_name PlayerState
extends RefCounted
## Everything another machine would need to know about a player. Plain data only:
## no nodes, no input, no rendering.

const MAX_HEALTH := 100.0

## What the hands are busy with. One thing at a time, and none of them allows firing.
enum Act { NONE, SWITCH, COOK, THROW, MELEE }

var id := 0
var name := ""
var team := 0
var is_bot := false

var position := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var on_floor := true
var crouch_amount := 0.0  ## 0 standing, 1 crouched
var sprinting := false

var health := MAX_HEALTH
var alive := true
var since_damage := 99.0
var respawn_in := 0.0
var kills := 0
var deaths := 0
var damaged_by := {}  ## player id -> damage since last at full health

var ammo := 0
var reserve := 0
var aim_amount := 0.0  ## 0 hip, 1 fully aimed
var reload_left := 0.0
var reload_total := 0.0
var fire_cooldown := 0.0
var sprint_lock := 0.0  ## time until the gun is up after sprinting
var bloom := 0.0
var shots_fired := 0

var slot := 0  ## gun in hand: 0 rifle, 1 pistol
var stowed_ammo := 0  ## rounds in the gun not in hand
var stowed_reserve := 0
var grenades := 0
var fuse := 0.0  ## time left on a grenade held with its pin out
var action := Act.NONE
var action_left := 0.0
var action_total := 0.0


func reloading() -> bool:
	return reload_left > 0.0


func busy() -> bool:
	return action != Act.NONE


## Seconds since the current action began.
func action_time() -> float:
	return action_total - action_left


func to_dict() -> Dictionary:
	return {
		"id": id, "team": team, "pos": position, "vel": velocity, "yaw": yaw, "pitch": pitch,
		"crouch": crouch_amount, "sprint": sprinting, "hp": health, "alive": alive,
		"ammo": ammo, "reserve": reserve, "aim": aim_amount, "reload": reload_left,
		"shots": shots_fired, "kills": kills, "deaths": deaths,
		"slot": slot, "stowed": [stowed_ammo, stowed_reserve], "nades": grenades, "act": action, "act_left": action_left, "act_total": action_total,
	}
