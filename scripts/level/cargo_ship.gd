extends Level
## "Deadweight": a container ship in a storm. 104 x 38 metres, mirrored end to end (left to
## right on the plan) so that neither team has the better half.
##   deck (y 0): stacks of containers with an alley down the middle, a narrow way between the
##     rows on either side, and the open side decks along the rails
##   middle: the deckhouse, with the bridge above it (y 3.2) and its wings out over the side decks
##   below (y -4): the engine room under the deckhouse, a workshop and a pump room on either
##     side of it, and a cargo hold at each end
## Ways down: a stairway into each hold and two inside the deckhouse, and ladders to each pump
## room and hold. `Storm` brings the rain, sea, lightning and thunder.

const HOLD := -4.0
const UP := 3.2  ## floor of the bridge
const TOP := 6.35  ## and its roof
const HOUSE := 9.0  ## half the deckhouse, both ways
const BEND := 10.0  ## where the engine room ends
const FORE := 20.0  ## and the rooms next to it
const HULL := 34.0  ## and the hold
const WHITE := Color(.72, .73, .70)
const DECK := Color(.30, .17, .13)
const PAINT := [Color(.46, .13, .10), Color(.13, .27, .42), Color(.62, .34, .10), Color(.17, .33, .25), Color(.50, .51, .50), Color(.24, .22, .30)]

var storm: Storm
var _white: Material
var _deck: Material  ## wet, out in the rain
var _plate: Material  ## the same kind of floor, dry
var _wet_white: Material
var _green: Material  ## engine-room green
var _pale_floor: Material


func _init() -> void:
	half = Vector2(52, 19)
	low = HOLD
	lid = 26.0
	walk_top = 5.6
	circle = Vector3(36, 27, 24)
	lane = 8.0
	step_reach = 13.0
	# Round the foot of each deck crane, and between the engines.
	points = [[Vector3(-20.6, 0, 0), 5.0], [Vector3(0, HOLD, 0), 4.6], [Vector3(20.6, 0, 0), 5.0]]


func _surfaces() -> void:
	scanned.area = AABB(Vector3(-half.x - 1, HOLD - .25, -half.y - 1), Vector3(half.x * 2 + 2, 13.25, half.y * 2 + 2))
	scanned.lowest = HOLD


func _build() -> void:
	_rng.seed = 9
	b.region = 26.0
	_white = _paint(WHITE)
	_green = _paint(Color(.34, .46, .38))
	_plate = _paint(Color(.24, .26, .27))
	_pale_floor = _paint(Color(.30, .36, .34))
	_deck = _wet(_paint(DECK))
	_wet_white = _wet(_white)
	_hull()
	_house()
	_bridge()
	_engine_room()
	for side: float in [-1.0, 1.0]:
		_below(side)
		_cargo(side)
		_crane(side)
		_side_decks(side)
		_end(side)
		_clutter(side)
	lookouts = [Vector3(.5, UP, 17.0), Vector3(-.5, UP, 17.0), Vector3(.5, UP, -17.0), Vector3(-.5, UP, -17.0)]


func _paint(c: Color) -> Material:
	return Materials.get_material("paint", c, 2.4)


## The same surface with rain standing on it.
func _wet(mat: Material) -> Material:
	var m := mat.duplicate()
	m.set_meta("set", mat.get_meta("set"))
	m.set_meta("wet", 1.0)
	return m


func _at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


## A floor with openings, each [x from, x to, z from, z to], all in metres on the level.
func _slab(mat: Material, x0: float, x1: float, z0: float, z1: float, top: float, thick: float, holes := []) -> void:
	var cuts := [z0, z1]
	for h: Array in holes:
		cuts.append_array([h[2], h[3]])
	cuts.sort()
	for i in cuts.size() - 1:
		if cuts[i + 1] - cuts[i] < .01:
			continue
		var middle: float = (cuts[i] + cuts[i + 1]) / 2
		var x := x0
		var row := holes.filter(func(h: Array) -> bool: return h[2] < middle and middle < h[3])
		row.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for h: Array in row + [[x1, x1]]:
			if h[0] - x > .01:
				var wide: float = cuts[i + 1] - cuts[i]
				b.solid(b._kind(mat), _at((x + h[0]) / 2, top - thick / 2, middle), Vector3(h[0] - x, thick, wide))
				var from := x
				while h[0] - from > .01:  # drawn in pieces, one for each region
					var to := minf(h[0], (floorf(from / b.region + .001) + 1) * b.region)
					b.box(mat, _at((from + to) / 2, top - thick / 2, middle), Vector3(to - from, thick, wide), false)
					from = to
			x = h[1]


## An opening, given from the middle of the ship outwards.
func _hole(side: float, x0: float, x1: float, z0: float, z1: float) -> Array:
	return [minf(side * x0, side * x1), maxf(side * x0, side * x1), z0, z1]


## Steel steps from the lower end to the upper one, along x or z.
func _stairs(foot: Vector3, head: Vector3, wide: float) -> void:
	b.ramp(steel, foot, head, wide, .12, false)
	var way := head - foot
	var across := Vector3(way.x, 0, way.z).normalized().cross(Vector3.UP)
	var n := roundi(way.y / .22)
	var tread := Vector2(way.x, way.z).length() / n
	var size := Vector3(tread, .05, wide) if absf(way.x) > absf(way.z) else Vector3(wide, .05, tread)
	for i in n:
		b.box(_plate, _at(0, 0, 0).translated(foot + way * ((i + .5) / n) + Vector3.UP * .03), size, false)
	for s: float in [-.5, .5]:
		b.bar(yellow, foot + across * wide * s + Vector3.UP * -.1, head + across * wide * s + Vector3.UP * -.1, .2)
		b.bar(yellow, foot + across * wide * s + Vector3.UP * .95, head + across * wide * s + Vector3.UP * .95, .05)


