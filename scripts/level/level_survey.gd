class_name LevelSurvey
extends RefCounted
## What the ground offers, measured once from the finished level: where there is cover and
## from which side, what can be climbed or vaulted, and where someone could come back.

const STEP := 1.5
const LOW := .7  ## height at which cover hides someone crouching
const TALL := 1.5  ## and standing
const CLIMB := 2.75  ## the highest ledge a thrust jump and mantle reach

enum Link {VAULT, CLIMB, THRUST, DROP, LADDER, RIDE}

## A place against something solid. `low` and `tall` have a bit for each of eight directions.
class Spot:
	var at: Vector3
	var low := 0
	var tall := 0
	var yaw := 0.0  ## the openest way to face, leaning towards the middle

class Way:
	var from: Vector3
	var to: Vector3
	var kind: Link
	var ladder: Ladder  ## for that kind
	var carrier: Carrier  ## the same for a ride
	var failed := 0
	var rid: RID

var spots: Array[Spot] = []
var ways: Array[Way] = []
var roofs: Array[Vector3] = []
var spawn_spots: Array[Spot] = []

var _level: Level  ## may be taken away while it is being measured
var _cells := {}
var _starts := {}
var _thrust := true
var _space: PhysicsDirectSpaceState3D
var _body := PhysicsShapeQueryParameters3D.new()


## The survey of a level, or null in the first second, while it is still being measured.
static func of(level: Level) -> LevelSurvey:
	return level.survey


## Measures a level a little each tick, so that nothing stutters.
static func make(level: Level) -> void:
	var tree := level.get_tree()
	var world := level.get_world_3d()
	var late := Time.get_ticks_msec() + 15000
	while is_instance_valid(level) and not level.walkable():
		if Time.get_ticks_msec() > late:
			push_error("%s: bots cannot walk from one end to the other" % level.id)
			late += 1000000
		await tree.physics_frame
	if not is_instance_valid(level):
		return
	var made := LevelSurvey.new()
	made._level = level
	if await made._measure(tree, world.direct_space_state, world.navigation_map):
		level.survey = made


static func direction(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)


static func side_of(to: Vector3) -> int:
	return posmod(roundi(atan2(-to.x, -to.z) / TAU * 8.0), 8)


## Returns false if the level went away meanwhile.
func _measure(tree: SceneTree, space: PhysicsDirectSpaceState3D, map: RID) -> bool:
	_space = space
	var capsule := CapsuleShape3D.new()
	capsule.radius = Soldier.RADIUS
	capsule.height = Soldier.STAND_HEIGHT
	_body.shape = capsule
	_body.collision_mask = Soldier.LAYER_WORLD
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Soldier.LAYER_WORLD
	var cast := func(from: Vector3, by: Vector3) -> Dictionary:
		ray.from = from
		ray.to = from + by
		return space.intersect_ray(ray)
	var inner := PhysicsPointQueryParameters3D.new()
	inner.collision_mask = Soldier.LAYER_WORLD
	var edge := _level.half - Vector2.ONE * 1.5
	var floors := [0.0] if _level.low == 0.0 else [0.0, _level.low]
	for down: float in floors:
		var x := -edge.x
		while x <= edge.x:
			var z := -edge.y
			while z <= edge.y:
				var ground := _level.floor_at(Vector3(x, 0, z)) + down
				var at := NavigationServer3D.map_get_closest_point(map, Vector3(x, ground + .1, z))
				z += STEP
				if Vector2(at.x - x, at.z - z + STEP).length() > .5 or absf(at.y - ground) > .5 or (_level.train and _level.train.on_track(at)):
					continue
				if floors.any(func(f: float) -> bool: return absf(at.y - ground + down - f) < absf(at.y - ground)):
					continue  # belongs to the other floor
				inner.position = at + Vector3.UP * .9
				if not space.intersect_point(inner, 1).is_empty():
					continue  # shut inside a container
				var s := Spot.new()
				s.at = Vector3(at.x, _ground(at.y, ground), at.z)
				for i in 8:
					var hit: Dictionary = cast.call(s.at + Vector3.UP * LOW, direction(i) * 1.2)
					if hit.is_empty():
						continue
					s.low |= 1 << i
					if not cast.call(s.at + Vector3.UP * TALL, direction(i) * 1.3).is_empty():
						s.tall |= 1 << i
					if i % 2 == 0:
						_find_way(map, cast, s.at, direction(i), s.at.distance_to(Vector3(hit.position.x, s.at.y, hit.position.z)))
				if s.low:
					spots.append(s)
					var cell := _cell(s.at)
					if not _cells.has(cell):
						_cells[cell] = []
					_cells[cell].append(s)
			x += STEP
			await tree.physics_frame
			if not is_instance_valid(_level):
				return false
	if not await _pick_spawns(tree, cast):
		return false
	_find_ladders(map)
	_find_rides(map)
	for w in ways:
		var key := Vector2i(floori(w.from.x), floori(w.from.z))
		if not _starts.has(key):
			_starts[key] = []
		_starts[key].append(w)
		w.rid = NavigationServer3D.link_create()
		NavigationServer3D.link_set_map(w.rid, map)
		NavigationServer3D.link_set_bidirectional(w.rid, false)
		NavigationServer3D.link_set_start_position(w.rid, w.from)
		NavigationServer3D.link_set_end_position(w.rid, w.to)
		NavigationServer3D.link_set_enter_cost(w.rid, [1.5, 3.0, 4.0, 1.0, 6.0, 9.0][w.kind])
		NavigationServer3D.link_set_travel_cost(w.rid, .3 if w.kind == Link.RIDE else 1.0)
		NavigationServer3D.link_set_enabled(w.rid, true)
	return true


