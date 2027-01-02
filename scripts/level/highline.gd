extends Level
## "Highline": the lower station of a cable car, in the snow. 88 x 76 metres on three terraces,
## mirrored left to right so neither team has the better end.
##   south: the village street, y 0 (z 12..38)   middle: the station, y 3 (z -14..12)
##   north: the upper terrace with the winch house, y 6 (z -38..-14)
## Two cable cars go between a dock on the street side, level with the station, and one above
## the upper terrace. One is up when the other is down. People ride in them, or on their roofs,
## and shoot from them; their sides stop bullets up to the windows. See Carrier.

const STATION := 3.0
const UPPER := 6.0
const DOCK := 9.2  ## the floor of the upper docks
const CAR_X := 18.5
const LOW_Z := 22.0  ## where the cars stop
const HIGH_Z := -27.0
const ROPE := 4.8  ## above a car's floor
const TREES := preload("res://scripts/level/firs.gd")
const FLAKES := preload("res://scripts/view/snowfall.gdshader")
const CREAM := Color(.80, .77, .68)
const DARK_WOOD := Color(.52, .42, .36)
## Slopes and stairs, for one side: x from, x to, z and y at the foot, z and y at the head.
const SLOPES := [[26.0, 30.0, 19.0, 0.0, 12.0, 3.0], [32.0, 36.0, -7.0, 3.0, -14.0, 6.0], [8.0, 12.0, -7.0, 3.0, -14.0, 6.0], [-2.0, 2.0, 19.0, 0.0, 12.0, 3.0]]
## What has a roof, so that it does not snow there: x from, x to, z from, z to.
const ROOFS := [[-14.0, 14.0, -5.0, 8.0], [-7.0, 7.0, -31.0, -20.0], [-14.5, -5.0, 22.5, 32.5], [5.0, 14.5, 22.5, 32.5],
		[-23.5, -19.9, 19.0, 25.0], [19.9, 23.5, 19.0, 25.0], [-23.5, -19.9, -30.0, -24.0], [19.9, 23.5, -30.0, -24.0]]

var _snow: Material
var _slush: Material
var _stone: Material
var _boards: Material
var _cream: Material
var _red: Material
var _green: Material
var _hums: Array[AudioStreamPlayer3D] = []


func _init() -> void:
	half = Vector2(44, 38)
	lid = 26.0
	walk_top = 10.0
	sky = 60.0
	circle = Vector3(33, 31, 25)
	light_top = 13.0
	worn = .6
	lane = 13.0
	points = [[Vector3(-27, 0, 23), 4.2], [Vector3(0, STATION, 1.5), 5.0], [Vector3(27, 0, 23), 4.2]]


func floor_at(at: Vector3) -> float:
	var x := absf(at.x)
	for s: Array in SLOPES:
		if x > s[0] and x < s[1] and at.z < s[2] and at.z > s[4]:
			return lerpf(s[3], s[5], (s[2] - at.z) / (s[2] - s[4]))
	return UPPER if at.z < -14.0 else STATION if at.z < 12.0 else 0.0


func _build() -> void:
	_rng.seed = 7  # the same on every computer, or cover would differ between two who play together
	_snow = Materials.get_material("snow", Color.WHITE, 3.0)
	_slush = Materials.get_material("slush", Color(.92, .93, .95), 2.6)
	_stone = Materials.get_material("concrete", Color(.60, .61, .64), 3.0)
	_boards = Materials.get_material("wood", DARK_WOOD, 1.4)
	_cream = Materials.get_material("plaster", CREAM, 3.2)
	_red = Materials.get_material("paint", Color(.60, .09, .07), 2.4)
	_green = Materials.get_material("paint", Color(.13, .25, .20), 2.4)
	rock = Materials.get_material("rock", Color(.58, .66, .80), 9.0)
	b.snow = _snow
	_ground()
	_edges()
	_station()
	_winch_house()
	for side: float in [-1.0, 1.0]:
		_street(side)
		_terrace(side)
		_upper(side)
		_dock_low(side)
		_dock_high(side)
		_ropes(side)
		_house(side)
		for x: float in [41.4, 38.6]:
			for z: float in [-3.6, .2, 4.0, 7.8]:
				spawns[0 if side < 0 else 1].append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * x, STATION + .05, z)))
	_bus()
	_antenna()


func _at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


# --- Ground and edges -------------------------------------------------------------

func _ground() -> void:
	b.box(_snow, _at(0, -.5, 25), Vector3(92, 1, 30))
	for t: Array in [[-1.0, STATION], [-27.0, UPPER]]:
		var size := Vector3(92, t[1] + .5, 26)
		b.box(_stone, _at(0, t[1] / 2 - .25, t[0]), size - Vector3(0, .02, .01), false)
		b.box(_snow, _at(0, t[1] - .02, t[0]), Vector3(92, .04, 26), false)
		b.solid("hard", _at(0, t[1] / 2 - .4, t[0]), size - Vector3(0, .3, 0))
		b.solid("snow", _at(0, t[1] - .15, t[0]), Vector3(92, .3, 26))
	b.casts = false
	b.snow = null
	# Where people walk and drive.
	b.block(_slush, 0, 0, 20.6, Vector3(88, .02, 5.0), 0, false)
	b.block(_slush, 0, STATION, 10.0, Vector3(80, .02, 2.6), 0, false)
	b.block(_slush, 0, STATION, -6.4, Vector3(70, .02, 1.9), 0, false)
	b.block(_slush, 0, UPPER, -17.6, Vector3(80, .02, 2.2), 0, false)
	for side: float in [-1.0, 1.0]:
		b.block(_slush, side * 18.6, STATION, .8, Vector3(3.4, .02, 15.6), 0, false)
		b.block(_slush, side * 37.0, STATION, 0, Vector3(3.2, .02, 17.0), 0, false)
		b.block(_slush, side * 16.5, UPPER, -25.0, Vector3(2.4, .02, 12.4), 0, false)
	b.snow = _snow
	b.casts = true
	# Low walls along both drops, open at the slopes and where the docks join on.
	for side: float in [-1.0, 1.0]:
		_parapet(side, STATION, 12.0, [[2.0, 20.0], [23.4, 26.0], [30.0, 44.0]])
		_parapet(side, UPPER, -14.0, [[0.0, 8.0], [12.0, 32.0], [36.0, 44.0]])
		for s: Array in SLOPES.slice(0, 3):
			_slope(side * (s[0] + s[1]) / 2, s[1] - s[0], s[2], s[3], s[4], s[5])
	var m: Array = SLOPES[3]
	_slope(0, m[1] - m[0], m[2], m[3], m[4], m[5])


func _parapet(side: float, y: float, z: float, runs: Array) -> void:
	for r: Array in runs:
		var x: float = side * (r[0] + r[1]) / 2
		b.block(_stone, x, y, z - .15, Vector3(r[1] - r[0], .9, .3))
		b.block(_snow, x, y + .9, z - .15, Vector3(r[1] - r[0], .1, .4))


## A solid slope up from the south, with a wall at both sides.
func _slope(x: float, wide: float, z0: float, y0: float, z1: float, y1: float) -> void:
	var prism := PrismMesh.new()
	prism.left_to_right = 1.0
	prism.size = Vector3(z0 - z1, y1 - y0, wide)
	var xf := Transform3D(Basis(Vector3.UP, PI / 2), Vector3(x, (y0 + y1) / 2, (z0 + z1) / 2))
	b.mesh(_stone, prism, xf)
	b.shape("snow", xf, prism.create_convex_shape())
	b.ramp(_slush, Vector3(x, y0 + .012, z0), Vector3(x, y1 + .012, z1), wide, .03)
	for s: float in [-1.0, 1.0]:
		b.ramp(_stone, Vector3(x + s * (wide / 2 + .1), y0 + .35, z0 + .1), Vector3(x + s * (wide / 2 + .1), y1 + .35, z1), .2, .7)


