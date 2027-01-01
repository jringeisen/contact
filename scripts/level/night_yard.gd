extends Level
## "Nightjar Junction": a railway yard at night. 96 x 72 metres, mirrored left to right so neither
## team has the better end. A Train runs through the middle, from north to south or back, about
## once a minute: it cuts the level in two, stops shots and kills whoever is on the track.
##   north: a footbridge over the track (z -27)   middle: sidings with parked wagons
##   south: the engine shed, with a walkway over the track (z 19..36)
## Almost all the light is baked, as OpenGL draws few lamps at once: `_lamp` lists it.

const GOODS := 6.4  ## height of the walls round the edge
const DECK := 5.25  ## of both ways over the track; the train is 4.1 m high
const BRIDGE_Z := -27.0
const WALK_Z := 33.4
const SHED_X := 20.0
const SHED_Z := 19.0
const SHED_H := 9.0
const TUNNEL := 42.0  ## metres that the tunnels go on past the edge
const SODIUM := Color(1.0, .66, .32)
const WARM := Color(1.0, .80, .55)
const COOL := Color(.80, .92, 1.0)

var _plaster: Material
var _sleeper: Material


func _init() -> void:
	half = Vector2(48, 36)
	lid = 30.0
	walk_top = 7.0
	circle = Vector3(33, 24, 23)
	lane = 13.0
	worn = .8
	dark = .5
	baked_fill = .10
	# Beside the workshops, and across the track in the middle.
	points = [[Vector3(-26, 0, 4), 4.5], [Vector3.ZERO, 6.0], [Vector3(26, 0, 4), 4.5]]


func _build() -> void:
	_rng.seed = 11  # the same on every computer
	_plaster = Materials.get_material("concrete", Color(1.05, 1.0, .9), 4.0)
	_sleeper = Materials.get_material("wood", Color(.55, .48, .42), .9)
	_ground()
	_edges()
	_bridge()
	_shed()
	_middle()
	for side: float in [-1.0, 1.0]:
		_sidings(side)
		_workshop(side)
		_signal_box(side)
		_yard(side)
		_end(side)
		_masts(side)
	lookouts = [Vector3(-8, DECK, BRIDGE_Z), Vector3(8, DECK, BRIDGE_Z), Vector3(-8, DECK, WALK_Z), Vector3(8, DECK, WALK_Z)]


func _ready() -> void:
	super()
	train = Train.new(self)
	add_child(train)
	train.build([[Vector3(3.9, 0, -5.4), true], [Vector3(-3.9, 0, 5.4), false], [Vector3(-3.9, 0, -22.0), true], [Vector3(3.9, 0, 17.6), true]])


func _at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


# --- Ground and edges -------------------------------------------------------------

func _ground() -> void:
	b.box(gravel, _at(0, -.5, 0), Vector3(54, 1, 78))
	for side: float in [-1.0, 1.0]:
		b.box(asphalt, _at(side * 41, -.5, 0), Vector3(28, 1, 78))
		# A concrete way across the yard, level with the rails.
		b.block(concrete, side * 14.6, 0, 0, Vector3(24.6, .03, 3.2), 0, false)
	b.casts = false
	b.block(concrete, 0, 0, 0, Vector3(4.6, .035, 3.2), 0, false)
	_rails(0, -half.y - TUNNEL, half.y + TUNNEL)
	for side: float in [-1.0, 1.0]:
		_rails(side * 7.5, -23.5, 35)
		_rails(side * 14, -17.6, 18)
		_rails(side * 37.5, -35, 35)
	# Yellow lines to stand behind.
	for x: float in [-2.75, 2.75]:
		for z in range(-34, 35, 2):
			b.block(yellow, x, 0, z, Vector3(.12, .012, 1.5), 0, false)
	b.casts = true


func _rails(x: float, z0: float, z1: float) -> void:
	for dx: float in [-.75, .75]:
		b.block(steel, x + dx, .02, (z0 + z1) / 2, Vector3(.07, .1, z1 - z0), 0, false)
	var n := floori((z1 - z0) / .75)
	for i in n:
		var z := z0 + (i + .5) * (z1 - z0) / n
		if absf(z) > 1.5:  # the way across covers them
			b.block(_sleeper, x, 0, z, Vector3(2.4, .035, .24), 0, false)


