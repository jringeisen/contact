extends Level
## "Blackwell": a missile silo, all of it under ground. 84 x 56 metres. In the middle stands the
## missile in its shaft, with a floor round it, a gallery 4.2 m up, and bridges between them.
##   north (z -28..-14): servers and launch control   south (z 14..28): generators and fuel pumps
##   between them, tunnels to the shaft with a workshop and a battery room beside each
## Everything is mirrored left to right, so neither team has the better end.
##
## Each time the launch countdown reaches zero, some of nine blast doors open and others shut.
## PHASES says which. In every phase two separate ways lead from one end to the other, and the shaft
## can be reached from both ends; `silo` in tests checks that.

const HALL := 13.5  ## from the middle of the shaft to its walls
const PIT := 6.0
const DEEP := 30.0
const GALLERY := 4.2
const EDGE := 10.5  ## the gallery's inner edge
const ROOF := 17.0
const TAN := .41421356  ## half a side of an octagon for each metre from its middle
const TOP := 7.0  ## of all the other rooms, above their ceilings: higher than bots look for floors

## Doors by group: the tunnels, shaft to the north and south rooms, and across the north and south.
enum Set { TUNNEL, SHAFT_NORTH, SHAFT_SOUTH, NORTH, SOUTH }
const PHASES := [
	[Set.TUNNEL, Set.NORTH, Set.SOUTH],
	[Set.SHAFT_NORTH, Set.SOUTH],
	[Set.TUNNEL, Set.SHAFT_NORTH, Set.SHAFT_SOUTH],
	[Set.SHAFT_SOUTH, Set.NORTH],
]
const TICKS := 60.0
const PERIOD := 45.0  ## seconds between two changes
const WARNING := 10.0  ## seconds of alarm before one
const RISE := 2.2  ## seconds for a door to open
const WAIT := 2.0  ## after zero, before the others begin to shut, so that a way opens first
const FALL := 3.0
const LEAVE := 3.5  ## bots stop counting on a door this long before it moves

const MINT := Color(.56, .68, .62)
const CREAM := Color(.78, .74, .64)
const TEAL := Color(.10, .33, .36)
const OCHRE := Color(.62, .42, .10)

var _groups: Array[int] = []  ## for each door, its Set
var _last := -1.0  ## the tick that was shown last
var _mint: Material
var _cream: Material
var _grate: Material
var _machine: Material
var _dark: Material
var _teal: Material
var _ochre: Material
var _pit: Material
var _lamp_glow: Material
var _screen: Material
var _trace: Material  ## lines on the screens
var _led_green: Material
var _led_amber: Material
var _clocks: Array[Label3D] = []
var _beacons: Array[OmniLight3D] = []


func _init() -> void:
	half = Vector2(42, 28)
	lid = 16.0
	walk_top = 6.6
	sky = 16.5
	circle = Vector3(8.4, 7.6, 8.4)
	haze = .006
	lane = 14.0
	worn = .4
	indoors = true
	points = [[Vector3(-21.5, 0, 20.5), 4.5], [Vector3.ZERO, 11.3], [Vector3(21.5, 0, 20.5), 4.5]]


func _at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func _build() -> void:
	_rng.seed = 7
	_mint = Materials.get_material("plaster", MINT, 3.0)
	_cream = Materials.get_material("plaster", CREAM, 3.0)
	_grate = Materials.get_material("metal", Color(.34, .36, .37), 1.2, .5)
	_machine = Materials.get_material("metal", Color(.30, .40, .36), 1.6, .3)
	_dark = Materials.get_material("metal", Color(.21, .225, .24), 1.6, .3)
	_teal = Materials.get_material("metal", TEAL, 1.6, .2)
	_ochre = Materials.get_material("metal", OCHRE, 1.6, .2)
	# The shaft lies below the baked light, and has lamps of its own.
	_pit = concrete.duplicate()
	_pit.remove_meta("set")
	_pit.albedo_color = Color(.42, .43, .42)
	_lamp_glow = Materials.glow(Color(1.0, .95, .84), 2.6)
	_screen = Materials.glow(Color(.03, .20, .20), .9)
	_trace = Materials.glow(Color(.15, .75, .70), 1.2)
	_led_green = Materials.glow(Color(.2, 1.0, .45), 2.0)
	_led_amber = Materials.glow(Color(1.0, .55, .10), 2.0)
	_floors()
	_hall()
	_shaft()
	_gallery()
	_missile()
	for side: float in [-1.0, 1.0]:
		_walls(side)
		_tunnel(side)
		_servers(side)
		_control(side)
		_generators(side)
		_pumps(side)
		_workshop(side)
		_batteries(side)
		_end(side)
	_hang_doors()
	lookouts = [Vector3(12, GALLERY, 6), Vector3(-12, GALLERY, -6), Vector3(0, GALLERY, 2.45), Vector3(0, GALLERY, -2.45)]


# --- Pieces -----------------------------------------------------------------------

## Eight boxes in a ring: `near` and `far` are distances from the middle to their sides.
func _ring(mat: Material, near: float, far: float, top: float, thick: float, solid := true) -> void:
	for k in 8:
		var turn := Basis(Vector3.UP, k * PI / 4)
		b.box(mat, Transform3D(turn, turn * Vector3(0, top - thick / 2, -(near + far) / 2)), Vector3(far * TAN * 2, thick, far - near), solid)


## A lamp that shines only in the baked light, with its fitting.
func _lamp(x: float, y: float, z: float, size: Vector3, strength: float, reach: float, colour := Color(1.0, .93, .80)) -> void:
	lamps.append([Vector3(x, y - .12, z), colour * strength * 2.3, reach])
	b.casts = false
	b.block(_dark, x, y - .05, z, size + Vector3(.1, -size.y + .06, .1), 0, false)
	b.block(_lamp_glow, x, y - .05 - size.y, z, size, 0, false)
	b.casts = true


## A coloured band along a wall at waist height. `gaps` as the wall's openings.
func _band(mat: Material, from: Vector3, to: Vector3, out: float, gaps := []) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP)
	var cuts := [0.0]
	for g: Array in gaps:
		cuts.append_array([g[0], g[1]])
	cuts.append(from.distance_to(to))
	b.casts = false
	for i in range(0, cuts.size(), 2):
		var long: float = cuts[i + 1] - cuts[i]
		if long > .05:
			for s: float in [-1.0, 1.0]:
				var at: Vector3 = from + along * (cuts[i] + cuts[i + 1]) / 2 + side * s * out + Vector3.UP * 1.25
				b.box(mat, Transform3D(Basis(along, Vector3.UP, side), at), Vector3(long, .26, .02), false)
	b.casts = true