func _edges() -> void:
	# North: the mountain. East and west: rock too, lower towards the valley.
	_cliff(Vector3(-46, UPPER, -38.3), Vector3(46, UPPER, -38.3), 13.0, 13.0, 1)
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * 44.3, 0, 40)
		var e := Vector3(side * 44.3, 0, -40)
		_cliff(a if side < 0 else e, e if side < 0 else a, 10.0 if side < 0 else 19.0, 19.0 if side < 0 else 10.0, 2 if side < 0 else 3)
		# The road goes on: into a tunnel that rocks have closed, or a gallery against avalanches.
		b.block(concrete, side * 43.9, 0, 20.6 - 3.2, Vector3(1.6, 5.0, .9))
		b.block(concrete, side * 43.9, 0, 20.6 + 3.2, Vector3(1.6, 5.0, .9))
		b.block(concrete, side * 43.8, 4.6, 20.6, Vector3(2.0, 1.0, 8.0))
		b.box(dark_paint, _at(side * 43.75, 2.3, 20.6), Vector3(.5, 4.6, 5.6))
		if side < 0:
			for i in 7:
				_boulder(-42.6 + _rng.randf_range(-.4, .5), 0, 18.4 + i * .75, _rng.randf_range(1.2, 2.1))
		else:
			for i in 4:
				b.block(_boards, 43.35, .4 + i * 1.05, 20.6, Vector3(.12, .8, 5.6), 0, false)
	# South: nets on steel posts at the edge of the valley.
	for i in 23:
		var x := -44.0 + i * 4.0
		b.block(rust, x, 0, half.y + .15, Vector3(.18, 3.4, .18))
		b.bar(rust, Vector3(x, 3.0, half.y + .15), Vector3(x, -.2, half.y + 2.2), .1)
	for i in 9:
		b.block(_boards, 0, .2 + i * .36, half.y + .05, Vector3(90, .2, .06), 0, false)
	b.solid("wood", _at(0, 1.7, half.y + .05), Vector3(92, 3.4, .1))
	b.box(_snow, _at(0, .05, half.y - .35), Vector3(90, .5, .9), false)


## A rough wall of rock from one place to another, seen from the right of that way. Snow lies on its ledges.
func _cliff(from: Vector3, to: Vector3, tall_from: float, tall_to: float, noise_seed: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = .09
	noise.fractal_octaves = 4
	var along := (to - from).normalized()
	var out := along.cross(Vector3.UP)  # towards the level
	var long := from.distance_to(to)
	var n := roundi(long / 1.1)
	var rows := 16
	var grid := []
	for i in n + 1:
		var column := PackedVector3Array()
		var tall := lerpf(tall_from, tall_to, float(i) / n)
		for k in rows + 1:
			var y := tall * k / rows
			var s := long * i / n
			var ledge := floorf(y / 3.1 + noise.get_noise_2d(s * .5, 40) * 1.5)
			var back := maxf(0.0, ledge) * .55 + .35 + noise.get_noise_3d(s, y * 1.4, 0) * 1.5 if k > 0 else .1
			if y < 2.4:
				back = clampf(back, -.1, .6)
			column.append(from + along * s + Vector3.UP * (y + noise.get_noise_2d(s * 2, y) * .5 * float(k > 0)) - out * back)
		column.append(column[-1] - out * 9.0 + Vector3.UP * 2.5)
		grid.append(column)
	var faces := PackedVector3Array()
	for i in n:
		for k in rows + 1:
			for t: Array in [[grid[i][k], grid[i][k + 1], grid[i + 1][k]], [grid[i + 1][k], grid[i][k + 1], grid[i + 1][k + 1]]]:
				var normal: Vector3 = -(t[1] - t[0]).cross(t[2] - t[0]).normalized()
				if normal.dot(out + Vector3.UP) < 0:
					normal = -normal
					t = [t[0], t[2], t[1]]
				var st := b._tool(_snow if normal.y > .52 else rock)
				b._lay_texture(st, normal)
				st.set_normal(normal)
				for p: Vector3 in t:
					b._corner(st, p)
				faces.append_array(PackedVector3Array(t))
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	b.shape("dirt", Transform3D.IDENTITY, s)


# --- Things to build with -----------------------------------------------------------

## Snow blown up against something, too low and soft to be cover.
func _drift(x: float, y: float, z: float, long: float, wide: float, tall: float, yaw := 0.0) -> void:
	var ball := SphereMesh.new()
	ball.radius = .5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	b.casts = false
	b.mesh(_snow, ball, _at(x, y - .02, z, yaw).scaled_local(Vector3(long, tall * 2, wide)))
	b.casts = true


## A heap of ploughed snow, high enough to hide behind.
func _bank(x: float, y: float, z: float, size: Vector3) -> void:
	var ball := SphereMesh.new()
	ball.radius = .5
	ball.height = 1.0
	ball.radial_segments = 14
	ball.rings = 8
	for i in 3:
		var fat := _rng.randf_range(1.15, 1.3)
		b.mesh(_snow, ball, _at(x + _rng.randf_range(-.12, .12), y, z + (i - 1) * size.z * .2, _rng.randf_range(-.12, .12)).scaled_local(Vector3(size.x * fat, size.y * _rng.randf_range(1.85, 2.05), size.z * .8)))
	var s := ConvexPolygonShape3D.new()
	var foot := size / 2
	s.points = [Vector3(-foot.x, 0, -foot.z), Vector3(foot.x, 0, -foot.z), Vector3(-foot.x, 0, foot.z), Vector3(foot.x, 0, foot.z),
			Vector3(-foot.x * .5, size.y * .8, -foot.z * .9), Vector3(foot.x * .5, size.y * .8, -foot.z * .9),
			Vector3(-foot.x * .5, size.y * .8, foot.z * .9), Vector3(foot.x * .5, size.y * .8, foot.z * .9)]
	b.shape("snow", _at(x, y, z), s)


func _boulder(x: float, y: float, z: float, wide: float) -> void:
	var size := Props.size("boulder")
	var by := wide / maxf(size.x, size.z)
	var xf := _at(x, y - .1, z, x * 1.7 + z)
	props.put("boulder", xf.scaled_local(Vector3.ONE * by))
	b.solid("dirt", xf.translated_local(Vector3.UP * size.y * by * .42), size * by * Vector3(.8, .84, .8))


## A roof with its ridge along x (or z), and gables of `mat` under its ends.
func _gable(mat: Material, x0: float, x1: float, z0: float, z1: float, y: float, rise: float, along_z := false) -> void:
	const OVER := .5
	var xf := _at((x0 + x1) / 2, y, (z0 + z1) / 2, PI / 2 if along_z else 0.0)
	var long := z1 - z0 if along_z else x1 - x0
	var deep := x1 - x0 if along_z else z1 - z0
	var fall := rise / (deep / 2)
	for s: float in [-1.0, 1.0]:
		var ridge := xf * Vector3(0, rise + .3, 0)
		var eave := xf * Vector3(0, .3 - fall * OVER, s * (deep / 2 + OVER))
		b.snow = null
		b.ramp(_boards, eave, ridge, long + OVER * 2, .16)
		b.snow = _snow
		b.casts = false
		b.ramp(_snow, eave + Vector3.UP * .18, ridge + Vector3.UP * .18, long + OVER * 2 - .1, .18)
		b.casts = true
		for k in floori(long / 2.4) + 1:  # rafters
			var at := -long / 2 + .25 + k * (long - .5) / floorf(long / 2.4)
			b.bar(_boards, xf * Vector3(at, .02, s * deep / 2), xf * Vector3(at, rise + .02, 0), .16)
		var prism := PrismMesh.new()
		prism.size = Vector3(deep, rise + .12, .3)
		var end := xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(s * (long / 2 - .02), (rise + .12) / 2, 0))
		b.mesh(mat, prism, end)
		b.shape("wood", end, prism.create_convex_shape())
	for k in floori(long / 4.8) + 1:
		var at := -long / 2 + .25 + k * (long - .5) / floorf(long / 4.8)
		b.bar(_boards, xf * Vector3(at, .06, -deep / 2), xf * Vector3(at, .06, deep / 2), .2)


