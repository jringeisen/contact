class_name CrashTuning
extends Resource
## Every number about vehicles hitting things. Open data/crash.tres in the inspector to change them.
## `Tuning.crash()` hands out the ones in use; when playing together, everyone uses the host's. Speeds are
## in metres a second: 1 m/s is 2.24 mph, and the truck's top speed is 23 m/s (51 mph).

@export_group("How hard a hit is")
## Speed into the surface below which touching something is not a crash at all.
@export_range(0, 5, .1) var least := 1.0
## From here on it is a medium crash into something solid,
@export_range(1, 20, .1) var medium := 5.0
## and from here on a heavy one.
@export_range(2, 30, .1) var heavy := 12.0
## Seconds before the same object can do damage or make a noise again, unless it is hit much harder.
@export_range(0, 3, .05) var cooldown := .5

@export_group("People")
## Speed of the truck, in m/s, at which someone is knocked down rather than shoved. 1 m/s is 2.2 mph.
@export_range(1, 20, .1) var person_medium := 4.0
## Speed at which they are killed. Off the road a truck does 15.6 at most, and it needs 5 m to get to 9.
@export_range(2, 30, .1) var person_heavy := 9.0
## Speed at which someone lying down, also after a blow, is killed by the wheels.
@export_range(.5, 20, .1) var run_over := 2.0
## The most that a shove hurts.
@export_range(0, 100, 1) var shove_damage := 8.0
## What a knockdown costs at its slowest and at its fastest. Full health is 100.
@export_range(0, 100, 1) var knock_damage_least := 25.0
@export_range(0, 200, 1) var knock_damage_most := 75.0
## Seconds until someone knocked down can move again.
@export_range(.2, 5, .1) var knock_time := 1.5
## Share of the truck's speed that a person knocked down takes on.
@export_range(0, 1.5, .05) var knock_push := 1.05
## Share of its speed the truck loses for each person hit hard.
@export_range(0, .5, .01) var person_slows := .07
## Damage to the truck for each m/s, where they hit it.
@export_range(0, 5, .1) var person_dents := .7

@export_group("Bodies")
## Share of the truck's speed that a body takes on where it was struck.
@export_range(0, 2, .05) var body_push := 1.12
## Upwards, as a share of the same.
@export_range(0, 1, .02) var body_lift := .16
## Bodies on the ground at once; then the oldest goes.
@export_range(1, 24, 1) var most_bodies := 10
## Seconds that one lies there in Closing Ground.
@export_range(5, 300, 1) var body_time := 60.0

@export_group("Crash")
## Share of the speed into a wall that comes back.
@export_range(0, .8, .01) var bounce := .16
## Grip along a surface: more loses more speed when scraping and turns the truck more.
@export_range(0, 1.5, .01) var scrape_grip := .30
## How easily a crash off the middle spins the truck. 0 is not at all.
@export_range(0, 3, .05) var spin := 1.0
## The fastest it spins, radians a second.
@export_range(0, 12, .1) var most_spin := 4.5
## How quickly spinning stops, radians a second each second.
@export_range(1, 30, .5) var spin_fades := 6.0
## How quickly the tyres stop it sliding sideways or being thrown back, m/s each second.
@export_range(1, 60, .5) var tyre_grip := 14.0
## Seconds without power after a medium crash and after the hardest one.
@export_range(0, 3, .05) var stall_medium := .35
@export_range(0, 5, .05) var stall_heavy := 1.2
## Speed at which crates and stalls break; slower, they are as solid as a wall.
@export_range(0, 20, .1) var break_speed := 3.0
## Share of its speed the truck loses breaking one.
@export_range(0, 1, .01) var break_slows := .12
## What the people in it lose for each m/s of a crash beyond `medium`.
@export_range(0, 20, .1) var occupant_damage := 2.6
## The nose goes down and the tail up by this many radians at top speed.
@export_range(0, .5, .01) var nose_dip := .13

@export_group("Damage to the truck")
## For each m/s into something solid beyond `least`. The truck has `car_health` in data/tuning.json.
@export_range(0, 60, .5) var wall_damage := 14.0
## On top of that for each m/s beyond `heavy`.
@export_range(0, 60, .5) var heavy_damage := 9.0
## Each time it scrapes along something, about four times a second.
@export_range(0, 20, .5) var scrape_damage := 2.0
## Damage to one side at which that side looks as bad as it can.
@export_range(20, 600, 5) var zone_ruined := 220.0
## Share of its health left at which it smokes and loses power,
@export_range(0, 1, .01) var weak_below := .6
## and at which it smokes heavily and pulls to one side.
@export_range(0, 1, .01) var failing_below := .3
## Power left in each of the two.
@export_range(0, 1, .01) var weak_power := .75
@export_range(0, 1, .01) var failing_power := .5
## How far it pulls to the worse side when failing, as a share of full steering.
@export_range(0, 1, .01) var pull := .22
## What a truck with a dead engine still takes from bullets and blasts before it blows up.
@export_range(0, 600, 5) var dead_hull := 150.0
## Seconds after which a dead or burnt-out truck stands whole again where it began. 0: only in the next round.
@export_range(0, 600, 5) var back_after := 0.0

@export_group("Feel")
## Camera shake in metres in the hardest crash, and how long it lasts.
@export_range(0, .5, .005) var shake := .11
@export_range(.05, 1, .01) var shake_time := .32
## The same tilting the view, in degrees.
@export_range(0, 5, .05) var shake_tilt := .9
## Loudness in dB added for the lightest and the hardest crash.
@export_range(-40, 6, .5) var quietest_db := -16.0
@export_range(-20, 12, .5) var loudest_db := 4.0
## Loose parts, planks and other pieces lying about at once, and how many seconds they lie there.
@export_range(0, 80, 1) var most_debris := 28
@export_range(1, 60, 1) var debris_time := 12.0


func _keys() -> Array:
	return get_property_list().filter(func(p: Dictionary) -> bool: return p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE)


func to_dict() -> Dictionary:
	var out := {}
	for p: Dictionary in _keys():
		out[p.name] = get(p.name)
	return out


## Takes numbers from another computer or a file: only known ones, kept within the range the inspector allows.
func adopt(from: Variant) -> void:
	if not from is Dictionary:
		return
	for p: Dictionary in _keys():
		var v: Variant = from.get(p.name)
		if (v is float or v is int) and is_finite(v):
			var ends: PackedStringArray = p.hint_string.split(",")
			set(p.name, clampf(v, float(ends[0]), float(ends[1])))
