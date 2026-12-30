class_name IslandWoods
extends RefCounted
## The trees, undergrowth and grass of the part of Gannet Island that has its new look (`IslandCover.AREA`).
## The trees that always stood there keep their places. All others come from a seed of their own, so that nothing else on
## the island moves when they change.

const WIDE := 2.3  ## metres at least between two trees

var _level: Level
var _land: IslandGround
var _cover: IslandCover
var _growth: Growth
var _rng := RandomNumberGenerator.new()
var _woods := FastNoiseLite.new()
var _stands := {}  ## square of 4 m -> places of trees
var _hulls := {}
var _old: Array[Transform3D] = []


func _init(level: Level, cover: IslandCover, growth: Growth) -> void:
	_level = level
	_land = level.land
	_cover = cover
	_growth = growth
	_rng.seed = 77
	_woods.seed = 9
	_woods.frequency = 1.0 / 34


static func has(p: Vector2) -> bool:
	return IslandCover.AREA.grow(-4.0).has_point(p)


## A tree that was there before.
func keep(xf: Transform3D) -> void:
	_old.append(xf)


## How thick the wood is somewhere, 0 to 1.
func thick(p: Vector2) -> float:
	var west := smoothstep(84.0, 97.0, p.y) * (1.0 - smoothstep(-13.0, -7.0, p.x))
	var east := smoothstep(126.0, 137.0, p.y) * smoothstep(8.0, 14.0, p.x)
	return clampf(maxf(west, east) * (.95 + _woods.get_noise_2dv(p) * .9), 0, 1)


## The same, but looked at from there: a little of the trees some way off counts too.
func around(p: Vector2) -> float:
	var sum := thick(p) * 2.0
	for way: Vector2 in [Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]:
		sum += thick(p + way)
	return minf(1.0, sum / 5.0)


func _note(p: Vector2) -> void:
	var key := Vector2i((p / 4.0).floor())
	if not _stands.has(key):
		_stands[key] = []
	_stands[key].append(p)


## Metres to the nearest tree, up to 4.
func _gap(p: Vector2) -> float:
	var key := Vector2i((p / 4.0).floor())
	var least := 4.0
	for x in range(-1, 2):
		for y in range(-1, 2):
			for q: Vector2 in _stands.get(key + Vector2i(x, y), []):
				least = minf(least, p.distance_to(q))
	return least


func _some() -> Vector2:
	var a := IslandCover.AREA.grow(-5.0)
	return a.position + Vector2(_rng.randf(), _rng.randf()) * a.size


func _stand(p: Vector2, s: float, lean := 0.0) -> Transform3D:
	var turn := Basis(Vector3.UP, _rng.randf() * TAU)
	if lean > 0.0:
		turn = Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf() * lean) * turn
	return Transform3D(turn.scaled_local(Vector3(s, s * _rng.randf_range(.94, 1.06), s)), _land.on(p) - Vector3.UP * .06)


func _tree(p: Vector2, inside: float) -> void:
	var damp := _woods.get_noise_2dv(p * .8 + Vector2(300, 0))
	var kind: String
	var s := _rng.randf_range(.82, 1.12)
	if inside < .3:  # the edges, and alone in the open
		kind = ["rowan_a", "rowan_b", "rowan_c", "rowan_a", "pine_b", "thorn_a"][_rng.randi() % 6]
		if kind.begins_with("thorn"):
			s = _rng.randf_range(.95, 1.25)
	elif damp > .12:
		kind = ["fir_a", "fir_a", "fir_b", "fir_b", "fir_c", "pine_a"][_rng.randi() % 6]
		s *= 1.25
	else:
		kind = ["pine_a", "pine_b", "pine_c", "pine_a", "pine_c", "fir_a", "rowan_b"][_rng.randi() % 7]
	var xf := _stand(p, s, .06)
	if kind.begins_with("rowan"):
		xf.origin.y -= .28  # its stem ends in a point
	_growth.plant(kind, xf if not kind.begins_with("thorn") else _leaning(p, s))
	_cover.shed(p, _rng.randf_range(3.2, 4.4) if not kind.begins_with("rowan") else 2.4)
	_note(p)


## Bent the way the wind blows.
func _leaning(p: Vector2, s: float) -> Transform3D:
	var yaw := -_growth.wind.angle() + _rng.randf_range(-.4, .4)
	return Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3.ONE * s), _land.on(p) - Vector3.UP * .08)


## Plants it all. `houses` are [where, width, depth, floors] as in GannetIsland.
func build(houses: Array) -> void:
	for h: Array in houses:
		var at := Vector2(h[0].origin.x, h[0].origin.z)
		if IslandCover.AREA.has_point(at):
			_cover.grow(at, 15.0, .12)
	for xf in _old:
		if _cover.path(Vector2(xf.origin.x, xf.origin.z)) < 1.6:
			continue  # it would stand in the way
		_tree(Vector2(xf.origin.x, xf.origin.z), thick(Vector2(xf.origin.x, xf.origin.z)))
	var made := 0
	for i in 5200:
		var p := _some()
		var inside := thick(p)
		if made < 300 and inside > .12 + _rng.randf() * .8 and _free(p, 3.4, 1.7) and _gap(p) > lerpf(3.6, WIDE, inside):
			_tree(p, inside)
			made += 1
	_undergrowth()
	_litter()
	for h: Array in houses:
		var at := Vector2(h[0].origin.x, h[0].origin.z)
		if IslandCover.AREA.has_point(at):
			_by_house(h)
	_cover.finish()