## A ladder to climb, with rails that go on above the floor it leads to.
func _ladder(foot: Vector3, top: float, out: Vector3) -> void:
	ladders.append(Ladder.new(foot, top, out))
	var side := out.cross(Vector3.UP)
	var rungs := foot - out * Ladder.GAP
	for s: float in [-.26, .26]:
		var x := rungs + side * s
		b.box(yellow, Transform3D(Basis.IDENTITY, Vector3(x.x, (foot.y + top + 1.0) / 2, x.z)), Vector3(.06, top + 1.0 - foot.y, .06), false)
	var y := foot.y + Ladder.RUNG
	b.casts = false
	while y < top - .05:
		var p := Vector3(rungs.x, y, rungs.z)
		b.bar(steel, p - side * .26, p + side * .26, .035)
		y += Ladder.RUNG
	b.casts = true


# --- Hull and deck ----------------------------------------------------------------

func _hull() -> void:
	var holes := []
	for s: float in [-1.0, 1.0]:
		holes.append(_hole(s, 24.0, 28.6, -11.85, -10.15))  # stairs to the hold
		holes.append(_hole(s, 15.5, 16.8, 8.4, 9.6))  # ladder to the pump room
		holes.append(_hole(s, 30.5, 31.8, 10.9, 12.1))  # ladder to the hold
		holes.append(_hole(s, 6.75, 8.45, -1.0, 3.6))  # stairs in the deckhouse
	_slab(_deck, -53, 53, -19.4, 19.4, 0, .3, holes)
	# Indoors the floor is dry.
	b.casts = false
	_slab(_pale_floor, -HOUSE, HOUSE, -HOUSE, HOUSE, .012, .01, [holes[3], holes[7]])
	# And painted white on the side seen from below.
	for i in 5:
		var x0: float = [-HULL, -FORE, -BEND, BEND, FORE][i]
		var x1: float = [-FORE, -BEND, BEND, FORE, HULL][i]
		var deep := BEND if i in [1, 2, 3] else 13.6
		_slab(_white, x0, x1, -deep, deep, -.3, .012, holes.filter(func(h: Array) -> bool: return h[0] >= x0 and h[1] <= x1))
	for z: float in [-19.2, 19.2]:
		for i in 26:  # ribs that hold up the bulwark
			b.block(_wet_white, -50 + i * 4.0, 0, z - signf(z) * .22, Vector3(.1, 1.0, .3), 0, false)
		b.block(_wet_white, 0, 1.12, z, Vector3(106, .08, .34), 0, false)
	b.casts = true
	for z: float in [-19.2, 19.2]:
		b.block(_wet_white, 0, 0, z, Vector3(106, 1.15, .16))
	for s: float in [-1.0, 1.0]:
		# Coamings round the openings, open where one goes down.
		for z: float in [-11.95, -10.05]:
			b.box(yellow, _at(s * 26.3, .12, z), Vector3(4.6, .24, .1), false)
			_railing(Vector3(s * 24.0, 0, z), Vector3(s * 28.6, 0, z))
		_railing(Vector3(s * 23.95, 0, -11.95), Vector3(s * 23.95, 0, -10.05))
		_stairs(Vector3(s * 22.4, HOLD, -11.0), Vector3(s * 28.6, 0, -11.0), 1.5)
		_hatch(s, 15.5, 16.8, 8.4, 9.6)
		_hatch(s, 30.5, 31.8, 10.9, 12.1)
		_ladder(Vector3(s * 16.0, HOLD, 9.0), 0, Vector3(s, 0, 0))
		_ladder(Vector3(s * 31.0, HOLD, 11.5), 0, Vector3(s, 0, 0))


## A low steel frame round a ladder's opening, with the lid thrown back.
func _hatch(s: float, x0: float, x1: float, z0: float, z1: float) -> void:
	for z: float in [z0 - .05, z1 + .05]:
		b.box(yellow, _at(s * (x0 + x1) / 2, .1, z), Vector3(x1 - x0, .2, .1), false)
	b.box(yellow, _at(s * (x1 + .05), .1, (z0 + z1) / 2), Vector3(.1, .2, z1 - z0 + .2), false)
	b.box(steel, Transform3D(Basis(Vector3.BACK, -s * .25), Vector3(s * (x1 + .28), .62, (z0 + z1) / 2)), Vector3(.06, 1.2, z1 - z0))


# --- Deckhouse ----------------------------------------------------------------------