## A frame round an opening in a wall, for looks. `flat` is the way the wall runs.
func _frame(at: Vector3, wide: float, tall: float, along_x: bool, mat: Material) -> void:
	b.casts = false
	var turn := 0.0 if along_x else PI / 2
	var xf := _at(at.x, at.y, at.z, turn)
	for s: float in [-1.0, 1.0]:
		b.box(mat, xf * _at(s * (wide / 2 + .06), tall / 2, 0), Vector3(.14, tall + .1, .42), false)
	b.box(mat, xf * _at(0, tall + .07, 0), Vector3(wide + .3, .14, .42), false)
	b.casts = true


## A closed window on a solid house: glass, frame, sill and shutters.
func _window(at: Vector3, out: Vector3, wide := 1.1, tall := 1.3) -> void:
	b.casts = false
	var xf := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), at)
	b.box(glass, xf * _at(0, 0, .02), Vector3(wide, tall, .06), false)
	for s: float in [-1.0, 1.0]:
		b.box(_white(), xf * _at(s * wide / 2, 0, .04), Vector3(.1, tall + .1, .1), false)
		b.box(_white(), xf * _at(0, s * tall / 2, .04), Vector3(wide + .1, .1, .1), false)
		b.box(_green, xf * _at(s * (wide / 2 + .34), 0, .04), Vector3(.52, tall, .06), false)
	b.box(_white(), xf * _at(0, 0, .05), Vector3(.06, tall, .06), false)
	b.box(_boards, xf * _at(0, -tall / 2 - .1, .1), Vector3(wide + .3, .1, .26), false)
	b.casts = true


func _white() -> Material:
	return Materials.get_material("paint", Color(.72, .72, .70), 2.4)


## A house that cannot be entered.
func _closed_house(x0: float, x1: float, z0: float, z1: float, y: float, tall: float, foot: Material, upper: Material, windows := true) -> void:
	var mid := Vector3((x0 + x1) / 2, y, (z0 + z1) / 2)
	b.block(foot, mid.x, y, mid.z, Vector3(x1 - x0, 1.1, z1 - z0))
	b.block(upper, mid.x, y + 1.1, mid.z, Vector3(x1 - x0 - .06, tall - 1.1, z1 - z0 - .06))
	_gable(upper, x0, x1, z0, z1, y + tall, 1.5, z1 - z0 > x1 - x0)
	for s: float in [-1.0, 1.0]:
		_drift(mid.x, y, mid.z + s * (z1 - z0) / 2, x1 - x0, .9, .22)
	if not windows:
		return
	for row in floori((tall - .4) / 2.5):
		var h := y + 1.75 + row * 2.5
		for s: float in [-1.0, 1.0]:
			for k: float in [-.27, .27]:
				_window(Vector3(mid.x + k * (x1 - x0), h, mid.z + s * ((z1 - z0) / 2 - .03)), Vector3(0, 0, s))
				_window(Vector3(mid.x + s * ((x1 - x0) / 2 - .03), h, mid.z + k * (z1 - z0)), Vector3(s, 0, 0))


## The pattern of Kingpost: steps from the lower end to the upper one, along z.
func _stairs(low: Vector3, high: Vector3, wide: float) -> void:
	b.ramp(steel, low, high, wide, .12, false)
	var n := roundi((high.y - low.y) / .2)
	var tread := absf(high.z - low.z) / n
	b.casts = false
	for i in n:
		var k := (i + .5) / n
		b.block(steel, low.x, lerpf(low.y, high.y, k) - .02, lerpf(low.z, high.z, k), Vector3(wide, .05, tread * .92), 0, false)
	b.casts = true
	for s: float in [-.5, .5]:
		var x := Vector3(s * (wide + .08), 0, 0)
		b.bar(steel, low + x + Vector3.UP * -.1, high + x + Vector3.UP * -.1, .16)
		b.bar(yellow, low + x + Vector3.UP * .9, high + x + Vector3.UP * .9, .06)
		for i in 5:
			var foot := (low + x).lerp(high + x, i / 4.0)
			b.bar(yellow, foot + Vector3.UP * -.05, foot + Vector3.UP * .92 + Vector3(.001, 0, 0), .05)


func _ladder(foot: Vector3, top: float, out: Vector3) -> void:
	ladders.append(Ladder.new(foot, top, out))
	var side := out.cross(Vector3.UP)
	var rungs := foot - out * Ladder.GAP
	for s: float in [-.26, .26]:
		var x := rungs + side * s
		b.box(steel, _at(x.x, (foot.y + top + 1.0) / 2, x.z), Vector3(.06, top + 1.0 - foot.y, .06), false)
	var y := foot.y + Ladder.RUNG
	b.casts = false
	while y < top - .05:
		var p := Vector3(rungs.x, y, rungs.z)
		b.bar(steel, p - side * .26, p + side * .26, .035)
		y += Ladder.RUNG
	b.casts = true


# --- The cable cars -----------------------------------------------------------------

## The way of a car's floor from the lower dock (0) to the upper one (1).
func _way(k: float) -> Vector2:
	return Vector2(lerpf(LOW_Z, HIGH_Z, k), STATION + (DOCK - STATION) * k * (2.0 - k))


## A car, its floor in the middle of the origin. The same for the old one in the hall.
func _draw_car(to: LevelBuilder, base: Transform3D, paint: Material, trim: Material) -> void:
	var put := func(mat: Material, x: float, y: float, z: float, size: Vector3) -> void:
		to.box(mat, base * _at(x, y, z), size, false)
	put.call(dark_paint, 0, -.08, 0, Vector3(2.56, .16, 5.16))
	put.call(steel, 0, .005, 0, Vector3(2.4, .02, 5.0))
	put.call(paint, 0, 2.38, 0, Vector3(2.64, .14, 5.24))
	put.call(trim, 0, 2.28, 0, Vector3(2.66, .08, 5.26))
	for s: float in [-1.0, 1.0]:
		put.call(paint, 0, .5, s * 2.55, Vector3(2.6, 1.0, .08))
		put.call(trim, 0, .8, s * 2.555, Vector3(2.62, .16, .09))
		put.call(dark_paint, 0, 1.02, s * 2.55, Vector3(2.6, .06, .12))
		put.call(dark_paint, 0, 1.64, s * 2.55, Vector3(.06, 1.24, .06))
		for e: float in [-1.0, 1.0]:
			put.call(paint, s * 1.26, .5, e * 1.69, Vector3(.08, 1.0, 1.78))
			put.call(trim, s * 1.265, .8, e * 1.69, Vector3(.09, .16, 1.79))
			put.call(dark_paint, s * 1.26, 1.02, e * 1.69, Vector3(.12, .06, 1.78))
			put.call(paint, s * 1.25, 1.64, e * 2.54, Vector3(.13, 1.3, .13))
			put.call(paint, s * 1.25, 1.2, e * .81, Vector3(.1, 2.3, .1))
			put.call(paint, s * 1.32, 1.15, e * 1.62, Vector3(.05, 2.1, .1))  # the door, slid back
	put.call(steel, 0, 2.05, 0, Vector3(.05, .05, 4.9))  # to hold on to