## A wall along x at one z, between |x| `x0` and `x1` on one side; openings are [from, to, foot, top] in |x|.
func _wall_x(mat: Material, side: float, x0: float, x1: float, z: float, tall: float, thick: float, gaps := [], stripe: Material = null) -> void:
	var cut := gaps.map(func(g: Array) -> Array: return [g[0] - x0, g[1] - x0, g[2], g[3]])
	var p := Vector3(side * x0, 0, z)
	var q := Vector3(side * x1, 0, z)
	b.wall(mat, p, q, tall, thick, cut)
	if stripe:
		_band(stripe, p, q, thick / 2 + .005, cut)


## The same along z at one x, from `z0` to `z1` away from the middle on the side `n`.
func _wall_z(mat: Material, x: float, n: float, z0: float, z1: float, tall: float, thick: float, gaps := [], stripe: Material = null) -> void:
	var cut := gaps.map(func(g: Array) -> Array: return [g[0] - z0, g[1] - z0, g[2], g[3]])
	var p := Vector3(x, 0, n * z0)
	var q := Vector3(x, 0, n * z1)
	b.wall(mat, p, q, tall, thick, cut)
	if stripe:
		_band(stripe, p, q, thick / 2 + .005, cut)


func _ceiling(x: float, z: float, size: Vector2, y: float, mat: Material) -> void:
	b.block(mat, x, y, z, Vector3(size.x, TOP - y, size.y))


## Beams under a ceiling, `along` x or z.
func _beams(x: float, z: float, size: Vector2, y: float, count: int, across_x: bool) -> void:
	b.casts = false
	for i in count:
		var k := (i + .5) / count - .5
		if across_x:
			b.block(dark_concrete, x, y - .28, z + k * size.y, Vector3(size.x, .3, .32), 0, false)
		else:
			b.block(dark_concrete, x + k * size.x, y - .28, z, Vector3(.32, .3, size.y), 0, false)
	b.casts = true


func _pipe(mat: Material, p: Vector3, q: Vector3, r: float) -> void:
	var along := (q - p).normalized()
	var turn := Basis(Quaternion(Vector3.UP, along)) if absf(along.y) < .99 else Basis.IDENTITY
	b.casts = false
	b.cylinder(mat, Transform3D(turn, (p + q) / 2), r, p.distance_to(q), false, 10)
	b.casts = true


# --- The shaft and the hall round it ----------------------------------------------

func _floors() -> void:
	for n: float in [-1.0, 1.0]:
		b.box(concrete, _at(0, -.25, n * 21.4), Vector3(86, .5, 15.6))
		b.box(concrete, _at(n * 28.4, -.25, 0), Vector3(29.6, .5, 27.2))
	_ring(dark_concrete, PIT, HALL + .1, 0, .5)
	b.casts = false
	_ring(yellow, PIT + .02, PIT + .28, .012, .02, false)
	_ring(yellow, EDGE - .1, EDGE, .012, .02, false)
	b.casts = true


func _hall() -> void:
	const MID := HALL + .4
	var long := (HALL + .8) * TAN * 2
	for k in 8:
		var turn := Basis(Vector3.UP, k * PI / 4)
		var p := turn * Vector3(-long / 2, 0, -MID)
		var q := turn * Vector3(long / 2, 0, -MID)
		var gaps := []
		if k % 4 == 0:  # doors to the north and south rooms
			for x: float in [-3.4, 3.4]:
				gaps.append([long / 2 + x - 1.3, long / 2 + x + 1.3, 0, BlastDoor.HEIGHT])
		elif k % 4 == 2:  # the tunnels
			gaps.append([long / 2 - 2.8, long / 2 + 2.8, 0, 3.4])
		b.wall(concrete, p, q, ROOF, .8, gaps)
		# Ribs and rails of steel, and a ring of pipes high up.
		b.casts = false
		for x: float in [-5.4, 5.4]:
			b.box(_grate, Transform3D(turn, turn * Vector3(x, ROOF / 2 + 2.2, -HALL + .1)), Vector3(.34, ROOF - 4.4, .2), false)
		for y: float in [8.2, 12.4]:
			b.box(_grate, Transform3D(turn, turn * Vector3(0, y, -HALL + .12)), Vector3(HALL * TAN * 2, .3, .24), false)
		b.casts = true
		for y: float in [9.0, 9.4, 9.75]:
			_pipe(_ochre if y > 9.5 else (_teal if y > 9.2 else steel), turn * Vector3(-5.5, y, -HALL + .3), turn * Vector3(5.5, y, -HALL + .3), .13)
		# Lamps over the gallery and under it.
		var out := turn * Vector3(0, 0, -HALL + 1.0)
		lamps.append([Vector3(out.x, 11.2, out.z), Color(1.0, .93, .80) * 4.0, 21.0])
		b.casts = false
		b.box(_dark, Transform3D(turn, Vector3(out.x, 11.45, out.z)), Vector3(1.9, .16, .5), false)
		b.box(_lamp_glow, Transform3D(turn, Vector3(out.x, 11.34, out.z)), Vector3(1.7, .08, .36), false)
		var low := turn * Vector3(0, 0, -12.0)
		lamps.append([Vector3(low.x, 3.7, low.z), Color(1.0, .90, .72) * 1.7, 7.5])
		b.box(_lamp_glow, Transform3D(turn, Vector3(low.x, GALLERY - .24, low.z)), Vector3(1.5, .06, .14), false)
		b.casts = true
	b.box(concrete, _at(0, ROOF + .3, 0), Vector3(30, .6, 30))
	# The two halves of the silo's lid, and the beams that carry them.
	b.casts = false
	for s: float in [-1.0, 1.0]:
		b.block(_grate, s * 3.35, ROOF - .5, 0, Vector3(6.6, .5, 13), 0, false)
		b.block(yellow, s * .14, ROOF - .53, 0, Vector3(.24, .06, 13), 0, false)
		for z: float in [-5.0, -2.5, 0.0, 2.5, 5.0]:
			b.block(_dark, s * 3.35, ROOF - .85, z, Vector3(6.6, .4, .3), 0, false)
		b.block(_dark, s * 6.9, ROOF - 1.1, 0, Vector3(.6, 1.1, 27), 0, false)
	b.casts = true
	# Things to hide behind on the way round.
	for s: float in [-1.0, 1.0]:
		_stack("crate_military", _at(s * 6.7, 0, s * 6.0, PI / 4), Vector3(2.4, 1.35, 1.0))
		_cabinet(s * 6.4, s * -6.6, -PI / 4)
		_console(s * 8.9, -.0, s * PI / 2, 2.4)
		_stack("crate_green", _at(s * 9.0, 0, s * -4.2, .1), Vector3(1.0, 1.0, 1.0))
		_thing("tool_chest", s * 12.9, 0, s * 4.4, s * -90, "metal")
		_thing("hand_truck", s * 9.6, 0, s * 9.0, s * 45, "metal")
	for i in 4:
		var turn := Basis(Vector3.UP, PI / 4 + i * PI / 2)
		_clocks.append(_clock(turn * Vector3(0, 6.9, -HALL + .22), turn.rotated(Vector3.UP, 0), 1.0))