func _free(p: Vector2, road: float, path: float) -> bool:
	return _cover.path(p) > path and _level._free(p, road)


func _undergrowth() -> void:
	var bushes := 0
	var young := 0
	var ferns := 0
	for i in 9000:
		var p := _some()
		var inside := thick(p)
		var gap := _gap(p)
		var pick := _rng.randf()
		if pick < .12:
			# Bushes where light still reaches: along the edges of the wood.
			if bushes < 85 and inside > .04 and inside < .75 and gap > 1.1 and _free(p, 2.2, 1.5):
				_growth.plant(["bush_a", "bush_b", "bush_c"][_rng.randi() % 3], _stand(p, _rng.randf_range(.9, 1.5)))
				bushes += 1
		elif pick < .2:
			if young < 34 and inside > .2 and gap > 1.6 and _free(p, 3.0, 1.9):
				_growth.plant("fir_young", _stand(p, _rng.randf_range(.32, .62), .08))
				_note(p)
				young += 1
		elif ferns < 1500 and inside > .25 and gap > .5 and _woods.get_noise_2dv(p * 1.7) > -.12 and _free(p, 1.4, .75):
			for k in 1 + _rng.randi() % 3:
				var q := p + Vector2(_rng.randf_range(-.7, .7), _rng.randf_range(-.7, .7))
				_growth.plant("fern_b" if _rng.randf() < .35 else "fern_a", _stand(q, _rng.randf_range(.6, .85)))
				ferns += 1
	# A hedge gone wild along the field, broken where people pass.
	for i in 150:
		var p := Vector2(_rng.randf_range(20, 88), 122.0 + _rng.randf_range(.9, 2.2))
		if _woods.get_noise_2dv(p * 2.0) > -.05 and _free(p, 2.5, 2.2) and _gap(p) > 1.3 and has(p):
			_growth.plant(["bush_a", "bush_a", "bush_b"][_rng.randi() % 3], _stand(p, _rng.randf_range(1.0, 1.55)))
			_note(p)


## Dead wood and stones.
func _litter() -> void:
	var counts := {"log": 9, "log_split": 4, "stump": 9, "stump_mossy": 7, "stick": 26, "stick_thick": 16, "roots": 5}
	for kind: String in counts:
		var left: int = counts[kind]
		for i in 400:
			if left == 0:
				break
			var p := _some()
			var small: bool = kind.begins_with("stick")
			if thick(p) < .35 or _gap(p) < (.5 if small else 1.9) or not _free(p, 3.0, .5 if small else 2.0):
				continue
			left -= 1
			_dead(kind, p)


func _dead(kind: String, p: Vector2) -> void:
	var n := _land.normal(p)
	var yaw := _rng.randf() * TAU
	var way := Vector3(sin(yaw), 0, cos(yaw))
	way = (way - n * way.dot(n)).normalized()
	var turn := Basis(n.cross(way), n, way)
	var s := _rng.randf_range(.9, 1.2)
	var xf := Transform3D(turn.scaled_local(Vector3.ONE * s), _land.on(p) - n * .04)
	_level.props.put(kind, xf)
	if kind.begins_with("stick"):
		return  # too small to stop a foot
	_note(p)
	_level._shell(p).shape("wood", xf, _hull(kind))
	for i in 2:
		_growth.plant("fern_a", _stand(p + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)), .7))


func _hull(kind: String) -> Shape3D:
	if not _hulls.has(kind):
		_hulls[kind] = Props.shape(kind).create_convex_shape(true, true)
	return _hulls[kind]


## Weeds at the foot of its walls, nettles behind it, and earth trodden bare before its doors.
func _by_house(h: Array) -> void:
	var at: Transform3D = h[0]
	for s: float in [-1.0, 1.0]:
		var door: Vector3 = at * Vector3(0, 0, s * (h[2] / 2 + 2.6))
		_cover.trample(Vector2(door.x, door.z), 1.1, .85)
		for i in 26:
			var along := _rng.randf_range(-h[1] / 2, h[1] / 2)
			if absf(along) < 1.3:
				continue
			var p: Vector3 = at * Vector3(along, 0, s * (h[2] / 2 + _rng.randf_range(.22, .5)))
			_growth.plant("weeds" if _rng.randf() < .8 else "nettles", _stand(Vector2(p.x, p.z), _rng.randf_range(.6, 1.1)))
		for i in 14:
			var p: Vector3 = at * Vector3(s * (h[1] / 2 + _rng.randf_range(.22, .6)), 0, _rng.randf_range(-h[2] / 2, h[2] / 2))
			_growth.plant("weeds" if _rng.randf() < .6 else "nettles", _stand(Vector2(p.x, p.z), _rng.randf_range(.6, 1.1)))