func _house() -> void:
	const H := HOUSE
	const HIGH := UP - .25
	for s: float in [-1.0, 1.0]:
		# Outer walls: two doors and two windows to each end, one door and two windows to each side.
		b.wall(_white, Vector3(s * H, 0, -H), Vector3(s * H, 0, H), HIGH, .2, [[3.1, 4.9, 0, 2.3], [6.4, 7.8, 1.1, 2.0], [10.6, 12.0, 1.1, 2.0], [14.6, 16.4, 0, 2.3]])
		b.wall(_white, Vector3(-H, 0, s * H), Vector3(H, 0, s * H), HIGH, .2, [[2.6, 4.4, 1.1, 2.0], [8.0, 10.0, 0, 2.3], [13.6, 15.4, 1.1, 2.0]])
		# A passage across the ship, with a mess room and a store beside it.
		b.wall(_green, Vector3(s * 1.7, 0, -H + .1), Vector3(s * 1.7, 0, H - .1), HIGH, .14, [[2.0, 3.6, 0, 2.2], [7.9, 9.9, 0, 2.2], [14.2, 15.8, 0, 2.2]])
		b.wall(_green, Vector3(minf(s * 1.7, s * H), 0, 4.4), Vector3(maxf(s * 1.7, s * H), 0, 4.4), HIGH, .14, [[3.0, 4.6, 0, 2.2]])
		# Down to the engine room, and up to the bridge.
		_stairs(Vector3(s * 7.6, HOLD, 5.2), Vector3(s * 7.6, 0, -1.0), 1.5)
		_railing(Vector3(s * 6.7, .01, -1.0), Vector3(s * 6.7, .01, 3.65))
		_railing(Vector3(s * 6.7, .01, 3.65), Vector3(s * 8.5, .01, 3.65))
		_stairs(Vector3(s * 4.6, 0, -7.2), Vector3(s * 4.6, UP, -2.2), 1.5)
		# Portholes and a white band outside, only to look at.
		b.casts = false
		b.block(_paint(Color(.12, .22, .36)), s * (H + .11), 2.62, 0, Vector3(.02, .22, H * 2), 0, false)
		b.casts = true
	var holes := []
	for s: float in [-1.0, 1.0]:
		holes.append(_hole(s, 3.75, 5.45, -6.6, -2.2))
	_slab(_plate, -H - .1, H + .1, -H - .1, H + .1, UP, .25, holes)


func _bridge() -> void:
	const X := 6.6
	const Z := 8.0
	const HIGH := TOP - UP - .25
	for s: float in [-1.0, 1.0]:
		# Windows nearly all the way round; their glass is long gone.
		var panes := [[.4, 2.9, 1.05, 2.2], [3.2, 5.7, 1.05, 2.2], [6.0, 8.5, 1.05, 2.2], [8.8, 11.0, 1.05, 2.2], [11.3, 12.9, 0, 2.2], [13.2, 15.6, 1.05, 2.2]]
		b.wall(_white, Vector3(s * X, UP, -Z), Vector3(s * X, UP, Z), HIGH, .16, panes)
		b.wall(_white, Vector3(-X, UP, s * Z), Vector3(X, UP, s * Z), HIGH, .16, [[.6, 2.8, 1.05, 2.2], [3.1, 5.2, 1.05, 2.2], [5.7, 7.5, 0, 2.2], [8.0, 10.1, 1.05, 2.2], [10.4, 12.6, 1.05, 2.2]])
		# The walkway round it, with a gap in the rail to drop from at each corner.
		_railing(Vector3(s * H_RAIL, UP, -6.8), Vector3(s * H_RAIL, UP, 5.6))
		_railing(Vector3(s * H_RAIL, UP, 7.4), Vector3(s * H_RAIL, UP, H_RAIL))
		_railing(Vector3(s * H_RAIL, UP, -H_RAIL), Vector3(s * H_RAIL, UP, -8.4))
		for z: float in [-1.0, 1.0]:
			_railing(Vector3(s * 1.5, UP, z * H_RAIL), Vector3(s * H_RAIL, UP, z * H_RAIL))
			_wing(s, z)
		# Consoles under the front windows, and a chart table.
		b.block(dark_paint, s * 5.75, UP, 0, Vector3(.9, .95, 4.6))
		b.box(_paint(Color(.36, .39, .40)), Transform3D(Basis(Vector3.BACK, s * .35), Vector3(s * 5.7, UP + 1.02, 0)), Vector3(.8, .08, 4.5), false)
		b.casts = false
		for i in 5:
			b.box(Materials.glow([Color(.2, .9, .5), Color(.9, .6, .2), Color(.3, .7, 1.0)][i % 3], .8), Transform3D(Basis(Vector3.BACK, s * .35), Vector3(s * 5.68, UP + 1.07, -1.8 + i * .9)), Vector3(.34, .02, .5), false)
		b.casts = true
		# Rails round the way down.
		_railing(Vector3(s * 3.7, UP, -6.6), Vector3(s * 3.7, UP, -2.2))
		_railing(Vector3(s * 5.5, UP, -6.6), Vector3(s * 5.5, UP, -2.2))
		_railing(Vector3(s * 3.7, UP, -6.6), Vector3(s * 5.5, UP, -6.6))
		b.block(wood, s * 1.3, UP, 5.2, Vector3(1.9, .92, 1.1))
	b.block(dark_paint, 0, UP, -.4, Vector3(1.0, 1.15, .7))  # the wheel stand
	b.box(_wet_white, _at(0, TOP - .125, 0), Vector3(X * 2 + 1.0, .25, Z * 2 + .8))
	# Funnel, mast and radar on the roof.
	b.block(_paint(Color(.12, .22, .36)), 0, TOP, 3.4, Vector3(4.2, 4.2, 3.0))
	b.block(_paint(PAINT[2]), 0, TOP + 2.4, 3.4, Vector3(4.24, .8, 3.04), 0, false)
	for x: float in [-1.0, 0.0, 1.0]:
		b.cylinder(dark_paint, _at(x, TOP + 4.5, 3.4), .3, 1.2, false, 12)
	b.block(_white, 0, TOP, -3.4, Vector3(.4, 7.0, .4), 0, false)
	b.block(_white, 0, TOP + 4.6, -3.4, Vector3(4.4, .14, .14), 0, false)
	b.block(_white, .3, TOP + 3.0, -3.0, Vector3(3.2, .22, .3), .4, false)
	b.cylinder(_white, _at(2.0, TOP + .8, -5.2), .7, 1.4, false, 14)