func _clock(at: Vector3, turn: Basis, size: float) -> Label3D:
	b.casts = false
	b.box(_dark, Transform3D(turn, at - turn.z * .06), Vector3(3.7, 1.15, .1) * size, false)
	b.casts = true
	var l := Label3D.new()
	l.font_size = 160
	l.pixel_size = .0058 * size
	l.outline_size = 0
	l.modulate = Color(1.0, .16, .08)
	l.text = "T-00:45"
	l.transform = Transform3D(turn, at + turn.z * .02)
	l.double_sided = false
	add_child(l)
	return l


func _shaft() -> void:
	const R := PIT + .25
	for k in 8:
		var turn := Basis(Vector3.UP, k * PI / 4)
		b.box(_pit, Transform3D(turn, turn * Vector3(0, -DEEP / 2 - .45, -R)), Vector3((PIT + .5) * TAN * 2, DEEP - .1, .5))
		for i in 6:
			b.box(_pit, Transform3D(turn, turn * Vector3(0, -4.0 - i * 4.6, -PIT + .12)), Vector3(PIT * TAN * 2, .5, .3), false)
		# The rail, all the way round.
		var e := (PIT + .12) * TAN
		_railing(turn * Vector3(-e, 0, -PIT - .12), turn * Vector3(e, 0, -PIT - .12))
	b.box(_pit, _at(0, -DEEP - .5, 0), Vector3(16, 1, 16))
	for i in 3:  # its lamps, deeper and deeper
		var turn := Basis(Vector3.UP, 1.0 + i * 2.2)
		var l := OmniLight3D.new()
		l.position = turn * Vector3(0, -4.0 - i * 7.0, -4.4)
		l.omni_range = 14.0
		l.light_energy = 6.0
		l.light_color = [Color(1.0, .80, .55), Color(.55, .85, 1.0), Color(1.0, .35, .22)][i]
		add_child(l)
		_fitting(turn * Vector3(0, -4.0 - i * 7.0, -PIT + .1), Vector3(.5, .12, .12))


func _gallery() -> void:
	_ring(_grate, EDGE, HALL + .1, GALLERY, .16)
	b.casts = false
	_ring(yellow, EDGE - .06, EDGE + .06, GALLERY + .03, .26, false)
	b.casts = true
	for k in 8:
		var turn := Basis(Vector3.UP, k * PI / 4)
		var e := EDGE * TAN
		# Posts under it, at the corners.
		var post := turn * Vector3(e, 0, -EDGE)
		b.block(_grate, post.x, 0, post.z, Vector3(.26, GALLERY - .16, .26), k * PI / 4 + PI / 8)
		var gaps := []
		if k % 4 == 0:
			gaps = [[2.6, e]]  # the head of the stairs
		elif k % 4 == 2:
			gaps = [[-.8, .8], [2.45, 3.35]]  # the bridge and the ladder
		var from := -e
		for g: Array in gaps + [[e, e]]:
			if g[0] - from > .1:
				_railing(turn * Vector3(from, GALLERY, -EDGE), turn * Vector3(g[0], GALLERY, -EDGE))
				if k % 2 == 1:
					b.box(_grate, Transform3D(turn, turn * Vector3(0, GALLERY + .45, -EDGE)), Vector3(4.4, .84, .04))
			from = g[1]
	for s: float in [-1.0, 1.0]:
		# Stairs: up from one side in the north and from the other in the south.
		var turn := Basis(Vector3.UP, 0.0 if s < 0 else PI)
		_stairs(turn * Vector3(-4.0, 0, -9.7), turn * Vector3(2.6, GALLERY, -9.7), 1.6)
		var land := turn * Vector3(3.65, GALLERY - .08, -9.7)
		b.box(_grate, Transform3D(turn, land), Vector3(2.1, .16, 1.65))
		_railing(turn * Vector3(2.6, GALLERY, -8.9), turn * Vector3(4.7, GALLERY, -8.9))
		_railing(turn * Vector3(4.7, GALLERY, -8.9), turn * Vector3(4.7, GALLERY, -10.0))
		b.bar(yellow, turn * Vector3(-4.0, 1.0, -8.9), turn * Vector3(2.6, GALLERY + 1.0, -8.9), .05)
		for i in 5:
			var x := -4.0 + i * 1.65
			b.bar(yellow, turn * Vector3(x, (x + 4.0) / 6.6 * GALLERY, -8.9), turn * Vector3(x + .001, (x + 4.0) / 6.6 * GALLERY + 1.0, -8.9), .045)
		_ladder(Vector3(s * (EDGE - Ladder.GAP), 0, s * 2.9), GALLERY, Vector3(-s, 0, 0))
		# The bridge to the missile.
		b.box(_grate, _at(s * (EDGE + 3.0) / 2, GALLERY - .08, 0), Vector3(EDGE - 3.0, .16, 1.6))
		for z: float in [-.8, .8]:
			_railing(Vector3(s * 3.2, GALLERY, z), Vector3(s * EDGE, GALLERY, z))
			b.bar(_dark, Vector3(s * 3.0, GALLERY - .3, z), Vector3(s * EDGE, GALLERY - .3, z), .2)
		_thing("crate_military", s * 12.7, GALLERY, s * -7.0, 45, "wood", 2)
		_cabinet(s * -12.75, s * -2.6, PI / 2, GALLERY)
	# The platform round the missile.
	_ring(_grate, 1.62, 3.2, GALLERY, .16)
	for k in 8:
		var turn := Basis(Vector3.UP, k * PI / 4)
		var e := 3.2 * TAN
		if k % 4 == 2:
			for x: float in [-1.0, 1.0]:
				_railing(turn * Vector3(x * .82, GALLERY, -3.2), turn * Vector3(x * e, GALLERY, -3.2))
		else:
			_railing(turn * Vector3(-e, GALLERY, -3.2), turn * Vector3(e, GALLERY, -3.2))


## Steps from the lower end to the upper one, along x.
func _stairs(low: Vector3, high: Vector3, wide: float) -> void:
	b.ramp(_grate, low, high, wide, .1, false)
	var n := roundi((high.y - low.y) / .21)
	var tread := absf(high.x - low.x) / n
	for i in n:
		var at := low.lerp(high, (i + .5) / n)
		b.block(_grate, at.x, at.y - .1, at.z, Vector3(tread + .02, .1, wide), 0, false)
	for s: float in [-.5, .5]:
		b.bar(yellow, low + Vector3(0, -.12, s * wide), high + Vector3(0, -.12, s * wide), .2)


