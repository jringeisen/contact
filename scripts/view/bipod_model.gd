class_name BipodModel
extends Node3D
## The two legs under a gun. Folded they lie forward along the barrel; opened, each reaches
## from its hinge to a foot that stands still on the ground while the gun moves above it, and
## steps after the gun once that has gone too far. Only for show: Soldier decides what is mounted.

const FOLDED := .165  ## length of a leg pushed together
const DRAWN := .40  ## and pulled out all the way
const APART := .135  ## how far to the side of the gun the feet stand
const AHEAD := .06  ## and in front of the hinges
const STRAY := .075  ## how far a foot may be from its best place before it steps
const STEP_TIME := .13
const HANG := .21  ## how far the feet hang when they stand on nothing

var _legs := []  ## for each side: [the whole leg, its middle part, its lower part with the foot]
var _open := 0.0
var _feet := []  ## where each stands: [place, seconds into a step or -1, where that began]


func _init(near: bool, steel: Material, rubber: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		add_child(leg)
		leg.position = Vector3(side * .0140, 0, 0)
		var middle := Node3D.new()
		leg.add_child(middle)
		var low := Node3D.new()
		leg.add_child(low)
		_tube(leg, [[-.115, .0050], [-.113, .0062], [-.104, .0062], [-.102, .0054], [0, .0054]], steel, near)
		_tube(middle, [[-.128, .0040], [-.126, .0050], [-.118, .0050], [-.116, .0042], [-.004, .0042]], steel, near)
		_tube(low, [[-.152, .0032], [-.006, .0032]], steel, near)
		_tube(low, [[-FOLDED, .0062], [-FOLDED + .003, .0082], [-FOLDED + .015, .0076], [-FOLDED + .020, .0050]], rubber, near)
		_legs.append([leg, middle, low])
	for i in 2:
		_reach(i, _folded(i))


func _tube(into: Node3D, points: Array, mat: Material, near: bool) -> void:
	Parts.add(into, Parts.turned(points, 16 if near else 8), mat, Vector3.ZERO, Vector3.ZERO, not near)


## The foot of a folded leg, in this node's space.
func _folded(i: int) -> Vector3:
	return _legs[i][0].position + Vector3(-.005 if i == 0 else .005, -.008, -1).normalized() * FOLDED


func _reach(i: int, foot: Vector3) -> void:
	var leg: Node3D = _legs[i][0]
	var to := foot - leg.position
	leg.basis = Basis.looking_at(to, Vector3.UP if absf(to.normalized().y) < .99 else Vector3.FORWARD)
	var more := clampf(to.length(), FOLDED, DRAWN) - FOLDED
	_legs[i][1].position.z = -more / 2
	_legs[i][2].position.z = -more


## Call once the gun is where it will be drawn. `mounted` goes to 1 as the legs take the weight.
func pose(delta: float, open: bool, mounted: float, yaw: float) -> void:
	_open = move_toward(_open, 1.0 if open else 0.0, delta / .30)
	if _open == 0.0:
		_feet.clear()
		for i in 2:
			_reach(i, _folded(i))
		return
	var space := get_world_3d().direct_space_state
	var level := Basis(Vector3.UP, yaw)
	var into := global_transform.affine_inverse()
	var best := []  # where each foot would stand, or INF
	for i in 2:
		var hinge: Vector3 = global_transform * (_legs[i][0].position as Vector3)
		var over := hinge + level * Vector3(-APART if i == 0 else APART, .10, -AHEAD)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * (.10 + DRAWN), Soldier.LAYER_WORLD)) if mounted > 0.0 else {}
		best.append(hit.position if hit else Vector3.INF)
	if mounted == 0.0 or Vector3.INF in best:
		_feet.clear()
	elif _feet.is_empty():
		_feet = best.map(func(at: Vector3) -> Array: return [at, -1.0, at])
	for i in 2:
		var foot := into * (global_transform * (_legs[i][0].position as Vector3) + level * Vector3((-1 if i == 0 else 1) * APART * .8, -HANG, -AHEAD))
		if _feet:
			foot = foot.lerp(into * _step(i, best[i], delta), smoothstep(0, 1, mounted))
		var from := _folded(i) - (_legs[i][0].position as Vector3)
		var to: Vector3 = foot - _legs[i][0].position
		var k := smoothstep(0, 1, _open)
		_reach(i, _legs[i][0].position + from.normalized().slerp(to.normalized(), k) * lerpf(from.length(), to.length(), k))


## Where a foot is now. One at a time goes after the gun, or both if it has gone far, as when aiming.
func _step(i: int, best: Vector3, delta: float) -> Vector3:
	var f: Array = _feet[i]
	if f[1] < 0.0:
		var off: float = f[0].distance_to(best)
		if off > STRAY and (_feet[1 - i][1] < 0.0 or off > STRAY * 2):
			f[1] = 0.0
			f[2] = f[0]
		return f[0]
	f[1] += delta
	var u := minf(1.0, f[1] / STEP_TIME)
	f[0] = (f[2] as Vector3).lerp(best, u * u * (3 - 2 * u))
	if u >= 1.0:
		f[1] = -1.0
	return f[0] + Vector3.UP * sin(u * PI) * .035


## Where the feet are, in the world.
func feet() -> Array:
	return _legs.map(func(l: Array) -> Vector3: return l[2].global_transform * Vector3(0, 0, -FOLDED))
