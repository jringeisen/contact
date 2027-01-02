extends Level
## "Kingpost": a building site around a tower crane. 92 x 72 metres, three lanes, mirrored
## left to right so neither team has the better end.
##   north: a concrete frame, two floors and a roof (z -32..-14)   middle: the crane
##   south: the compound, with a covered walkway (z 12..34)
## The crane has a ring at 7.2 m, reached by ladders at both sides and by a bridge from the
## frame's roof, and a deck at 14.4 m, reached by ladders from the ring. The deck sees most of
## the open ground, but its rails stop no bullets, and both ends of the level, the frame's
## floors, the walkway and the culverts are hidden from it.

const RING := 7.2
const DECK := 14.4
const RING_HALF := 3.8
const DECK_HALF := 2.4
const FLOOR := 3.6  ## of the frame's middle storey
const FRAME_X := 17.0
const FRAME_Z := [-32.0, -14.0]
const WHITE := Color(.70, .71, .69)

var _ply: Material
var _pale: Material
var _dirt: Material
var _net: Material


func _init() -> void:
	half = Vector2(46, 36)
	lid = 30.0
	walk_top = 17.0
	circle = Vector3(33, 29, 21)
	haze = .001
	# Both compounds, half of each in view from the deck, and the foot of the crane, which is not.
	points = [[Vector3(-23, 0, 20), 4.5], [Vector3.ZERO, 6.0], [Vector3(23, 0, 20), 4.5]]


func _build() -> void:
	_rng.seed = 5  # the same on every computer, or cover would differ between two who play together
	_ply = Materials.get_material("wood", Color(.86, .74, .56), 1.6)
	_pale = Materials.get_material("concrete", Color(1.12, 1.1, 1.05), 3.2)
	_dirt = Materials.get_material("gravel", Color(.86, .74, .60), 3.4)
	_net = Materials.get_material("fabric", Color(.20, .40, .32), 1.4)
	_ground()
	_edges()
	_crane()
	_frame()
	for side: float in [-1.0, 1.0]:
		_middle(side)
		_compound(side)
		_end(side)
		_clutter(side)
	_walkway()
	_digger()
	lookouts = [Vector3(0, DECK, 6.8), Vector3(1.6, DECK, 1.5), Vector3(-1.6, DECK, 1.5)]


func _at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


# --- Ground and edges -------------------------------------------------------------

func _ground() -> void:
	b.box(_dirt, _at(0, -.5, 0), Vector3(108, 1, 88))
	b.casts = false
	# The haul road, the slab the crane stands on, and mats laid for the machines.
	for side: float in [-1.0, 1.0]:
		b.block(asphalt, side * 27.5, 0, 0, Vector3(37, .02, 7.0), 0, false)
		b.block(dark_concrete, side * 9.6, 0, 27.5, Vector3(7.0, .02, 9.0), 0, false)
	b.block(concrete, 0, 0, 0, Vector3(18, .025, 17), 0, false)
	for i in 5:
		b.block(wood, -3.2 + i * 1.6, 0, 27.5, Vector3(1.4, .05, 8.0), 0, false)
	b.casts = true


func _edges() -> void:
	# North: the backs of neighbouring buildings.
	for i in 8:
		var x := -40.25 + i * 11.5
		var tall: float = [15.0, 12.0, 17.0, 13.5, 13.5, 17.0, 12.0, 15.0][i]
		b.block(brick if i % 2 == 0 else _pale, x, 0, -half.y - .5, Vector3(11.5, tall, 1.0))
		b.block(dark_concrete, x, tall, -half.y - .5, Vector3(11.6, .3, 1.3))
		b.casts = false
		for row in floori(tall / 3.4) - 1:
			for k: float in [-3.6, 0.0, 3.6]:
				b.block(glass, x + k, 4.6 + row * 3.3, -half.y + .01, Vector3(1.3, 1.7, .06), 0, false)
				b.block(dark_concrete, x + k, 4.45 + row * 3.3, -half.y + .05, Vector3(1.6, .14, .2), 0, false)
		b.casts = true
	# South: a painted hoarding along the street.
	for i in 38:
		var x := -45.1 + i * 2.44
		b.block(Materials.get_material("paint", BLUE if i % 6 < 3 else WHITE, 2.4), x, 0, half.y + .12, Vector3(2.44, 2.9, .2))
		b.block(wood, x - 1.22, 0, half.y - .02, Vector3(.1, 3.0, .1), 0, false)
	b.block(wood, 0, 2.9, half.y + .1, Vector3(93, .1, .3), 0, false)
	# Ends: neighbours under repair, behind scaffolding and green netting.
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x + .5)
		b.block(brick, x, 0, 0, Vector3(1.0, 13.0, half.y * 2 + 2))
		b.block(dark_concrete, x, 13.0, 0, Vector3(1.4, .4, half.y * 2 + 2))
		b.casts = false
		for z in range(-34, 35, 4):
			b.block(steel, x - side * .62, 0, z, Vector3(.07, 12.6, .07), 0, false)
			b.block(_net, x - side * .66, 4.4, z + 2, Vector3(.03, 7.6, 3.9), 0, false)
		for y: float in [2.2, 4.3, 6.4, 8.5, 10.6]:
			b.block(steel, x - side * .62, y, 0, Vector3(.06, .06, 70), 0, false)
			b.block(_ply, x - side * .52, y - .08, 0, Vector3(.3, .06, 70), 0, false)
		b.casts = true


# --- The crane --------------------------------------------------------------------

func _crane() -> void:
	const M := 1.1  # half the mast's width
	b.block(dark_concrete, 0, 0, 0, Vector3(5.0, .9, 5.0))
	for x: float in [-M, M]:
		for z: float in [-M, M]:
			b.block(yellow, x, .9, z, Vector3(.24, DECK - 1.0, .24))
	_lattice(.9, DECK - .3, M, 6)
	_ring()
	_deck()
	_jibs()