func _ladder(foot: Vector3, top: float, out: Vector3) -> void:
	ladders.append(Ladder.new(foot, top, out))
	var side := out.cross(Vector3.UP)
	var rungs := foot - out * Ladder.GAP
	for s: float in [-.26, .26]:
		var x := rungs + side * s
		b.box(yellow, Transform3D(Basis.IDENTITY, Vector3(x.x, (top + 1.0) / 2, x.z)), Vector3(.06, top + 1.0, .06), false)
	b.casts = false
	var y := Ladder.RUNG
	while y < top - .05:
		var p := Vector3(rungs.x, y, rungs.z)
		b.bar(steel, p - side * .26, p + side * .26, .035)
		y += Ladder.RUNG
	b.casts = true


func _missile() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(.80, .80, .77)
	white.roughness = .42
	white.metallic_specular = .5
	var black := white.duplicate()
	black.albedo_color = Color(.045, .045, .05)
	var red := white.duplicate()
	red.albedo_color = Color(.55, .06, .04)
	var paint := [Materials.placed(white, scanned), Materials.placed(black, scanned), Materials.placed(red, scanned)]
	# [foot, head, radius at the foot, at the head, paint]
	for part: Array in [[-25.5, -23.0, 1.15, .8, 1], [-23.0, -9.0, 1.5, 1.5, 0], [-9.0, -8.3, 1.52, 1.52, 1], [-8.3, 2.4, 1.5, 1.5, 0], [2.4, 3.0, 1.52, 1.52, 1],
			[3.0, 7.4, 1.5, 1.5, 0], [7.4, 7.7, 1.52, 1.52, 2], [7.7, 9.2, 1.5, 1.12, 1], [9.2, 11.6, 1.12, 1.12, 0], [11.6, 13.2, 1.12, .74, 0], [13.2, 14.4, .74, .30, 1], [14.4, 14.9, .30, .04, 1]]:
		var m := CylinderMesh.new()
		m.bottom_radius = part[2]
		m.top_radius = part[3]
		m.height = part[1] - part[0]
		m.radial_segments = 40
		m.rings = 1
		m.cap_top = false
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = paint[part[4]]
		mi.position.y = (part[0] + part[1]) / 2
		add_child(mi)
	for a: Array in [[0.0, .16], [PI, .16], [PI / 2, .07]]:  # cable ducts up its side
		var turn := Basis(Vector3.UP, a[0] + PI / 8)
		b.box(_dark, Transform3D(turn, turn * Vector3(0, -7.8, -1.52)), Vector3(a[1] * 2, 30.0, .12), false)
	for side: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "B\nL\nA\nC\nK\nW\nE\nL\nL"
		l.font_size = 96
		l.line_spacing = -22
		l.pixel_size = .0042
		l.outline_size = 0
		l.modulate = Color(.05, .05, .055)
		l.shaded = false
		l.double_sided = false
		l.position = Vector3(0, 0.4, side * 1.53)
		l.rotation.y = 0.0 if side > 0 else PI
		add_child(l)
	var s := CylinderShape3D.new()
	s.radius = 1.5
	s.height = 36.0
	b.shape("metal", _at(0, -10.0, 0), s)
	var tip := CylinderShape3D.new()
	tip.radius = 1.0
	tip.height = 5.4
	b.shape("metal", _at(0, 10.7, 0), tip)
	# Hoses from the walls.
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI / 2 + PI / 4)
		var y := 6.4 + (k % 2) * 1.6
		var from := turn * Vector3(0, y + 1.6, -HALL + .2)
		var to := turn * Vector3(0, y - .4, -1.45)
		var last := from
		for i in range(1, 9):
			var t := i / 8.0
			var p := from.lerp(to, t) + Vector3.DOWN * sin(t * PI) * 1.5
			b.bar(_dark, last, p, .13)
			last = p


# --- Walls of the rooms -----------------------------------------------------------

func _walls(side: float) -> void:
	var door := [0, BlastDoor.HEIGHT]
	for n: float in [-1.0, 1.0]:
		var stripe := _teal if n < 0 else _ochre
		var plain := _mint if n < 0 else _cream
		# Between the shaft and the outer rooms.
		_wall_x(plain, side, 5.7, 14.3, n * 13.9, TOP, .8)
		_wall_z(concrete, side * 14.1, n, 2.8, 14.2, TOP, .4)
		_wall_x(plain, side, 14.3, 30.0, n * 14.1, TOP, .4, [[22.5, 25.0, 0, 2.5]], stripe)
		# Partitions, with a window to shoot through.
		_wall_z(plain, side * 13.5, n, 14.3, 28.0, TOP, .4, [[16.0, 18.4, 0, 2.5], [19.6, 22.0, 1.05, 2.1], [23.4, 26.0, 0, 2.5]])
		_wall_z(plain, side * 30.0, n, 14.0, 28.0, TOP, .4, [[17.0, 19.6, 0, 2.5], [23.5, 26.0, 0, 2.5]], stripe)
		_wall_z(concrete, side * 30.0, n, 2.8, 14.0, TOP, .4, [[6.4, 8.8, 0, 2.5]])
		_wall_x(concrete, side, 13.9, 30.0, n * 3.0, TOP, .4, [[25.2, 27.6, 0, 2.5]])
		_wall_x(_cream, side, 30.2, 42.0, n * 10.0, TOP, .4, [[34.5, 38.0, 0, 2.6]], stripe)
		b.block(plain, side * 14.9, 0, n * (half.y + .25), Vector3(30.2, TOP, .5))
		b.block(_cream, side * 36.4, 0, n * (half.y + .25), Vector3(12.8, TOP, .5))
		_ceiling(side * 14.9, n * 20.9, Vector2(30.4, 14.0), 4.8, concrete)
		_ceiling(side * 22.0, n * 8.5, Vector2(16.2, 11.4), 4.0, concrete)
		_beams(side * 21.7, n * 20.9, Vector2(16.4, 13.2), 4.8, 4, false)
		_beams(side * 7.0, n * 20.9, Vector2(12.8, 13.2), 4.8, 3, false)
		_beams(side * 22.0, n * 8.5, Vector2(15.6, 10.8), 4.0, 3, false)
		# Pipes under the ceilings.
		for i in 3:
			_pipe([steel, stripe, _dark][i], Vector3(side * (.5 if n > 0 else 13.8), 4.2 - .04 * i, n * (27.5 - i * .32)), Vector3(side * 29.8, 4.2 - .04 * i, n * (27.5 - i * .32)), .11)
		for x: float in [3.6, 9.8]:
			for z: float in [17.4, 23.6]:
				_lamp(side * x, 4.5, n * z, Vector3(1.4, .07, .24), .95, 9.0)
		for x: float in [16.6, 21.8, 27.0]:
			for z: float in [17.4, 23.8]:
				_lamp(side * x, 4.5, n * z, Vector3(1.4, .07, .24), .8 if n < 0 else .9, 8.5, Color(.86, .95, 1.0) if n < 0 else Color(1.0, .86, .66))
		for x: float in [18.4, 25.8]:
			_lamp(side * x, 3.7, n * 8.6, Vector3(.24, .07, 1.4), .95, 8.5)
	_wall_z(concrete, side * 42.25, 1, -28.0, 28.0, TOP, .5)
	b.casts = false
	b.block(_teal, side * 41.99, 1.12, 0, Vector3(.02, .26, 55.6), 0, false)
	b.casts = true
	_ceiling(side * 36.1, 0, Vector2(12.4, 56.4), 4.4, concrete)
	_beams(side * 36.1, 0, Vector2(12.0, 56.0), 4.4, 11, true)
	for z: float in [-24.0, -16.5, -5.0, 0.0, 5.0, 16.5, 24.0]:
		_lamp(side * 36.0, 4.1, z, Vector3(.24, .07, 1.4), .85, 9.0)