func _edges() -> void:
	const OPEN := 2.6  # half the width of a tunnel
	const HIGH := 5.1
	for s: float in [-1.0, 1.0]:
		var z := s * (half.y + .4)
		# A retaining wall under the streets, with a tunnel in the middle of it.
		for e: float in [-1.0, 1.0]:
			for i in 9:
				b.block(concrete if s < 0 else brick, e * (OPEN + 2.55 + i * 5.1), 0, z, Vector3(5.04, GOODS, .8))
				b.block(dark_concrete, e * (OPEN + 5.1 + i * 5.1), 0, z - s * .25, Vector3(.5, GOODS + .3, .7))
			b.block(dark_concrete, e * (OPEN + .35), 0, z - s * .3, Vector3(.7, HIGH + .5, .9))
			b.box(dark_concrete, _at(e * (OPEN + .3), HIGH / 2, s * (half.y + .8 + TUNNEL / 2)), Vector3(.6, HIGH, TUNNEL))
			for i in 5:  # niches
				b.block(dark_paint, e * (OPEN - .01), .4, s * (half.y + 4 + i * 7), Vector3(.05, 2.0, 1.0), 0, false)
		b.block(concrete if s < 0 else brick, 0, HIGH, z, Vector3(OPEN * 2, GOODS - HIGH, .8))
		b.block(dark_concrete, 0, HIGH, z - s * .3, Vector3(OPEN * 2 + 1.4, .55, .9))
		b.block(dark_concrete, 0, GOODS, z, Vector3(97, .3, 1.1))
		b.box(dark_concrete, _at(0, HIGH + .3, s * (half.y + .8 + TUNNEL / 2)), Vector3(OPEN * 2 + 1.2, .6, TUNNEL))
		b.box(gravel, _at(0, -.5, s * (half.y + 3 + TUNNEL / 2)), Vector3(OPEN * 2 + 1.2, 1, TUNNEL))
		b.box(dark_paint, _at(0, HIGH / 2, s * (half.y + .8 + TUNNEL)), Vector3(OPEN * 2, HIGH, .4))
		for y: float in [.55, 1.1]:
			b.block(steel, 0, GOODS + y, z, Vector3(96, .05, .05), 0, false)
		for i in 33:
			b.block(steel, -48 + i * 3, GOODS + .3, z, Vector3(.06, .85, .06), 0, false)
	# Ends: brick goods sheds with closed doors, some with a lamp over them.
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x + .3)
		b.block(brick, x, 0, 0, Vector3(.6, 8.0, 74))
		b.block(concrete, x - side * .1, 0, 0, Vector3(.7, .7, 74))
		b.block(concrete, x - side * .1, 8, 0, Vector3(.9, .35, 74))
		for z: float in [-27.0, -9.0, 9.0, 27.0]:
			b.block(dark_concrete, x - side * .28, 0, z, Vector3(.25, 4.5, 5.4))
			b.casts = false
			for k in 20:
				b.block(roof, x - side * .43, .05 + k * .205, z, Vector3(.1, .17, 4.6), 0, false)
			b.casts = true
			_wall_lamp(Vector3(side * 47.5, 5.1, z), Vector3(-side, 0, 0), SODIUM, 4.5, 13)
		for z: float in [-18.0, 0.0, 18.0]:
			for dz: float in [-1.6, 1.6]:
				b.block(dark_concrete, x - side * .3, 4.4, z + dz, Vector3(.14, .12, 1.9), 0, false)
				b.block(glass, x - side * .31, 4.6, z + dz, Vector3(.03, 1.7, 1.5), 0, false)


# --- Ways over the track -----------------------------------------------------------

## A deck across the track along x, with stairs down at both ends.
func _way_over(z: float, wide: float) -> void:
	const HALF := 10.0
	const FOOT := 17.8
	b.box(steel, _at(0, DECK - .06, z), Vector3(HALF * 2, .12, wide))
	for e: float in [-1.0, 1.0]:
		var edge := z + e * wide / 2
		b.block(dark_paint, 0, DECK - .42, edge, Vector3(HALF * 2, .36, .14))
		_railing(Vector3(-HALF, DECK, edge), Vector3(HALF, DECK, edge))
		for s: float in [-1.0, 1.0]:
			b.bar(dark_paint, Vector3(s * HALF, DECK - .2, edge), Vector3(s * FOOT, -.1, edge), .2)
			b.bar(yellow, Vector3(s * HALF, DECK + 1, edge), Vector3(s * FOOT, 1, edge), .05)
			b.bar(yellow, Vector3(s * HALF, DECK + .5, edge), Vector3(s * FOOT, .5, edge), .04)
			for i in 6:
				var k := i / 5.0
				b.block(yellow, s * lerpf(HALF, FOOT - .1, k), DECK * (1 - k), edge, Vector3(.05, 1.0, .05), 0, false)
			b.solid("metal", _rise(Vector3(s * HALF, DECK + 1, edge), Vector3(s * FOOT, 1, edge)), Vector3(Vector2(FOOT - HALF, DECK).length(), .07, .07))
			for x: float in [4.3, 9.8]:
				b.block(dark_paint, s * x, 0, edge, Vector3(.24, DECK - .1, .24))
	for s: float in [-1.0, 1.0]:
		b.ramp(steel, Vector3(s * FOOT, 0, z), Vector3(s * HALF, DECK, z), wide, .12, false)
		for i in 26:
			var k := (i + .5) / 26
			b.block(steel, s * lerpf(FOOT, HALF, k), DECK * k - .07, z, Vector3(.34, .05, wide - .1), 0, false)