## Rungs of bracing round a square mast.
func _lattice(from: float, to: float, m: float, bays: int) -> void:
	var h := (to - from) / bays
	for i in bays:
		var y := from + i * h
		for turn in 4:
			var r := Basis(Vector3.UP, turn * PI / 2)
			b.bar(yellow, r * Vector3(-m, y, m), r * Vector3(m, y + h, m), .10)
			b.bar(yellow, r * Vector3(-m, y + h, m), r * Vector3(m, y + h, m), .10)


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
				b.box(mat, _at((x + h[0]) / 2, top - thick / 2, middle), Vector3(h[0] - x, thick, cuts[i + 1] - cuts[i]))
			x = h[1]


func _ring() -> void:
	const R := RING_HALF
	_slab(steel, -R, R, -R, R, RING, .12, [[-1.0, 1.0, -1.0, 1.0]])
	for s: float in [-1.0, 1.0]:
		b.block(yellow, 0, RING - .32, s * R, Vector3(R * 2, .2, .12), 0, false)
		b.block(yellow, s * R, RING - .32, 0, Vector3(.12, .2, R * 2), 0, false)
		for z: float in [-1.1, 1.1]:
			b.bar(yellow, Vector3(s * 1.1, RING - 2.7, z), Vector3(s * R, RING - .2, z), .14)
			b.bar(yellow, Vector3(z, RING - 2.7, s * 1.1), Vector3(z, RING - .2, s * R), .14)
		# Rails, open where the ladders come up and where the bridge leaves.
		_railing(Vector3(s * R, RING, -R), Vector3(s * R, RING, 1.75))
		_railing(Vector3(s * R, RING, 2.65), Vector3(s * R, RING, R))
		_railing(Vector3(s * .95, RING, -R), Vector3(s * R, RING, -R))
		_ladder(Vector3(s * (R + Ladder.GAP), 0, 2.2), RING, Vector3(s, 0, 0))
		_ladder(Vector3(s * (DECK_HALF + Ladder.GAP), RING, -1.0), DECK, Vector3(s, 0, 0))
	_railing(Vector3(-R, RING, R), Vector3(R, RING, R))
	# Spare ballast, stacked by the foot of the mast.
	for i in 2:
		b.block(dark_concrete, 0, i * 1.02, 8.4, Vector3(4.6 - i * .5, 1.0, 1.3))
	# The bridge to the frame's roof.
	var far: float = FRAME_Z[1]
	b.box(steel, _at(0, RING - .06, (far - R) / 2), Vector3(1.9, .12, -far - R))
	for s: float in [-1.0, 1.0]:
		_railing(Vector3(s * .95, RING, -R), Vector3(s * .95, RING, far))
		b.bar(yellow, Vector3(s * .9, RING - .3, -R), Vector3(s * .9, RING - .3, far), .22)


func _deck() -> void:
	const D := DECK_HALF
	b.box(steel, _at(0, DECK - .08, 0), Vector3(D * 2, .16, D * 2))
	for s: float in [-1.0, 1.0]:
		b.block(yellow, 0, DECK - .4, s * D * .8, Vector3(D * 2, .24, .16), 0, false)
		b.block(yellow, s * D * .8, DECK - .4, 0, Vector3(.16, .24, D * 2), 0, false)
		_railing(Vector3(s * D, DECK, -D), Vector3(s * D, DECK, -1.45))
		_railing(Vector3(s * D, DECK, -.55), Vector3(s * D, DECK, D))
		_railing(Vector3(s * .85, DECK, D), Vector3(s * D, DECK, D))
		_railing(Vector3(s * .85, DECK, -D), Vector3(s * D, DECK, -D))
		_railing(Vector3(s * .85, DECK, D), Vector3(s * .85, DECK, 8.2))
		# Sheets on the rails: they cover the legs, and more of someone who stands back.
		_sheet(Vector3(s * D, DECK, .55), Vector3(s * D, DECK, D))
		_sheet(Vector3(s * D, DECK, -D), Vector3(s * D, DECK, -1.5))
		_sheet(Vector3(s * .9, DECK, D), Vector3(s * D, DECK, D))
		_sheet(Vector3(s * .9, DECK, -D), Vector3(s * D, DECK, -D))
		_sheet(Vector3(s * .88, DECK, 4.2), Vector3(s * .88, DECK, 8.2))
		b.bar(yellow, Vector3(s * .8, DECK - .3, D), Vector3(s * .8, DECK - .3, 10.2), .24)
	# The walkway along the counter-jib, and its weights.
	b.box(steel, _at(0, DECK - .06, (D + 8.4) / 2), Vector3(1.8, .12, 8.4 - D))
	for i in 3:
		b.block(dark_concrete, 0, DECK - 1.1, 8.55 + i * .56, Vector3(2.3, 2.7, .52))
	# The turntable in the middle, and the post above it.
	b.cylinder(dark_paint, _at(0, DECK + .5, 0), .85, 1.0)
	b.cylinder(yellow, _at(0, DECK + 1.04, 0), .95, .1, false)
	b.block(yellow, 0, DECK + 1.0, 0, Vector3(1.0, 1.7, 1.0))
	# The driver's cab, in front, hides the bridge from above.
	b.block(_white(), 0, DECK - .5, -3.25, Vector3(1.6, .9, 1.6))
	b.block(glass, 0, DECK + .4, -3.25, Vector3(1.5, 1.3, 1.5))
	b.block(_white(), 0, DECK + 1.7, -3.25, Vector3(1.7, .14, 1.75))
	for x: float in [-.76, .76]:
		for z: float in [-4.0, -2.5]:
			b.block(_white(), x, DECK + .4, z, Vector3(.09, 1.3, .09), 0, false)


func _sheet(p: Vector3, q: Vector3) -> void:
	var size := (q - p).abs() + Vector3(.04, .82, .04)
	b.box(_white(), Transform3D(Basis.IDENTITY, (p + q) / 2 + Vector3.UP * .43), size)


func _white() -> Material:
	return Materials.get_material("paint", WHITE, 2.4)