## The walls that hold blast doors, and the doors themselves.
func _hang_doors() -> void:
	for n: float in [-1.0, 1.0]:
		_wall_z(_mint if n < 0 else _cream, 0, n, 14.3, 28.0, TOP, .8, [[19.0, 22.0, 0, BlastDoor.HEIGHT]])
		_door(0, n * 20.5, PI / 2, 3.0, Set.NORTH if n < 0 else Set.SOUTH)
		for side: float in [-1.0, 1.0]:
			_door(side * 3.4, n * 13.9, 0, 2.6, Set.SHAFT_NORTH if n < 0 else Set.SHAFT_SOUTH)
	for side: float in [-1.0, 1.0]:
		b.wall(concrete, Vector3(side * 20.5, 0, -2.9), Vector3(side * 20.5, 0, 2.9), TOP, .8, [[1.1, 4.7, 0, BlastDoor.HEIGHT]])
		_door(side * 20.5, 0, PI / 2, 3.6, Set.TUNNEL)


func _door(x: float, z: float, yaw: float, wide: float, group: Set) -> void:
	var d := BlastDoor.new(wide)
	d.transform = _at(x, 0, z, yaw)
	add_child(d)
	d.build(scanned, [Color(.72, .74, .70), TEAL.lightened(.3), OCHRE.lightened(.2), TEAL.lightened(.3), OCHRE.lightened(.2)][group])
	doors.append(d)
	_groups.append(group)
	# Its frame, striped at the foot, and warning paint on the floor.
	b.casts = false
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			b.box(_dark, d.transform * _at(s * (wide / 2 + .14), 1.3, f * .41), Vector3(.28, 2.6, .06), false)
			b.box(yellow, d.transform * _at(0, .006, f * .75), Vector3(wide, .012, .14), false)
		b.box(_dark, d.transform * _at(0, 3.0, s * .41), Vector3(wide + .56, .78, .03), false)
	b.casts = true


# --- What stands in them ------------------------------------------------------------

## A row of tall racks of computers, `long` metres along z, or along x when turned.
func _racks(x: float, z: float, long: float, yaw := 0.0) -> void:
	var base := _at(x, 0, z, yaw)
	b.box(_dark, base * _at(0, 1.05, 0), Vector3(.95, 2.1, long))
	b.casts = false
	var n := roundi(long / .8)
	for i in n:
		var at := (i + .5) * long / n - long / 2
		for s: float in [-1.0, 1.0]:
			b.box(steel, base * _at(s * .48, 1.05, at), Vector3(.02, 1.9, long / n - .08), false)
			for k in 6:
				b.box(_dark, base * _at(s * .492, .32 + k * .3, at), Vector3(.012, .2, long / n - .2), false)
				b.box(_led_green if (i + k * 2) % 5 else _led_amber, base * _at(s * .50, .36 + k * .3, at + (.18 if (i * k) % 2 else -.12)), Vector3(.01, .025, .12), false)
	b.casts = true


## A console, waist high, with sloping screens on the side towards +z of its own.
func _console(x: float, z: float, yaw: float, long: float) -> void:
	var base := _at(x, 0, z, yaw)
	b.box(_machine, base * _at(0, .5, 0), Vector3(long, 1.0, .8))
	b.box(_machine, base * _at(0, 1.14, -.22), Vector3(long, .3, .3))
	b.casts = false
	var n := maxi(1, roundi(long / .95))
	for i in n:
		var at := (i + .5) * long / n - long / 2
		b.box(_screen, base * Transform3D(Basis(Vector3.RIGHT, -.25), Vector3(at, 1.15, -.055)), Vector3(long / n - .3, .22, .02), false)
		b.box(_dark, base * _at(at, 1.005, .16), Vector3(long / n - .2, .02, .36), false)
		for k in 4:
			b.box([_led_green, _led_amber][(i + k) % 2], base * _at(at - .2 + k * .13, 1.02, .2), Vector3(.05, .02, .05), false)
	b.casts = true


## An upright electrical cabinet.
func _cabinet(x: float, z: float, yaw: float, y := 0.0) -> void:
	var base := _at(x, y, z, yaw)
	b.box(_machine, base * _at(0, .95, 0), Vector3(1.5, 1.9, .55))
	b.casts = false
	for s: float in [-.37, .37]:
		for f: float in [-1.0, 1.0]:
			b.box(_grate, base * _at(s, .95, f * .28), Vector3(.68, 1.74, .02), false)
			b.box(_led_green, base * _at(s, 1.6, f * .295), Vector3(.18, .04, .01), false)
			b.box(yellow, base * _at(s, 1.25, f * .295), Vector3(.16, .14, .01), false)
	b.casts = true


func _tunnel(side: float) -> void:
	_ceiling(side * 22.0, 0, Vector2(16.4, 6.0), 3.5, concrete)
	b.casts = false
	for i in 7:
		var x := side * (15.0 + i * 2.35)
		if absf(absf(x) - 20.5) < .9 or absf(absf(x) - 26.4) < 1.3:
			continue
		for z: float in [-2.74, 2.74]:
			b.block(_grate, x, 0, z, Vector3(.28, 3.5, .14), 0, false)
		b.block(_grate, x, 3.34, 0, Vector3(.28, .16, 5.6), 0, false)
	b.casts = true
	for z: float in [-2.45, -2.2, 2.45]:
		_pipe(_teal if z > 0 else (_ochre if z < -2.3 else steel), Vector3(side * 14.4, 3.1, z), Vector3(side * 20.0, 3.1, z), .1)
		_pipe(_teal if z > 0 else (_ochre if z < -2.3 else steel), Vector3(side * 21.0, 3.1, z), Vector3(side * 29.8, 3.1, z), .1)
	for x: float in [16.8, 23.4, 28.4]:
		_lamp(side * x, 3.42, 0, Vector3(1.3, .07, .22), .7, 7.0)
	_stack("crate_green", _at(side * 23.6, 0, side * 1.95, 0), Vector3(1.6, 1.0, 1.0))
	_stack("crate_military", _at(side * 17.2, 0, side * -2.0, 0), Vector3(1.9, 1.35, 1.0))