func _rise(p: Vector3, q: Vector3) -> Transform3D:
	var along := (q - p).normalized()
	var side := along.cross(Vector3.UP).normalized()
	return Transform3D(Basis(along, side.cross(along), side), (p + q) / 2)


func _bridge() -> void:
	_way_over(BRIDGE_Z, 2.4)
	# Thin plates half-way along each side, to stop behind; no more, or it would be a fort.
	for x: float in [-6.0, 6.0]:
		for e: float in [-1.0, 1.0]:
			b.block(dark_paint, x, DECK, BRIDGE_Z + e * 1.24, Vector3(2.4, 1.05, .06))
	for x: float in [-9.6, 9.6]:
		b.block(steel, x, DECK, BRIDGE_Z - 1.2, Vector3(.08, 2.9, .08), 0, false)
		_globe(Vector3(x, DECK + 2.8, BRIDGE_Z - 1.05), WARM, 1.5, 9)
	# Signals for the train hang under it.
	for x: float in [-2.2, 2.2]:
		b.block(dark_paint, x, DECK - 1.3, BRIDGE_Z, Vector3(.36, .95, .3), 0, false)


func _shed() -> void:
	const TALL := 5.0
	var doors := []
	for x: float in [-7.5, 0.0, 7.5]:
		doors.append([SHED_X + x - 2.4, SHED_X + x + 2.4, 0.0, TALL])
	for k in 9:
		doors.append([1.7 + k * 4.4, 3.3 + k * 4.4 + .2, 6.2, 8.0])
	b.wall(brick, Vector3(-SHED_X, 0, SHED_Z), Vector3(SHED_X, 0, SHED_Z), SHED_H, .4, doors)
	for x: float in [-7.5, 0.0, 7.5]:
		b.block(dark_concrete, x, TALL, SHED_Z, Vector3(5.4, .45, .6))
		for e: float in [-1.0, 1.0]:
			b.block(yellow, x + e * 2.5, 0, SHED_Z, Vector3(.22, TALL, .5))
	for side: float in [-1.0, 1.0]:
		b.wall(brick, Vector3(side * SHED_X, 0, SHED_Z), Vector3(side * SHED_X, 0, half.y), SHED_H, .4,
				[[4.0, 6.0, 0.0, 2.5], [8.2, 10.4, 1.1, 2.4], [2.0, 5.0, 4.6, 6.6], [7.0, 10.0, 4.6, 6.6], [12.0, 15.0, 4.6, 6.6]])
		b.block(dark_concrete, side * SHED_X, 2.5, SHED_Z + 5, Vector3(.55, .25, 2.5))
		b.block(dark_concrete, side * SHED_X, 0, SHED_Z, Vector3(.7, SHED_H + .2, .7))
		b.block(dark_concrete, side * SHED_X, 0, half.y - .2, Vector3(.7, SHED_H + .2, .7))
	b.block(brick, 0, GOODS + .3, half.y + .4, Vector3(SHED_X * 2, SHED_H - GOODS - .3, .8))
	# A roof on steel trusses.
	b.block(roof, 0, SHED_H, (SHED_Z + half.y) / 2 + .1, Vector3(SHED_X * 2 + 1, .2, half.y - SHED_Z + 1.4))
	for i in 4:
		var z := SHED_Z + 2.4 + i * 4.1
		b.block(steel, 0, SHED_H - .3, z, Vector3(SHED_X * 2, .24, .18), 0, false)
		b.block(steel, 0, SHED_H - 1.4, z, Vector3(SHED_X * 2, .16, .14), 0, false)
		b.casts = false
		for k in 20:
			var x := -SHED_X + k * 2.0
			b.bar(steel, Vector3(x, SHED_H - (1.4 if k % 2 else .3), z), Vector3(x + 2, SHED_H - (.3 if k % 2 else 1.4), z), .08)
		b.casts = true
	for side: float in [-1.0, 1.0]:
		b.block(concrete, side * 13.2, 0, (SHED_Z + half.y) / 2, Vector3(13.2, .03, half.y - SHED_Z - .4), 0, false)
		for z: float in [22.6, 28.6]:
			for x: float in [-11.6, -3.9, 3.9, 11.6]:
				if x * side > 0:
					_hung(Vector3(x, 6.9, z), WARM, 6.0, 11.5)
	_way_over(WALK_Z, 2.0)
	for side: float in [-1.0, 1.0]:
		_parked("engine", side * 7.5, 27.0, ORANGE if side < 0 else BLUE, PI if side < 0 else 0.0)
		# Benches and shelves by the walls, and things under repair.
		var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1, y := 0.0) -> void:
			_thing(name, side * x, y, z, side * yaw, kind, count)
		put.call("tool_chest", 19.2, 26.4, -90, "metal")
		put.call("cabinet", 19.3, 29.3, -90, "metal")
		put.call("cabinet", 19.3, 30.4, -90, "metal")
		put.call("welder", 12.2, 21.2, 40, "metal")
		put.call("compressor", 14.6, 34.6, 0, "metal")
		put.call("crate_military", 18.6, 20.4, 0, "wood", 2)
		_crate(side * 14.6, 0, 25.4, 1.3, .2)
		_crate(side * 15.9, 0, 25.7, 1.0, -.2)
		_axles(side * 14.8, 29.4)
		_crate(side * 4.6, 0, 22.4, 1.2, .1)
		_drum(side * 4.4, 31.6, dark_paint)
		_drum(side * 4.6, 30.9, yellow)
		_barrier(side * 4.5, 26.6, PI / 2)