func _jibs() -> void:
	const Y := 17.0
	const END := -29.0
	var peak := Vector3(0, 22.6, 0)
	for x: float in [-.5, .5]:
		for z: float in [-.5, .5]:
			b.bar(yellow, Vector3(x, DECK + 2.6, z), Vector3(0, 22.6, 0) + Vector3(x, 0, z) * .3, .16)
	# The long arm: two chords below, one above, and the bracing between them.
	var top := Y + 1.25
	for x: float in [-.62, .62]:
		b.bar(yellow, Vector3(x, Y, -.4), Vector3(x, Y, END), .14)
	b.bar(yellow, Vector3(0, top, -.4), Vector3(0, top, END + 1.0), .16)
	var n := 15
	for i in n:
		var z := lerpf(-.6, END + .8, float(i) / n)
		var next := lerpf(-.6, END + .8, float(i + 1) / n)
		for x: float in [-.62, .62]:
			b.bar(yellow, Vector3(x, Y, z), Vector3(0, top, (z + next) / 2), .075)
			b.bar(yellow, Vector3(0, top, (z + next) / 2), Vector3(x, Y, next), .075)
		b.bar(yellow, Vector3(-.62, Y, z), Vector3(.62, Y, z), .075)
	for z: float in [-11.0, -22.0]:
		b.bar(steel, peak, Vector3(0, top, z), .07)
	for x: float in [-.8, .8]:
		b.bar(steel, peak, Vector3(x, DECK + 1.6, 8.6), .07)
	# The trolley, its ropes, and a bundle of beams over the frame's roof.
	b.block(dark_paint, 0, Y - .35, -23, Vector3(1.5, .3, 1.8), 0, false)
	for x: float in [-.3, .3]:
		b.bar(steel, Vector3(x, Y - .3, -23), Vector3(x * .4, 13.2, -23), .035)
	b.block(yellow, 0, 12.7, -23, Vector3(.4, .6, .3), 0, false)
	for x: float in [-2.2, 2.2]:
		b.bar(steel, Vector3(0, 12.7, -23), Vector3(x, 11.4, -23), .035)
	for i in 3:
		for k in 2:
			b.block(rust, 0, 10.9 + k * .27, -23.3 + i * .3, Vector3(6.4, .24, .24), 0, false)


## A ladder to climb, with rails that go on above the floor it leads to.
func _ladder(foot: Vector3, top: float, out: Vector3) -> void:
	ladders.append(Ladder.new(foot, top, out))
	var side := out.cross(Vector3.UP)
	var rungs := foot - out * Ladder.GAP
	for s: float in [-.26, .26]:
		var x := rungs + side * s
		b.box(steel, Transform3D(Basis.IDENTITY, Vector3(x.x, (foot.y + top + 1.0) / 2, x.z)), Vector3(.06, top + 1.0 - foot.y, .06), false)
	var y := foot.y + Ladder.RUNG
	b.casts = false
	while y < top - .05:
		var p := Vector3(rungs.x, y, rungs.z)
		b.bar(steel, p - side * .26, p + side * .26, .035)
		y += Ladder.RUNG
	b.casts = true


# --- North: the frame ---------------------------------------------------------------

func _frame() -> void:
	const X := FRAME_X
	var z0: float = FRAME_Z[0]
	var z1: float = FRAME_Z[1]
	var up1 := []
	var up2 := []
	for s: float in [-1.0, 1.0]:
		up1.append([s * 13 - .95, s * 13 + .95, -22.8, -16.9])
		up2.append([s * 8 - .95, s * 8 + .95, -29.8, -23.9])
	_slab(concrete, -X, X, z0, z1, FLOOR, .28, up1)
	_slab(concrete, -X, X, z0, z1, RING, .28, up2)
	b.block(concrete, 0, 0, -23, Vector3(X * 2, .025, 18), 0, false)
	for i in 7:
		var x := -X + .3 + i * (X * 2 - .6) / 6
		for z: float in [z1 - .3, -23.4, z0 + .3]:
			if absf(x) < .1 and z > -15:
				continue  # keeps the way under the bridge clear
			b.block(_pale, x, 0, z, Vector3(.5, FLOOR - .28, .5))
			b.block(_pale, x, FLOOR, z, Vector3(.5, RING - FLOOR - .28, .5))
			b.casts = false
			for dx: float in [-.15, .15]:  # bars left for the next storey
				for dz: float in [-.15, .15]:
					b.block(rust, x + dx, RING, z + dz, Vector3(.03, 1.1, .03), 0, false)
			b.casts = true
	for s: float in [-1.0, 1.0]:
		_stairs(Vector3(s * 13, 0, -16.9), Vector3(s * 13, FLOOR, -22.8), 1.8)
		_stairs(Vector3(s * 8, FLOOR, -29.8), Vector3(s * 8, RING, -23.9), 1.8)
		# Rails round the openings.
		for dx: float in [-.95, .95]:
			_railing(Vector3(s * 13 + dx, FLOOR, -22.8), Vector3(s * 13 + dx, FLOOR, -16.9))
			_railing(Vector3(s * 8 + dx, RING, -29.8), Vector3(s * 8 + dx, RING, -23.9))
		_railing(Vector3(s * 13 - .95, FLOOR, -16.9), Vector3(s * 13 + .95, FLOOR, -16.9))
		_railing(Vector3(s * 8 - .95, RING, -29.8), Vector3(s * 8 + .95, RING, -29.8))
		# Ground floor: walls going up between the columns.
		b.wall(brick, Vector3(s * 5.6, 0, -23.4), Vector3(s * 11.2, 0, -23.4), FLOOR - .28, .22)
		b.wall(brick, Vector3(s * 5.6, 0, -18.6), Vector3(s * 5.6, 0, -14.3), FLOOR - .28, .22, [[1.2, 3.0, 1.05, 2.3]])
		b.wall(brick, Vector3(s * X, 0, z0), Vector3(s * X, 0, z1), FLOOR - .28, .24, [[2.2, 4.4, 0, 2.4], [8.6, 11.4, 1.05, 2.4], [14.0, 16.2, 0, 2.4]])
		b.wall(brick, Vector3(minf(s * 5.9, s * 16.7), 0, z1 - .3), Vector3(maxf(s * 5.9, s * 16.7), 0, z1 - .3), 1.05, .22, [[4.6, 6.6, 0, 1.05]])
		_cement(s * 9.0, 0, -18.4, .1 * s)
		_blocks(s * 14.6, 0, -27.6, PI / 2)
		_mixer(s * 3.4, -28.6)
		_crate(s * 2.5, 0, -19.6, 1.2, .2 * s)
		# Middle floor: outer walls with window openings, open towards the crane.
		b.wall(_pale, Vector3(s * X, FLOOR, z0), Vector3(s * X, FLOOR, z1), RING - FLOOR - .28, .24, [[2.0, 4.6, 1.0, 2.5], [7.6, 10.4, 1.0, 2.5], [13.4, 16.0, 1.0, 2.5]])
		b.wall(_pale, Vector3(minf(s * 2.4, s * X), FLOOR, z1 - .2), Vector3(maxf(s * 2.4, s * X), FLOOR, z1 - .2), 1.0, .2, [[5.6, 8.0, 0, 1.0]])
		b.wall(_pale, Vector3(s * 3.4, FLOOR, -26.0), Vector3(s * 3.4, FLOOR, -19.6), RING - FLOOR - .28, .2)
		_blocks(s * 9.2, FLOOR, -18.2, 0)
		_crate(s * 15.2, FLOOR, -29.6, 1.1, .1)
		_pallets_at(s * 6.0, FLOOR, -28.8)
		# Roof: a low wall with gaps to drop from, and things to hide behind.
		b.wall(_pale, Vector3(minf(s * 1.2, s * X), RING, z1 - .15), Vector3(maxf(s * 1.2, s * X), RING, z1 - .15), .95, .2, [[4.2, 6.0, 0, .95], [11.0, 12.8, 0, .95]])
		b.wall(_pale, Vector3(s * (X - .1), RING, z0), Vector3(s * (X - .1), RING, z1), .95, .2, [[8.0, 10.0, 0, .95]])
		_blocks(s * 4.6, RING, -18.6, PI / 2)
		_cement(s * 12.4, RING, -20.4, 0)
		for y: float in [0.0, .8]:  # coolers, back to back
			for back: float in [0.0, 1.0]:
				_place("aircon", _at(s * 13.4, RING + y, -28.05 - .7 * back, PI * back), "", Vector3(2.4, .8, .7))
		b.block(dark_paint, s * 13.4, RING, -28.4, Vector3(2.2, 1.45, .8), 0, false)
		b.solid("metal", _at(s * 13.4, RING + .8, -28.4), Vector3(2.4, 1.6, 1.4))
	b.wall(_pale, Vector3(-X, FLOOR, z0 + .15), Vector3(X, FLOOR, z0 + .15), RING - FLOOR - .28, .2)
	b.wall(_pale, Vector3(-X, RING, z0 + .1), Vector3(X, RING, z0 + .1), .95, .2)
	b.wall(brick, Vector3(-X, 0, z0 + .1), Vector3(X, 0, z0 + .1), FLOOR - .28, .2, [[8.0, 9.8, 0, 2.4], [16.0, 18.0, 1.05, 2.3], [24.2, 26.0, 0, 2.4]])
	b.block(_ply, 0, RING, -27.6, Vector3(3.4, 1.2, 1.0))