func _carriers() -> void:
	for side: float in [-1.0, 1.0]:
		var c := Carrier.new()
		c.from = Vector3(side * CAR_X, STATION, LOW_Z)
		c.to = Vector3(side * CAR_X, DOCK, HIGH_Z)
		c.bow = (DOCK - STATION) / 4.0
		c.travel = 14.0
		c.rest = 8.0
		c.ahead = 0.0 if side < 0 else c.travel + c.rest
		c.size = Vector2(2.6, 5.2)
		c.room = [AABB(Vector3(-1.32, -.2, -2.62), Vector3(2.64, 4.4, 5.24))]
		c.decks = [Vector3(side * 21.2, STATION, LOW_Z), Vector3(side * 21.2, DOCK, HIGH_Z)]
		c.seats = [Vector3(.55, 0, 1.6), Vector3(-.55, 0, -1.6), Vector3(-.55, 0, 1.6), Vector3(.55, 0, -1.6)]
		var body := StaticBody3D.new()
		body.collision_layer = Soldier.LAYER_WORLD
		body.collision_mask = 0
		body.set_meta("surface", "metal")
		body.set_meta("moves", true)
		body.name = "Car"
		var put := func(x: float, y: float, z: float, size: Vector3) -> void:
			var s := BoxShape3D.new()
			s.size = size
			var shape := CollisionShape3D.new()
			shape.shape = s
			shape.position = Vector3(x, y, z)
			body.add_child(shape)
		put.call(0, -.1, 0, Vector3(2.6, .2, 5.2))
		put.call(0, 2.37, 0, Vector3(2.64, .18, 5.24))
		for s: float in [-1.0, 1.0]:
			put.call(0, .52, s * 2.55, Vector3(2.6, 1.05, .1))
			for e: float in [-1.0, 1.0]:
				put.call(s * 1.26, .52, e * 1.7, Vector3(.1, 1.05, 1.8))
				put.call(s * 1.25, 1.64, e * 2.54, Vector3(.12, 1.3, .12))
		add_child(body)
		c.body = body.get_rid()
		c.view = Node3D.new()
		c.view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(c.view)
		var car := LevelBuilder.new(c.view)
		car.scanned = scanned
		car.snow = null
		_draw_car(car, Transform3D.IDENTITY, _red, _white())
		car.box(_snow, _at(0, 2.5, 0), Vector3(2.5, .12, 5.1), false)
		for z: float in [-.7, .7]:
			car.bar(dark_paint, Vector3(0, 2.45, z), Vector3(0, 4.35, z * .35), .12)
		car.box(dark_paint, _at(0, 4.4, 0), Vector3(.16, .2, 1.7), false)
		for z: float in [-.7, -.3, .3, .7]:
			car.cylinder(steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, ROPE - .14, z)), .14, .1, false, 12)
		car.finish()
		for mi: MeshInstance3D in c.view.get_children():
			mi.add_to_group("overlay")  # marks would stay behind in the air
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var hum := AudioStreamPlayer3D.new()
		var loop: AudioStreamWAV = load("res://audio/cable.wav").duplicate()
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		hum.stream = loop
		hum.position.y = ROPE - .5
		hum.unit_size = 5.0
		hum.max_distance = 45.0
		hum.volume_db = -80.0
		c.view.add_child(hum)
		hum.play()
		_hums.append(hum)
		carriers.append(c)


## The ropes, the wheels at both ends and the two pylons between.
func _ropes(side: float) -> void:
	var x := side * CAR_X
	var line := PackedVector3Array([Vector3(x, STATION + ROPE, 28.0)])
	for i in 15:
		var p := _way(i / 14.0)
		line.append(Vector3(x, p.y + ROPE, p.x))
	line.append(Vector3(x, DOCK + ROPE, -33.0))
	b.casts = false
	b.snow = null
	for i in line.size() - 1:
		b.bar(dark_paint, line[i], line[i + 1], .06)
		b.bar(dark_paint, line[i] + Vector3(0, -.32, 0), line[i + 1] + Vector3(0, -.32, 0), .03)
	b.casts = true
	for end: Array in [[28.0, 0.0, STATION], [-33.0, UPPER, DOCK]]:
		var z: float = end[0]
		var top: float = end[2] + ROPE
		b.cylinder(_red, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, top - .95, z)), .95, .16, false, 28)
		b.cylinder(dark_paint, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, top - .95, z)), .25, .5, false, 14)
		for s: float in [-.5, .5]:
			b.block(_green, x + s, end[1], z, Vector3(.24, top - end[1] - .6, .34))
			b.bar(_green, Vector3(x + s, end[1], z + signf(z) * 2.4), Vector3(x + s, top - 1.2, z), .2)
		b.block(_green, x, top - .6, z, Vector3(1.5, .2, .5), 0, false)
	b.snow = _snow
	for z: float in [11.3, -13.0]:
		var k := (LOW_Z - z) / (LOW_Z - HIGH_Z)
		var high := _way(k).y + ROPE
		var px := side * 16.0
		b.block(concrete, px, STATION, z, Vector3(1.1, .5, 1.1))
		b.block(_green, px, STATION + .5, z, Vector3(.6, high - STATION + .6, .6))
		b.bar(_green, Vector3(px, high + .7, z), Vector3(x + side * .4, high + .7, z), .34)
		b.bar(_green, Vector3(px, high - 1.2, z), Vector3(x - side * .9, high + .6, z), .2)
		b.block(dark_paint, x, high + .08, z, Vector3(.2, .5, 2.6), 0, false)


## Where one gets on at the station's end: a deck over the street, level with the terrace.
func _dock_low(side: float) -> void:
	var y := STATION
	b.snow = null
	b.box(_boards, _at(side * 21.7, y - .1, 18.5), Vector3(3.4, .2, 13.0))
	b.snow = _snow
	b.box(_snow, _at(side * 21.7, y + .005, 15.4), Vector3(3.3, .02, 6.8), false)
	for z: float in [14.0, 19.0, 24.6]:
		for x: float in [20.3, 23.1]:
			b.block(_green, side * x, 0, z, Vector3(.22, y - .2, .22))
	for x: float in [20.2, 23.2]:
		b.bar(_green, Vector3(side * x, y - .32, 12.0), Vector3(side * x, y - .32, 25.0), .24)
	_rail(side, 23.35, y, 12.1, 25.0)
	_rail(side, 20.05, y, 12.1, 21.0)
	_rail(side, 20.05, y, 23.0, 25.0)
	_stairs(Vector3(side * 21.7, 0, 32.0), Vector3(side * 21.7, y, 25.0), 2.2)
	_railing(Vector3(side * 20.05, y, 25.0), Vector3(side * 20.5, y, 25.0))
	_railing(Vector3(side * 22.9, y, 25.0), Vector3(side * 23.35, y, 25.0))
	_canopy(side, y, 19.0, 25.0)


func _dock_high(side: float) -> void:
	var y := DOCK
	b.snow = null
	b.box(_boards, _at(side * 21.7, y - .1, -27.0), Vector3(3.4, .2, 6.0))
	b.snow = _snow
	for z: float in [-29.7, -24.4]:
		for x: float in [20.3, 23.1]:
			b.block(_green, side * x, UPPER, z, Vector3(.24, y - UPPER - .2, .24))
	for x: float in [20.2, 23.2]:
		b.bar(_green, Vector3(side * x, y - .32, -30.0), Vector3(side * x, y - .32, -24.0), .24)
	b.bar(_green, Vector3(side * 20.3, UPPER + .1, -29.7), Vector3(side * 23.1, y - .4, -29.7), .12)
	_rail(side, 23.35, y, -30.0, -29.45)
	_rail(side, 23.35, y, -28.55, -24.0)
	_rail(side, 20.05, y, -30.0, -28.0)
	_rail(side, 20.05, y, -26.0, -24.0)
	_railing(Vector3(side * 20.05, y, -30.0), Vector3(side * 23.35, y, -30.0))
	_railing(Vector3(side * 20.05, y, -24.0), Vector3(side * 20.5, y, -24.0))
	_railing(Vector3(side * 22.9, y, -24.0), Vector3(side * 23.35, y, -24.0))
	_ladder(Vector3(side * (23.4 + Ladder.GAP), UPPER, -29.0), y, Vector3(side, 0, 0))
	_stairs(Vector3(side * 21.7, UPPER, -17.0), Vector3(side * 21.7, y, -24.0), 2.2)
	_canopy(side, y, -30.0, -24.0)
	# Boards on the outer rail, so that who waits is not wholly in the open.
	b.box(_boards, _at(side * 23.38, y + .48, -26.2), Vector3(.05, .9, 4.2))


func _rail(side: float, x: float, y: float, z0: float, z1: float) -> void:
	_railing(Vector3(side * x, y, z0), Vector3(side * x, y, z1))