## Two pairs of wheels waiting for a wagon.
func _axles(x: float, z: float) -> void:
	for i in 2:
		for dx: float in [-.75, .75]:
			b.cylinder(rust, _at(x + dx, .5, z + i * 1.15) * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO), .5, .14, false, 18)
		b.cylinder(steel, _at(x, .5, z + i * 1.15) * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO), .09, 1.9, false, 8)
	b.solid("metal", _at(x, .5, z + .57), Vector3(1.7, 1.0, 2.1))


# --- Wagons -------------------------------------------------------------------------

func _parked(kind: String, x: float, z: float, paint := RED, yaw := 0.0) -> void:
	var xf := _at(x, 0, z, yaw)
	for part: Array in Wagons.build(kind, self, b, xf, Materials.get_material("paint", paint, 2.4)):
		b.shape("metal", xf * part[1], part[0])


func _sidings(side: float) -> void:
	var west := side < 0
	const OX := Color(.42, .18, .13)
	_parked("open", side * 7.5, -14, OX if west else GREEN)
	_parked("low", side * 7.5, 1.9)
	_parked("tanker", side * 14, -7.4, GREY if west else SAND)
	_parked("open", side * 14, 10.5, GREEN if west else OX)
	# Planks up to the open doors.
	for at: Vector2 in [Vector2(7.5, -14), Vector2(14, 10.5)]:
		for e: float in [-1.0, 1.0]:
			var x := side * at.x
			b.ramp(wood, Vector3(x + e * 3.5, -.02, at.y), Vector3(x + e * 1.36, Wagons.FLOOR, at.y), 1.7, .08)
	# Buffer stops.
	for at: Vector2 in [Vector2(7.5, -23.0), Vector2(14, -17.2), Vector2(14, 17.8)]:
		var x := side * at.x
		b.block(dark_concrete, x, 0, at.y, Vector3(2.6, .8, .7))
		b.block(rust, x, .8, at.y, Vector3(2.4, .35, .35))
		b.block(yellow, x, .84, at.y + (.2 if at.y < 0 else -.2), Vector3(2.4, .2, .06), 0, false)
	_barrier(side * 10.8, -9.2, .1 * side)
	_barrier(side * 10.7, 5.4, PI / 2)
	_pallets(side * 10.9, -2.6)
	_drum(side * 10.4, 14.6, dark_paint)
	_drum(side * 10.9, 15.1, yellow)
	_crate(side * 10.7, 0, -18.6, 1.3, .2)
	_reel(side * 17.6, -1.8)


## A wooden drum of cable on its side.
func _reel(x: float, z: float, r := .8) -> void:
	for dz: float in [-.42, .42]:
		b.cylinder(wood, _at(x, r, z + dz) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), r, .1, false, 20)
	b.cylinder(dark_paint, _at(x, r, z) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), r * .72, .8, false, 16)
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = .94
	b.shape("wood", _at(x, r, z) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), s)


# --- Beside the track -----------------------------------------------------------------

func _middle() -> void:
	for side: float in [-1.0, 1.0]:
		_barrier(side * 4.7, 3.7, 0)
		_barrier(side * 4.7, -3.7, 0)
		_crate(side * 4.8, 0, -9.4, 1.2, .15)
		_reel(side * 4.8, 9.6)
		_crate(side * 4.7, 0, 13.6, 1.3, -.1)
		_thing("fuse_box", side * 4.62, 1.0, -18.4, 0, "metal")
		b.block(dark_paint, side * 4.6, 0, -18.6, Vector3(1.0, 1.9, .5))
		_pallets(side * 5.0, -23.6)
		_crate(side * 4.6, 0, -31.2, 1.4, .1)
	# Posts of the warning lights that come with the train.
	for at: Vector2 in [Vector2(3.9, -5.4), Vector2(-3.9, 5.4), Vector2(-3.9, -22.0), Vector2(3.9, 17.6)]:
		b.block(steel, at.x, 0, at.y, Vector3(.12, 3.3, .12))
		b.block(dark_paint, at.x, 2.35, at.y, Vector3(.12, .5, 1.2), 0, false)
		for tilt: float in [-.8, .8]:
			b.box(_white(), Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(at.x, 3.35, at.y)), Vector3(.05, .14, 1.2), false)


