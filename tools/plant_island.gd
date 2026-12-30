extends Node
## Plants Gannet Island: works out where every tree, bush and fern stands and what covers the ground, and saves it for
## IslandPlants. Takes about two minutes. Run after changing anything solid there, or the paths, then bake the ways again:
## godot --headless --path . res://tools/plant_island.tscn && godot --headless --path . res://tools/bake_ways.tscn

const SAMPLE := Rect2(-78, 54, 170, 128)  ## the woods and fields south of the town, which were laid out by hand
const TREES := 2600  ## that have always stood there, some way apart
const CLOSE := 2.3  ## metres at least between two trees
## Soil that is tilled: [middle, turn, size]. All of it lies in walled fields.
const TILLED := [[Vector2(-153, 70), .2, Vector2(50, 78)], [Vector2(-280, 120), .1, Vector2(50, 78)], [Vector2(66, -98), .1, Vector2(54, 50)]]

var _level: GannetIsland
var _land: IslandGround
var _cover: IslandCover
var _rng := RandomNumberGenerator.new()
var _woods := FastNoiseLite.new()  ## fine differences within a wood
var _forest := FastNoiseLite.new()  ## where the woods are
var _stands := {}  ## square of 4 m -> places of trees
var _wind := Vector2(.86, -.5)
var _near := {}  ## [kind, square] -> places
var _far := {}  ## [sheet, larger square] -> places
var _things := {}
var _counts := {}


func _ready() -> void:
	var began := Time.get_ticks_msec()
	GannetIsland.bare = true
	_level = Levels.make("island")
	add_child(_level)
	_land = _level.land
	_cover = _level.cover
	_rng.seed = 77
	_woods.seed = 9
	_woods.frequency = 1.0 / 34
	_forest.seed = 21
	_forest.frequency = 1.0 / 70
	_wind = _level.growth.wind
	_cover.begin()
	_cover.grow_all(_grass)
	_cover_paths()
	for t: Array in TILLED:
		_cover.plough(t[0], t[1], t[2])
	_plant()
	var out := IslandPlants.new()
	for key: Array in _near:
		out.near.append([key[0], _near[key]])
	for key: Array in _far:
		out.far.append([key[0], _far[key]])
	for kind: String in _things:
		out.things.append([kind, _things[kind]])
	out.cover = _cover.packed()
	out.stamp = IslandPlants.stamp_of(_level)
	ResourceSaver.save(out, IslandPlants.PATH, ResourceSaver.FLAG_COMPRESS)
	print(_counts)
	await _shade(out)
	print("%d groups near by, %d far, %d kB, %.0f s" % [out.near.size(), out.far.size(), FileAccess.get_file_as_bytes(IslandPlants.PATH).size() / 1024, (Time.get_ticks_msec() - began) / 1000.0])
	get_tree().quit()


## Looks from every square metre of ground towards the sun, on the island as it is with everything on it.
func _shade(out: IslandPlants) -> void:
	_level.queue_free()
	await get_tree().process_frame
	GannetIsland.bare = false
	var level: GannetIsland = Levels.make("island")
	add_child(level)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := level.get_world_3d().direct_space_state
	var to := level.sun.global_basis.z
	var n := int(IslandGround.HALF * 2)
	var image := Image.create_empty(n, n, false, Image.FORMAT_L8)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_LEAVES
	ray.hit_from_inside = true
	for y in n:
		for x in n:
			var p := Vector2(x + .5, y + .5) - Vector2.ONE * IslandGround.HALF
			if level.land.shore(p) < -4.0:
				continue
			ray.from = level.land.on(p) + Vector3.UP * .4
			ray.to = ray.from + to * 45.0
			if space.intersect_ray(ray):
				image.set_pixel(x, y, Color.WHITE)
	image.resize(n / 2, n / 2, Image.INTERPOLATE_BILINEAR)
	image.resize(n, n, Image.INTERPOLATE_CUBIC)
	out.shade = image.save_png_to_buffer()
	ResourceSaver.save(out, IslandPlants.PATH, ResourceSaver.FLAG_COMPRESS)