func _canopy(side: float, y: float, z0: float, z1: float) -> void:
	for z: float in [z0 + .2, z1 - .2]:
		b.block(_green, side * 23.35, y, z, Vector3(.16, 2.9, .16))
		b.bar(_green, Vector3(side * 23.35, y + 2.2, z), Vector3(side * 21.0, y + 2.95, z), .12)
	b.box(roof, _at(side * 21.75, y + 2.98, (z0 + z1) / 2), Vector3(3.5, .1, z1 - z0))
	b.box(_snow, _at(side * 21.75, y + 3.12, (z0 + z1) / 2), Vector3(3.4, .2, z1 - z0 - .1), false)
	b.casts = false
	_window_sign(side * 21.75, y + 2.7, z1 + .02)
	b.casts = true


func _window_sign(x: float, y: float, z: float) -> void:
	b.box(_red, _at(x, y, z), Vector3(2.4, .36, .06), false)
	b.box(_white(), _at(x, y, z + .035), Vector3(2.2, .05, .01), false)


func show_carriers(tick: float) -> void:
	super.show_carriers(tick)
	for i in _hums.size():
		var share := carriers[i].speed(tick).length() / 4.4
		_hums[i].volume_db = linear_to_db(maxf(.0001, share)) - 12.0
		_hums[i].pitch_scale = .7 + .3 * clampf(share, 0.0, 1.0)


## The wind up here, over what is heard in every level.
func _wind() -> void:
	var loop: AudioStreamWAV = load("res://audio/ambience.wav").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(loop.get_length() * loop.mix_rate)
	var wind := AudioStreamPlayer.new()
	wind.stream = loop
	wind.pitch_scale = .72
	wind.volume_db = -15.0
	add_child(wind)
	wind.play(5.0)


# --- Middle: the station --------------------------------------------------------------

func _station() -> void:
	const Y := STATION
	const H := 4.0
	b.snow = null
	b.block(dark_concrete, 0, Y, 1.5, Vector3(27.6, .03, 12.6), 0, false)
	# A stone foot with boards above it, as the houses here have.
	for z: float in [-5.0, 8.0]:
		var doors := [[6.0, 9.0, 0, 2.6], [19.0, 22.0, 0, 2.6]]
		if z > 0:
			doors.append([11.5, 16.5, 1.05, 2.6])
		b.wall(_cream, Vector3(-14, Y, z), Vector3(14, Y, z), H, .34, doors + ([[1.6, 3.4, 1.2, 2.5], [24.6, 26.4, 1.2, 2.5]] if z < 0 else []))
		for x: float in [-6.5, 6.5]:
			_frame(Vector3(x, Y, z), 3.0, 2.6, true, _boards)
		for x: float in [-12.6, -3.0, 3.0, 12.6]:
			b.block(_boards, x, Y, z, Vector3(.3, H, .42), 0, false)
	for x: float in [-14.0, 14.0]:
		b.wall(_cream, Vector3(x, Y, -5), Vector3(x, Y, 8), H, .34, [[5.0, 8.0, 0, 2.6], [9.6, 11.6, 1.05, 2.4]])
		_frame(Vector3(x, Y, 1.5), 3.0, 2.6, false, _boards)
	b.snow = _snow
	_gable(_boards, -14, 14, -5, 8, Y + H, 2.2)
	b.box(_red, _at(0, Y + 3.3, 8.22), Vector3(7.0, .8, .08), false)
	b.box(_white(), _at(0, Y + 3.3, 8.27), Vector3(6.7, .06, .02), false)
	b.snow = null
	# The car that was taken out of service, on its stand.
	b.block(dark_concrete, 0, Y, 1.4, Vector3(2.0, .45, 4.4))
	_draw_car(b, _at(0, Y + .62, 1.4), _green, _white())
	b.solid("metal", _at(0, Y + 1.0, 1.4), Vector3(2.64, 1.5, 5.24))
	b.solid("metal", _at(0, Y + 3.0, 1.4), Vector3(2.64, .2, 5.24))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.solid("metal", _at(x * 1.25, Y + 2.3, 1.4 + z * 2.54), Vector3(.12, 1.3, .12))
	for side: float in [-1.0, 1.0]:
		# Turnstiles and the counters beside them.
		for i in 3:
			b.block(dark_paint, side * (6.9 + i * 1.1), Y, 4.0, Vector3(.3, 1.05, .8))
			b.bar(steel, Vector3(side * (6.9 + i * 1.1), Y + .8, 4.0), Vector3(side * (7.6 + i * 1.1), Y + .7, 4.0), .05)
		b.block(_boards, side * 11.6, Y, -2.2, Vector3(.8, 1.1, 3.2))
		_thing("bench", side * 4.6, Y, -4.3, 0, "wood")
		_thing("bench", side * 11.0, Y, 7.2, 180, "wood")
		_thing("metal_rack", side * 13.4, Y, 5.6, -90 * side, "metal")
		_thing("bin", side * 4.0, Y, 7.3, 0, "metal")
		_thing("cabinet", side * 13.5, Y, -3.9, -90 * side, "metal")
		_thing("cupboard", side * 9.9, Y, -4.45, 0, "wood")
	b.snow = _snow
	# Behind the hall: the emergency generator, under a sheet of snow.
	b.block(_green, 0, Y, -10.0, Vector3(2.8, 2.1, 3.6))
	b.block(dark_paint, 0, Y, -10.0, Vector3(3.0, .18, 3.9))
	b.cylinder(rust, _at(.9, Y + 2.5, -11.2), .1, .9, false, 10)
	b.block(_snow, 0, Y + 2.1, -10.0, Vector3(2.7, .16, 3.5), 0, false)
	for i in 5:
		b.block(dark_paint, 1.41, Y + .5 + i * .24, -10.2, Vector3(.04, .1, 2.0), 0, false)
		b.block(dark_paint, -1.41, Y + .5 + i * .24, -10.2, Vector3(.04, .1, 2.0), 0, false)
	for x: float in [-10.6, 10.6]:
		_drift(x, Y, 8.3, 5.4, 1.1, .3)
		_drift(x * .3, Y, -5.3, 5.0, 1.0, .28)


# --- North: the winch house -------------------------------------------------------------

func _winch_house() -> void:
	const Y := UPPER
	const H := 3.4
	b.snow = null
	b.block(dark_concrete, 0, Y, -25.5, Vector3(13.6, .03, 10.6), 0, false)
	b.wall(_stone, Vector3(-7, Y, -20), Vector3(7, Y, -20), H, .34, [[6.0, 8.0, 0, 2.4], [1.8, 3.8, 1.1, 2.3], [10.2, 12.2, 1.1, 2.3]])
	b.wall(_stone, Vector3(-7, Y, -31), Vector3(7, Y, -31), H, .34, [[5.0, 9.0, 1.1, 2.4]])
	for x: float in [-7.0, 7.0]:
		b.wall(_stone, Vector3(x, Y, -31), Vector3(x, Y, -20), H, .34, [[4.5, 6.5, 0, 2.4]])
		_frame(Vector3(x, Y, -25.5), 2.0, 2.4, false, _boards)
	_frame(Vector3(0, Y, -20), 2.0, 2.4, true, _boards)
	b.snow = _snow
	_gable(_boards, -7, 7, -31, -20, Y + H, 1.9)
	b.snow = null
	# The winch: a drum of rope between two stands, its motor behind.
	b.block(dark_concrete, 0, Y, -25.5, Vector3(3.0, .4, 4.0))
	b.cylinder(steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, Y + 1.35, -24.9)), .85, 1.7, false, 24)
	for s: float in [-1.0, 1.0]:
		b.cylinder(_red, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * .95, Y + 1.35, -24.9)), 1.05, .14, false, 28)
		b.block(_green, s * 1.25, Y + .4, -24.9, Vector3(.3, 1.2, 1.2), 0, false)
	b.block(_green, 0, Y + .4, -26.7, Vector3(1.6, 1.3, 1.4), 0, false)
	b.solid("metal", _at(0, Y + 1.2, -25.5), Vector3(3.0, 2.4, 4.0))
	for side: float in [-1.0, 1.0]:
		_thing("tool_chest", side * 5.6, Y, -30.4, 0, "metal")
		_thing("cabinet", side * 6.5, Y, -22.0, -90 * side, "metal")
		_thing("drum", side * 6.3, Y, -29.6, 0, "metal")
		_crate(side * 4.6, Y, -21.2, 1.0, .1 * side)
	b.snow = _snow