func _white() -> Material:
	return Materials.get_material("paint", Color(.70, .71, .69), 1.4)


func _workshop(side: float) -> void:
	const HX := 4.5
	const HZ := 4.0
	const H := 3.4
	var cx := side * 27.0
	var zc := -11.0
	# Doors on opposite corners, so there is no straight line through.
	for e: float in [-1.0, 1.0]:
		var near := e * side < 0  # the wall that looks at the track
		b.wall(brick, Vector3(cx + e * HX, 0, zc - HZ), Vector3(cx + e * HX, 0, zc + HZ), H, .3,
				[[5.0, 6.7, 0.0, 2.4], [1.2, 3.4, 1.05, 2.3]] if near else [[1.2, 2.9, 0.0, 2.4], [4.6, 6.8, 1.05, 2.3]])
		b.wall(brick, Vector3(cx - HX, 0, zc + e * HZ), Vector3(cx + HX, 0, zc + e * HZ), H, .3,
				[[1.2, 3.4, 1.05, 2.3], [5.6, 7.8, 1.05, 2.3]])
		_wall_lamp(Vector3(cx + e * (HX + .35), 3.0, zc + (1.85 if near else -1.95)), Vector3(e, 0, 0), WARM, 1.5, 8)
	b.block(roof, cx, H, zc, Vector3(HX * 2 + .9, .2, HZ * 2 + .9))
	b.block(dark_concrete, cx, 0, zc, Vector3(HX * 2, .015, HZ * 2), 0, false)
	b.block(roof, cx - side, H + .2, zc + 1, Vector3(1.4, .8, 1.2))
	b.block(dark_concrete, cx, 0, zc, Vector3(1.0, 1.0, 2.8))
	b.block(wood, cx, 1.0, zc, Vector3(1.15, .07, 3.0))
	_hung(Vector3(cx, 3.1, zc), WARM, 2.3, 8, .3)
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1) -> void:
		_thing(name, side * x, 0, z, side * yaw, kind, count)
	put.call("shelves", 27.4, -14.5, 0, "wood")
	put.call("tool_chest", 23.2, -14.2, 90, "metal")
	put.call("welder", 30.8, -7.7, -100, "metal")
	put.call("aircon", 25.4, -6.5, 0, "metal")
	put.call("gas", 28.6, -6.6, 20, "metal")
	put.call("gas", 29.0, -6.55, 130, "metal")
	_tyres(side * 30.9, -15.5, 3)


func _signal_box(side: float) -> void:
	const HX := 4.0
	const HZ := 3.2
	const H := 3.2
	var cx := side * 27.0
	var zc := -29.4
	for e: float in [-1.0, 1.0]:
		b.wall(brick, Vector3(cx + e * HX, 0, zc - HZ), Vector3(cx + e * HX, 0, zc + HZ), H, .3, [[3.6, 5.2, 0.0, 2.4]] if e * side < 0 else [[1.0, 2.6, 0.0, 2.4]])
	b.wall(brick, Vector3(cx - HX, 0, zc - HZ), Vector3(cx + HX, 0, zc - HZ), H, .3)
	b.wall(brick, Vector3(cx - HX, 0, zc + HZ), Vector3(cx + HX, 0, zc + HZ), H, .3, [[1.0, 3.2, 1.05, 2.3], [4.8, 7.0, 1.05, 2.3]])
	b.block(dark_concrete, cx, H, zc, Vector3(HX * 2 + .4, .25, HZ * 2 + .4))
	b.block(dark_concrete, cx, 0, zc, Vector3(HX * 2, .015, HZ * 2), 0, false)
	# The room upstairs, out of reach, with its lights on.
	b.block(wood, cx, H + .25, zc, Vector3(HX * 2 - .2, .9, HZ * 2 - .2))
	b.block(dark_paint, cx, H + 1.15, zc, Vector3(HX * 2 - .5, 1.5, HZ * 2 - .5))
	b.block(roof, cx, H + 2.65, zc, Vector3(HX * 2 + .9, .22, HZ * 2 + .9))
	b.block(brick, cx + side * 2.6, H + 2.8, zc - 1.6, Vector3(.7, 1.3, .7))
	for i in 5:
		_glow(Vector3(cx - 2.9 + i * 1.45, H + 1.9, zc + HZ - .24), Vector3(1.25, 1.25, .04), Color(.95, .72, .42), .55)
	for i in 4:
		_glow(Vector3(cx - side * (HX - .24), H + 1.9, zc - 2.15 + i * 1.43), Vector3(.04, 1.25, 1.25), Color(.95, .72, .42), .55)
	_lamp(Vector3(cx, H + 2.0, zc + HZ + .8), WARM, 1.1, 9)
	_hung(Vector3(cx, 2.95, zc), COOL, 1.4, 7, .22)
	_thing("desk", side * 28.4, 0, -31.8, 0, "metal")
	_thing("cabinet", side * 30.3, 0, -29.6, -side * 90, "metal")
	_thing("chair", side * 28.2, 0, -30.7, 160, "wood")
	b.block(dark_paint, side * 26.0, 0, -29.0, Vector3(1.2, 1.3, .6))