# --- What the land is like ----------------------------------------------------

## Which grass grows somewhere before anything is planted: dry and stiff in the dunes, short where the wind is hard on
## the hill, grazed in the walled fields, and tall elsewhere.
func _grass(p: Vector2) -> float:
	var in_from := _land.shore(p)
	if in_from < -2.0:
		return 1.0
	var kind := .62 + .22 * _woods.get_noise_2dv(p * 1.6)
	if _in_field(p, 0.0):
		kind = .36 + .2 * _woods.get_noise_2dv(p * 1.6)
	kind = lerpf(kind, .4, smoothstep(22.0, 30.0, _land.height(p)))
	var out := IslandGround.from_places(p)
	if out < 1.2:
		kind = lerpf(.30, kind, smoothstep(.95, 1.2, out))
	return lerpf(1.0, kind, smoothstep(26.0, 46.0, in_from + 18.0 * _woods.get_noise_2dv(p * 2.0)))


func _cover_paths() -> void:  # `begin` laid them; the grass was painted over since
	for i in _cover.lines.size():
		for p in _cover.lines[i]:
			_cover.grow(p, 1.8, .22)


## Whether somewhere is in one of the walled fields, `more` metres past the walls or less.
func _in_field(p: Vector2, more: float) -> bool:
	for f: Array in GannetIsland.FIELDS:
		var q: Vector2 = (p - f[0]).rotated(-f[1]).abs()
		if q.x < f[2] * 14.0 + more and q.y < f[3] * 14.0 + more:
			return true
	return false


func _tilled(p: Vector2) -> bool:
	for t: Array in TILLED:
		var q: Vector2 = (p - t[0]).rotated(-t[1]).abs()
		if q.x < t[2].x / 2 + 1.0 and q.y < t[2].y / 2 + 1.0:
			return true
	return false


## How thick the wood is somewhere, 0 to 1.
func _thick(p: Vector2) -> float:
	if SAMPLE.has_point(p):
		var west := smoothstep(84.0, 97.0, p.y) * (1.0 - smoothstep(-13.0, -7.0, p.x))
		var east := smoothstep(126.0, 137.0, p.y) * smoothstep(8.0, 14.0, p.x)
		return clampf(maxf(west, east) * (.95 + _woods.get_noise_2dv(p) * .9), 0, 1)
	var much := _forest.get_noise_2dv(p) * 1.6 + .3 + .12 * _woods.get_noise_2dv(p * 1.5)
	much = smoothstep(.40, .74, much) * smoothstep(1.0, 1.22, IslandGround.from_places(p)) * smoothstep(24.0, 58.0, _land.shore(p))
	return much * .12 if _in_field(p, 3.0) else much


## How much the sea wind has to say there.
func _windy(p: Vector2) -> float:
	return maxf(1.0 - smoothstep(38.0, 85.0, _land.shore(p)), smoothstep(20.0, 27.0, _land.height(p)))


func _note(p: Vector2) -> void:
	_stands.get_or_add(Vector2i((p / 4.0).floor()), []).append(p)


## Metres to the nearest tree, up to 4.
func _gap(p: Vector2) -> float:
	var key := Vector2i((p / 4.0).floor())
	var least := 4.0
	for x in range(-1, 2):
		for y in range(-1, 2):
			for q: Vector2 in _stands.get(key + Vector2i(x, y), []):
				least = minf(least, p.distance_to(q))
	return least


func _free(p: Vector2, road: float, path: float) -> bool:
	return _land.shore(p) > 7.0 and _cover.path(p) > path and _level._free(p, road) and not _tilled(p) and _land.normal(p).y > .8