## Steps from the lower end to the upper one, running along z.
func _stairs(low: Vector3, high: Vector3, wide: float) -> void:
	b.ramp(concrete, low, high, wide, .12, false)
	var n := roundi((high.y - low.y) / .2)
	var tread := absf(high.z - low.z) / n
	for i in n:
		var k := (i + .5) / n
		b.block(concrete, low.x, lerpf(low.y, high.y, k) - .16, lerpf(low.z, high.z, k), Vector3(wide, .2, tread + .02), 0, false)
	for s: float in [-.5, .5]:
		b.bar(steel, low + Vector3(s * wide, -.16, 0), high + Vector3(s * wide, -.16, 0), .2)


# --- Props of a building site ---------------------------------------------------------

## A pallet of building blocks, chest high.
func _blocks(x: float, y: float, z: float, yaw: float) -> void:
	var base := _at(x, y, z, yaw)
	b.box(wood, base * _at(0, .07, 0), Vector3(1.9, .14, 1.05), false)
	b.box(_pale, base * _at(0, .68, 0), Vector3(1.8, 1.08, 1.0), false)
	b.solid("hard", base * _at(0, .61, 0), Vector3(1.9, 1.22, 1.05))
	b.casts = false
	for i in 4:
		b.box(dark_concrete, base * _at(0, .36 + i * .22, 0), Vector3(1.82, .02, 1.02), false)
	for i in 3:
		b.box(dark_concrete, base * _at(-.45 + i * .45, .68, 0), Vector3(.02, 1.06, 1.02), false)
	b.casts = true


## The same, of cement in bags.
func _cement(x: float, y: float, z: float, yaw: float) -> void:
	var base := _at(x, y, z, yaw)
	b.box(wood, base * _at(0, .07, 0), Vector3(1.9, .14, 1.05), false)
	props.fill("cement", base * _at(0, .14, 0), Vector3(1.86, 1.08, 1.03))
	b.solid("dirt", base * _at(0, .61, 0), Vector3(1.9, 1.22, 1.05))
	b.shade(_pale, base * _at(0, .66, 0), Vector3(1.75, 1.0, .95))


func _pallets_at(x: float, y: float, z: float) -> void:
	for i in 6:
		b.box(wood, _at(x, y + .05 + i * .15, z, .05 * (i % 3)), Vector3(1.2, .11, 1.1), false)
	b.solid("wood", _at(x, y + .45, z), Vector3(1.2, .9, 1.1))


func _mixer(x: float, z: float) -> void:
	b.cylinder(yellow, Transform3D(Basis(Vector3.RIGHT, .5), Vector3(x, 1.0, z)), .45, .9)
	b.block(dark_paint, x, 0, z, Vector3(.9, .6, 1.1))


## A site cabin. `front` is the way its door and windows look, along z: 1 or -1.
func _cabin(x: float, y: float, z: float, yaw: float, color: Color) -> void:
	var base := _at(x, y, z, yaw)
	var mat := Materials.get_material("paint", color, 2.4)
	b.box(mat, base * _at(0, 1.35, 0), Vector3(6.0, 2.5, 2.5), false)
	b.solid("metal", base * _at(0, 1.3, 0), Vector3(6.06, 2.6, 2.56))
	b.box(dark_paint, base * _at(0, .06, 0), Vector3(6.0, .12, 2.5), false)
	b.casts = false
	b.box(dark_paint, base * _at(0, 2.55, 0), Vector3(6.08, .1, 2.58), false)
	for s: float in [-1.0, 1.0]:
		for e: float in [-3.0, 3.0]:
			b.box(dark_paint, base * _at(e, 1.3, s * 1.25), Vector3(.12, 2.5, .1), false)
		for k: float in [-1.7, .4]:
			b.box(_white(), base * _at(k, 1.6, s * 1.255), Vector3(1.4, 1.0, .05), false)
			b.box(glass, base * _at(k, 1.6, s * 1.27), Vector3(1.26, .86, .05), false)
		b.box(dark_paint, base * _at(2.2, 1.1, s * 1.26), Vector3(.85, 2.0, .05), false)
	b.casts = true