## Something ahead that can be climbed on to or vaulted.
func _find_way(map: RID, cast: Callable, at: Vector3, dir: Vector3, gap: float) -> void:
	var top: Dictionary = cast.call(at + dir * (gap + .25) + Vector3.UP * (CLIMB + .3), Vector3.DOWN * (CLIMB - .4))
	if top.is_empty() or top.normal.y < .8:
		return
	var up: float = top.position.y - at.y
	if up < .6 or up > CLIMB or not cast.call(at + Vector3.UP * .3, Vector3.UP * (up + 1.8)).is_empty():
		return
	if not cast.call(top.position + Vector3.UP * .1, Vector3.UP * 1.8).is_empty():
		return  # no room to stand up there
	# The body must fit, first at the wall and then over the edge.
	for d: float in [gap - Soldier.RADIUS - .02, gap + Soldier.RADIUS + .06]:
		_body.transform.origin = at + dir * d + Vector3.UP * (up + .06 + Soldier.STAND_HEIGHT / 2)
		if not _space.intersect_shape(_body, 1).is_empty():
			return
	var stand := NavigationServer3D.map_get_closest_point(map, top.position + dir * .5)
	if absf(stand.y - top.position.y) < .35 and Vector2(stand.x - top.position.x, stand.z - top.position.z).length() < 1.1:
		_add_way(at, stand, Link.THRUST if up > (2.3 if at.y > _level.water else 1.6) else Link.CLIMB)  # one jumps less high out of water
		if _add_way(stand, at, Link.DROP) and up > 1.5:
			roofs.append(stand)
	elif up < 1.3:
		var far := NavigationServer3D.map_get_closest_point(map, at + dir * (gap + 1.3))
		var down := .4 if _level.water == -INF else 1.2  # over a ledge into the water
		if far.y < at.y + .35 and far.y > at.y - down and (far - at).dot(dir) > gap + .6 and absf((far - at).cross(dir).y) < .5:
			_add_way(at, Vector3(far.x, _ground(far.y, at.y - .05), far.z), Link.VAULT)


## Just above the ground at that height, or whatever is lower there, like the bottom of a flood.
## `y` is from the ways for bots, a little too high.
func _ground(y: float, ground: float) -> float:
	return ground + .05 if y > ground - .25 else maxf(y - .2, _level.low + .05)