func _some(within := Rect2(-IslandGround.HALF, -IslandGround.HALF, IslandGround.HALF * 2, IslandGround.HALF * 2)) -> Vector2:
	return within.position + Vector2(_rng.randf(), _rng.randf()) * within.size


# --- Putting things down ---------------------------------------------------------

func _put(kind: String, xf: Transform3D) -> void:
	var p := Vector2(xf.origin.x, xf.origin.z)
	var key := [kind, Vector2i((p / Growth.CELL).floor())]
	if not _near.has(key):
		_near[key] = PackedFloat32Array()
	IslandPlants.write(_near[key], xf)
	_counts[kind] = _counts.get(kind, 0) + 1
	if Growth.KINDS[kind].get("alone", false):
		return
	key = [Growth.KINDS[kind].sheet, Vector2i((p / Growth.FAR_CELL).floor())]
	if not _far.has(key):
		_far[key] = PackedFloat32Array()
	IslandPlants.write(_far[key], xf)
	var about := Growth.far_numbers(kind)
	_far[key].append_array([about.r, about.g, about.b, about.a])


func _stand(p: Vector2, s: float, lean := 0.0) -> Transform3D:
	var turn := Basis(Vector3.UP, _rng.randf() * TAU)
	if lean > 0.0:
		turn = Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf() * lean) * turn
	return Transform3D(turn.scaled_local(Vector3(s, s * _rng.randf_range(.94, 1.06), s)), _land.on(p) - Vector3.UP * .06)


## Bent the way the wind blows.
func _leaning(p: Vector2, s: float) -> Transform3D:
	var yaw := -_wind.angle() + _rng.randf_range(-.4, .4)
	return Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3.ONE * s), _land.on(p) - Vector3.UP * .08)


func _of(kinds: Array) -> String:
	return kinds[_rng.randi() % kinds.size()]


func _tree(p: Vector2, inside: float) -> void:
	var damp := _woods.get_noise_2dv(p * .8 + Vector2(300, 0))
	var broad := _forest.get_noise_2dv(p * .45 + Vector2(900, 0))  # some woods are of broad-leaved trees
	var windy := _windy(p)
	var s := _rng.randf_range(.82, 1.12)
	var kind: String
	if windy > .25 + _rng.randf() * .6:
		kind = _of(["thorn_a", "thorn_b", "thorn_a", "thorn_b", "rowan_c"])
	elif inside < .3:  # the edges, and alone in the open
		kind = _of(["rowan_a", "rowan_b", "rowan_c", "rowan_a", "pine_b", "thorn_a"])
	elif broad > .12 and not SAMPLE.has_point(p):
		kind = _of(["rowan_a", "rowan_b", "rowan_c", "rowan_b", "rowan_a", "fir_b"])
	elif damp > .12:
		kind = _of(["fir_a", "fir_a", "fir_b", "fir_b", "fir_c", "pine_a"])
	else:
		kind = _of(["pine_a", "pine_b", "pine_c", "pine_a", "pine_c", "fir_a", "rowan_b"])
	if _rng.randf() < (.05 if inside > .3 else .03) + .05 * windy:
		kind = _of(["snag_a", "snag_b"])
	if kind.begins_with("thorn"):
		s = _rng.randf_range(.95, 1.25) * lerpf(1.0, .72, windy)
	elif windy > .3:
		s *= .74  # nothing grows tall in the salt
	var xf := _stand(p, s, .06)
	if kind.begins_with("rowan") or kind.begins_with("snag"):
		xf.origin.y -= .28 * s  # its stem ends in a point
	_put(kind, xf if not kind.begins_with("thorn") else _leaning(p, s))
	var wide := 2.4 if kind.begins_with("rowan") else 1.6 if kind[0] in ["s", "t"] else _rng.randf_range(3.2, 4.4)
	_cover.shed(p, wide if inside > .2 else 1.1)  # under a tree that stands alone the grass goes on
	_note(p)


# --- All of it ----------------------------------------------------------------------