const H_RAIL := HOUSE + .02


## A wing of the bridge: a walkway out over the side deck, with a ladder down on each side.
func _wing(s: float, z: float) -> void:
	if s > 0:
		b.box(_deck, _at(0, UP - .1, z * 13.6), Vector3(3.0, .2, 9.1))
		b.box(_wet_white, _at(0, UP + .5, z * 18.1), Vector3(3.0, 1.0, .1))
		b.block(_white, 0, UP - .5, z * 13.6, Vector3(.3, .3, 9.0), 0, false)
		for x: float in [-1.2, 1.2]:
			b.block(_white, x, 0, z * 17.6, Vector3(.18, UP - .2, .18))
	_railing(Vector3(s * 1.5, UP, z * 9.02), Vector3(s * 1.5, UP, z * 15.9))
	_railing(Vector3(s * 1.5, UP, z * 16.9), Vector3(s * 1.5, UP, z * 18.1))
	_ladder(Vector3(s * (1.5 + Ladder.GAP), 0, z * 16.4), UP, Vector3(s, 0, 0))


# --- Below --------------------------------------------------------------------------

func _engine_room() -> void:
	const HIGH := -HOLD - .3
	b.box(_plate, _at(0, HOLD - .15, 0), Vector3(HULL * 2 + .4, .3, 27.4))
	for s: float in [-1.0, 1.0]:
		b.wall(_green, Vector3(-BEND, HOLD, s * BEND), Vector3(BEND, HOLD, s * BEND), HIGH, .3)
		b.wall(_green, Vector3(s * BEND, HOLD, -BEND), Vector3(s * BEND, HOLD, BEND), HIGH, .24, [[1.6, 3.4, 0, 2.3], [9.0, 11.0, 0, 2.4], [16.8, 18.6, 0, 2.3]])
		for z: float in [-4.1, 4.1]:
			_engine(s * 2.95, z, s)
		# Control desks give the middle something to crouch behind.
		b.block(_green, s * 3.4, HOLD, 0, Vector3(.7, 1.1, 1.7))
		b.box(dark_paint, _at(s * 3.4, HOLD + 1.13, 0), Vector3(.8, .06, 1.8), false)
		# Switchboards along the wall.
		for i in 3:
			b.block(_paint(Color(.42, .45, .46)), s * (2.0 + i * 1.15), HOLD, -9.5, Vector3(1.1, 2.1, .6))
			b.casts = false
			b.block(dark_paint, s * (2.0 + i * 1.15), HOLD + 1.3, -9.18, Vector3(.7, .5, .04), 0, false)
			b.casts = true
		b.cylinder(_paint(PAINT[0]), _at(s * 2.6, HOLD + 1.1, 8.9), .7, 2.2)
	# Pipes under the ceiling.
	b.casts = false
	for z: float in [-7.4, -7.0, -1.9, 1.9, 6.6, 7.1]:
		b.cylinder(steel if absf(z) > 5 else _paint(PAINT[2]), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, -.62, z)), .12, 19.6, false, 10)
	for x: float in [-6.0, 0.0, 6.0]:
		b.block(_green, x, -.62, 0, Vector3(.2, .32, 19.6), 0, false)
	b.casts = true


## Half of a diesel engine, taller than a person, with its cylinder heads and exhausts.
func _engine(x: float, z: float, s: float) -> void:
	b.block(_green, x, HOLD, z, Vector3(3.9, 1.0, 2.0))
	b.block(_green, x, HOLD + 1.0, z, Vector3(3.7, 1.15, 1.4))
	b.casts = false
	for i in 4:
		var at := x - 1.35 + i * .9
		b.block(steel, at, HOLD + 2.15, z, Vector3(.6, .35, .9), 0, false)
		b.cylinder(rust, _at(at, HOLD + 2.75, z + .25), .11, .7, false, 8)
		for side: float in [-1.0, 1.0]:
			b.block(dark_paint, at, HOLD + .25, z + side * 1.01, Vector3(.6, .5, .04), 0, false)
			b.block(steel, at, HOLD + 1.3, z + side * .72, Vector3(.5, .5, .06), 0, false)
	b.cylinder(rust, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, HOLD + 3.1, z + .25)), .24, 3.8, false, 12)
	b.casts = true
	b.solid("metal", _at(x, HOLD + 2.35, z), Vector3(3.7, .5, .9))
	b.block(yellow, x - s * 2.1, HOLD, z, Vector3(.24, .5, 1.2), 0, false)