func _find_ladders(map: RID) -> void:
	for l in _level.ladders:
		var foot := NavigationServer3D.map_get_closest_point(map, l.at + l.out * .2)
		var head := NavigationServer3D.map_get_closest_point(map, l.landing())
		if foot.distance_to(l.at) > 1.2 or head.distance_to(l.landing()) > 1.0:
			push_warning("ladder at %s leads nowhere a bot can walk" % l.at)
			continue
		for up: bool in [true, false]:
			var w := Way.new()
			w.from = foot if up else head
			w.to = head if up else foot
			w.kind = Link.LADDER
			w.ladder = l
			ways.append(w)


func _find_rides(map: RID) -> void:
	for c in _level.carriers:
		for i in 2:
			var w := Way.new()
			w.from = NavigationServer3D.map_get_closest_point(map, c.decks[i])
			w.to = NavigationServer3D.map_get_closest_point(map, c.decks[1 - i])
			w.kind = Link.RIDE
			w.carrier = c
			if w.from.distance_to(c.decks[i]) < 1.0 and w.to.distance_to(c.decks[1 - i]) < 1.0:
				ways.append(w)
			else:
				push_warning("no way for a bot to the carrier at %s" % c.decks[i])


func _add_way(from: Vector3, to: Vector3, kind: Link) -> bool:
	for w in ways:
		if w.kind == kind and w.from.distance_to(from) < 2.5 and w.to.distance_to(to) < 2.5:
			return false
	var w := Way.new()
	w.from = from
	w.to = to
	w.kind = kind
	ways.append(w)
	return true


## Places with something tall at one side, spread over the whole level.
func _pick_spawns(tree: SceneTree, cast: Callable) -> bool:
	for s in spots:
		if s.tall == 0 or s.at.y < _level.water or spawn_spots.any(func(o: Spot) -> bool: return o.at.distance_to(s.at) < 4.5):
			continue
		var best := -1.0
		for i in 8:
			var hit: Dictionary = cast.call(s.at + Vector3.UP * TALL, direction(i) * 30)
			var open: float = s.at.distance_to(hit.position) if hit else 30.0
			open *= 1.0 + .5 * direction(i).dot(Vector3(-s.at.x, 0, 0).normalized())
			if open > best:
				best = open
				s.yaw = TAU * i / 8.0
		if best > 5.0:
			spawn_spots.append(s)
			if spawn_spots.size() % 8 == 0:
				await tree.physics_frame
				if not is_instance_valid(_level):
					return false
	return true


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 6), floori(at.z / 6))


## Places nearby that something solid hides from a threat, nearest first.
func cover_from(here: Vector3, threat: Vector3, reach: float) -> Array:
	var out := []
	var c := _cell(here)
	var n := ceili(reach / 6)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			for s: Spot in _cells.get(c + Vector2i(i, j), []):
				var far := s.at.distance_to(here)
				if far < reach and absf(s.at.y - here.y) < 1.5 and s.at.distance_to(threat) > 7.0 and s.low & (1 << side_of(threat - s.at)):
					# Rather away from the threat than towards it.
					out.append([far + maxf(0, here.distance_to(threat) - s.at.distance_to(threat)), s])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.map(func(a: Array) -> Spot: return a[1])


## The climb, vault or drop between two points of a path, or null for plain walking.
func way_between(a: Vector3, b: Vector3) -> Way:
	for i in range(-1, 2):
		for j in range(-1, 2):
			for w: Way in _starts.get(Vector2i(floori(a.x) + i, floori(a.z) + j), []):
				if w.from.distance_to(a) < .6 and w.to.distance_to(b) < .6:
					return w
	return null


## With thrust jumps switched off, the high ledges are out of reach.
func allow_thrust(on: bool) -> void:
	if on == _thrust:
		return
	_thrust = on
	for w in ways:
		if w.kind == Link.THRUST:
			NavigationServer3D.link_set_enabled(w.rid, on and w.failed < 3)


## Ways that keep failing are not tried again.
func report(w: Way, worked: bool) -> void:
	if w.kind in [Link.LADDER, Link.RIDE]:  # someone else was on it
		return
	w.failed = 0 if worked else w.failed + 1
	if w.failed >= 3:
		NavigationServer3D.link_set_enabled(w.rid, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for w in ways:
			if w.rid.is_valid():
				NavigationServer3D.free_rid(w.rid)