## A length of precast concrete tunnel, to walk through along x.
func _culvert(x: float, z: float, long: float, yaw := 0.0) -> void:
	var base := _at(x, 0, z, yaw)
	b.box(_pale, base * _at(0, .04, 0), Vector3(long, .08, 2.6))
	b.box(_pale, base * _at(0, 2.5, 0), Vector3(long, .24, 2.6))
	for s: float in [-1.0, 1.0]:
		b.box(_pale, base * _at(0, 1.27, s * 1.19), Vector3(long, 2.3, .22))
		for k: float in [-.45, .45]:
			b.box(_pale, base * _at(s * (long / 2 - .1), .18 if k < 0 else 2.28, 0), Vector3(.18, .2, 2.2), false)


## Precast panels stood up in a row along x and propped: a long clear wall.
func _panels(x: float, z: float, long: float, tall := 3.2) -> void:
	b.block(_pale, x, 0, z, Vector3(long, tall, .3))
	b.casts = false
	for i in floori(long / 3.0) + 1:
		var at := x - long / 2 + i * long / floorf(long / 3.0)
		b.block(dark_concrete, at, 0, z, Vector3(.03, tall, .31), 0, false)
	b.casts = true


## A bundle of long steel bars on timber.
func _bars(x: float, z: float, yaw: float) -> void:
	var base := _at(x, 0, z, yaw)
	for k: float in [-2.0, 2.0]:
		b.box(wood, base * _at(k, .08, 0), Vector3(.2, .16, 1.3), false)
	b.box(rust, base * _at(0, .52, 0), Vector3(6.0, .7, .9), false)
	b.casts = false
	for i in 7:
		b.box(rust, base * _at(.2 * (i % 2), .3 + (i % 4) * .17, -.47 + .94 * (i % 2)), Vector3(6.3, .06, .06), false)
		b.box(rust, base * _at(.15 * (i % 3), .89, -.4 + i * .13), Vector3(6.3, .06, .06), false)
	b.casts = true
	b.solid("metal", base * _at(0, .47, 0), Vector3(6.1, .94, 1.0))


## A plywood mould for a wall, standing along z, with timber ribs and props.
func _shutter(x: float, z: float, long: float) -> void:
	b.block(_ply, x, 0, z, Vector3(.24, 2.7, long))
	b.casts = false
	for y: float in [.4, 1.3, 2.2]:
		b.block(yellow, x, y, z, Vector3(.4, .12, long), 0, false)
	for i in floori(long / 1.1):
		b.block(wood, x, 0, z - long / 2 + .5 + i * 1.1, Vector3(.34, 2.74, .09), 0, false)
	b.casts = true


## A concrete mixer truck, its cab towards the crane.
func _truck(x: float, z: float, side: float) -> void:
	for dx: float in [-2.9, 1.3, 2.5]:
		for dz: float in [-.95, .95]:
			b.cylinder(dark_paint, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x + side * dx, .5, z + dz)), .5, .36, false, 16)
	b.block(dark_paint, x, .55, z, Vector3(7.4, .4, 1.5), 0, false)
	b.solid("metal", _at(x, .5, z), Vector3(7.6, 1.0, 2.3))
	b.block(Materials.get_material("paint", RED, 2.4), x - side * 2.9, .75, z, Vector3(1.9, 2.1, 2.3))
	b.block(glass, x - side * 3.86, 1.75, z, Vector3(.05, .85, 2.0), 0, false)
	for dz: float in [-1.16, 1.16]:
		b.block(glass, x - side * 3.0, 1.8, z + dz, Vector3(.9, .7, .04), 0, false)
	var tilt := Basis(Vector3.BACK, PI / 2 + side * .16)
	b.cylinder(_white(), Transform3D(tilt, Vector3(x + side * .7, 2.35, z)), 1.18, 3.4)
	b.cylinder(Materials.get_material("paint", RED, 2.4), Transform3D(tilt, Vector3(x + side * .7, 2.35, z)), 1.21, .5, false)
	b.cylinder(_white(), Transform3D(tilt, Vector3(x + side * 2.7, 2.68, z)), .7, 1.0, false)
	b.bar(steel, Vector3(x + side * 3.0, 2.4, z), Vector3(x + side * 3.9, 1.1, z), .4)


# --- Middle, either side of the crane ----------------------------------------------