func _yard(side: float) -> void:
	var west := side < 0
	# Between the workshops and the sidings.
	_container(side * 31, 0, 14.4, 0, BLUE if west else RED)
	_container(side * 24, 0, 17.2, 0, SAND if west else GREY)
	_container(side * 21.2, 0, -21.2, PI / 2, GREY if west else BLUE, true)
	_wreck("van", _at(side * 20.6, 0, 6.6, .25 * side))
	_barrier(side * 21.4, -5.2, PI / 2)
	_barrier(side * 25.6, 9.4, 0)
	_barrier(side * 31.4, 4.0, PI / 2 + .1)
	_barrier(side * 26.4, -1.6, 0)
	_crate(side * 22.6, 0, 1.0, 1.3, .2)
	_crate(side * 29.6, 0, 7.6, 1.2, -.15)
	_pallets(side * 32.4, -4.2)
	_crate(side * 33.0, 0, -18.6, 1.4, .1)
	_barrier(side * 26.6, -20.0, 0)
	_barrier(side * 32.6, -23.6, PI / 2)
	_reel(side * 21.6, 12.8, .7)
	# Bays of gravel and sand along the shed.
	for k: float in [-4.6, 0.0, 4.6]:
		b.block(concrete, side * 29.2 + k, 0, 30.4, Vector3(.4, 1.9, 6.6))
	b.block(concrete, side * 29.2, 0, 33.8, Vector3(9.6, 1.9, .4))
	for k: float in [-2.3, 2.3]:
		var heap := gravel if k < 0 else Materials.get_material("sand", Color.WHITE, 2.6)
		b.box(heap, Transform3D(Basis(Vector3.RIGHT, .42), Vector3(side * 29.2 + k, .1, 32.0)), Vector3(4.2, 1.9, 4.2))
	_crate(side * 23.0, 0, 26.0, 1.3, .1)
	_barrier(side * 29.2, 23.4, 0)
	_drum(side * 22.0, 30.4, dark_paint)
	_drum(side * 22.3, 31.1, yellow)
	_crate(side * 23.4, 0, 33.8, 1.5, -.1)
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1) -> void:
		_thing(name, side * x, 0, z, side * yaw, kind, count)
	put.call("generator", 34.6, 13.2, 90, "metal")
	put.call("crate_green", 27.2, 16.0, 10, "wood", 2)
	put.call("cement", 22.0, 24.0, 10, "dirt", 5)
	put.call("jerrycan", 34.6, 14.6, 30, "metal")
	put.call("rubbish", 31.9, -33.6, 0, "dirt")


func _end(side: float) -> void:
	var paints := [BLUE, Color(.42, .18, .13), GREEN, GREY]
	var kinds := ["box", "coal", "box", "container"]
	var i := 0
	for z: float in [-27.0, -10.0, 7.0, 24.0]:
		_parked(kinds[i], side * 37.5, z, paints[i if side < 0 else 3 - i], PI if i % 2 else 0.0)
		i += 1
	for z: float in [-30.0, -22.0, -13.0, -5.0, 4.0, 12.0, 21.0, 30.0]:
		for x: float in [45.0, 42.6]:
			spawns[0 if side < 0 else 1].append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * x, .05, z)))
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1) -> void:
		_thing(name, side * x, 0, z, side * yaw, kind, count)
	put.call("cabinet", 47.4, .6, -90, "metal")
	put.call("cabinet", 47.4, -.5, -90, "metal")
	put.call("crate_military", 47.2, -17.4, -90, "wood", 3)
	put.call("crate_green", 46.6, -18.3, 60, "wood")
	put.call("generator", 47.2, 16.6, -90, "metal")
	put.call("rubbish", 47.3, 34.9, 0, "dirt")
	_tyres(side * 47.2, 17.9, 4)
	_drum(side * 47.2, -34.8, dark_paint)
	_drum(side * 46.5, -34.9, yellow)


# --- Lamps ------------------------------------------------------------------------------

