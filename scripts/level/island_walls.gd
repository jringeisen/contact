class_name IslandWalls
extends RefCounted
## Field walls of stones laid without mortar, the rocks between them, fences and gates, for the part of Gannet Island that
## has its new look. How long, how high and where a wall is does not change: `stones` fills the box that stops people.

const SIZE := Vector3(4.05, 1.3, .5)
const KINDS := 4
const NEAR := 40.0

var _level: Level
var _walls := {}  ## [kind, square] -> Array of Transform3D
var _ends := []  ## of all pieces, to find where one is missing
var _rng := RandomNumberGenerator.new()
var _fate := RandomNumberGenerator.new()
var _gates := 0


func _init(level: Level) -> void:
	_level = level
	_rng.seed = 53
	_fate.seed = 54


## Whether the next piece of wall has come down.
func falls() -> bool:
	return _fate.randf() < .07


## One piece of wall that fills a box of `SIZE` with its middle at the origin of `on`.
func stones(on: Transform3D, fallen := false) -> void:
	var key := [KINDS if fallen else _rng.randi() % KINDS, Vector2i((Vector2(on.origin.x, on.origin.z) / 50.0).floor())]
	if not _walls.has(key):
		_walls[key] = []
	if _rng.randf() < .5:
		on = on * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_walls[key].append(on)
	for s: float in [-1.0, 1.0]:
		_ends.append(on * Vector3(s * 2.0, -.65, 0))


## A rock where a round one lay: `r` is how large that was, turned by `yaw`.
func rock(at: Vector2, r: float, yaw: float) -> void:
	var kind: String = ["rock_long", "rock_flat", "rock_tall"][_rng.randi() % 3]
	var own := Props.size(kind)
	var s := r * 2.0 / maxf(own.x, own.z)
	var tall := clampf(r * 1.05 / (own.y * s), .8, 1.5)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s * tall, s)), _level.land.on(at) - Vector3.UP * r * .16)
	_level.props.put(kind, xf)
	_level._shell(at).shape("hard", xf, _level.hull(kind))


