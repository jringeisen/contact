class_name Impact
extends RefCounted
## One thing hitting another: the only way a vehicle's collisions are described, whatever it ran into.
## `Car` measures it before the physics takes the speed away, `Match.car_crash` decides what it does, and
## the views show it. All of it can be sent to another computer; see `pack`.

enum Tier { SCRAPE, LIGHT, MEDIUM, HEAVY }
enum Zone { FRONT, REAR, LEFT, RIGHT }

const SURFACES := ["hard", "metal", "wood", "dirt", "snow", "glass", "body", "car"]

var car := 0  ## the id of the one that hit
var tier := Tier.LIGHT
var into := 0.0  ## m/s straight into the surface, just before
var along := 0.0  ## and along it
var at := Vector3.ZERO
var normal := Vector3.UP  ## of what was hit, towards the car
var velocity := Vector3.ZERO  ## of the car there, just before
var surface := "hard"
var zone := Zone.FRONT
var local := Vector3.ZERO  ## `at` as the car sees it
var victim := -1  ## a person: their id
var broke := -1  ## a crate or the like that gave way: its place in Level.breakables
var other := -1  ## another car's id

# Not sent.
var key: Variant  ## tells one object from another
var push := Vector3.ZERO  ## the change of speed the car got from it


## How hard, for something solid or for a person.
static func tier_of(speed: float, person := false) -> Tier:
	var t := Tuning.crash()
	if speed >= (t.person_heavy if person else t.heavy):
		return Tier.HEAVY
	if speed >= (t.person_medium if person else t.medium):
		return Tier.MEDIUM
	return Tier.LIGHT if speed >= t.least else Tier.SCRAPE


## 0 for the lightest crash there is, 1 at the truck's top speed.
func strength() -> float:
	if tier == Tier.SCRAPE:
		return 0.0
	return clampf(inverse_lerp(Tuning.crash().least, float(Tuning.royale().car_top_mps), into), 0, 1)


## The side of a car that a push comes from. Both are as the car sees them.
static func zone_of(where: Vector3, way: Vector3) -> Zone:
	var ends := absf(where.z / Car.HALF.z) * absf(way.z)
	var sides := absf(where.x / Car.HALF.x) * absf(way.x)
	if ends >= sides:
		return Zone.FRONT if where.z < 0.0 else Zone.REAR
	return Zone.LEFT if where.x < 0.0 else Zone.RIGHT


func pack() -> Array:
	return [car, tier, into, along, at, normal, velocity, SURFACES.find(surface), zone, local, victim, broke, other]


## Null if anything about it is wrong: it may come from anyone.
static func unpack(d: Variant, m: Match) -> Impact:
	const KINDS := [TYPE_INT, TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_INT, TYPE_INT, TYPE_VECTOR3, TYPE_INT, TYPE_INT, TYPE_INT]
	if not d is Array or d.size() != KINDS.size() or m.royale == null:
		return null
	for i in KINDS.size():
		if typeof(d[i]) != KINDS[i] or (d[i] is float and not is_finite(d[i])) or (d[i] is Vector3 and not d[i].is_finite()):
			return null
	var cars := m.royale.cars.size()
	if d[0] < 0 or d[0] >= cars or d[1] < 0 or d[1] > Tier.HEAVY or d[7] < 0 or d[7] >= SURFACES.size() or d[8] < 0 or d[8] > Zone.RIGHT \
			or d[10] < -1 or d[10] >= m.soldiers.size() or d[11] < -1 or d[11] >= m.level.breakables.size() or d[12] < -1 or d[12] >= cars:
		return null
	var h := Impact.new()
	h.car = d[0]
	h.tier = d[1]
	h.into = clampf(d[2], 0, 100)
	h.along = clampf(d[3], 0, 100)
	h.at = d[4]
	h.normal = d[5].normalized()
	h.velocity = d[6].limit_length(100)
	h.surface = SURFACES[d[7]]
	h.zone = d[8]
	h.local = d[9].clamp(-Car.HALF - Vector3.ONE, Car.HALF + Vector3.ONE)
	h.victim = d[10]
	h.broke = d[11]
	h.other = d[12]
	return h