# --- Either side ------------------------------------------------------------------------

func _street(side: float) -> void:
	# The inn, west, and the chapel, east, of one plan.
	var x0 := minf(side * 5, side * 14.5)
	var x1 := maxf(side * 5, side * 14.5)
	var mat := _cream if side < 0 else _stone
	const H := 3.3
	b.snow = null
	b.block(wood if side < 0 else dark_concrete, side * 9.75, 0, 27.5, Vector3(9.2, .03, 9.7), 0, false)
	var door := 5.5 if side > 0 else 2.0
	var pane := 3.0 if side > 0 else 3.5
	b.wall(mat, Vector3(x0, 0, 22.5), Vector3(x1, 0, 22.5), H, .34, [[door, door + 2.0, 0, 2.4]])
	b.wall(mat, Vector3(x0, 0, 32.5), Vector3(x1, 0, 32.5), H, .34, [[pane, pane + 3.0, 1.05, 2.4]])
	for x: float in [5.0, 14.5]:
		b.wall(mat, Vector3(side * x, 0, 22.5), Vector3(side * x, 0, 32.5), H, .34, [[4.5, 6.5, 0, 2.4]])
		_frame(Vector3(side * x, 0, 28.0), 2.0, 2.4, false, _boards)
	_frame(Vector3(side * 11.5, 0, 22.5), 2.0, 2.4, true, _boards)
	b.snow = _snow
	_gable(_boards if side < 0 else mat, x0, x1, 22.5, 32.5, H, 2.4, true)
	b.snow = null
	if side < 0:  # a bar, tables
		b.block(_boards, -8.2, 0, 24.4, Vector3(3.6, 1.1, .7))
		_thing("shelves", -8.2, 0, 23.0, 0, "wood")
		_thing("table", -9.8, 0, 30.6, 10, "wood")
		_thing("stool", -11.0, 0, 30.4, 40, "wood")
		_thing("stool", -8.6, 0, 31.0, 0, "wood")
		_thing("cupboard", -13.9, 0, 31.2, 90, "wood")
	else:  # an altar and pews, that give the same cover
		b.block(_boards, 8.2, 0, 24.4, Vector3(3.6, 1.1, .7))
		b.block(_boards, 8.2, 0, 22.9, Vector3(.16, 2.6, .12), 0, false)
		b.block(_boards, 8.2, 1.7, 22.9, Vector3(1.2, .16, .12), 0, false)
		_thing("bench", 9.8, 0, 30.6, 0, "wood")
		_thing("bench", 9.8, 0, 31.6, 0, "wood")
		_thing("cupboard", 13.9, 0, 31.2, -90, "wood")
	b.snow = _snow
	if side > 0:  # its bell
		b.block(_stone, 9.75, 5.2, 23.6, Vector3(1.8, 2.6, 1.8))
		b.block(dark_paint, 9.75, 6.3, 22.68, Vector3(.8, 1.1, .06), 0, false)
		for s: float in [-1.0, 1.0]:
			b.ramp(_snow, Vector3(9.75 + s * 1.15, 7.7, 23.6), Vector3(9.75, 9.4, 23.6), 2.3, .14)
	else:
		b.block(_stone, -9.0, 4.4, 30.6, Vector3(.9, 2.3, .9))
	for z: float in [24.4, 30.6]:
		_drift(side * 4.7, 0, z, 1.0, 3.6, .3)
		_drift(side * 14.8, 0, z, 1.0, 3.4, .28)
	# Cover on the street.
	_truck(side * 13.4, 0, 16.0, 0, _green)
	b.block(_stone, side * 6.8, 0, 18.0, Vector3(1.5, 2.2, 1.9))
	_small_roof(side * 6.8, 2.2, 18.0, 2.0, 2.3)
	b.block(_stone, side * 3.8, 0, 20.5, Vector3(.6, 1.0, 3.0))
	b.block(_snow, side * 3.8, 1.0, 20.5, Vector3(.7, .12, 3.1))
	_logs(side * 17.0, 0, 35.6, 4.0)
	b.block(_stone, side * 27.0, 0, 23.0, Vector3(2.2, 1.0, .5))
	b.block(_snow, side * 27.0, 1.0, 23.0, Vector3(2.3, .1, .6))
	_crate(side * 37.0, 0, 16.6, 1.5, .1 * side)
	_crate(side * 37.2, 0, 17.95, 1.0, .3)
	_crate(side * 36.9, 1.5, 16.6, .9, .4)
	_wreck("jeep", _at(side * 33.0, 0, 22.4, PI / 2 + .2 * side))
	_barrier(side * 25.0, 35.0, PI / 2)
	_bank(side * 40.4, 0, 27.4, Vector3(2.0, 2.0, 4.4))
	_bank(side * 24.6, 0, 30.2, Vector3(1.8, 1.9, 3.6))
	_drift(side * 31.0, 0, 12.3, 1.6, 1.2, .3)
	_drift(side * 38.5, 0, 12.3, 9.0, 1.5, .4)
	_drift(side * 8.0, 0, 12.3, 9.0, 1.4, .4)
	_tyres(side * 38.6, 14.0, 4)
	_drum(side * 24.4, 13.0, yellow)
	_drum(side * 25.1, 13.3, dark_paint)


func _house(side: float) -> void:
	_closed_house(minf(side * 31, side * 37), maxf(side * 31, side * 37), 26.0, 33.0, 0, 4.6, _stone, _boards)


## A crate with snow on it, unless it stands in a room.
func _crate(x: float, y: float, z: float, s: float, yaw: float) -> void:
	super._crate(x, y, z, s, yaw)
	if b.snow:
		b.box(_snow, _at(x, y + s + .02, z, yaw), Vector3(s * .94, .07, s * .94), false)


func _small_roof(x: float, y: float, z: float, wide: float, deep: float) -> void:
	for s: float in [-1.0, 1.0]:
		b.ramp(_snow, Vector3(x + s * wide * .56, y - .05, z), Vector3(x, y + .75, z), deep, .16)


func _logs(x: float, y: float, z: float, long: float) -> void:
	b.casts = false
	for row in 4:
		for i in 4 - row / 2:
			b.cylinder(_boards, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x + (i - (3 - row / 2) / 2.0) * .5, y + .25 + row * .47, z + _rng.randf_range(-.1, .1))), .25, long, false, 12)
	b.casts = true
	b.solid("wood", _at(x, y + 1.0, z), Vector3(2.0, 2.0, long))
	b.shade(_boards, _at(x, y + 1.0, z), Vector3(1.8, 1.9, long - .1))
	b.box(_snow, _at(x, y + 2.03, z), Vector3(1.5, .16, long - .2), false)


## A lorry with a covered bed, along z.
func _truck(x: float, y: float, z: float, yaw: float, paint: Material) -> void:
	var base := _at(x, y, z, yaw)
	b.snow = null
	for dz: float in [-2.1, 1.2, 2.2]:
		for dx: float in [-.95, .95]:
			b.cylinder(dark_paint, base * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(dx, .48, dz)), .48, .34, false, 16)
	b.box(dark_paint, base * _at(0, .75, .2), Vector3(1.5, .35, 5.6), false)
	b.snow = _snow
	b.box(paint, base * _at(0, 1.55, -2.15), Vector3(2.2, 1.7, 1.6), false)
	b.box(glass, base * _at(0, 1.95, -2.94), Vector3(1.9, .7, .05), false)
	for dx: float in [-1.1, 1.1]:
		b.box(glass, base * _at(dx, 1.95, -2.2), Vector3(.05, .65, .9), false)
	b.box(paint, base * _at(0, 1.2, .85), Vector3(2.3, .6, 4.2), false)
	b.box(Materials.get_material("fabric", Color(.24, .27, .20), .5), base * _at(0, 2.2, .85), Vector3(2.24, 1.5, 4.1), false)
	b.box(_snow, base * _at(0, 3.0, .85), Vector3(2.1, .16, 4.0), false)
	b.solid("metal", base * _at(0, 1.25, 0), Vector3(2.3, 2.5, 5.9))
	b.solid("metal", base * _at(0, 2.7, .85), Vector3(2.24, .6, 4.1))