func _middle(side: float) -> void:
	# The lift shaft: tall, with a way through. It hides the end of the level from the deck.
	var x := side * 27.0
	const H := 9.6
	b.wall(concrete, Vector3(x - 2.6, 0, -3.4), Vector3(x - 2.6, 0, 3.4), H, .35, [[1.0 if side < 0 else 4.0, 2.8 if side < 0 else 5.8, 0, 2.4]])
	b.wall(concrete, Vector3(x + 2.6, 0, -3.4), Vector3(x + 2.6, 0, 3.4), H, .35, [[1.0 if side > 0 else 4.0, 2.8 if side > 0 else 5.8, 0, 2.4]])
	for z: float in [-3.4, 3.4]:
		b.wall(concrete, Vector3(x - 2.6, 0, z), Vector3(x + 2.6, 0, z), H, .35)
		b.casts = false
		for y: float in [2.7, 5.4, 8.1]:
			b.block(dark_concrete, x, y, z, Vector3(5.18, .05, .37), 0, false)
		b.casts = true
	b.block(concrete, x, 2.9, 0, Vector3(5.2, .25, 6.8))
	_crate(x + side * 1.4, 0, 2.2, 1.1, .1)
	# Long walls to run along, on either side of the road.
	_panels(side * 17.6, -9.2, 12.0)
	_panels(side * 16.0, 9.4, 9.0)
	for i in 3:
		var px := side * (13.6 + i * 4.0)
		b.bar(steel, Vector3(px, 2.4, -9.05), Vector3(px, .05, -7.6), .08)
	# Cover along the road.
	_wreck("jeep", _at(side * 9.6, 0, -5.4, .15 * side))
	_barrier(side * 8.4, 4.6, PI / 2 + .1 * side)
	_cement(side * 13.4, 0, 1.6, .15 * side)
	_blocks(side * 15.4, 0, -4.8, PI / 2)
	_bars(side * 13.0, 6.4, .08 * side)
	# Stacks of shuttering boards across the road, so that nobody sees down the whole of it.
	b.block(_ply, side * 16.4, 0, -1.4, Vector3(1.2, 2.2, 2.4), .1)
	b.block(_ply, side * 21.6, 0, 3.4, Vector3(1.2, 2.2, 2.4), -.08)
	_shutter(side * 17.4, 5.4, 3.0)
	_crate(side * 20.6, 0, -2.6, 1.3, .2)
	_crate(side * 20.4, 1.3, -2.6, .8, .5)
	_barrier(side * 22.2, 1.4, PI / 2)
	_pallets(side * 24.6, -6.4)
	_drum(side * 23.2, 7.6, _blue())
	_drum(side * 23.8, 8.2, dark_paint)
	# Shuttering, a mixer truck and a generator break up the long views.
	_shutter(side * 11.4, -9.6, 5.0)
	_shutter(side * 11.0, 10.6, 4.4)
	_shutter(side * 25.0, -9.4, 3.6)
	_truck(side * 26.6, 8.6, side)
	b.block(yellow, side * 31.6, .1, -3.4, Vector3(1.3, 1.9, 2.6))
	b.block(dark_paint, side * 31.6, 0, -3.4, Vector3(1.4, .1, 2.8), 0, false)
	# The way north, past the end of the frame.
	_culvert(side * 21.4, -16.2, 4.4, PI / 2)
	_blocks(side * 20.6, 0, -22.4, .1)
	_bars(side * 23.4, -27.2, PI / 2)
	_barrier(side * 25.6, -12.6, .1)
	_panels(side * 28.0, -20.6, 9.0)
	_crate(side * 20.4, 0, -31.0, 1.4, .1)
	b.block(_ply, side * 11.0, 0, -34.7, Vector3(.24, 2.7, 2.6))
	b.block(_ply, side * 5.0, 0, -33.3, Vector3(.24, 2.7, 2.6))
	_shutter(side * 18.4, -34.0, 3.2)
	_wreck("van", _at(side * 29.0, 0, -26.6, .1 * side))
	_blocks(side * 29.6, 0, -31.8, 0)


func _blue() -> Material:
	return Materials.get_material("paint", BLUE, 2.4)


# --- South: the compound --------------------------------------------------------------

func _compound(side: float) -> void:
	_cabin(side * 21.0, 0, 15.0, 0, WHITE)
	_cabin(side * 21.0, 2.62, 15.0, 0, BLUE)
	_cabin(side * 11.2, 0, 15.4, 0, GREEN if side < 0 else BLUE)
	_culvert(side * 27.6, 23.4, 5.0)
	_culvert(side * 20.4, 29.6, 4.4, PI / 2)
	_cement(side * 16.6, 0, 26.2, PI / 2)
	_blocks(side * 5.4, 0, 14.6, 0)
	_bars(side * 11.4, 32.6, 0)
	_barrier(side * 25.4, 19.0, .1 * side)
	_barrier(side * 25.6, 31.6, PI / 2)
	_crate(side * 17.0, 0, 33.6, 1.4, .2)
	_pallets(side * 28.4, 12.4)
	_drum(side * 24.6, 13.2, yellow)
	_drum(side * 24.8, 14.0, dark_paint)
	_panels(side * 29.4, 28.4, 7.0)
	_shutter(side * 13.4, 29.2, 4.4)
	_shutter(side * 4.6, 32.6, 3.6)
	_shutter(side * 32.6, 17.4, 3.4)
	# A cement silo on legs, seen from all over the level.
	b.cylinder(_white(), _at(side * 14.6, 6.4, 20.0), 1.35, 6.4)
	b.block(yellow, side * 14.6, 5.4, 20.0, Vector3(2.76, .4, 2.76), 0, false)
	for dx: float in [-1.0, 1.0]:
		for dz: float in [-1.0, 1.0]:
			b.block(steel, side * 14.6 + dx, 0, 20.0 + dz, Vector3(.18, 5.6, .18))


## The covered way for visitors: a boarded roof on posts, the one crossing of the south that
## the deck cannot look into.
func _walkway() -> void:
	b.block(_ply, 0, 2.75, 21.6, Vector3(24, .12, 3.4))
	b.block(steel, 0, 2.6, 20.0, Vector3(24, .15, .1), 0, false)
	b.block(steel, 0, 2.6, 23.2, Vector3(24, .15, .1), 0, false)
	for i in 9:
		for z: float in [20.0, 23.2]:
			b.block(steel, -12 + i * 3.0, 0, z, Vector3(.1, 2.75, .1))
	# Boards between some of the posts.
	for s: float in [-1.0, 1.0]:
		b.block(_ply, s * 7.5, 0, 20.0, Vector3(3.0, 2.5, .08))
		b.block(_ply, s * 4.5, 0, 23.2, Vector3(3.0, 1.1, .08))
		b.block(_ply, s * 10.5, 0, 23.2, Vector3(3.0, 2.5, .08))
	b.block(_ply, 0, 0, 20.0, Vector3(3.0, 1.1, .08))
	_crate(0, 0, 22.2, 1.0, .3)