func finish() -> void:
	var near := []
	var far := _far()
	for i in KINDS:
		near.append(_pile(i))
	near.append(_heap())
	for key: Array in _walls:
		for part in 3:  # near by, further away, and the shadow of the near one, for which the plain one does
			var further := part > 0
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = far if further and key[0] < KINDS else near[key[0]]
			many.instance_count = _walls[key].size()
			for i in many.instance_count:
				many.set_instance_transform(i, _walls[key][i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			node.name = "Walls"
			node.lod_bias = 100.0
			if part == 1:
				node.visibility_range_begin = NEAR
			else:
				node.visibility_range_end = NEAR
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if further else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_level.add_child(node)
	_gate(Vector2(34.0, 95.0), Vector2(38.2, 95.0))
	_fence(Vector2(21.0, 71.0), Vector2(29.0, 72.4))
	_fence(Vector2(33.0, 72.8), Vector2(45.5, 73.6))
	# Round the farmhouse, the churchyard, the lighthouse and the camp.
	for f: Array in [[Vector2(-241, 206), Vector2(-236, 190)], [Vector2(-236, 190), Vector2(-222, 186)], [Vector2(-45, 10), Vector2(-27, 9.5)], [Vector2(-21, 9.5), Vector2(-15, 10)],
			[Vector2(316, -28), Vector2(320, -44)], [Vector2(108, 132), Vector2(122, 136)], [Vector2(168, 78), Vector2(171, 94)]]:
		_fence(f[0], f[1])


## A stone: a box with its corners pushed about, shaded as if it were round.
func _stone(st: SurfaceTool, at: Vector3, size: Vector3, rng: RandomNumberGenerator, turn := Basis.IDENTITY, hidden := -1) -> void:
	var corner: Array[Vector3] = []
	for i in 8:
		var c := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		c *= Vector3(rng.randf_range(.72, 1.0), rng.randf_range(.76, 1.0), rng.randf_range(.76, 1.0))
		corner.append(c * size / 2)
	var shift := Vector2(rng.randf() * 7, rng.randf() * 7)
	const FACES := [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]
	for k in 6:
		if k == hidden:
			continue
		var f: Array = FACES[k]
		var a := corner[f[0]]
		var u := (corner[f[1]] - a).normalized()
		var n := (corner[f[2]] - a).cross(corner[f[1]] - a).normalized()
		if n.dot(a + corner[f[2]]) < 0:
			n = -n
		var v := n.cross(u)
		for i: int in ([0, 1, 2, 0, 2, 3] if (corner[f[1]] - a).cross(corner[f[2]] - a).dot(n) < 0 else [0, 2, 1, 0, 3, 2]):
			var p := corner[f[i]]
			st.set_normal((turn * (n * .55 + (p / size * 2).normalized() * .45)).normalized())
			st.set_tangent(Plane(turn * u, 1))
			st.set_uv(Vector2((p - a).dot(u), (p - a).dot(v)) * 1.6 + shift)
			st.add_vertex(at + turn * p)


## A piece of wall of some hundred stones: large ones at the foot, a row on edge along the top.
func _pile(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + kind
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := -SIZE.y / 2 - .12
	var top := SIZE.y / 2 - .19
	while y < top - .05:
		var high := lerpf(.25, .14, (y + .65) / 1.3) * rng.randf_range(.88, 1.12)
		high = minf(high, top - y)
		for side: float in [-1.0, 1.0]:
			var x := -SIZE.x / 2 - rng.randf_range(0, .1)
			while x < SIZE.x / 2 - .04:
				var long := minf(rng.randf_range(.17, .52), SIZE.x / 2 + .05 - x)
				var deep := rng.randf_range(.24, .32)
				var out := lerpf(.25, .215, (y + .65) / 1.3) + rng.randf_range(-.02, .025)
				_stone(st, Vector3(x + long / 2, y + high / 2, side * (out - deep / 2)), Vector3(long * 1.09, high * 1.13, deep), rng, Basis(Vector3.BACK, rng.randf_range(-.06, .06)), 0 if side > 0 else 1)
				x += long
		y += high
	var x := -SIZE.x / 2
	while x < SIZE.x / 2 - .03:
		var thick := minf(rng.randf_range(.09, .22), SIZE.x / 2 + .02 - x)
		var tall := rng.randf_range(.17, .27)
		_stone(st, Vector3(x + thick / 2, top + tall / 2 - .02, rng.randf_range(-.02, .02)), Vector3(thick * 1.05, tall, rng.randf_range(.38, .50)), rng, Basis(Vector3.BACK, rng.randf_range(-.22, .10)))
		x += thick
	return _done(st)


func _done(st: SurfaceTool) -> ArrayMesh:
	st.index()
	st.set_material(_level.scanned.swap(Materials.get_material("rock", Color(.46, .46, .44), 9.0)))
	return st.commit()


## A piece that has come down: its lowest stones in place, broken off in steps at both ends, and the rest beside it.
func _heap() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 950
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var x := -SIZE.x / 2
		while x < SIZE.x / 2 - .04:
			var long := minf(rng.randf_range(.22, .52), SIZE.x / 2 + .05 - x)
			var ends := smoothstep(.5, 1.0, absf(x + long / 2) / (SIZE.x / 2))
			var y := -SIZE.y / 2 - .12
			while y < lerpf(-.32, .42, ends * ends) + rng.randf_range(-.08, .08):
				var high := rng.randf_range(.17, .24)
				_stone(st, Vector3(x + long / 2, y + high / 2, side * rng.randf_range(.08, .12)), Vector3(long * 1.08, high * 1.12, .28), rng, Basis(Vector3.BACK, rng.randf_range(-.1, .1)))
				y += high
			x += long
	for i in 34:  # rolled off to one side
		var size := Vector3(rng.randf_range(.18, .42), rng.randf_range(.14, .24), rng.randf_range(.16, .30))
		var out := absf(rng.randfn(0, .38))
		var at := Vector3(clampf(rng.randfn(0, .85), -1.9, 1.9), -.60 + maxf(0.0, .24 - out * .45), .28 + out)
		_stone(st, at, size, rng, Basis(Vector3.UP, rng.randf() * PI) * Basis(Vector3.RIGHT, rng.randf_range(-.5, .5)))
	return _done(st)


## The same from further away: a box with an uneven top and a picture of such a wall on it.
func _far() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var tops := []
	for i in n + 1:
		tops.append(SIZE.y / 2 + rng.randf_range(-.07, .04))
	for i in n:
		var a := -SIZE.x / 2 + SIZE.x * i / n
		var c := a + SIZE.x / n
		for side: float in [-1.0, 1.0]:
			_quad(st, [Vector3(a, -.8, side * .25), Vector3(c, -.8, side * .25), Vector3(c, tops[i + 1], side * .2), Vector3(a, tops[i], side * .2)], Vector3(0, .15, side).normalized())
		_quad(st, [Vector3(a, tops[i], .2), Vector3(c, tops[i + 1], .2), Vector3(c, tops[i + 1], -.2), Vector3(a, tops[i], -.2)], Vector3.UP)
	for side: float in [-1.0, 1.0]:
		var x := side * SIZE.x / 2
		_quad(st, [Vector3(x, -.8, .25), Vector3(x, -.8, -.25), Vector3(x, tops[0], -.2), Vector3(x, tops[0], .2)], Vector3(side, 0, 0))
	st.index()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://textures/island/wall_far.jpg")  # a picture of the near kind: see tools/picture_wall.gd
	m.roughness = 1.0
	m.metallic_specular = .2
	m.set_meta("made_of", "stone")
	st.set_material(m)
	return st.commit()


func _quad(st: SurfaceTool, q: Array, n: Vector3) -> void:
	var turned: bool = (q[1] - q[0]).cross(q[2] - q[0]).dot(n) > 0
	for i: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
		var p: Vector3 = q[i]
		st.set_normal(n)
		st.set_tangent(Plane(1, 0, 0, 1) if absf(n.x) < .5 else Plane(0, 0, 1, 1))
		st.set_uv(Vector2((p.x if absf(n.x) < .5 else p.z) / SIZE.x + .5, .5 - (p.y / SIZE.y if absf(n.y) < .5 else .4)))
		st.add_vertex(p)


## Posts and rails from one place to another, in lengths that a car can knock over one by one.
func _fence(from: Vector2, to: Vector2) -> void:
	var n := roundi(from.distance_to(to) / 2.6)
	var old := Materials.get_material("wood", Color(.70, .68, .64), .9)
	for i in n:
		var a: Vector3 = _level.land.on(from.lerp(to, float(i) / n))
		var c: Vector3 = _level.land.on(from.lerp(to, float(i + 1) / n))
		var one := Breakable.new(_level, (a + c) / 2 + Vector3.UP * .55, Vector3(a.distance_to(c), 1.1, .12), 120.0)
		var posts := [a] if i < n - 1 else [a, c]
		for p: Vector3 in posts:
			var lean := Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0, .06))
			one.b.box(old, Transform3D(lean * Basis(Vector3.UP, _rng.randf()), p + Vector3.UP * .5), Vector3(.12, 1.25, .12), false)
		for y: float in [.42, .72, 1.0]:
			if y == .72 and _rng.randf() < .25:
				continue  # a rail is gone
			var sag := _rng.randf_range(-.03, .03)
			one.b.bar(old, a + Vector3.UP * (y + sag), c + Vector3.UP * (y - sag), .075)
		var way := (c - a).normalized()
		var side := way.cross(Vector3.UP).normalized()
		one.b.solid("wood", Transform3D(Basis(way, side.cross(way), side), (a + c) / 2 + Vector3.UP * .55), Vector3(a.distance_to(c), 1.05, .10))
		one.finish()


## A field gate that stands wide open, back against the wall beside it.
## In a gap of a field wall. Only some have kept theirs.
func gate(a: Vector2, c: Vector2) -> void:
	_gates += 1
	if _gates % 3 or a.distance_to(Vector2(36, 95)) < 8:
		return
	var old := Materials.get_material("wood", Color(.74, .72, .68), .9)
	for p: Vector2 in [a, c]:
		_level._shell(p).box(old, Transform3D(Basis(Vector3.UP, _fate.randf_range(-.1, .1)), _level.land.on(p) + Vector3.UP * .6), Vector3(.2, 1.7, .2))
	var way2 := (c - a).normalized().rotated(_fate.randf_range(1.2, 1.9) * (1.0 if _gates % 2 else -1.0))
	var from: Vector3 = _level.land.on(a + way2 * .1)
	var to: Vector3 = _level.land.on(a + way2 * 3.4)
	var way := (to - from).normalized()
	var side := way.cross(Vector3.UP).normalized()
	_leaf(Transform3D(Basis(way, side.cross(way), side), (from + to) / 2 + Vector3.UP * .66), old)


## The first one, by the path out of the woods.
func _gate(a: Vector2, c: Vector2) -> void:
	var old := Materials.get_material("wood", Color(.74, .72, .68), .9)
	for p: Vector2 in [a, c]:
		_level._shell(p).box(old, Transform3D(Basis(Vector3.UP, _rng.randf_range(-.1, .1)), _level.land.on(p) + Vector3.UP * .6), Vector3(.2, 1.7, .2))
	var on: Vector3 = _level.land.on(a) + Vector3(-1.75, .72, .42)
	var way := Vector3(_level.land.on(a + Vector2(-3.4, .4)) - _level.land.on(a + Vector2(-.1, .4))).normalized() * -1.0
	var turn := Basis(way, way.cross(Vector3.FORWARD).normalized() * -1.0, Vector3.BACK).orthonormalized()
	_leaf(Transform3D(turn, on), old)


func _leaf(at: Transform3D, old: Material) -> void:
	var one := Breakable.new(_level, at.origin, Vector3(3.3, 1.1, .1), 120.0)
	for y: float in [-.5, -.24, .02, .27, .5]:
		one.b.box(old, at * Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), Vector3(3.3, .09, .035), false)
	for x: float in [-1.6, 0.0, 1.6]:
		one.b.box(old, at * Transform3D(Basis.IDENTITY, Vector3(x, 0, .035)), Vector3(.10, 1.1, .04), false)
	one.b.box(old, at * Transform3D(Basis(Vector3.BACK, .30), Vector3(0, 0, -.035)), Vector3(3.3, .08, .03), false)
	one.b.solid("wood", at, Vector3(3.3, 1.1, .1))
	one.finish()
