class_name PlayerState
extends RefCounted
## Everything another machine would need to know about a player. Plain data only:
## no nodes, no input, no rendering.

const MAX_HEALTH := 100.0

## What the hands are busy with. One thing at a time, and none of them allows firing.
enum Act { NONE, SWITCH, COOK, THROW, MELEE, PLATE, MINE, TEND }  ## TEND is holding a key for something in Closing Ground, such as helping someone up

## Ways of getting about that take over from running and jumping.
enum Move { NORMAL, SLIDE, WALL, MANTLE, LADDER, ABOARD, RIDE, FALL, CHUTE, DRIVE, SEAT }  ## ABOARD is in the gunner's seat of a helicopter; the rest are Royale's: flying in, falling, under a parachute, driving and riding in a car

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

# Movement, all of it Mover's. List anything added here in MOVEMENT.
var move := Move.NORMAL
var move_time := 0.0  ## since that began
var air_time := 0.0
var coyote := 0.0  ## time left to jump after leaving the ground or a wall
var jump_ask := 0.0  ## time a press of jump still counts
var slide_ask := 0.0
var slide_wait := 0.0  ## time until the next slide
var energy := 1.0  ## for thrusting, 0 to 1
var energy_wait := 0.0  ## time until it fills again
var thrusting := false
var thrust_used := false  ## already pushed since jump was pressed
var origin_y := 0.0  ## the ground the thrust height is measured from
var wall_normal := Vector3.ZERO  ## of the wall being run along, or the last one
var wall_place := 0.0  ## and how far along that normal it was
var wall_runs := 0  ## since last on the ground
var mantle_y := 0.0  ## height of the ledge
var mantle_go := Vector3.ZERO  ## speed on reaching it
var low_left := 0.0  ## time to stay crouched to get through a gap
var ladder := 0  ## which of the level's ladders, while on one
var ladder_wait := 0.0  ## time until one can be taken hold of again
var spin := 0.0  ## 1 when the barrels of a helicopter's minigun turn fast enough to fire
var faced := 0.0  ## the way to look after getting out of a helicopter
var prone_amount := 0.0  ## 0 crouched or standing, 1 lying down
var lie_yaw := 0.0  ## the way the body lies; the legs follow the view when there is room for them
var lie_rise := 0.0  ## how much higher the ground is at the boots than under the head
var rides := 0  ## which of the level's carriers takes them along, counted from 1; 0 for none
var ride_at := Vector3.ZERO  ## where they are in it. Their speed and `eye_before` are within it too.
var car := 0  ## 1 + the id of the car they are in
var seat := 0  ## and which of its seats
var car_speed := 0.0  ## m/s, for the driver, whose `lie_yaw` is the way the car points
var car_drift := Vector3.ZERO  ## what a crash added to that, m/s over the ground, until the tyres grip again
var car_spin := 0.0  ## and how fast it still turns the car, radians a second
var car_stall := 0.0  ## seconds until the engine pulls again
var down := 0.0  ## seconds until they can get up after being knocked over
var wounded := false  ## lies there bleeding, still alive, until someone of the squad helps them up; only in Closing Ground. `health` is the time left.
var mount := 0.0  ## 1 while a bipod stands on the ground and carries the gun

const MOVEMENT := ["move", "move_time", "air_time", "coyote", "jump_ask", "slide_ask", "slide_wait", "energy", "energy_wait",
	"thrusting", "thrust_used", "origin_y", "wall_normal", "wall_place", "wall_runs", "mantle_y", "mantle_go", "low_left", "ladder", "ladder_wait", "spin", "faced",
	"prone_amount", "lie_yaw", "lie_rise", "mount", "rides", "ride_at", "car", "seat", "car_speed", "car_drift", "car_spin", "car_stall", "down", "wounded"]

var health := MAX_HEALTH
var armor := 0.0  ## takes damage before health does; found in Closing Ground, or fitted in an operation
var alive := true
var since_damage := 99.0
var respawn_in := 0.0
var kills := 0
var deaths := 0
var streak := 0  ## kills since last dying
var rewards := [0, 0, 0, 0]  ## earned for them and not yet used, by Support.Kind; kept through a death
var damaged_by := {}  ## player id -> damage since last at full health

var ammo := 0
var reserve := 0
var aim_amount := 0.0  ## 0 hip, 1 fully aimed
var reload_left := 0.0
var reload_total := 0.0
var reload_loaded := false  ## the rounds are in, and only the last of the movement is left
var fire_cooldown := 0.0
var sprint_wait := 0.0  ## time until a sprint button held through a shot counts again
var sprint_lock := 0.0  ## time until the gun is up after sprinting
var bloom := 0.0
var spray := 0  ## shots since the recoil pattern last began again
var since_shot := 9.0
var eye_before := Vector3.ZERO  ## where the eye was a tick ago
var shots_fired := 0

var slot := 0  ## gun in hand: 0 rifle, 1 pistol
var stowed_ammo := 0  ## rounds in the gun not in hand
var stowed_reserve := 0
var grenades := 0
var specials := 0  ## smoke or flash grenades, whichever is in the kit
var flashes := 0  ## of a full pouch, whose `specials` are smoke
var devices := {}  ## how many are left of each thing its specialties brought, as {"decoy": 1, "sapper": 2}
var plates := 0  ## of armor, carried and not fitted yet
var special_held := false  ## the one in the hand is that, not a frag
var flash_held := false  ## and it is one of the flashes
var decoy_held := false  ## or it is a decoy
var laying := ""  ## the specialty whose device is being put down
var blind := 0.0  ## seconds until the eyes recover from a flash
var fuse := 0.0  ## time left on a grenade held with its pin out
var action := Act.NONE
var action_left := 0.0
var action_total := 0.0


## Movement's part of Soldier.save().
func movement() -> Array:
	return MOVEMENT.map(func(key: String) -> Variant: return get(key))


func load_movement(d: Array) -> void:
	for i in MOVEMENT.size():
		set(MOVEMENT[i], d[i])


func reset_movement(floor_y: float) -> void:
	load_movement([Move.NORMAL, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, false, false, floor_y, Vector3.ZERO, 0.0, 0, 0.0, Vector3.ZERO, 0.0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, Vector3.ZERO, 0, 0, 0.0, Vector3.ZERO, 0.0, 0.0, 0.0, false])


## Alive and on the ground, where others can see, shoot and bump into them.
func on_foot() -> bool:
	return alive and move != Move.ABOARD and move != Move.RIDE


## On the way down from a helicopter, or still in it.
func flying() -> bool:
	return move == Move.RIDE or move == Move.FALL or move == Move.CHUTE


func in_car() -> bool:
	return move == Move.DRIVE or move == Move.SEAT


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
		"crouch": crouch_amount, "prone": prone_amount, "mount": mount, "sprint": sprinting, "hp": health, "alive": alive,
		"ammo": ammo, "reserve": reserve, "aim": aim_amount, "reload": reload_left,
		"shots": shots_fired, "kills": kills, "deaths": deaths,
		"slot": slot, "stowed": [stowed_ammo, stowed_reserve], "nades": grenades, "specials": specials, "act": action, "act_left": action_left, "act_total": action_total,
	}