func _digger() -> void:
	for x: float in [-1.15, 1.15]:
		b.block(dark_paint, x, 0, 28.6, Vector3(.6, .85, 4.0))
		for z: float in [-1.6, 1.6]:
			b.cylinder(steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, .43, 28.6 + z)), .42, .64, false, 14)
	b.block(dark_paint, 0, .5, 28.6, Vector3(1.8, .5, 2.4))
	b.block(yellow, 0, 1.0, 29.2, Vector3(2.6, 1.3, 2.7))
	b.block(yellow, .1, 2.3, 30.0, Vector3(2.0, .3, 1.0), 0, false)
	b.block(glass, -.75, 1.4, 27.5, Vector3(1.05, 1.5, 1.4))
	b.block(yellow, -.75, 2.9, 27.5, Vector3(1.15, .1, 1.5), 0, false)
	b.bar(yellow, Vector3(.4, 1.6, 27.9), Vector3(.4, 4.6, 25.4), .42)
	b.bar(yellow, Vector3(.4, 4.6, 25.4), Vector3(.4, 1.6, 23.9), .34)
	b.bar(steel, Vector3(.4, 2.2, 26.9), Vector3(.4, 4.2, 25.9), .14)
	b.block(dark_paint, .4, .9, 24.1, Vector3(1.0, .8, .7), 0, false)


# --- Ends -----------------------------------------------------------------------------

func _end(side: float) -> void:
	# A broken row, two cabins high, hides each spawn from the lanes and from the crane.
	var tint := [BLUE, WHITE, GREEN, WHITE, RED]
	var i := 0
	for z: float in [-28.0, -15.6, -.2, 14.4, 27.4]:
		_cabin(side * 36.2, 0, z, PI / 2, tint[i])
		_cabin(side * 36.2, 2.62, z, PI / 2, tint[(i + 2) % 5])
		i += 1
	_barrier(side * 32.6, -8.4, PI / 2)
	_barrier(side * 32.4, 6.8, PI / 2 + .1)
	_blocks(side * 32.4, 0, 20.6, PI / 2)
	_blocks(side * 38.9, 0, -21.6, PI / 2)
	_crate(side * 38.8, 0, 7.6, 1.3, .2)
	for z: float in [-32.6, -18.6, -3.6, -.6, 15.4, 17.6, 30.8, 33.0]:
		for x: float in [43.6, 41.2]:
			spawns[0 if side < 0 else 1].append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * x, .05, z)))


## Things standing about, against walls and in nooks: the lanes, doors, windows, ladders and the
## long walls to run along stay clear. The same on both sides.
func _clutter(side: float) -> void:
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1, y := 0.0) -> void:
		_thing(name, side * x, y, z, side * yaw, kind, count)
	# In the frame, ground floor.
	put.call("cart", 8.6, -22.7, 0, "metal")
	put.call("welder", 6.4, -22.9, 0, "metal")
	put.call("cement", 10.4, -22.9, 90, "dirt", 5)
	for x: float in [7.0, 7.95]:
		put.call("metal_rack", x, -23.86, 180, "metal")
		for y: float in [.36, .87]:
			props.fill("carton", _at(side * x, y, -23.86), Vector3(.8, .38, .5))
	put.call("tool_chest", 9.2, -23.8, 180, "metal")
	put.call("generator", 4.8, -31.4, 0, "metal")
	put.call("ladder", 12.4, -31.3, 90, "wood")
	put.call("bin", 14.6, -31.4, 0, "metal")
	put.call("hand_truck", 3.0, -31.3, 0, "metal")
	# Upstairs, and on its roof.
	put.call("carton", 16.4, -31.2, 0, "wood", 3, FLOOR)
	put.call("carton", 15.9, -31.25, 15, "wood", 1, FLOOR)
	put.call("tool_chest", 16.5, -25.9, -90, "metal", 1, FLOOR)
	put.call("cement", 16.4, -20.1, 0, "dirt", 4, FLOOR)
	put.call("bucket", 15.8, -20.2, 0, "wood", 1, FLOOR)
	put.call("cement", 10.0, -14.75, 90, "dirt", 3, RING)
	put.call("bin", 15.6, -31.3, 0, "metal", 1, RING)
	# At the foot of the crane.
	put.call("cabinet", 2.72, .2, 90, "metal")
	put.call("jerrycan", 2.72, -1.6, 70, "metal")
	put.call("jerrycan", 2.72, -2.1, 100, "metal")
	# Round the lift shaft and beside the road.
	put.call("cabinet", 23.98, -2.3, -90, "metal")
	put.call("aircon", 29.98, 1.6, 90, "metal")
	put.call("compressor", 31.6, -5.75, 0, "metal")
	put.call("gas", 31.4, -1.7, 0, "metal")
	put.call("gas", 31.8, -1.7, 60, "metal")
	put.call("welder", 25.6, -9.0, 90, "metal")
	put.call("jerrycan", 32.5, -3.0, 0, "metal")
	put.call("jerrycan", 32.5, -3.35, 25, "metal")
	# Between the cabins of the compound.
	put.call("aircon", 24.25, 15.4, 90, "metal")
	put.call("aircon", 17.75, 15.0, -90, "metal")
	put.call("gas", 7.95, 15.0, 0, "metal")
	put.call("gas", 7.95, 15.4, 50, "metal")
	put.call("rubbish", 14.5, 16.7, 0, "dirt")
	put.call("rubbish", 14.55, 16.15, 90, "dirt")
	put.call("bin", 14.55, 14.9, 90, "metal")
	# Along the hoarding.
	put.call("cart", 22.4, 35.3, 180, "metal")
	put.call("generator", 9.6, 35.5, 180, "metal")
	put.call("cement", 27.8, 35.5, 90, "dirt", 5)
	put.call("cement", 28.6, 35.5, 90, "dirt", 3)
	put.call("ladder", 33.4, 35.4, 90, "wood")
	_tyres(side * 31.0, 35.4, 4)
	# At the end of the site. The backs of the cabins stay clear, to run along.
	put.call("aircon", 45.5, -29.4, -90, "metal")
	put.call("bin", 45.4, 12.9, -90, "metal")
	put.call("cabinet", 45.5, 28.6, -90, "metal")
	put.call("generator", 45.4, 2.6, -90, "metal")
	put.call("jerrycan", 45.5, 3.5, 10, "metal")
	put.call("crate_military", 45.4, -25.4, -90, "wood", 2)
	put.call("hand_truck", 45.3, -23.9, -90, "metal")
	put.call("cart", 45.1, 24.6, -90, "metal")
	_tyres(side * 45.4, -10.0, 4)
	_drum(side * 45.4, -11.0, dark_paint)
	var car := _at(side * 44.7, 0, 8.4, side * .04)
	props.put("car", car)
	b.solid("metal", car.translated(Vector3.UP * .42), Vector3(1.7, .84, 4.25))
	b.solid("metal", car.translated(Vector3.UP * 1.05), Vector3(1.4, .62, 2.1))