func _below(side: float) -> void:
	const HIGH := -HOLD - .3
	var x0 := minf(side * BEND, side * FORE)
	var x1 := maxf(side * BEND, side * FORE)
	for z: float in [-BEND, BEND]:
		b.wall(_white, Vector3(x0, HOLD, z), Vector3(x1, HOLD, z), HIGH, .3)
	for z: float in [-1.7, 1.7]:
		b.wall(_white, Vector3(x0, HOLD, z), Vector3(x1, HOLD, z), HIGH, .16, [[4.2, 5.8, 0, 2.3]])
	b.wall(_white, Vector3(side * FORE, HOLD, -13.6), Vector3(side * FORE, HOLD, 13.6), HIGH, .24, [[6.0, 7.8, 0, 2.3], [12.6, 14.6, 0, 2.4], [19.4, 21.2, 0, 2.3]])
	# Hold.
	var h0 := minf(side * FORE, side * HULL)
	var h1 := maxf(side * FORE, side * HULL)
	for z: float in [-13.6, 13.6]:
		b.wall(rust, Vector3(h0, HOLD, z), Vector3(h1, HOLD, z), HIGH, .3)
		b.casts = false
		for i in 7:
			b.block(rust, side * (FORE + 1.2 + i * 2.0), HOLD, z - signf(z) * .25, Vector3(.14, HIGH, .24), 0, false)
		b.casts = true
	b.wall(rust, Vector3(side * HULL, HOLD, -13.6), Vector3(side * HULL, HOLD, 13.6), HIGH, .3)
	b.casts = false
	for i in 4:
		b.block(rust, side * (FORE + 2.5 + i * 3.2), -.62, 0, Vector3(.24, .32, 27), 0, false)
	for z: float in [-.9, .9]:
		b.cylinder(steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 15, -.6, z)), .1, 9.8, false, 10)
	b.casts = true
	_container(side * 27.0, HOLD, -3.6, 0, PAINT[1])
	_container(side * 27.0, HOLD, 3.8, 0, PAINT[2], true)
	_container(side * 31.6, HOLD, -9.4, PI / 2, PAINT[3])
	_crate(side * 23.0, HOLD, 1.4, 1.3, .2)
	_crate(side * 23.2, HOLD, 8.6, 1.4, .1)
	_crate(side * 24.6, HOLD, 8.4, 1.0, .4)
	_crate(side * 28.0, HOLD, 10.6, 1.3, -.2)
	_crate(side * 31.9, HOLD, 1.0, 1.4, .1)
	_crate(side * 26.4, HOLD, -8.4, 1.2, .3)
	# Pump room.
	for z: float in [4.2, 7.0]:
		b.cylinder(_paint(PAINT[1]), _at(side * 12.2, HOLD + 1.2, z), .85, 2.4)
	b.block(_green, side * 15.6, HOLD, 5.2, Vector3(1.8, 1.1, 1.0))
	b.cylinder(_green, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 15.6, HOLD + 1.35, 5.2)), .35, 1.7, false, 14)
	b.block(_green, side * 18.6, HOLD, 8.4, Vector3(1.1, 1.9, 1.8))


# --- Cargo --------------------------------------------------------------------------

## [x, z, containers on each other, colour, whether the lowest is open at both ends].
## The rows are 2.45 m apart; the ways between blocks are at z 0, 8.5
## (wide near the deckhouse, narrow by the ends) and by the rails.
const STACKS := [
	[15.55, -3.45, 1, 0, false], [15.55, 3.45, 1, 4, true],
	[15.55, -11.15, 2, 2, true], [15.55, -13.6, 1, 4, false], [15.55, 11.15, 1, 1, false], [15.55, 13.6, 2, 0, false],
	[25.65, -3.45, 2, 3, false], [25.65, 3.45, 2, 1, false], [25.65, 5.9, 2, 5, true],
	[25.65, -13.6, 2, 0, false], [25.65, 11.15, 2, 4, false], [25.65, 13.6, 1, 2, false],
	[35.05, -3.45, 3, 1, false], [35.05, -5.9, 2, 0, true], [35.05, 3.45, 2, 2, false], [35.05, 5.9, 3, 4, false],
	[35.05, -11.15, 2, 5, true], [35.05, -13.6, 3, 3, false], [35.05, 11.15, 3, 0, false], [35.05, 13.6, 2, 1, false],
]


func _cargo(side: float) -> void:
	for s: Array in STACKS:
		for i: int in s[2]:
			_container(side * s[0], i * 2.6, s[1], 0, PAINT[(s[3] + i * 2) % PAINT.size()], s[4] and i == 0)
	# Rods that lash the stacks to the deck, too thin to stop anything.
	b.casts = false
	for s: Array in STACKS:
		for e: float in [-1.0, 1.0]:
			var x: float = side * s[0] + e * 3.12
			b.bar(steel, Vector3(x, .05, s[1] - 1.0), Vector3(x, 2.6, s[1] + 1.0), .03)
			b.bar(steel, Vector3(x, .05, s[1] + 1.0), Vector3(x, 2.6, s[1] - 1.0), .03)
	b.casts = true


## A deck crane, laid up for sea with its arm resting forward over the stacks.
func _crane(side: float) -> void:
	var x := side * 20.6
	b.cylinder(_wet_white, _at(x, 5.0, 0), 1.15, 10.0)
	b.cylinder(yellow, _at(x, .2, 0), 1.45, .4, true)
	b.block(yellow, x, 10.0, 0, Vector3(3.4, 3.2, 3.0))
	b.block(glass, x + side * 1.72, 11.2, .7, Vector3(.06, 1.2, 1.1), 0, false)
	b.block(yellow, x - side * .8, 13.2, 0, Vector3(1.0, 3.4, 1.0), 0, false)
	var root := Vector3(x + side * 1.7, 11.0, 0)
	var tip := Vector3(side * 45.0, 10.4, 0)
	for z: float in [-.7, .7]:
		b.bar(yellow, root + Vector3(0, 0, z), tip + Vector3(0, 0, z * .4), .24)
		b.bar(yellow, root + Vector3(0, 1.3, z), tip + Vector3(0, .5, z * .4), .16)
		for i in 9:
			var p := root.lerp(tip, i / 9.0)
			var q := root.lerp(tip, (i + 1) / 9.0)
			b.bar(yellow, p + Vector3(0, 0, z * (1 - i / 15.0)), q + Vector3(0, lerpf(1.3, .5, (i + 1) / 9.0), z * (1 - i / 15.0)), .09)
	b.bar(steel, Vector3(x - side * .8, 16.5, 0), tip + Vector3.UP * .4, .06)
	b.block(yellow, side * 44.6, 0, 0, Vector3(.4, 10.4, .4), 0, false)  # the rest under its tip
	b.solid("metal", _at(side * 44.6, 5.2, 0), Vector3(.4, 10.4, .4))