func _terrace(side: float) -> void:
	const Y := STATION
	_closed_house(minf(side * 23, side * 30), maxf(side * 23, side * 30), -4.0, 7.0, Y, 5.0, _stone, _boards if side < 0 else _cream)
	b.box(_red if side < 0 else _green, _at(side * 22.94, Y + 2.95, 1.5), Vector3(.08, .5, 3.6), false)
	# A rack of skis.
	b.block(_boards, side * 21.0, Y, 1.0, Vector3(.7, 2.0, 3.8))
	b.casts = false
	for i in 12:
		var tint: Color = [Color(.62, .12, .10), Color(.12, .24, .46), Color(.72, .70, .64), Color(.74, .56, .12)][i % 4]
		b.block(Materials.get_material("paint", tint, 2.4), side * 20.62, Y + .1, -.72 + i * .31, Vector3(.04, 1.75 + .1 * (i % 3), .1), 0, false)
	b.casts = true
	_crate(side * 22.5, Y, 9.6, 1.5, .1)
	_crate(side * 22.4, Y + 1.5, 9.6, .9, .5)
	# A kiosk, shut for good.
	b.block(_boards, side * 22.5, Y, -8.2, Vector3(2.0, 2.5, 4.2))
	b.block(_red, side * 21.47, Y + 1.0, -8.2, Vector3(.06, 1.1, 2.8), 0, false)
	b.block(_snow, side * 22.5, Y + 2.5, -8.2, Vector3(2.3, .2, 4.5))
	_snowcat(side * 27.7, Y, -9.5, side)
	_truck(side * 33.4, Y, -1.5, PI if side < 0 else PI, _green if side < 0 else dark_paint)
	_crate(side * 33.1, Y, 7.7, 1.3, .1)
	_crate(side * 33.3, Y, 9.3, 1.5, .2)
	_crate(side * 33.1, Y + 1.3, 7.7, .9, .5)
	_barrier_at(side * 12.0, Y, 9.7, 0)
	_barrier_at(side * 17.4, Y, -9.4, .1 * side)
	_thing("generator", side * 30.9, Y, 3.0, -90 * side, "metal")
	_bank(side * 5.4, Y, -9.4, Vector3(1.8, 1.7, 3.0))
	_bank(side * 14.8, Y, -1.8 + 11.6, Vector3(1.5, 1.4, 2.0))
	_drift(side * 26.0, Y, -13.6, 5.0, 1.2, .35)
	_drift(side * 40.0, Y, -13.6, 7.0, 1.4, .4)
	_drift(side * 4.0, Y, -13.6, 7.0, 1.3, .4)


func _barrier_at(x: float, y: float, z: float, yaw: float) -> void:
	b.block(concrete, x, y, z, Vector3(2.8, .95, .5), yaw)


## A machine that grooms the slopes, its blade towards the station.
func _snowcat(x: float, y: float, z: float, side: float) -> void:
	b.snow = null
	for dz: float in [-1.15, 1.15]:
		b.block(dark_paint, x, y + .12, z + dz, Vector3(3.6, .75, .75), 0, false)
		for dx: float in [-1.3, -.45, .45, 1.3]:
			b.cylinder(steel, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x + dx, y + .5, z + dz)), .34, .8, false, 14)
	b.snow = _snow
	b.block(_red, x, y + .6, z, Vector3(3.0, .8, 1.7), 0, false)
	b.block(_red, x - side * .5, y + 1.4, z, Vector3(1.5, .5, 1.8), 0, false)
	b.block(glass, x - side * .5, y + 1.9, z, Vector3(1.4, .85, 1.7), 0, false)
	b.block(_red, x - side * .5, y + 2.72, z, Vector3(1.6, .12, 1.9), 0, false)
	b.block(steel, x - side * 2.1, y + .1, z, Vector3(.16, 1.2, 3.6), 0, false)
	b.solid("metal", _at(x - side * .1, y + .8, z), Vector3(3.9, 1.5, 3.2))
	b.solid("metal", _at(x - side * .5, y + 2.1, z), Vector3(1.6, 1.5, 1.9))


func _upper(side: float) -> void:
	const Y := UPPER
	_closed_house(minf(side * 27, side * 34.5), maxf(side * 27, side * 34.5), -31.0, -24.0, Y, 3.8, _stone, _boards)
	for p: Array in [[12.0, -33.0, 3.0], [11.0, -34.6, 2.0], [13.2, -31.6, 1.7], [40.6, -34.6, 2.6], [24.6, -35.6, 2.2]]:
		_boulder(side * p[0], Y, p[1], p[2])
	b.block(_stone, side * 10.5, Y, -20.5, Vector3(3.0, 1.0, .5))
	b.block(_snow, side * 10.5, Y + 1.0, -20.5, Vector3(3.1, .1, .6))
	_bank(side * 27.0, Y, -17.5, Vector3(2.1, 2.1, 4.0))
	b.block(_stone, side * 37.5, Y, -26.5, Vector3(.5, 1.0, 3.0))
	b.block(_snow, side * 37.5, Y + 1.0, -26.5, Vector3(.6, .1, 3.1))
	_bank(side * 38.0, Y, -18.8, Vector3(1.9, 1.8, 3.4))
	# A tank of fuel on its cradle.
	b.cylinder(_red, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(side * 4.8, Y + 1.1, -17.2)), .8, 2.5, true, 20)
	for z: float in [-18.0, -16.4]:
		b.block(dark_concrete, side * 4.8, Y, z, Vector3(1.4, .5, .3))
	b.box(_snow, _at(side * 4.8, Y + 1.9, -17.2), Vector3(.7, .1, 2.4), false)
	_logs(side * 16.8, Y, -33.4, 3.6)
	_crate(side * 25.6, Y, -29.2, 1.4, .15)
	_crate(side * 9.0, Y, -27.6, 1.3, .2)
	_crate(side * 9.0, Y, -29.2, 1.0, .5)
	_drift(side * 9.0, Y, -31.0, 3.0, 2.0, .3)
	_drift(side * 32.0, Y, -37.6, 14.0, 2.0, .7)
	_drift(side * 8.0, Y, -37.6, 10.0, 1.8, .6)


func _bus() -> void:
	# It came to rest here in the autumn.
	var cream := Materials.get_material("paint", CREAM, 2.4)
	b.box(cream, _at(0, 1.0, 28.75), Vector3(2.4, 1.3, 8.4), false)
	b.box(glass, _at(0, 2.0, 28.75), Vector3(2.34, .75, 8.3), false)
	b.box(cream, _at(0, 2.5, 28.75), Vector3(2.4, .3, 8.4), false)
	b.box(_red, _at(0, 1.2, 28.75), Vector3(2.44, .3, 8.44), false)
	b.casts = false
	for i in 8:
		for s: float in [-1.0, 1.0]:
			b.block(cream, s * 1.19, 1.6, 24.7 + i * 1.157, Vector3(.05, .8, .14), 0, false)
	b.casts = true
	b.solid("metal", _at(0, 1.33, 28.75), Vector3(2.4, 2.66, 8.4))
	b.box(_snow, _at(0, 2.75, 28.75), Vector3(2.3, .26, 8.2), false)
	for s: float in [-1.0, 1.0]:
		_drift(s * 1.2, 0, 28.6, 1.5, 9.0, .55)