func _plant() -> void:
	for h: Array in _level.houses:
		_cover.grow(Vector2(h[0].origin.x, h[0].origin.z), 15.0, .12)
	for room: Array in _level.rooms():
		_cover.clear(room[0], Vector2(room[1].x, room[1].z))
	_old_trees()
	# Between them, until the woods are as thick as they should be.
	for i in 60000:
		var p := _some()
		var inside := _thick(p)
		var sample := SAMPLE.has_point(p)
		if inside > .12 + _rng.randf() * .8 and _gap(p) > (lerpf(3.6, CLOSE, inside) if sample else lerpf(3.99, 3.0, inside)) and _free(p, 3.4, 1.7):
			_tree(p, inside)
	_undergrowth()
	_hedges()
	_shore()
	_litter()
	_driftwood()
	for h: Array in _level.houses:
		_by_house(h)


## The trees that the island had from the beginning keep their places.
func _old_trees() -> void:
	var rng := _level._rng  # goes on where the boulders ended
	var count := 0
	for i in TREES * 12:
		var p := Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400))
		if _forest.get_noise_2dv(p) * 1.6 + .30 < rng.randf() or _land.shore(p) < 16 or _land.normal(p).y < .82 or IslandGround.from_places(p) < 1.02 or not _level._free(p, 3.0):
			continue
		for k in 3:  # were its size and turn
			rng.randf()
		count += 1
		if count > TREES:
			return
		if _cover.path(p) < 1.6 or _tilled(p) or (_in_field(p, 1.0) and _rng.randf() < .8):
			continue
		_tree(p, _thick(p))


func _undergrowth() -> void:
	var ferns := 0
	for i in 230000:
		var p := _some()
		var inside := _thick(p)
		if inside < .04:
			continue
		var gap := _gap(p)
		var pick := _rng.randf()
		if pick < .11:
			# Bushes where light still reaches: along the edges of the wood.
			if inside < .75 and gap > 1.1 and _woods.get_noise_2dv(p * 1.3) > -.12 and _rng.randf() < .55 and _free(p, 2.2, 1.5):
				_put(_of(["bush_a", "bush_b", "bush_c"]), _stand(p, _rng.randf_range(.9, 1.5)))
				_note(p)
		elif pick < .15:
			# What will be trees one day.
			if inside > .2 and gap > 1.6 and _rng.randf() < .5 and _free(p, 3.0, 1.9):
				if _windy(p) < .3 and _rng.randf() < .7:
					_put("fir_young", _stand(p, _rng.randf_range(.32, .62), .08))
				else:
					_put(_of(["rowan_a", "rowan_b", "rowan_c"]), _stand(p, _rng.randf_range(.30, .5), .1).translated(Vector3.DOWN * .08))
				_note(p)
		elif ferns < 9000 and inside > .25 and gap > .5 and _woods.get_noise_2dv(p * 1.7) > -.12 and _free(p, 1.4, .75):
			for k in 1 + _rng.randi() % 3:
				var q := p + Vector2(_rng.randf_range(-.7, .7), _rng.randf_range(-.7, .7))
				_put("fern_b" if _rng.randf() < .35 else "fern_a", _stand(q, _rng.randf_range(.6, .85)))
				ferns += 1