# --- Side decks and ends --------------------------------------------------------------

func _side_decks(side: float) -> void:
	for z: float in [-1.0, 1.0]:
		_lifeboat(side * 6.0, z * 13.3)
	# Things too big for the stacks stand along the rails, so that nobody sees down the whole side.
	_container(side * 30.4, 0, -17.4, 0, PAINT[4])
	_vent(side * 10.6, -16.6)
	_winch(side * 14.0, -17.0, side)
	_winch(side * 36.6, 17.0, side)
	_locker(side * 21.4, -17.9, 2.2)
	_locker(side * 28.8, 16.4, 1.1)
	_locker(side * 21.0, 17.9, 1.1)
	_crate(side * 14.6, 0, 16.6, 1.2, .2)
	_vent(side * 38.4, -16.4)
	# Between the blocks.
	_locker(side * 11.0, -5.6, 1.1)
	_locker(side * 11.4, 8.5, 2.2)
	_locker(side * 20.6, -8.5, 1.1)
	_locker(side * 30.4, 8.5, 1.1)
	_crate(side * 10.6, 0, 2.6, 1.2, .1)
	_crate(side * 18.9, 0, 8.7, 1.1, .3)
	_crate(side * 30.2, 0, -4.4, 1.3, .2)
	_crate(side * 30.5, 0, 4.6, 1.2, -.1)
	_vent(side * 31.0, -7.3)
	# Low cover where the ways are wide.
	_locker(side * 16.0, -6.2, 1.1)
	_crate(side * 25.4, 0, -6.4, 1.2, .2)
	_winch(side * 13.4, 6.0, side)


## A steel box for gear; the low ones can be fired over.
func _locker(x: float, z: float, tall: float) -> void:
	b.block(_wet_white, x, 0, z, Vector3(1.8, tall, 1.3))
	b.casts = false
	b.block(_paint(PAINT[2]), x, tall - .12, z, Vector3(1.88, .1, 1.38), 0, false)
	for k: float in [-.45, .45]:
		b.block(dark_paint, x + k, tall * .45, z, Vector3(.08, .16, 1.34), 0, false)
	b.casts = true


func _vent(x: float, z: float) -> void:
	b.cylinder(_wet_white, _at(x, .9, z), .5, 1.8, true, 16)
	b.cylinder(yellow, _at(x, 1.95, z), .85, .4, true, 16)


func _winch(x: float, z: float, side: float) -> void:
	b.block(dark_paint, x, 0, z, Vector3(2.6, .3, 1.8))
	b.cylinder(_green, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, .85, z)), .55, 1.3)
	b.cylinder(rust, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, .85, z)), .62, .9, false)
	b.block(_green, x + side * .95, .3, z, Vector3(.7, 1.0, 1.5))


func _lifeboat(x: float, z: float) -> void:
	var orange := _wet(_paint(Color(.78, .27, .06)))
	for k: float in [-1.8, 1.8]:
		b.block(_white, x + k, 0, z, Vector3(.24, 1.0, 1.9))
		b.bar(_white, Vector3(x + k * 1.3, 0, z - 1.3), Vector3(x + k * 1.3, 3.0, z - 1.3), .18)
		b.bar(_white, Vector3(x + k * 1.3, 3.0, z - 1.3), Vector3(x + k * 1.3, 3.0, z + .4), .16)
	b.block(orange, x, .75, z, Vector3(4.6, 1.0, 2.1))
	b.block(orange, x, 1.75, z, Vector3(3.8, .7, 1.7))
	for e: float in [-1.0, 1.0]:
		b.box(orange, Transform3D(Basis(Vector3.UP, PI / 4), Vector3(x + e * 2.3, 1.25, z)), Vector3(1.48, 1.0, 1.48), false)
	b.casts = false
	b.block(_white, x, 1.6, z, Vector3(4.9, .1, 2.2), 0, false)
	for i in 4:
		b.block(glass, x - 1.35 + i * .9, 1.95, z, Vector3(.4, .3, 1.74), 0, false)
	b.casts = true


func _end(side: float) -> void:
	# The breakwater hides each spawn, and things behind its gaps hide what one could see through them.
	for z: Array in [[-14.9, -10.0], [-7.0, -1.3], [1.3, 7.0], [10.0, 14.9]]:
		b.block(_wet_white, side * 40.6, 0, (z[0] + z[1]) / 2, Vector3(.2, 2.6, z[1] - z[0]))
		b.casts = false
		for k in 3:
			b.box(_white, Transform3D(Basis(Vector3.BACK, side * .3), Vector3(side * 41.0, 1.0, lerpf(z[0] + .3, z[1] - .3, k / 2.0))), Vector3(.08, 2.2, .1), false)
		b.casts = true
	b.block(_green, side * 43.2, 0, 0, Vector3(1.7, 2.3, 3.0))
	for z: float in [-8.5, 8.5]:
		b.block(_wet_white, side * 43.4, 0, z, Vector3(1.6, 2.4, 3.6))
	for z: float in [-17.0, 17.0]:
		b.block(_wet_white, side * 43.4, 0, z, Vector3(1.8, 2.4, 3.6))
	_winch(side * 47.0, -12.4, side)
	_winch(side * 47.0, 12.4, side)
	for z: float in [-15.6, -5.0, 5.0, 15.6]:
		for k: float in [-.35, .35]:
			b.cylinder(dark_paint, _at(side * 50.8, .35, z + k), .17, .7, true, 12)
	b.block(_wet_white, side * 52.3, 0, 0, Vector3(.6, 2.5, 39))
	for z: float in [-17.4, -13.4, -10.4, -7.4, -3.6, -1.2, 1.2, 3.6, 7.4, 10.4, 13.4, 17.4]:
		spawns[0 if side < 0 else 1].append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * 49.2, .05, z)))