func _servers(side: float) -> void:
	_racks(side * 17.0, -20.9, 4.0)
	_racks(side * 20.6, -17.0, 3.6)
	_racks(side * 20.9, -24.4, 3.6)
	_racks(side * 25.2, -21.2, 4.0)
	_racks(side * 28.6, -21.5, 1.8)
	_thing("desk", side * 27.6, 0, -15.0, 180, "wood")
	_thing("chair", side * 27.6, 0, -16.2, 0, "wood")
	_cabinet(side * 18.2, -14.75, 0)
	_thing("carton", side * 14.3, 0, -27.0, 0, "wood", 3)
	_thing("carton", side * 14.35, 0, -21.6, 20, "wood", 2)
	# Trays of cable overhead.
	b.casts = false
	for x: float in [17.0, 20.7, 25.2]:
		b.block(_grate, side * x, 3.4, -21, Vector3(.6, .1, 12.8), 0, false)
	b.casts = true


func _control(side: float) -> void:
	# The wall of screens. Both rooms look at their half of the same one.
	b.casts = false
	b.block(_dark, side * 6.8, 1.5, -27.9, Vector3(9.4, 2.4, .3), 0, false)
	for i in 3:
		b.block(_screen, side * (3.75 + i * 3.05), 1.66, -27.74, Vector3(2.9, 2.08, .03), 0, false)
		for k in 7:  # what they show: tracks and bars
			b.block(_led_green if k % 3 else _led_amber, side * (2.6 + i * 3.05 + k * .37), 1.85 + absf(sin(k * 2.1 + i)) * .9, -27.72, Vector3(.24, .05, .02), 0, false)
			b.block(_trace, side * (2.6 + i * 3.05 + k * .37), 1.85, -27.72, Vector3(.02, absf(sin(k * 1.3 + i * 2)) * 1.5 + .1, .02), 0, false)
		for y: float in [.35, .85, 1.35, 1.85]:
			b.block(_trace, side * (3.75 + i * 3.05), 1.66 + y, -27.725, Vector3(2.7, .012, .01), 0, false)
	b.casts = true
	lamps.append([Vector3(side * 6.8, 2.6, -27.0), Color(.2, .85, .78) * 1.3, 7.0])
	_console(side * 7.6, -24.6, PI, 4.6)
	_console(side * 9.6, -21.0, PI, 3.8)
	_console(side * 4.2, -22.6, PI, 1.9)
	_thing("chair", side * 7.0, 0, -23.6, 170, "wood")
	_thing("chair", side * 10.2, 0, -20.0, 190, "wood")
	# The table with the map.
	b.block(_machine, side * 7.4, 0, -17.6, Vector3(2.8, .95, 1.5))
	b.casts = false
	b.block(_screen, side * 7.4, .95, -17.6, Vector3(2.4, .02, 1.1), 0, false)
	for i in 9:
		b.block(_trace, side * 7.4 - 1.12 + i * .28, .97, -17.6, Vector3(.012, .006, 1.05), 0, false)
	for i in 5:
		b.block(_trace, side * 7.4, .97, -18.08 + i * .24, Vector3(2.35, .006, .012), 0, false)
		b.block(_led_amber if i % 2 else _led_green, side * 7.4 - .8 + i * .37, .975, -17.6 + sin(i * 2.4) * .36, Vector3(.07, .01, .07), .7, false)
	b.casts = true
	_cabinet(side * 11.2, -14.75, 0)
	_thing("cabinet", side * 1.0, 0, -17.0, side * 90, "metal")
	_thing("bin", side * 1.6, 0, -27.0, 0, "metal")
	_clocks.append(_clock(Vector3(side * 6.8, 4.15, -27.6), Basis.IDENTITY, .42))


## A diesel generator on its bed, along x.
func _generator(x: float, z: float, yaw := 0.0) -> void:
	var base := _at(x, 0, z, yaw)
	b.box(_dark, base * _at(0, .14, 0), Vector3(4.4, .28, 1.7), false)
	b.box(_ochre, base * _at(-.75, .95, 0), Vector3(2.7, 1.35, 1.3), false)
	b.box(_dark, base * _at(1.35, .85, 0), Vector3(1.4, 1.15, 1.1), false)
	b.box(_grate, base * _at(-2.13, .95, 0), Vector3(.1, 1.2, 1.2), false)
	b.solid("metal", base * _at(0, .85, 0), Vector3(4.4, 1.7, 1.6))
	b.cylinder(steel, base * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-.75, 1.82, 0)), .2, 1.8, false, 14)
	b.casts = false
	for i in 6:
		for s: float in [-1.0, 1.0]:
			b.box(_dark, base * _at(-1.85 + i * .44, .95, s * .66), Vector3(.28, .9, .03), false)
	for s: float in [-1.0, 1.0]:
		b.box(_led_green, base * _at(1.35, 1.2, s * .56), Vector3(.3, .08, .02), false)
	b.casts = true
	_pipe(steel, base * Vector3(-1.5, 1.8, 0), base * Vector3(-1.5, 4.5, 0), .1)


func _generators(side: float) -> void:
	_generator(side * 21.6, 25.0)
	_generator(side * 18.4, 17.4)
	_stack("crate_green", _at(side * 25.0, 0, 18.4, .1), Vector3(1.8, 1.1, 1.1))
	_stack("crate_military", _at(side * 17.2, 0, 21.8, PI / 2), Vector3(2.4, 1.35, 1.0))
	b.cylinder(_machine, _at(side * 27.4, 1.3, 21.6), .95, 2.6)
	_pipe(_machine, Vector3(side * 27.4, 2.6, 21.6), Vector3(side * 27.4, 4.6, 21.6), .16)
	_cabinet(side * 27.6, 14.75, 0)
	_cabinet(side * 20.4, 14.75, 0)
	for z: float in [27.0, 26.3]:
		_drum(side * 29.2, z, yellow if z > 26.5 else dark_paint)
	_thing("jerrycan", side * 14.2, 0, 27.3, 0, "metal")
	_thing("tool_chest", side * 14.1, 0, 22.8, side * -90, "metal")