## Hedges gone wild along the outside of some field walls, broken where people pass, and nettles where nobody mows.
func _hedges() -> void:
	for f: Array in GannetIsland.FIELDS:
		var right := Vector2.from_angle(f[1])
		var down := right.orthogonal() * -1
		var half := Vector2(f[2], f[3]) * 14.0
		for side in 4:
			var along := right if side < 2 else down
			var out := (down if side < 2 else right) * (1.0 if side % 2 else -1.0)
			var from: Vector2 = f[0] + out * ((half.y if side < 2 else half.x) + 1.4)
			var long := half.x if side < 2 else half.y
			var hedge: bool = _rng.randf() < .6 or f[0].distance_to(Vector2(60, 95)) < 1.0
			for i in int(long * 2 / .9):
				var p := from + along * (-long + (i + _rng.randf()) * .9) + out * _rng.randf_range(-.5, .7)
				if hedge and _woods.get_noise_2dv(p * 2.0) > -.12 and _gap(p) > 1.15 and _free(p, 2.5, 2.2):
					_put(_of(["bush_a", "bush_a", "bush_b"]), _stand(p, _rng.randf_range(1.0, 1.6)))
					_note(p)
				elif _woods.get_noise_2dv(p * 3.0 + Vector2(50, 0)) > .1 and _free(p, 1.0, .9):
					_put(_of(["weeds", "nettles", "weeds"]), _stand(p - out * .5, _rng.randf_range(.7, 1.1)))


## Low scrub that the wind has bent over, in patches behind the beach and on the bare hill.
func _shore() -> void:
	for i in 40000:
		var p := _some()
		var in_from := _land.shore(p)
		if in_from < 15.0 or _windy(p) < .3 or IslandGround.from_places(p) < 1.05 or _woods.get_noise_2dv(p * 1.9 + Vector2(0, 700)) < .18 or _gap(p) < 1.5 or not _free(p, 2.4, 1.6):
			continue
		if _rng.randf() < .22:
			_put(_of(["thorn_a", "thorn_b"]), _leaning(p, _rng.randf_range(.38, .62)))
		else:
			_put(_of(["bush_b", "bush_c", "bush_a"]), _stand(p, _rng.randf_range(.8, 1.5)))
		_note(p)


## Dead wood.
func _litter() -> void:
	var counts := {"log": 60, "log_split": 26, "stump": 62, "stump_mossy": 44, "stick": 200, "stick_thick": 110, "roots": 28}
	for kind: String in counts:
		var left: int = counts[kind]
		for i in 40000:
			if left == 0:
				break
			var p := _some()
			var small: bool = kind.begins_with("stick")
			if _thick(p) < .35 or _gap(p) < (.5 if small else 1.7) or not _free(p, 3.0, .5 if small else 2.0):
				continue
			left -= 1
			_dead(kind, p)


## Trunks and branches that the sea has thrown up, along the line of seaweed.
func _driftwood() -> void:
	var left := 46
	for i in 6000:
		var p := _some()
		var high := _land.height(p)
		if left > 0 and high > .25 and high < .8 and _land.shore(p) < 30 and _free(p, 6.0, 3.0):
			left -= 1
			_dead(["log", "stick_thick", "stick", "log_split", "stick_thick"][i % 5], p)


func _dead(kind: String, p: Vector2) -> void:
	var n := _land.normal(p)
	var yaw := _rng.randf() * TAU
	var way := Vector3(sin(yaw), 0, cos(yaw))
	way = (way - n * way.dot(n)).normalized()
	var s := _rng.randf_range(.9, 1.2)
	if not _things.has(kind):
		_things[kind] = PackedFloat32Array()
	IslandPlants.write(_things[kind], Transform3D(Basis(n.cross(way), n, way).scaled_local(Vector3.ONE * s), _land.on(p) - n * .04))
	_counts[kind] = _counts.get(kind, 0) + 1
	if kind.begins_with("stick"):
		return
	_note(p)
	for i in 2 if _land.height(p) > 1.2 else 0:
		_put("fern_a", _stand(p + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)), .7))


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
			_weed(at * Vector3(along, 0, s * (h[2] / 2 + _rng.randf_range(.22, .5))), .8)
		for i in 14:
			_weed(at * Vector3(s * (h[1] / 2 + _rng.randf_range(.22, .6)), 0, _rng.randf_range(-h[2] / 2, h[2] / 2)), .6)


func _weed(at: Vector3, plain: float) -> void:
	_put("weeds" if _rng.randf() < plain else "nettles", _stand(Vector2(at.x, at.z), _rng.randf_range(.6, 1.1)))