func _antenna() -> void:
	const Y := UPPER
	b.block(concrete, 0, Y, -36.1, Vector3(3.0, 1.2, 3.2))
	for x: float in [-.6, .6]:
		for z: float in [-.6, .6]:
			b.bar(_red, Vector3(x, Y + 1.2, -36.1 + z), Vector3(x * .3, Y + 17, -36.1 + z * .3), .1)
	for i in 8:
		var y := Y + 1.8 + i * 1.9
		var w := lerpf(.6, .18, i / 8.0)
		for turn in 4:
			var r := Basis(Vector3.UP, turn * PI / 2)
			b.bar(_white() if i % 2 else _red, Vector3(0, y, -36.1) + r * Vector3(-w, 0, w), Vector3(0, y + 1.7, -36.1) + r * Vector3(w * .85, 0, w * .85), .05)
	b.cylinder(_white(), Transform3D(Basis(Vector3.RIGHT, PI / 2 - .1), Vector3(0, Y + 11, -35.4)), .8, .25, false, 20)


func _patrol() -> void:
	for s: float in [-1.0, 1.0]:
		for p: Vector3 in [Vector3(27, 0, 24.6), Vector3(17, 0, 21), Vector3(16.8, 0, 28), Vector3(10, 0, 20.4), Vector3(10, 0, 28), Vector3(3, 0, 27), Vector3(3.2, 0, 35.4),
				Vector3(11, 0, 35.4), Vector3(28.4, 0, 35), Vector3(38.8, 0, 23), Vector3(38.8, 0, 34.6), Vector3(34.6, 0, 15), Vector3(28, 0, 20.4), Vector3(4, 0, 15.6), Vector3(17.6, 0, 14.4),
				Vector3(4.4, 3, 1.4), Vector3(9.4, 3, .8), Vector3(4, 3, 6), Vector3(17.6, 3, 1.6), Vector3(18.4, 3, -8), Vector3(18, 3, 9.6), Vector3(8, 3, 10), Vector3(3.4, 3, -7),
				Vector3(27, 3, 9.6), Vector3(36.8, 3, 0), Vector3(37, 3, 9.8), Vector3(37.6, 3, -10), Vector3(24.8, 3, -5.4), Vector3(12.8, 3, -6.2),
				Vector3(21.7, 3, 18), Vector3(21.7, DOCK, -27),
				Vector3(10, 6, -16.6), Vector3(3.4, 6, -22), Vector3(5, 6, -25.6), Vector3(17, 6, -20), Vector3(16.4, 6, -28), Vector3(9.8, 6, -24.4), Vector3(3.4, 6, -33.4),
				Vector3(21, 6, -33.6), Vector3(31, 6, -34.6), Vector3(31, 6, -19.6), Vector3(34, 6, -16.4), Vector3(40.4, 6, -24), Vector3(24.8, 6, -21)]:
			patrol_points.append(Vector3(p.x * s, p.y, p.z))
	lookouts = [Vector3(21.7, DOCK, -25.6), Vector3(-21.7, DOCK, -25.6)]


# --- Out of reach, light and weather -------------------------------------------------------

func _backdrop() -> void:
	add_child(_mountains())
	add_child(TREES.around(self))
	add_child(_snowfall())
	_wind()


## How high the land lies beyond the level: a wall of peaks to the north, a valley to the south
## with another range behind it.
func _land(x: float, z: float, ridges: FastNoiseLite, bumps: FastNoiseLite) -> float:
	var out := Vector2(maxf(0.0, absf(x) - half.x), maxf(0.0, absf(z) - half.y)).length()
	var north := smoothstep(60, -90, z)
	var far := smoothstep(20, 340, out)
	var peaks := pow(1.0 - absf(ridges.get_noise_2d(x, z)), 2.2) * 190.0 * far
	var slope := lerpf(-out * .55, 12.0 + out * .5, north) * smoothstep(0, 60, out)
	var south := smoothstep(130, 420, z) * 210.0
	return maxf(-90.0, slope * (1.0 - far * .5)) + peaks * lerpf(.75, 1.0, north) + south * .55 + bumps.get_noise_2d(x, z) * 14.0 * smoothstep(8, 90, out) - .8


func _mountains() -> MeshInstance3D:
	var ridges := FastNoiseLite.new()
	ridges.seed = 12
	ridges.frequency = .0042
	ridges.fractal_octaves = 4
	var bumps := FastNoiseLite.new()
	bumps.seed = 4
	bumps.frequency = .02
	const ROUND := 200
	const RINGS := 46
	var points_: PackedVector3Array = []
	for r in RINGS + 1:
		for i in ROUND:
			var a := TAU * i / ROUND
			var way := Vector2(cos(a), sin(a))
			var edge := minf((half.x + 1.5) / maxf(.001, absf(way.x)), (half.y + 1.0) / maxf(.001, absf(way.y)))
			var at := way * lerpf(edge, 760.0, pow(float(r) / RINGS, 2.4))
			var y := _land(at.x, at.y, ridges, bumps)
			if r == 0:
				y = minf(floor_at(Vector3(at.x, 0, at.y)), 0.0) - 1.0
			points_.append(Vector3(at.x, y, at.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for p in points_:
		st.add_vertex(p)
	for r in RINGS:
		for i in ROUND:
			var i2 := (i + 1) % ROUND
			var p := r * ROUND + i
			var q := r * ROUND + i2
			for k: int in [p, p + ROUND, q, q, p + ROUND, q + ROUND]:
				st.add_index(k)
	st.generate_normals()
	var land := ShaderMaterial.new()
	land.shader = preload("res://scripts/view/snowy_land.gdshader")
	land.set_shader_parameter("rock_map", load(Materials.SCANS % ["rock", "colour"]))
	land.set_shader_parameter("snow_map", load(Materials.SCANS % ["snow", "colour"]))
	st.set_material(land)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Light snow over the whole level, drawn round whoever looks. The shader keeps it out from under roofs.
func _snowfall() -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = FLAKES
	var roofs := PackedVector4Array()
	for r: Array in ROOFS:
		roofs.append(Vector4(r[0], r[1], r[2], r[3]))
	m.set_shader_parameter("roofs", roofs)
	quad.material = m
	mm.mesh = quad
	mm.instance_count = 6000
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	mm.custom_aabb = AABB(Vector3.ONE * -400, Vector3.ONE * 800)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.add_to_group("overlay")
	return mi


func _light() -> void:
	_daylight()
	sun.rotation_degrees = Vector3(-27, 28, 0)
	sun.light_color = Color(1.0, .92, .80)
	sun.light_energy = 2.0
	sun.light_angular_distance = 1.2
	environment.tonemap_exposure = 1.12
	environment.ambient_light_energy = 1.0
	environment.fog_light_color = Color(.66, .70, .76)
	environment.fog_density = .0014
	environment.fog_sky_affect = .1
	environment.adjustment_saturation = 1.0
	_grade(.26, Color(.95, 1.0, 1.08), Color(1.03, 1.0, .97))  # blue shade on snow in a low sun
	_photo_sky(17, 1.0, .22, Color.WHITE, Color(.62, .65, .70))
	_probe(Vector3(0, STATION + 2.4, 1.5), Vector3(28, 5.0, 13), Color(.50, .52, .56), .6)
	_probe(Vector3(0, UPPER + 2.0, -25.5), Vector3(14, 4.2, 11), Color(.46, .48, .52), .5)
	for side: float in [-1.0, 1.0]:
		_probe(Vector3(side * 9.75, 2.0, 27.5), Vector3(9.5, 4.2, 10), Color(.48, .48, .50), .5)
		_lamp(Vector3(side * 8.0, STATION + 3.6, 1.6), 10.0, 1.6)
		_lamp(Vector3(side * 9.75, 2.9, 27.4), 8.0, 1.3)
	_lamp(Vector3(0, UPPER + 3.0, -23.0), 8.0, 1.2)


func _lamp(at: Vector3, reach: float, strength: float) -> void:
	var bulb := OmniLight3D.new()
	bulb.position = at
	bulb.omni_range = reach
	bulb.light_energy = strength
	bulb.light_color = Color(1, .82, .58)
	add_child(bulb)
	_fitting(at + Vector3.UP * .3, Vector3(.9, .08, .2))


func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .45 + .5
	var eye := Vector3(sin(a) * 33, 15 + sin(time * .07) * 2, cos(a) * 34)
	return Transform3D(Basis.looking_at(Vector3(0, 5, -6) - eye), eye)