## A lamp that is only in the baked light. It shines all round, or down in a cone if `angle` is given.
func _lamp(at: Vector3, color: Color, energy: float, reach: float, angle := 0.0, ahead := Vector3.DOWN) -> void:
	var c := color.srgb_to_linear() * energy
	baked_lamps.append({"at": [at.x, at.y, at.z], "colour": [c.r, c.g, c.b], "range": reach,
		"ahead": [ahead.x, ahead.y, ahead.z], "angle": deg_to_rad(angle)})


func _glow(at: Vector3, size: Vector3, color: Color, energy: float) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = Materials.glow(color, energy)
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## A shaded lamp hanging from a ceiling `drop` metres above it.
func _hung(at: Vector3, color: Color, energy: float, reach: float, drop := 1.8) -> void:
	b.block(dark_paint, at.x, at.y + .1, at.z, Vector3(.05, drop, .05), 0, false)
	b.cylinder(dark_paint, Transform3D(Basis.IDENTITY, at + Vector3.UP * .12), .3, .16, false, 14)
	_glow(at, Vector3(.3, .08, .3), color, 6.0)
	_lamp(at - Vector3.UP * .15, color, energy, reach)


func _wall_lamp(at: Vector3, out: Vector3, color: Color, energy: float, reach: float) -> void:
	b.block(dark_paint, at.x, at.y + .06, at.z, Vector3(.3, .1, .3) + out.abs() * .25, 0, false)
	_glow(at, Vector3(.2, .12, .2), color, 6.0)
	_lamp(at + out * .3 - Vector3.UP * .15, color, energy, reach)


func _globe(at: Vector3, color: Color, energy: float, reach: float) -> void:
	_glow(at, Vector3(.24, .3, .24), color, 5.0)
	_lamp(at, color, energy, reach)


func _masts(side: float) -> void:
	for at: Vector2 in [Vector2(20.8, -16.6), Vector2(33.6, 1.0), Vector2(17.6, 15.6)]:
		var x := side * at.x
		b.cylinder(steel, _at(x, 5.2, at.y), .13, 10.4, true, 10)
		b.block(dark_concrete, x, 0, at.y, Vector3(.7, .5, .7))
		for y in 8:
			b.block(steel, x, 2.6 + y, at.y + .2, Vector3(.4, .04, .04), 0, false)
		b.block(dark_paint, x, 10.3, at.y, Vector3(1.9, .1, .5), 0, false)
		for e: float in [-.6, .6]:
			b.box(dark_paint, Transform3D(Basis(Vector3.BACK, e * .5), Vector3(x + e, 10.2, at.y)), Vector3(.62, .2, .46), false)
			_glow(Vector3(x + e, 10.07, at.y), Vector3(.5, .06, .36), SODIUM, 9.0)
		_lamp(Vector3(x, 9.7, at.y + .7), SODIUM, 20.0, 18, 74)  # clear of the mast, or that would shade its own foot
	# The middle has its own, dimmer, on low posts, so that the track is a place to see and be seen.
	for z: float in [-11.8, 11.6]:
		b.block(steel, side * 4.3, 0, z, Vector3(.1, 4.6, .1))
		b.block(steel, side * 3.95, 4.55, z, Vector3(.8, .07, .07), 0, false)
		_glow(Vector3(side * 3.65, 4.48, z), Vector3(.34, .07, .2), COOL, 6.0)
		_lamp(Vector3(side * 3.65, 4.3, z), COOL, 2.0, 9)


# --- Ways, backdrop and light ------------------------------------------------------------

func _patrol() -> void:
	for x: float in [-42, -33, -29, -22, -17.4, -10.6, -4.6, 4.6, 10.6, 17.4, 22, 29, 33, 42]:
		for z: float in [-33, -24.6, -17.5, -8, -1, 6, 12, 21, 26, 31]:
			if (absf(x) < 40 or absf(z + 1) < 1 or z == 21) and not (z == 31 and absf(x) in [29.0, 33.0]):
				patrol_points.append(Vector3(x, 0, z))
	for x: float in [-8.0, 0.0, 8.0]:
		patrol_points.append(Vector3(x, DECK, BRIDGE_Z))
		patrol_points.append(Vector3(x, DECK, WALK_Z))
	for side: float in [-1.0, 1.0]:
		patrol_points.append(Vector3(side * 7.5, Wagons.FLOOR, -14))
		patrol_points.append(Vector3(side * 14, Wagons.FLOOR, 10.5))
		patrol_points.append(Vector3(side * 24.6, 0, -11))
		patrol_points.append(Vector3(side * 24.6, 0, -30))