func _patrol() -> void:
	for s: float in [-1.0, 1.0]:
		for p: Vector2 in [Vector2(7, -7), Vector2(7, 7), Vector2(12.5, -2), Vector2(18, 1), Vector2(17, 7), Vector2(23.5, -9.5),
				Vector2(23, -14), Vector2(27, 0), Vector2(31, 4), Vector2(31, -5), Vector2(27, -17), Vector2(27, -23.5), Vector2(20, -26.5),
				Vector2(32.5, -12), Vector2(32.5, -24), Vector2(27, 9), Vector2(17, 12.6), Vector2(25, 21), Vector2(16, 17.6),
				Vector2(17, 30), Vector2(23.5, 26.5), Vector2(8, 26), Vector2(8, 34), Vector2(3.4, 17.4), Vector2(32.6, 25), Vector2(32.4, 14.6),
				Vector2(9, 21.6), Vector2(15.4, -20), Vector2(8, -21.5), Vector2(9, -27), Vector2(3, -16.5), Vector2(4, -23),
				Vector2(41, 0), Vector2(41, 20), Vector2(41, -20)]:
			patrol_points.append(Vector3(p.x * s, 0, p.y))
		for p: Vector2 in [Vector2(10, -16), Vector2(5.6, -21), Vector2(10.5, -26), Vector2(15.2, -25)]:
			patrol_points.append(Vector3(p.x * s, FLOOR, p.y))
		for p: Vector2 in [Vector2(3, -16), Vector2(10.4, -17.6), Vector2(11, -26)]:
			patrol_points.append(Vector3(p.x * s, RING, p.y))
		patrol_points.append(Vector3(2.8 * s, RING, 2.8))


# --- Out of reach, and light -------------------------------------------------------------

func _backdrop() -> void:
	var far := LevelBuilder.new(self)
	var ground := Materials.get_material("asphalt", Color(1.1, 1.1, 1.1), 6.0)
	far.box(ground, _at(0, -.6, 0), Vector3(420, 1, 420), false)
	far.casts = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var walls := [brick, _pale, Materials.get_material("concrete", Color(.72, .70, .68), 6.0), Materials.get_material("brick", Color(.70, .62, .56), 1.7)]
	# Blocks of the town on every side, taller further off.
	for ring in 3:
		var away: float = [18.0, 44.0, 84.0][ring]
		var n: int = [22, 24, 26][ring]
		for i in n:
			var a := TAU * (i + rng.randf_range(-.2, .2)) / n
			var edge := Vector2(cos(a), sin(a))
			var reach := minf((half.x + away) / maxf(.001, absf(edge.x)), (half.y + away) / maxf(.001, absf(edge.y)))
			var at := edge * reach
			var size := Vector3(rng.randf_range(11, 19), rng.randf_range(8, 15) + ring * rng.randf_range(4, 11), rng.randf_range(11, 17))
			var mat: Material = walls[rng.randi() % walls.size()]
			far.block(mat, at.x, 0, at.y, size, 0, false)
			far.block(dark_concrete, at.x, size.y, at.y, Vector3(size.x + .4, .5, size.z + .4), 0, false)
			far.block(dark_paint, at.x + 2, size.y + .5, at.y, Vector3(3, 1.8, 2.4), 0, false)
			for y in range(3, int(size.y) - 1, 3):  # rows of windows as single dark bands
				far.block(glass, at.x, y, at.y, Vector3(size.x - 2, 1.3, size.z + .08), 0, false)
				far.block(glass, at.x, y, at.y, Vector3(size.x + .08, 1.3, size.z - 2), 0, false)
				for k in int(size.x / 2.4):
					var x := at.x - size.x / 2 + 1.6 + k * 2.4
					for s: float in [-1.0, 1.0]:
						far.block(mat, x, y, at.y + s * (size.z / 2 + .04), Vector3(1.0, 1.3, .12), 0, false)
	# Burned out in the street behind the hoarding, seen from the crane and the frame's roof.
	for w: Array in [["van", -31, 43.2, 1.3], ["jeep", -24.5, 44.6, 2.3], ["jeep", -9, 43.4, 1.75], ["van", 5.5, 44.4, 1.1], ["van", 21, 43.2, 1.9], ["jeep", 27.5, 44.6, .7]]:
		_wreck(w[0], _at(w[1], -.1, w[2], w[3]), false)
	# Another crane, far off.
	far.block(yellow, 70, 0, -96, Vector3(2, 46, 2), 0, false)
	far.block(yellow, 54, 46, -96, Vector3(62, 1.6, 1.4), 0, false)
	far.finish()


func _light() -> void:
	_daylight()
	sun.rotation_degrees = Vector3(-34, -152, 0)
	sun.light_color = Color(1.0, .93, .82)
	_photo_sky(43, 1.0)
	environment.adjustment_saturation = 1.04
	_grade(.30, Color(.95, 1.0, 1.06), Color(1.01, 1.0, .98))  # a clear, blue morning
	_probe(Vector3(0, 1.7, -23), Vector3(34, 3.5, 18), Color(.46, .48, .52), .6)
	_probe(Vector3(0, FLOOR + 1.7, -23), Vector3(34, 3.5, 18), Color(.50, .52, .55), .65)
	for s: float in [-1.0, 1.0]:
		_probe(Vector3(s * 27, 1.45, 0), Vector3(5.4, 3.1, 7.0), Color(.48, .49, .52), .5)
	for s: float in [-1.0, 1.0]:
		var bulb := OmniLight3D.new()
		bulb.position = Vector3(s * 8.6, 2.9, -20)
		bulb.omni_range = 8
		bulb.light_energy = 1.0
		bulb.light_color = Color(1, .90, .72)
		add_child(bulb)
		_fitting(Vector3(s * 8.6, 3.26, -20), Vector3(1.2, .06, .12))


func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .5 + .95
	var eye := Vector3(sin(a) * 36, 15 + sin(time * .07) * 2, cos(a) * 28)
	return Transform3D(Basis.looking_at(Vector3(0, 7, -2) - eye), eye)