func _pumps(side: float) -> void:
	# Tanks lying on cradles.
	b.cylinder(_cream_steel(), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 8.0, 1.2, 25.4)), 1.05, 4.6)
	for x: float in [6.4, 9.6]:
		b.block(_dark, side * x, 0, 25.4, Vector3(.35, .8, 1.9))
		b.cylinder(_ochre, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * x, 1.2, 25.4)), 1.07, .2, false)
	b.cylinder(_cream_steel(), _at(side * 11.6, 1.6, 20.6), .9, 3.2)
	_pipe(_ochre, Vector3(side * 11.6, 3.2, 20.6), Vector3(side * 11.6, 4.6, 20.6), .14)
	# Pumps, joined by pipes along the floor.
	for at: Array in [[4.4, 18.4], [8.0, 21.6], [4.0, 24.4]]:
		b.block(_dark, side * at[0], 0, at[1], Vector3(1.7, .2, 1.1))
		b.block(_ochre, side * at[0], .2, at[1], Vector3(1.5, .95, .9))
		b.cylinder(steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * (at[0] + .1), 1.22, at[1])), .26, 1.2, false, 14)
	_pipe(_teal, Vector3(side * 8.0, .5, 22.2), Vector3(side * 8.0, .5, 24.4), .14)
	_pipe(_ochre, Vector3(side * 8.9, .5, 21.6), Vector3(side * 10.8, .5, 21.0), .12)
	_thing("compressor", side * 9.4, 0, 16.2, 90, "metal")
	_cabinet(side * 11.2, 14.75, 0)
	for z: float in [16.4, 17.1]:
		_drum(side * 1.0, z, dark_paint)
	_thing("gas", side * 1.0, 0, 27.2, 0, "metal")
	_thing("gas", side * 1.45, 0, 27.3, 30, "metal")


func _cream_steel() -> Material:
	return Materials.get_material("metal", Color(.70, .69, .62), 1.6, .2)


func _workshop(side: float) -> void:
	_thing("table", side * 18.4, 0, -13.2, 0, "wood")
	_thing("desk", side * 28.6, 0, -11.6, -side * 90, "wood")
	_thing("welder", side * 15.0, 0, -4.2, side * 90, "metal")
	_thing("cart", side * 22.4, 0, -4.4, 0, "metal")
	for x: float in [18.6, 19.55, 20.5]:
		_thing("metal_rack", side * x, 0, -8.3, 0, "metal")
		_thing("metal_rack", side * x, 0, -8.9, 180, "metal")
	_stack("crate_military", _at(side * 25.0, 0, -8.6, PI / 2), Vector3(2.4, .92, 1.0))
	_thing("generator", side * 15.0, 0, -11.0, side * 90, "metal")
	_thing("bucket", side * 21.4, 0, -13.5, 0, "wood")
	_cabinet(side * 14.75, -7.6, PI / 2)


func _batteries(side: float) -> void:
	for x: float in [17.8, 21.4]:
		for z: float in [6.2, 10.6]:
			b.block(_dark, side * x, 0, z, Vector3(1.1, 1.25, 3.0))
			b.casts = false
			for i in 6:
				b.block(_cream_steel(), side * x, 1.25, z - 1.22 + i * .49, Vector3(.9, .1, .36), 0, false)
				for s: float in [-1.0, 1.0]:
					b.block(_teal, side * x + s * .56, .2, z - 1.22 + i * .49, Vector3(.02, .9, .38), 0, false)
			b.casts = true
	_stack("crate_green", _at(side * 26.0, 0, 9.8, .15), Vector3(1.8, 1.1, 1.1))
	_cabinet(side * 29.5, 12.2, PI / 2)
	_cabinet(side * 14.75, 8.6, PI / 2)
	_thing("hand_truck", side * 23.6, 0, 3.7, 0, "metal")


func _end(side: float) -> void:
	# In front of the tunnel, so that nobody looks from the shaft into the place teams start from.
	_stack("crate_military", _at(side * 33.0, 0, 0, PI / 2), Vector3(3.0, 2.3, 1.0))
	_stack("crate_green", _at(side * 34.6, 0, -4.8, .1), Vector3(1.8, 1.1, 1.1))
	_stack("crate_green", _at(side * 34.6, 0, 4.8, -.1), Vector3(1.8, 1.1, 1.1))
	_console(side * 38.6, -9.3, 0, 2.6)
	_thing("bench", side * 32.4, 0, -9.4, 0, "wood")
	_thing("bench", side * 32.4, 0, 9.4, 180, "wood")
	# Barracks.
	for z: float in [12.6, 15.4, 21.2, 24.0]:
		_thing("bed", side * 40.8, 0, -z, 0, "wood")
	for i in 4:
		b.block(_teal, side * (32.4 + i * .82), 0, -21.4, Vector3(.78, 2.0, .6))
	_thing("table", side * 34.6, 0, -15.6, 0, "wood")
	_thing("chair", side * 34.2, 0, -14.6, 180, "wood")
	_thing("chair", side * 35.2, 0, -16.7, 10, "wood")
	_thing("cupboard", side * 31.2, 0, -12.0, side * 90, "wood")
	_thing("cupboard", side * 36.2, 0, -27.5, 0, "wood")
	# Stores.
	for z: float in [13.0, 13.98, 14.96]:
		_thing("metal_rack", side * 41.5, 0, z, -side * 90, "metal")
	for x: float in [33.4, 34.35, 35.3, 36.25]:
		_thing("metal_rack", side * x, 0, 20.9, 0, "metal")
		_thing("metal_rack", side * x, 0, 21.5, 180, "metal")
	_stack("crate_military", _at(side * 33.6, 0, 16.0, .1), Vector3(2.4, 1.35, 1.0))
	_stack("crate", _at(side * 40.4, 0, 21.6, 0), Vector3(1.6, 1.4, 1.6))
	_drum(side * 31.0, 27.2, yellow)
	_drum(side * 31.7, 27.3, dark_paint)
	_thing("jerrycan", side * 41.4, 0, 27.4, 0, "metal", 1)
	for z: float in [-26.4, -18.4, -7.0, -2.4, 2.4, 7.0, 18.0, 25.4]:
		for x: float in [40.0, 37.9]:
			spawns[0 if side < 0 else 1].append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * x, .05, z)))


# --- Bounds, ways and light ---------------------------------------------------------

## The shaft is open below, so there is no floor under it, only its bottom.
func _bounds() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_BOUNDS
	body.collision_mask = 0
	body.name = "Bounds"
	add_child(body)
	for side: float in [-1.0, 1.0]:
		_bound(body, Vector3(side * (half.x + 2), 6, 0), Vector3(4, 30, half.y * 2 + 8))
		_bound(body, Vector3(0, 6, side * (half.y + 2)), Vector3(half.x * 2 + 8, 30, 4))
		_bound(body, Vector3(side * 27, -3, 0), Vector3(38, 4, 64))
		_bound(body, Vector3(0, -3, side * 21), Vector3(18, 4, 26))
	_bound(body, Vector3(0, lid + 2, 0), Vector3(half.x * 2 + 8, 4, half.y * 2 + 8))


func has_room(at: Vector3) -> bool:
	return super(at) or (Vector2(at.x, at.z).length() < PIT + 1.0 and at.y > -DEEP - 1.0 and at.y < 1.0)


func deadly(at: Vector3) -> bool:
	return at.y < -9.0


## The doorways are cut out of the ways and joined again by links, which a shut door takes away.
func _navigation() -> void:
	var cut := StaticBody3D.new()
	cut.collision_layer = Soldier.LAYER_WORLD
	cut.collision_mask = 0
	add_child(cut)
	for d in doors:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(d.wide + .4, BlastDoor.HEIGHT, .1)
		c.shape = s
		c.transform = d.transform * _at(0, BlastDoor.HEIGHT / 2, 0)
		cut.add_child(c)
	super()
	cut.free()
	for d in doors:
		d.link(get_world_3d().navigation_map)