func _backdrop() -> void:
	var far := LevelBuilder.new(self)
	var pale := Materials.get_material("concrete", Color(.40, .41, .45), 8.0)
	var bricks := Materials.get_material("brick", Color(.45, .42, .42), 1.7)
	var ground := Materials.get_material("gravel", Color(.6, .6, .6), 6.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lit := []  # places of windows with a light on: [middle, size]
	var dark_ones := []
	# The town round the cutting, a street above it, and dark blocks with a few windows lit.
	for s: float in [-1.0, 1.0]:
		far.box(ground, _at(0, GOODS - .6, s * 82), Vector3(300, 1, 90), false)
		far.box(ground, _at(s * 100, GOODS - .6, 0), Vector3(100, 1, 74), false)
		for i in 9:
			var w := rng.randf_range(12, 17)
			var h := rng.randf_range(9, 24)
			var at := Vector3(-72 + i * 18, GOODS, s * rng.randf_range(54, 66))
			far.block(bricks if i % 3 else pale, at.x, at.y, at.z, Vector3(w, h, 12), 0, false)
			_windows(lit, dark_ones, rng, at + Vector3(0, 0, -s * 6.03), Vector3.RIGHT, w, h)
		for i in 5:
			var w := rng.randf_range(12, 16)
			var h := rng.randf_range(8, 20)
			var at := Vector3(s * rng.randf_range(66, 76), GOODS, -34 + i * 17)
			far.block(bricks if i % 2 else pale, at.x, at.y, at.z, Vector3(12, h, w), 0, false)
			_windows(lit, dark_ones, rng, at + Vector3(-s * 6.03, 0, 0), Vector3.BACK, w, h)
		# Street lamps along the top of the wall.
		for i in 7:
			var x := -45.0 + i * 15.0
			if absf(x) < 1:
				continue
			far.block(steel, x, GOODS, s * 39.5, Vector3(.14, 6, .14), 0, false)
			far.block(steel, x, GOODS + 6, s * 38.9, Vector3(.1, .1, 1.4), 0, false)
			_glow(Vector3(x, GOODS + 5.93, s * 38.4), Vector3(.24, .08, .5), SODIUM, 7.0)
			if s < 0:
				_lamp(Vector3(x, GOODS + 5.6, s * 37.4), SODIUM, 4.5, 15, 75, Vector3(0, -1, -s * .45).normalized())
	for i in 4:
		far.cylinder(pale, _at(-58 + i * 9.0, GOODS + 10, -86), 4.1, 20, false, 28)
	far.finish()
	for some: Array in [[lit, Materials.glow(Color(1, .74, .42), .8)], [dark_ones, glass]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = BoxMesh.new()
		many.instance_count = some[0].size()
		for i in some[0].size():
			many.set_instance_transform(i, Transform3D(Basis.from_scale(some[0][i][1]), some[0][i][0]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = some[1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _windows(lit: Array, unlit: Array, rng: RandomNumberGenerator, at: Vector3, along: Vector3, wide: float, tall: float) -> void:
	for row in floori(tall / 3.2) - 1:
		for k in floori(wide / 2.6) - 1:
			(lit if rng.randf() < .2 else unlit).append([at + along * ((k + 1) * 2.6 - wide / 2) + Vector3.UP * (2.4 + row * 3.2), along * 1.1 + Vector3.UP * 1.5 + along.cross(Vector3.UP).abs() * .08])


func _light() -> void:
	_daylight()
	# The moon.
	sun.rotation_degrees = Vector3(-34, 152, 0)
	sun.light_color = Color(.62, .76, 1.0)
	sun.light_energy = .62
	sun.light_angular_distance = .4
	environment.ambient_light_energy = 1.7
	environment.tonemap_exposure = 2.15
	environment.fog_light_color = Color(.055, .072, .105)
	environment.fog_density = .0035
	environment.fog_sky_affect = .1
	environment.glow_intensity = .6
	environment.glow_bloom = .04
	environment.adjustment_saturation = 1.0
	_grade(.20, Color(.91, .99, 1.13), Color(1.04, 1.0, .93))  # blue night, warm lamps
	_photo_sky(17, .5, .22, Color.WHITE, Color(.02, .025, .035))
	_probe(Vector3(0, 4.5, 27.5), Vector3(40, 9.4, 17.4), Color(.42, .38, .32), .5)
	for side: float in [-1.0, 1.0]:
		_probe(Vector3(side * 27, 1.7, -11), Vector3(9.2, 3.6, 8.2), Color(.5, .45, .4), .5)
		_probe(Vector3(side * 27, 1.6, -29.4), Vector3(8.2, 3.3, 6.6), Color(.4, .45, .5), .5)


func menu_view(time: float) -> Transform3D:
	if train:  # it passes behind the menu too
		train.pass_by(time)
	var a := sin(time * .05) * .4 + .75
	var eye := Vector3(sin(a) * 34, 11 + sin(time * .07) * 1.5, -cos(a) * 25)
	return Transform3D(Basis.looking_at(Vector3(0, 2.5, 2) - eye), eye)