## Things standing about, against walls and in nooks. The same at both ends.
func _clutter(side: float) -> void:
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1, y := 0.0) -> void:
		_thing(name, side * x, y, z, side * yaw, kind, count)
	# Mess room and store.
	put.call("bench", 4.0, 1.0, 0, "wood")
	put.call("cupboard", 2.2, -2.6, 90, "wood")
	put.call("carton", 8.5, 8.4, 0, "wood", 3)
	put.call("carton", 8.4, 7.75, 20, "wood")
	put.call("cabinet", 2.2, 8.2, 90, "metal")
	put.call("chair", 3.0, 6.0, 40, "wood")
	put.call("fuse_box", 1.86, 1.4, 90, "metal", 1, 1.2)
	# Workshop.
	put.call("desk", 13.0, -9.2, 0, "wood", 1, HOLD)
	put.call("tool_chest", 14.8, -9.4, 0, "metal", 1, HOLD)
	put.call("metal_rack", 17.0, -9.55, 0, "metal", 1, HOLD)
	put.call("welder", 18.9, -9.2, 0, "metal", 1, HOLD)
	put.call("generator", 17.2, -4.9, 90, "metal", 1, HOLD)
	put.call("compressor", 13.2, -4.9, 0, "metal", 1, HOLD)
	put.call("gas", 10.6, -9.4, 20, "metal", 1, HOLD)
	put.call("gas", 11.0, -9.45, 90, "metal", 1, HOLD)
	# Hold and engine room.
	put.call("crate_military", 21.0, -5.0, 90, "wood", 2, HOLD)
	put.call("crate_green", 33.2, 6.4, 0, "wood", 2, HOLD)
	put.call("hand_truck", 21.0, 12.8, 0, "metal", 1, HOLD)
	put.call("jerrycan", 9.4, -4.6, 90, "metal", 1, HOLD)
	put.call("tool_chest", 7.0, -9.4, 0, "metal", 1, HOLD)
	# On deck, in the lee of something.
	put.call("generator", 9.6, -13.2, 90, "metal")
	put.call("crate_military", 41.4, -12.4, 90, "wood", 2)
	put.call("crate_military", 41.4, 4.2, 90, "wood", 2)
	put.call("crate_green", 45.0, 0.6, 0, "wood")
	put.call("jerrycan", 41.2, -4.0, 60, "metal")


func _patrol() -> void:
	for s: float in [-1.0, 1.0]:
		for p: Vector2 in [Vector2(10.7, 0), Vector2(18.8, 3.5), Vector2(22.4, -4), Vector2(30.4, 2.2), Vector2(30.4, -2.2), Vector2(38.8, 0), Vector2(26, 0),
				Vector2(15, 0), Vector2(15, -8.5), Vector2(24, -8.5), Vector2(33, -8.5), Vector2(24, 8.5), Vector2(35, 8.5), Vector2(20.4, -12.5), Vector2(20.4, 12.5),
				Vector2(30.4, -13), Vector2(29.8, 13.4), Vector2(17.4, -16.8), Vector2(25.4, -17), Vector2(35, -17.2), Vector2(16.8, 17), Vector2(25.4, 17.2), Vector2(33.4, 17),
				Vector2(39, 12), Vector2(39, -12), Vector2(10.8, -12), Vector2(10.8, 12.4), Vector2(5, 17), Vector2(5, -17), Vector2(5, 10.4), Vector2(5, -10.4),
				Vector2(45.8, 4), Vector2(45.8, -4), Vector2(3.6, 3), Vector2(4.6, 7)]:
			patrol_points.append(Vector3(p.x * s, 0, p.y))
		for p: Vector2 in [Vector2(1.6, 0), Vector2(8.6, -5), Vector2(5.4, 0), Vector2(5, 7), Vector2(5, -7), Vector2(15, 0), Vector2(15, -6.6), Vector2(14.4, 7.4),
				Vector2(22, -7.4), Vector2(22, 5), Vector2(29.4, 0), Vector2(26, 11.8), Vector2(28.6, -7), Vector2(32.6, -3.6)]:
			patrol_points.append(Vector3(p.x * s, HOLD, p.y))
		for p: Vector2 in [Vector2(2.4, 1), Vector2(2.6, -4), Vector2(8, 0)]:
			patrol_points.append(Vector3(p.x * s, UP, p.y))


# --- Out of reach, and light ------------------------------------------------------------

