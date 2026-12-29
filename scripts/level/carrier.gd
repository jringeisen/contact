class_name Carrier
extends RefCounted
## Something solid that moves by itself and takes along whoever is in or on it, such as a cable car.
## A level lists its own in `Level.carriers` (see README, "Things that carry people").
##
## Where it is depends only on the tick, so every computer in a round has the same answer. It never
## turns, so a place in it is the place in the world less `at(tick)`.

const TICKS := 60.0

var from: Vector3  ## where its origin is at the first stop
var to: Vector3  ## and at the second
var bow := 0.0  ## metres that its way rises above the straight line, half-way
var travel := 15.0  ## seconds from one stop to the other
var rest := 7.0  ## seconds that it stands at each
var ease := 2.5  ## seconds to gather speed, and to slow down
var ahead := 0.0  ## seconds that it is ahead of the round's clock
var room: Array[AABB] = []  ## whoever has their feet in one of these goes along; in its own space
var decks: PackedVector3Array = []  ## where to wait at each stop, in the world
var seats: PackedVector3Array = []  ## places inside for bots, in its own space
var size := Vector2.ONE  ## along x and z, for the map
var body: RID
var view: Node3D  ## what is drawn


## Its place, and how fast it goes, at a tick.
func at(tick: float) -> Vector3:
	var k := _share(tick)
	return from.lerp(to, k) + Vector3.UP * bow * 4.0 * k * (1.0 - k)


func speed(tick: float) -> Vector3:
	return (at(tick + .5) - at(tick - .5)) * TICKS


func _clock(tick: float) -> float:
	return fposmod(tick / TICKS + ahead, 2.0 * (rest + travel))


## How far along it is: 0 at the first stop, 1 at the second.
func _share(tick: float) -> float:
	var t := _clock(tick)
	var back := t >= rest + travel
	var k := _run(clampf(fmod(t, rest + travel) - rest, 0.0, travel))
	return 1.0 - k if back else k


## The way made `t` seconds after leaving: speeding up evenly, then steady, then slowing down.
func _run(t: float) -> float:
	var top := 1.0 / (travel - ease)
	if t < ease:
		return top * t * t / (2.0 * ease)
	if t > travel - ease:
		return 1.0 - top * pow(travel - t, 2.0) / (2.0 * ease)
	return top * (t - ease / 2.0)


## Which stop it stands at, 0 or 1, or -1 on the way.
func stop(tick: float) -> int:
	var t := _clock(tick)
	return -1 if fmod(t, rest + travel) >= rest else int(t >= rest + travel)


## Seconds until it leaves the stop it stands at, or reaches the next one.
func left(tick: float) -> float:
	var t := fmod(_clock(tick), rest + travel)
	return rest - t if t < rest else rest + travel - t


## Puts what is solid where it is at a tick. At once, unlike moving a node.
func hold(tick: float) -> void:
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, at(tick)))


## Whether something with its foot there, in the world, goes along.
func takes(feet: Vector3, tick: float) -> bool:
	var here := feet - at(tick)
	for r in room:
		if r.has_point(here):
			return true
	return false


## Everyone whose place depends on one: the number of the one that takes them along, counted from 1, or 0.
static func under(all: Array[Carrier], feet: Vector3, tick: float) -> int:
	for i in all.size():
		if all[i].takes(feet, tick):
			return i + 1
	return 0