func _light() -> void:
	_daylight()
	sun.light_energy = 0.0
	sun.shadow_enabled = false
	sun.visible = false
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(.01, .012, .014)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(.30, .32, .34)
	environment.ambient_light_energy = .5
	environment.fog_light_color = Color(.09, .105, .11)
	environment.fog_density = .006
	environment.tonemap_exposure = 1.75
	environment.glow_intensity = .5
	_grade(.20, Color(.97, 1.03, .97), Color(1.02, 1.0, .95))  # old lamps on painted concrete
	# Two floodlights in the roof draw the shadows of the missile and the bridges.
	for s: float in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(s * 9.5, 15.6, s * -5.5)
		spot.spot_range = 24
		spot.spot_angle = 42
		spot.light_energy = 5.0
		spot.light_color = Color(1.0, .90, .74)
		spot.shadow_enabled = not Materials.simple()  # in OpenGL each such light draws the hall once more
		add_child(spot)
		spot.look_at(Vector3(s * 1.5, 0, s * 1.5))
		_fitting(spot.position + Vector3(0, .15, 0), Vector3(.7, .2, .7))
		var red := OmniLight3D.new()
		red.position = Vector3(s * 7.0, 8.0, s * 7.0)
		red.omni_range = 17
		red.light_energy = 2.2
		red.light_color = Color(1.0, .16, .07)
		red.visible = false
		red.add_to_group("alarm")
		_beacons.append(red)
		add_child(red)
	_probe(Vector3(0, 6.5, 0), Vector3(27, 21, 27), Color(.4, .4, .4), .5)
	for s: float in [-1.0, 1.0]:
		for n: float in [-1.0, 1.0]:
			_probe(Vector3(s * 15, 2.4, n * 21), Vector3(30, 5.0, 14), Color(.4, .4, .4), .5)
		_probe(Vector3(s * 36, 2.3, 0), Vector3(12.4, 4.8, 56), Color(.4, .4, .4), .5)
		_probe(Vector3(s * 22, 1.9, 0), Vector3(16.4, 4.4, 28), Color(.4, .4, .4), .5)


func _patrol() -> void:
	for s: float in [-1.0, 1.0]:
		for p: Array in [[9.4, 0], [6.9, -8.2], [7.8, 7.4], [2.0, -7.6], [2.0, 7.6], [11.9, 0],
				[23, 0], [28.5, 0], [17, 0.8],
				[15.2, -17.2], [22.8, -15.6], [23, -20], [18.8, -24.8], [27.6, -25],
				[11.8, -17.2], [3.4, -16.4], [2, -20.5], [6.2, -21], [11.8, -24.8], [2.4, -25.2],
				[15, 17.2], [23.7, 15.8], [22, 20.6], [15.4, 24.8], [27.6, 25],
				[11.8, 17.2], [3.4, 16.4], [2, 20.5], [6, 20.4], [11.6, 24.6], [2, 23],
				[26.4, -5], [23.6, -11.4], [16.8, -6], [26.4, 5], [23.8, 12], [19.6, 8.4],
				[32, -18.3], [37.6, -13.4], [38.4, -24], [32, 18.3], [37.6, 13], [38.4, 24], [36.2, -1], [32, 7.5], [32, -7.5]]:
			patrol_points.append(Vector3(s * p[0], 0, p[1]))
		patrol_points.append(Vector3(s * 12, GALLERY, 0))
		patrol_points.append(Vector3(0, GALLERY, s * 12))


func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .7 + .6
	var eye := Vector3(sin(a) * 11.4, 6.6 + sin(time * .07) * .8, cos(a) * 11.4)
	return Transform3D(Basis.looking_at(Vector3(0, 4.2, 0) - eye), eye)


# --- The countdown ------------------------------------------------------------------

static func phase_at(tick: float) -> int:
	return posmod(floori(tick / TICKS / PERIOD), PHASES.size())


## How high a set of doors hangs, 0 to 1.
static func lift_at(group: int, tick: float) -> float:
	var into := fposmod(tick / TICKS, PERIOD)
	var now := phase_at(tick)
	var on: bool = group in PHASES[now]
	if tick < PERIOD * TICKS or on == (group in PHASES[now - 1]):  # as it was
		return float(on)
	return smoothstep(0, RISE, into) if on else 1 - clampf((into - WAIT) / FALL, 0, 1)


func keep_time(tick: float) -> void:
	if tick < 0.0:
		return
	var into := fposmod(tick / TICKS, PERIOD)
	var left := PERIOD - into
	var now := phase_at(tick)
	var hot := left < WARNING
	var blink := hot and fmod(left, 1.0) > .5
	var clock := "%d:%02d" % [ceili(left) / 60, ceili(left) % 60]
	for i in doors.size():
		var d := doors[i]
		var group := _groups[i]
		var next: bool = group in PHASES[(now + 1) % PHASES.size()]
		var on: bool = group in PHASES[now]
		var up := lift_at(group, tick)
		if up != d.lift:
			if (d.lift == 0.0 and up < .2) or (d.lift == 1.0 and up > .8):
				Sfx.play_at("door_up" if up > d.lift else "door_down", d.global_position + Vector3.UP * 1.5, 2, 34)
			elif up == 0.0 and d.lift < .2:
				Sfx.play_at("door_shut", d.global_position + Vector3.UP * .5, 4, 45)
			d.raise(up)
		var through := up > .85 and not (on and not next and left < LEAVE)
		d.allow(through)
		var colour := BlastDoor.GREEN if on else BlastDoor.RED
		if on != next and blink or up > 0.0 and up < 1.0:
			colour = BlastDoor.AMBER
		d.show_sign(colour, "%s %s" % ["SHUTS" if on else "OPENS", clock] if on != next else ("STAYS OPEN" if on else "STAYS SHUT"))
	routes = NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)  # a new one is ready a moment after a link changes
	for c in _clocks:
		var text := "T-00:%02d" % ceili(left)
		if c.text != text:
			c.text = text
	for l in _beacons:
		l.visible = blink or into < 1.5
	# Only when time goes on as usual, not when a new round starts it again.
	if tick > _last and tick - _last < 30.0:
		var was := PERIOD - fposmod(_last / TICKS, PERIOD)
		for at: float in [WARNING, 7.5, 5.0]:
			if was > at and left <= at:
				Sfx.play_ui("klaxon", -15)
		for at: float in [3.0, 2.0, 1.0]:
			if was > at and left <= at:
				Sfx.play_ui("count", -17)
	_last = tick


func news() -> Array:
	var left := PERIOD - fposmod(maxf(_last, 0.0) / TICKS, PERIOD)
	return ["Doors change in %d" % ceili(left), left < WARNING]