func _backdrop() -> void:
	var far := LevelBuilder.new(self)
	var red := _paint(Color(.34, .10, .08))
	var black := _paint(Color(.07, .08, .10))
	for z: float in [-19.35, 19.35]:
		far.block(black, 0, -7.0, z, Vector3(106, 6.7, .2), 0, false)
		far.block(red, 0, -16.0, z, Vector3(106, 9.0, .2), 0, false)
	# The bow narrows; the stern is cut off square. Both are raised, behind the walls at the ends.
	for i in 15:
		var wide := 38.6 * sqrt(1.0 - pow((i + .5) / 15.0, 2.2))
		far.block(_wet_white, 53.2 + i * 1.2, 1.0, 0, Vector3(1.21, 1.6, wide), 0, false)
		far.block(black, 53.2 + i * 1.2, -7.0, 0, Vector3(1.21, 8.0, wide), 0, false)
		far.block(red, 53.2 + i * 1.2, -16.0, 0, Vector3(1.21, 9.0, wide), 0, false)
	far.block(_wet_white, -57.4, 1.0, 0, Vector3(9.4, 1.6, 38.6), 0, false)
	far.block(black, -57.4, -7.0, 0, Vector3(9.4, 8.0, 38.6), 0, false)
	far.block(red, -57.4, -16.0, 0, Vector3(9.4, 9.0, 38.6), 0, false)
	far.block(_white, 60, 2.6, 0, Vector3(.5, 9.0, .5), 0, false)
	far.block(_white, -60, 2.6, 0, Vector3(.4, 6.0, .4), 0, false)
	for s: float in [-1.0, 1.0]:
		far.cylinder(_green, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(57, 3.5, s * 5)), .9, 2.4, false)
		far.cylinder(_green, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-56, 3.5, s * 7)), .9, 2.4, false)
	far.finish()
	storm = Storm.new()
	storm.setup(self)
	add_child(storm)


func _light() -> void:
	_daylight()
	# What is left of the evening behind the clouds. Lightning comes from the same side, only much brighter.
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_color = Color(.70, .82, 1.0)
	sun.light_energy = Storm.DUSK
	environment.fog_light_color = Color(.15, .18, .21)
	environment.fog_density = .011
	environment.fog_sky_affect = .55
	environment.adjustment_saturation = .92
	_grade(.30, Color(.92, 1.02, 1.05), Color(.99, 1.0, .99))  # cold steel
	_photo_sky(40, .62, .30, Color(.70, .80, .90), Color(.03, .04, .045))
	# Floodlights: on the cranes, and on the front of the deckhouse.
	for s: float in [-1.0, 1.0]:
		_flood(Vector3(s * 18.8, 9.8, 1.6), Vector3(s * 14.0, 0, 5.0), 17, 50, 11.0, Color(1.0, .80, .52))
		_flood(Vector3(s * 22.4, 9.8, -1.6), Vector3(s * 29.5, 0, -5.0), 18, 50, 11.0, Color(1.0, .80, .52))
		for z: float in [-1.0, 1.0]:
			_flood(Vector3(s * 4.0, 2.75, z * 9.2), Vector3(s * 5.0, 0, z * 14.5), 9, 62, 5.5, Color(1.0, .84, .62))
		_flood(Vector3(s * 9.2, 2.7, 0), Vector3(s * 12.0, 0, 0), 8, 64, 5.0, Color(1.0, .84, .62))
		_flood(Vector3(s * 41.0, 3.2, 9.0), Vector3(s * 47.0, 0, 9.0), 11, 62, 6.0, Color(1.0, .80, .52))
		_flood(Vector3(s * 41.0, 3.2, -9.0), Vector3(s * 47.0, 0, -9.0), 11, 62, 6.0, Color(1.0, .80, .52))
		# Below, all of them point down, so that none shines through the deck.
		_tube(Vector3(s * 6.6, -.75, -5.0), 2.4)
		_tube(Vector3(s * 6.0, -.75, 7.8), 2.0)
		_tube(Vector3(s * 15.0, -.55, 0), 2.0)
		_tube(Vector3(s * 14.6, -.55, -6.4), 2.4)
		_tube(Vector3(s * 14.8, -.55, 6.6), 1.8)
		_tube(Vector3(s * 24.0, -.75, -8.0), 2.0, Color(1.0, .74, .46))
		_tube(Vector3(s * 24.6, -.75, 6.6), 2.0, Color(1.0, .74, .46))
		_tube(Vector3(s * 30.0, -.75, .2), 2.0, Color(1.0, .74, .46))
		_tube(Vector3(s * 5.4, UP - .4, 1.0), 1.8)
		_tube(Vector3(s * 5.4, UP - .4, 6.8), 1.5)
	_tube(Vector3(0, -.75, 0), 3.0)
	_tube(Vector3(0, UP - .4, 5.0), 1.6)
	_tube(Vector3(0, UP - .4, -5.0), 1.6)
	_tube(Vector3(0, TOP - .4, 0), 1.1, Color(.9, .35, .22))


func _flood(from: Vector3, to: Vector3, reach: float, angle: float, power: float, colour: Color) -> void:
	var lamp := SpotLight3D.new()
	lamp.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < .98 else Vector3.RIGHT)
	lamp.spot_range = reach
	lamp.spot_angle = angle
	lamp.light_energy = power
	lamp.light_color = colour
	add_child(lamp)
	_fitting(from, Vector3(.5, .16, .5))


func _tube(at: Vector3, power: float, colour := Color(.86, .95, 1.0)) -> void:
	_flood(at, at + Vector3.DOWN, 7.5, 78, power * 2.6, colour)


## How far one makes people out on deck: not far in the dark and rain, but lightning shows everyone.
func sight(tick: float) -> float:
	return lerpf(storm.dim, super(tick), smoothstep(.15, .5, storm.flash(tick)))


## How far sounds carry: thunder drowns them.
func hush(tick: float) -> float:
	return 1.0 - .8 * storm.thunder(tick)


func begin(m: Match) -> void:
	storm.begin(m)


func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .4 + .8
	var eye := Vector3(sin(a) * 40, 9.5 + sin(time * .07) * 1.5, cos(a) * 25)
	return Transform3D(Basis.looking_at(Vector3(4, 2.5, 0) - eye), eye)
