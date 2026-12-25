class_name Level
extends Node3D
## "Kestrel Yard": a rail freight yard cut into a quarry. 96 x 64 metres, three
## lanes, mirrored left to right so neither team has the better end.
##   north: rail sidings (z -30..-12)   middle: warehouse   south: container yard (z 12..30)
## Team 0 spawns at the west end, team 1 at the east.

const HALF_X := 48.0
const HALF_Z := 32.0
const PLAY_AREA := AABB(Vector3(-HALF_X, -1, -HALF_Z), Vector3(HALF_X * 2, 40, HALF_Z * 2))

var spawns := [[], []]
var patrol_points: PackedVector3Array = []
var ladders: Array[Ladder] = []
var lookouts: PackedVector3Array = []  ## high places that a bot sometimes goes up to and watches from
var sun: DirectionalLight3D
var environment: Environment
var survey: LevelSurvey  ## null for the first second

var b: LevelBuilder
var concrete: Material
var dark_concrete: Material
var asphalt: Material
var gravel: Material
var brick: Material
var wood: Material
var steel: Material
var rust: Material
var rock: Material
var roof: Material
var yellow: Material
var dark_paint: Material
var glass: Material
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20
	concrete = Materials.get_material("concrete", Color(.95, .94, .92), 3.5)
	dark_concrete = Materials.get_material("concrete", Color(.62, .62, .63), 3.0)
	asphalt = Materials.get_material("asphalt", Color(1.35, 1.32, 1.28), 5.0)
	gravel = Materials.get_material("gravel", Color(1.0, .97, .92), 2.6)
	brick = Materials.get_material("brick", Color(.88, .86, .84), 1.7)
	wood = Materials.get_material("wood", Color(.95, .9, .85), 0.9)
	steel = Materials.get_material("metal", Color(.42, .43, .45), 1.2, 0.8)
	rust = Materials.get_material("paint", Color(.42, .30, .24), 2.0)
	rock = Materials.get_material("rock", Color(1.05, 1.0, .95), 9.0)
	roof = Materials.get_material("paint", Color(.38, .41, .42), 3.0)
	yellow = Materials.get_material("paint", Color(.85, .62, .10), 2.0)
	dark_paint = Materials.get_material("paint", Color(.16, .18, .19), 2.0)
	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(.09, .12, .14)
	glass.roughness = 0.08
	glass.metallic_specular = 0.8

	(asphalt as StandardMaterial3D).normal_scale = .45
	b = LevelBuilder.new(self)
	_ground()
	_perimeter()
	_warehouse()
	_rail_lane()
	_container_yard()
	for side: float in [-1.0, 1.0]:
		_office(side)
		_spawn_end(side)
	_midfield()
	b.finish()
	_bounds()
	_backdrop()
	_light()
	_navigation()
	LevelSurvey.make(self)


# --- Ground and edges -------------------------------------------------------

func _ground() -> void:
	b.box(asphalt, Transform3D(Basis.IDENTITY, Vector3(0, -.5, 10)), Vector3(110, 1, 48))
	b.box(gravel, Transform3D(Basis.IDENTITY, Vector3(0, -.5, -24)), Vector3(110, 1, 20))
	# Kerb line, worn lane paint and drain covers.
	b.block(dark_concrete, 0, 0, -14, Vector3(96, .03, .35), 0, false)
	var white := Materials.get_material("paint", Color(.62, .62, .58), 1.2)
	for x in range(-44, 45, 4):
		if absf(x) > 15:
			b.block(white, x, 0, 9.6, Vector3(1.8, .008, .12), 0, false)
	for x: float in [-34.0, -10.0, 10.0, 34.0]:
		b.block(steel, x, 0, 12.4, Vector3(.8, .012, .8), 0, false)


func _perimeter() -> void:
	# North: concrete retaining wall under a quarry face.
	for i in 16:
		var x := -45.0 + i * 6.0
		b.block(concrete, x, 0, -HALF_Z - .4, Vector3(5.94, 4.6, .8))
		b.block(dark_concrete, x - 3, 0, -HALF_Z - .1, Vector3(.5, 4.9, .7))
	b.block(dark_concrete, 0, 4.6, -HALF_Z - .4, Vector3(97, .3, 1.1))
	# South: concrete panels with a mesh fence and wire on top.
	for i in 24:
		var x := -46.0 + i * 4.0
		b.block(concrete, x, 0, HALF_Z + .15, Vector3(3.94, 3.4, .3))
		b.block(dark_concrete, x - 2, 0, HALF_Z, Vector3(.35, 3.6, .5))
		b.block(steel, x - 2, 3.6, HALF_Z + .1, Vector3(.07, 1.5, .07), 0, false)
	for y: float in [3.75, 4.0, 4.25, 4.5, 4.75, 5.0]:
		b.block(steel, 0, y, HALF_Z + .1, Vector3(96, .02, .02), 0, false)
	# Ends: brick depot fronts with closed roller doors.
	for side: float in [-1.0, 1.0]:
		var x := side * (HALF_X + .3)
		b.wall(brick, Vector3(x, 0, -HALF_Z - 1), Vector3(x, 0, HALF_Z + 1), 8.0, .6)
		b.block(concrete, x - side * .1, 0, 0, Vector3(.7, .7, 66))
		b.block(concrete, x - side * .1, 8, 0, Vector3(.9, .35, 66))
		for z: float in [-24.0, -8.0, 8.0, 24.0]:
			b.block(dark_concrete, x - side * .28, 0, z, Vector3(.25, 4.5, 5.4))
			for k in 20:
				b.block(roof, x - side * .43, .05 + k * .205, z, Vector3(.1, .17, 4.6), 0, false)
			b.block(yellow, x - side * .45, 0, z - 2.55, Vector3(.35, 1.1, .2))
			b.block(yellow, x - side * .45, 0, z + 2.55, Vector3(.35, 1.1, .2))
		for z: float in [-16.0, 0.0, 16.0]:
			for dz: float in [-1.6, 1.6]:
				b.block(dark_concrete, x - side * .3, 4.4, z + dz, Vector3(.14, .12, 1.9), 0, false)
				b.block(glass, x - side * .31, 4.6, z + dz, Vector3(.03, 1.7, 1.5), 0, false)


## Invisible walls directly above and behind the visible ones, plus a lid.
## They stop people but let bullets through.
func _bounds() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_BOUNDS
	body.collision_mask = 0
	body.name = "Bounds"
	add_child(body)
	for side: float in [-1.0, 1.0]:
		_bound(body, Vector3(side * (HALF_X + 2), 18, 0), Vector3(4, 44, HALF_Z * 2 + 8))
		_bound(body, Vector3(0, 18, side * (HALF_Z + 2)), Vector3(HALF_X * 2 + 8, 44, 4))
	_bound(body, Vector3(0, 32, 0), Vector3(HALF_X * 2 + 8, 4, HALF_Z * 2 + 8))
	_bound(body, Vector3(0, -3, 0), Vector3(HALF_X * 2 + 8, 4, HALF_Z * 2 + 8))


func _bound(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position = at
	body.add_child(c)


# --- Middle: warehouse ------------------------------------------------------

func _warehouse() -> void:
	const X := 13.0
	const Z := 9.0
	const H := 7.2
	for side: float in [-1.0, 1.0]:
		# Ends: big door in the middle, small windows up high.
		b.wall(brick, Vector3(side * X, 0, -Z), Vector3(side * X, 0, Z), H, .35,
				[[6.0, 12.0, 0.0, 3.7], [2.0, 4.4, 4.3, 5.6], [13.6, 16.0, 4.3, 5.6]])
		for z: float in [-3.1, 3.1]:
			b.block(yellow, side * X, 0, z, Vector3(.5, 3.7, .2))
		b.block(dark_paint, side * X, 3.7, 0, Vector3(.55, .5, 6.6))
		b.block(dark_concrete, side * (X + 1.2), 0, 0, Vector3(2, .03, 5.8), 0, false)
	# Long sides: two doors, ground windows, upper windows.
	var long := []
	for m: float in [-1.0, 1.0]:
		long.append([13 + m * 9.2 - .85, 13 + m * 9.2 + .85, 0.0, 2.4])
		for wx: float in [2.4, 5.6]:
			long.append([13 + m * wx - 1.0, 13 + m * wx + 1.0, 1.1, 2.4])
		for wx: float in [2.4, 6.4, 10.2]:
			long.append([13 + m * wx - 1.1, 13 + m * wx + 1.1, 4.25, 5.6])
	# The north side has no ground windows: a clear wall to run along between its doors.
	var plain := long.filter(func(o: Array) -> bool: return o[2] != 1.1)
	for z: float in [-Z, Z]:
		var holes := plain if z < 0 else long
		b.wall(brick, Vector3(-X, 0, z), Vector3(X, 0, z), H, .35, holes)
		for o: Array in holes:
			var cx: float = (o[0] + o[1]) / 2 - 13
			var w: float = o[1] - o[0]
			b.block(dark_concrete, cx, o[3], z, Vector3(w + .3, .2, .45))
			if o[2] > 0:
				b.block(dark_concrete, cx, o[2] - .1, z, Vector3(w + .2, .1, .5))
			if o[2] > 3:
				b.block(dark_paint, cx, o[2], z, Vector3(.05, o[3] - o[2], .05), 0, false)
	# Corner piers, floor slab, and roof with open skylight strips.
	for x: float in [-X, X]:
		for z: float in [-Z, Z]:
			b.block(dark_concrete, x, 0, z, Vector3(.6, H + .2, .6))
	b.block(dark_concrete, 0, 0, 0, Vector3(2 * X - .3, .015, 2 * Z - .3), 0, false)
	for i in 5:
		var x := -11.0 + i * 5.5
		b.block(roof, x, H, 0, Vector3(4.3, .15, 2 * Z + .8))
	for z: float in [-Z + .2, -4.6, 0.0, 4.6, Z - .2]:
		b.block(steel, 0, H - .35, z, Vector3(2 * X, .35, .16), 0, false)
	for x: float in [-8.25, -2.75, 2.75, 8.25]:
		b.block(steel, x, H - .02, 0, Vector3(.06, .05, 2 * Z), 0, false)

	# Upper walkway along the north side, reached by two stairs from the middle.
	const DECK := 3.2
	b.box(steel, Transform3D(Basis.IDENTITY, Vector3(0, DECK - .06, -6.65)), Vector3(25.6, .12, 4.3))
	b.box(steel, Transform3D(Basis.IDENTITY, Vector3(0, DECK - .06, -3.6)), Vector3(2.4, .12, 1.8))
	for x: float in [-12.0, -8.0, -4.0, 4.0, 8.0, 12.0]:
		b.block(steel, x, 0, -4.7, Vector3(.2, DECK - .1, .2))
	for x: float in [-1.1, 1.1]:
		b.block(steel, x, 0, -2.8, Vector3(.14, DECK - .1, .14))
	for side: float in [-1.0, 1.0]:
		b.ramp(steel, Vector3(side * 7.6, 0, -3.6), Vector3(side * 1.2, DECK, -3.6), 1.7, .12, false)
		for i in 17:
			var k := (i + .5) / 17.0
			b.block(steel, side * lerpf(7.6, 1.2, k), DECK * k - .07, -3.6, Vector3(.36, .05, 1.6), 0, false)
		for z: float in [-4.42, -2.78]:
			b.bar(steel, Vector3(side * 7.6, -.02, z), Vector3(side * 1.2, DECK - .1, z), .16)
		b.bar(yellow, Vector3(side * 7.6, .95, -2.78), Vector3(side * 1.2, DECK + .95, -2.78), .05)
		for i in 5:
			var k := i / 4.0
			b.block(yellow, side * lerpf(7.4, 1.3, k), DECK * k, -2.78, Vector3(.05, .98, .05), 0, false)
		_railing(Vector3(side * 1.3, DECK, -4.5), Vector3(side * 12.8, DECK, -4.5))
	_railing(Vector3(-1.2, DECK, -2.72), Vector3(1.2, DECK, -2.72))
	for x: float in [-9.0, 9.0]:
		_crate(x, DECK, -7.6, 1.0, .1)
	b.block(dark_paint, 0, DECK, -8.2, Vector3(1.8, 1.0, .7))

	# Floor cover: racking on the south side, crates and a workbench.
	for side: float in [-1.0, 1.0]:
		_rack(side * 6.5, 4.4)
		_crate(side * 2.6, 0, 1.2, 1.2, side * .2)
		_crate(side * 9.8, 0, -1.6, 1.2, side * -.15)
		_crate(side * 9.7, 1.2, -1.6, .8, side * .4)
		_drum(side * 11.8, -7.5, dark_paint)
		_drum(side * 11.1, -8.1, yellow)
	_crate(0, 0, 5.6, 1.4, .1)
	b.block(dark_concrete, 0, 0, -6.6, Vector3(3.2, 1.05, 1.0))
	b.block(wood, 0, 1.05, -6.6, Vector3(3.4, .08, 1.15))


func _railing(p: Vector3, q: Vector3) -> void:
	for y: float in [.5, 1.0]:
		b.bar(yellow, p + Vector3.UP * y, q + Vector3.UP * y, .05)
	var n := ceili(p.distance_to(q) / 1.8)
	for i in n + 1:
		var at := p.lerp(q, float(i) / n)
		b.block(yellow, at.x, at.y, at.z, Vector3(.05, 1.0, .05), 0, false)
	# People cannot step off, bullets pass between the bars: thin top and mid rail only.
	var along := (q - p).normalized()
	var xf := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (p + q) / 2 + Vector3.UP * 1.0)
	b.solid("metal", xf, Vector3(p.distance_to(q), .07, .07))
	b.solid("metal", xf.translated(Vector3.DOWN * .5), Vector3(p.distance_to(q), .07, .07))


func _rack(x: float, z: float) -> void:
	for dx: float in [-2.4, 0.0, 2.4]:
		for dz: float in [-.5, .5]:
			b.block(yellow, x + dx, 0, z + dz, Vector3(.1, 4.0, .1))
	for y: float in [.15, 1.55, 2.95]:
		b.block(steel, x, y, z, Vector3(4.9, .1, 1.1))
		for k in 4:
			if _rng.randf() < .8:
				var s := Vector3(_rng.randf_range(.7, 1.05), _rng.randf_range(.5, 1.1), .85)
				b.block([wood, dark_paint, Materials.get_material("wood", Color(.7, .62, .5), .9)][_rng.randi() % 3],
						x - 1.8 + k * 1.2, y + .1, z, s)


# --- North: rail sidings ----------------------------------------------------

func _rail_lane() -> void:
	b.casts = false
	for z: float in [-19.0, -25.5]:
		for dz: float in [-.75, .75]:
			b.block(steel, 0, .02, z + dz, Vector3(96, .1, .07), 0, false)
		for i in 137:
			b.block(wood, -47.6 + i * .7, 0, z, Vector3(.24, .035, 2.4), 0, false)
	b.casts = true
	var ox := Materials.get_material("paint", Color(.45, .20, .15), 2.4)
	var green := Materials.get_material("paint", Color(.24, .32, .27), 2.4)
	for side: float in [-1.0, 1.0]:
		_boxcar(side * 16, -19, ox if side < 0 else green)
		_flatcar(side * 29, -25.5)
		_container(side * 29, 1.15, -25.5, 0, Color(.55, .30, .12) if side < 0 else Color(.18, .30, .42))
		_barrier(side * 7.5, -16.2, .15 * side)
		_barrier(side * 4.6, -22.3, PI / 2)
		_pallets(side * 24.5, -16.0)
		_crate(side * 12.0, 0, -28.6, 1.4, .1)
		_crate(side * 13.5, 0, -28.4, 1.1, -.2)
		# Closes the view along the north edge, and cover between the tracks.
		_container(side * 21, 0, -29.3, PI / 2, GREY)
		_barrier(side * 13.5, -22.4, PI / 2)
		_barrier(side * 21.5, -21.6, PI / 2)
		_pallets(side * 30.0, -21.0)
		_barrier(side * 30.0, -13.4, 0)
	_boxcar(0, -25.5, dark_paint)
	_container(0, 0, -15.2, 0, SAND)
	# Pipes waiting to be loaded, in the middle of the lane.
	for i in 3:
		b.cylinder(dark_concrete, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, .55 if i < 2 else 1.42, -17.6 + [-.55, .55, 0.0][i])), .52, 5.0)


func _wheels(x: float, z: float) -> void:
	for dx: float in [-4.6, -3.0, 3.0, 4.6]:
		for dz: float in [-.75, .75]:
			b.cylinder(steel, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x + dx, .53, z + dz)), .44, .14, false)
		b.cylinder(steel, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x + dx, .53, z)), .07, 1.5, false, 8)
	for dx: float in [-3.8, 3.8]:
		b.block(rust, x + dx, .1, z, Vector3(2.6, .85, 1.7))
	b.block(rust, x, .82, z, Vector3(12.0, .3, 2.5))
	for dx: float in [-6.2, 6.2]:
		b.block(steel, x + dx, .8, z, Vector3(.5, .25, .3), 0, false)


func _boxcar(x: float, z: float, mat: Material) -> void:
	_wheels(x, z)
	b.block(mat, x, 1.12, z, Vector3(11.8, 2.75, 2.7))
	b.block(roof, x, 3.87, z, Vector3(12.0, .12, 2.85))
	b.block(roof, x, 3.99, z, Vector3(12.0, .1, .7), 0, false)
	for dz: float in [-1.38, 1.38]:
		for i in 15:
			var dx := -5.7 + i * .815
			if absf(dx) > 1.5:
				b.block(mat, x + dx, 1.12, z + dz, Vector3(.09, 2.7, .1), 0, false)
		b.block(mat, x, 1.2, z + dz, Vector3(2.7, 2.5, .12), 0, false)
		b.block(steel, x, 1.12, z + dz * 1.02, Vector3(5.6, .09, .12), 0, false)
		b.block(steel, x, 3.68, z + dz * 1.02, Vector3(5.6, .09, .12), 0, false)
		b.block(steel, x + 1.1, 2.0, z + dz * 1.06, Vector3(.08, .7, .06), 0, false)
	for i in 7:
		b.block(steel, x + 5.95, 1.3 + i * .38, z + .9, Vector3(.05, .04, .45), 0, false)


func _flatcar(x: float, z: float) -> void:
	_wheels(x, z)
	b.block(wood, x, 1.08, z, Vector3(12.0, .08, 2.6))


# --- South: container yard --------------------------------------------------

const BLUE := Color(.16, .29, .42)
const RED := Color(.50, .14, .11)
const ORANGE := Color(.66, .32, .12)
const GREEN := Color(.20, .34, .26)
const GREY := Color(.50, .52, .53)
const SAND := Color(.62, .55, .42)


func _container_yard() -> void:
	for side: float in [-1.0, 1.0]:
		var west := side < 0
		_container(side * 30, 0, 16.2, 0, BLUE if west else GREEN)
		_container(side * 29.4, 2.6, 16.3, .03 * side, SAND if west else GREY)
		_container(side * 21, 0, 22.5, PI / 2, RED if west else ORANGE)
		_container(side * 13.6, 0, 16.6, 0, GREY if west else SAND, true)
		_container(side * 12, 0, 27.4, 0, ORANGE if west else BLUE)
		_container(side * 11.4, 2.6, 27.5, 0, GREEN if west else RED)
		_container(side * 27.6, 0, 28.6, .06 * side, GREY)
		_barrier(side * 6.4, 13.2, 0)
		_barrier(side * 7.0, 22.4, PI / 2 + .1 * side)
		_drum(side * 25.0, 20.6, dark_paint)
		_drum(side * 25.7, 20.9, dark_paint)
		_drum(side * 25.2, 21.4, yellow)
		_pallets(side * 16.8, 21.4)
		_crate(side * 33.6, 0, 23.0, 1.3, .3)
		# Between the middle and this lane.
		_container(side * 26, 0, 12.0, PI / 2, RED if west else BLUE)
		_barrier(side * 31.0, 9.5, 0)
		# The back row is one long face to run along. A crate closes the gap behind it.
		_container(side * 6.05, 0, 27.4, 0, GREY if west else SAND)
		_crate(side * 18.0, 0, 30.2, 1.8, .1)
	_container(0, 0, 20.4, PI / 2, RED, true)
	_container(0, 0, 27.4, 0, BLUE)
	_crate(0, 0, 14.4, 1.2, .5)


func _container(x: float, y: float, z: float, yaw: float, color: Color, open := false) -> void:
	const L := 6.06
	const W := 2.44
	const H := 2.59
	var mat := Materials.get_material("paint", color, 2.4)
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))
	var put := func(at: Vector3, size: Vector3, m := mat, solid := false) -> void:
		b.box(m, base * Transform3D(Basis.IDENTITY, at), size, solid)
	b.casts = true
	if open:
		put.call(Vector3(0, .025, 0), Vector3(L, .05, W), wood, true)
		put.call(Vector3(0, H - .05, 0), Vector3(L, .1, W), mat, true)
		for s: float in [-1.0, 1.0]:
			put.call(Vector3(0, H / 2, s * (W / 2 - .06)), Vector3(L, H, .06), mat, true)
			for e: float in [-1.0, 1.0]:  # doors folded back against the sides
				put.call(Vector3(e * (L / 2 + .55), H / 2, s * (W / 2 + .03)), Vector3(1.1, H - .3, .06), mat, true)
	else:
		put.call(Vector3(0, H / 2, 0), Vector3(L - .1, H - .1, W - .1))
		b.solid("metal", base * Transform3D(Basis.IDENTITY, Vector3(0, H / 2, 0)), Vector3(L, H, W))
	# Corrugation, frame and door bars, too flat for a shadow of their own.
	b.casts = false
	for s: float in [-1.0, 1.0]:
		for i in 20:
			put.call(Vector3(-L / 2 + .3 + i * .287, H / 2, s * (W / 2 - .035)), Vector3(.15, H - .3, .05))
		for h: float in [.08, H - .08]:
			put.call(Vector3(0, h, s * (W / 2 - .06)), Vector3(L, .16, .12))
		for e: float in [-1.0, 1.0]:
			put.call(Vector3(e * (L / 2 - .08), H / 2, s * (W / 2 - .08)), Vector3(.16, H, .16))
	for e: float in [-1.0, 1.0]:
		put.call(Vector3(e * (L / 2 - .06), H - .08, 0), Vector3(.12, .16, W))
		if not open:
			put.call(Vector3(e * (L / 2 - .06), .08, 0), Vector3(.12, .16, W))
			for k: float in [-.85, -.35, .35, .85]:
				put.call(Vector3(e * (L / 2 + .02), H / 2, k), Vector3(.04, H - .2, .04), steel)
			put.call(Vector3(e * (L / 2 + .035), 1.1, 0), Vector3(.03, .05, 1.5), steel)
	b.casts = true


# --- Between the warehouse and the spawns ------------------------------------

func _office(side: float) -> void:
	var cx := side * 28.0
	const HX := 4.0
	const HZ := 4.2
	const H := 3.2
	var plaster := Materials.get_material("concrete", Color(1.15, 1.1, .98), 4.0)
	var zc := -2.0
	# Doors on opposite corners so there is no straight line through.
	b.wall(plaster, Vector3(cx - HX, 0, zc - HZ), Vector3(cx - HX, 0, zc + HZ), H, .25,
			[[1.0, 2.5, 0.0, 2.3], [4.6, 6.8, 1.05, 2.3]] if side < 0 else [[5.9, 7.4, 0.0, 2.3], [1.6, 3.8, 1.05, 2.3]])
	b.wall(plaster, Vector3(cx + HX, 0, zc - HZ), Vector3(cx + HX, 0, zc + HZ), H, .25,
			[[5.9, 7.4, 0.0, 2.3], [1.6, 3.8, 1.05, 2.3]] if side < 0 else [[1.0, 2.5, 0.0, 2.3], [4.6, 6.8, 1.05, 2.3]])
	for z: float in [zc - HZ, zc + HZ]:
		b.wall(plaster, Vector3(cx - HX, 0, z), Vector3(cx + HX, 0, z), H, .25,
				[[1.0, 3.2, 1.05, 2.3], [4.8, 7.0, 1.05, 2.3]])
	b.block(roof, cx, H, zc, Vector3(HX * 2 + .8, .18, HZ * 2 + .8))
	b.block(dark_concrete, cx, 0, zc, Vector3(HX * 2, .015, HZ * 2), 0, false)
	b.block(roof, cx + 1.5, H + .18, zc - 2, Vector3(1.4, .9, 1.2))
	# Desk, filing cabinets and a half partition.
	b.block(wood, cx - side * .3, .72, zc - 2.8, Vector3(1.9, .06, .85))
	b.block(dark_paint, cx - side * .3, 0, zc - 2.8, Vector3(1.7, .72, .7))
	b.block(dark_paint, cx + side * 2.9, 0, zc + 3.6, Vector3(1.2, 1.35, .6))
	b.block(plaster, cx, 0, zc + .6, Vector3(.2, 2.6, 3.0))


func _spawn_end(side: float) -> void:
	# A broken row of containers hides each spawn from the lanes.
	var tint := [BLUE, GREY, RED, GREEN, SAND]
	var i := 0
	for z: float in [-21.5, -10.5, 0.0, 10.5, 23.0]:
		_container(side * 38.2, 0, z, PI / 2, tint[i])
		i += 1
	_container(side * 38.2, 2.6, 0.2, PI / 2, ORANGE)
	_barrier(side * 34.4, 5.4, PI / 2)
	_barrier(side * 34.4, -16.0, PI / 2 + .1)
	_barrier(side * 34.6, 10.4, PI / 2 - .1)
	for z: float in [-26.0, -16.0, -6.0, 5.0, 15.5, 27.0]:
		for x: float in [44.6, 42.4]:
			spawns[0 if side < 0 else 1].append(
					Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * x, .05, z)))


func _midfield() -> void:
	for side: float in [-1.0, 1.0]:
		_barrier(side * 18.0, -4.6, PI / 2)
		_barrier(side * 18.4, 4.2, PI / 2 + .15 * side)
		_pallets(side * 16.0, 9.2)
		_crate(side * 21.4, 0, -9.8, 1.3, .25)
		_crate(side * 21.2, 0, 8.2, 1.3, -.1)
		_crate(side * 21.2, 1.3, 8.2, .8, .3)
		# Fuel tank on a plinth, closing the long view down the outside of the warehouse.
		b.block(dark_concrete, side * 17.6, 0, -12.4, Vector3(4.4, .35, 2.4))
		b.cylinder(Materials.get_material("paint", Color(.72, .72, .68), 2.0),
				Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 17.6, 1.5, -12.4)), 1.1, 4.0)
		for dx: float in [-1.3, 1.3]:
			b.block(steel, side * 17.6 + dx, .35, -12.4, Vector3(.25, .5, 1.6))
		# Lamp posts.
		for z: float in [-12.6, 11.6]:
			b.cylinder(steel, Transform3D(Basis.IDENTITY, Vector3(side * 24.2, 3.6, z)), .09, 7.2, true, 10)
			b.block(steel, side * 23.6, 7.15, z, Vector3(1.4, .08, .08), 0, false)
			b.block(dark_paint, side * 22.9, 7.05, z, Vector3(.6, .12, .3), 0, false)


# --- Props ------------------------------------------------------------------

func _crate(x: float, y: float, z: float, s: float, yaw: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y + s / 2, z))
	b.box(wood, base, Vector3.ONE * (s - .06), false)
	b.solid("wood", base, Vector3.ONE * s)
	var e := s / 2 - .05
	var trim := Materials.get_material("wood", Color(.68, .6, .5), .9)
	for i: float in [-e, e]:
		for j: float in [-e, e]:
			b.box(trim, base * Transform3D(Basis.IDENTITY, Vector3(i, j, 0)), Vector3(.1, .1, s), false)
			b.box(trim, base * Transform3D(Basis.IDENTITY, Vector3(i, 0, j)), Vector3(.1, s, .1), false)
			b.box(trim, base * Transform3D(Basis.IDENTITY, Vector3(0, i, j)), Vector3(s, .1, .1), false)


func _barrier(x: float, z: float, yaw: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))
	b.box(concrete, base * Transform3D(Basis.IDENTITY, Vector3(0, .12, 0)), Vector3(3.0, .24, .62))
	b.box(concrete, base * Transform3D(Basis.IDENTITY, Vector3(0, .32, 0)), Vector3(3.0, .2, .42))
	b.box(concrete, base * Transform3D(Basis.IDENTITY, Vector3(0, .7, 0)), Vector3(3.0, .6, .24))
	b.box(yellow, base * Transform3D(Basis.IDENTITY, Vector3(0, .88, 0)), Vector3(2.6, .1, .25), false)


func _drum(x: float, z: float, mat: Material) -> void:
	b.cylinder(mat, Transform3D(Basis.IDENTITY, Vector3(x, .44, z)), .29, .88)
	for y: float in [.02, .3, .58, .87]:
		b.cylinder(mat, Transform3D(Basis.IDENTITY, Vector3(x, y, z)), .305, .03, false)


func _pallets(x: float, z: float) -> void:
	var yaw := _rng.randf_range(-.2, .2)
	for i in 7:
		var base := Transform3D(Basis(Vector3.UP, yaw + _rng.randf_range(-.05, .05)), Vector3(x, i * .145, z))
		for k in 3:
			b.box(wood, base * Transform3D(Basis.IDENTITY, Vector3(0, .05, -.5 + k * .5)), Vector3(1.2, .09, .1), false)
		for k in 6:
			b.box(wood, base * Transform3D(Basis.IDENTITY, Vector3(-.52 + k * .208, .12, 0)), Vector3(.13, .025, 1.1), false)
	b.solid("wood", Transform3D(Basis(Vector3.UP, yaw), Vector3(x, .51, z)), Vector3(1.2, 1.02, 1.1))


# --- Out of reach -----------------------------------------------------------

func _backdrop() -> void:
	var n := FastNoiseLite.new()
	n.seed = 4
	n.frequency = .035
	n.fractal_octaves = 5
	# Quarry face behind the north wall, wrapping round both ends.
	var line := PackedVector2Array()
	for i in 41:
		line.append(Vector2(lerpf(72, 54, i / 40.0), lerpf(70, -36, i / 40.0)))
	for i in 81:
		line.append(Vector2(lerpf(54, -54, i / 80.0), -36.5))
	for i in 41:
		line.append(Vector2(lerpf(-54, -72, i / 40.0), lerpf(-36, 70, i / 40.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(rock)
	st.set_smooth_group(-1)
	const ROWS := 16
	var grid := []
	for i in line.size():
		var p := line[i]
		var out := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).orthogonal().normalized()
		if out.dot(p) < 0:
			out = -out
		var top := 19.0 + n.get_noise_2d(i * 2.2, 90) * 14.0
		var column := []
		for j in ROWS + 1:
			var k := float(j) / ROWS
			var ledge := floorf(k * 4.0) * 2.2 + k * 3.0
			var rough := n.get_noise_3d(p.x * 2, k * 60, p.y * 2) * 4.0
			var off := maxf(0.0, ledge + rough * minf(1.0, k * 5))
			column.append(Vector3(p.x + out.x * off, k * top - .5, p.y + out.y * off))
		var last: Vector3 = column[ROWS]
		column.append(last + Vector3(out.x * 40, n.get_noise_2d(i * 3.0, 5) * 5, out.y * 40))
		grid.append(column)
	for i in grid.size() - 1:
		for j in ROWS + 1:
			for v: Vector3 in [grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i][j], grid[i + 1][j + 1], grid[i + 1][j]]:
				st.add_vertex(v)
	st.generate_normals()
	var cliff := MeshInstance3D.new()
	cliff.mesh = st.commit()
	var two_sided: StandardMaterial3D = rock.duplicate()
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	cliff.material_override = two_sided
	add_child(cliff)

	# Works beyond the south wall: silos, sheds, a gantry crane, and far hills.
	var far := LevelBuilder.new(self)
	var pale := Materials.get_material("concrete", Color(.8, .8, .78), 8.0)
	var ground := Materials.get_material("gravel", Color(.8, .8, .72), 6.0)
	far.box(ground, Transform3D(Basis.IDENTITY, Vector3(0, -.6, 90)), Vector3(260, 1, 116), false)
	for i in 4:
		far.cylinder(pale, Transform3D(Basis.IDENTITY, Vector3(-34 + i * 8.6, 11, 58)), 4.1, 22, false, 32)
	far.block(pale, -21, 22, 58, Vector3(30, 3, 5), 0, false)
	far.block(roof, 26, 0, 60, Vector3(36, 9, 18), 0, false)
	far.block(brick, 8, 0, 52, Vector3(3, 26, 3), 0, false)
	for x: float in [30.0, 52.0]:
		for z: float in [42.0, 50.0]:
			far.block(yellow, x, 0, z, Vector3(.7, 17, .7), 0, false)
	far.block(yellow, 38, 17, 42.5, Vector3(40, 1.4, 1), 0, false)
	far.block(yellow, 38, 17, 49.5, Vector3(40, 1.4, 1), 0, false)
	far.finish()


# --- Light and navigation ---------------------------------------------------

func _light() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 148, 0)
	sun.light_color = Color(1.0, .90, .76)
	sun.light_energy = 2.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90
	sun.directional_shadow_split_1 = .08
	sun.directional_shadow_split_2 = .22
	sun.directional_shadow_split_3 = .5
	sun.light_angular_distance = .5
	sun.shadow_blur = 1.2
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(.26, .40, .58)
	sky_mat.sky_horizon_color = Color(.72, .73, .72)
	sky_mat.sky_curve = .13
	sky_mat.ground_horizon_color = Color(.62, .61, .58)
	sky_mat.ground_bottom_color = Color(.28, .26, .23)
	sky_mat.sun_angle_max = 12
	sky_mat.sun_curve = .08
	sky_mat.sky_cover = _clouds()
	sky_mat.sky_cover_modulate = Color(1, .97, .93, .75)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.15
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.35
	environment.fog_enabled = true
	environment.fog_light_color = Color(.70, .70, .68)
	environment.fog_density = .0022
	environment.fog_sky_affect = .15
	environment.glow_enabled = true
	environment.glow_intensity = .35
	environment.glow_bloom = .02
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = .92
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	# Inside is darker than the open sky would make it.
	_probe(Vector3(0, 3.7, 0), Vector3(26.2, 7.6, 18.2), Color(.42, .44, .48), .55)
	for side: float in [-1.0, 1.0]:
		_probe(Vector3(side * 28, 1.6, -2), Vector3(8.2, 3.4, 8.6), Color(.5, .5, .5), .6)
	for x: float in [-9.0, 0.0, 9.0]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 6.6, 3.0)
		lamp.rotation_degrees.x = -90
		lamp.spot_range = 9
		lamp.spot_angle = 58
		lamp.light_energy = 3.0
		lamp.light_color = Color(1, .86, .66)
		add_child(lamp)
		_fitting(Vector3(x, 6.68, 3.0), Vector3(.5, .12, .5))
		var under := OmniLight3D.new()
		under.position = Vector3(x, 2.7, -6.8)
		under.omni_range = 6
		under.light_energy = .9
		under.light_color = Color(.85, .93, 1)
		add_child(under)
		_fitting(Vector3(x, 3.04, -6.8), Vector3(1.2, .06, .12))
	for side: float in [-1.0, 1.0]:
		var bulb := OmniLight3D.new()
		bulb.position = Vector3(side * 28, 2.8, -2.6)
		bulb.omni_range = 6
		bulb.light_energy = .8
		bulb.light_color = Color(.9, .95, 1)
		add_child(bulb)
		_fitting(Vector3(side * 28, 3.12, -2.6), Vector3(.12, .06, 1.2))


func _fitting(at: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = Materials.glow(Color(1, .93, .82), 3.0)
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _probe(at: Vector3, size: Vector3, ambient: Color, energy: float) -> void:
	var p := ReflectionProbe.new()
	p.position = at
	p.size = size
	p.interior = true
	p.box_projection = true
	p.blend_distance = .6
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.ambient_color = ambient
	p.ambient_color_energy = energy
	p.max_distance = 60
	add_child(p)


func _clouds() -> Texture2D:
	var n := FastNoiseLite.new()
	n.seed = 9
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = .004
	n.fractal_octaves = 6
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([.0, .48, .78, 1.0])
	ramp.colors = PackedColorArray([Color(.8, .8, .82, 0), Color(.8, .8, .82, 0), Color(.86, .85, .84, .75), Color(.7, .7, .72, .95)])
	var t := NoiseTexture2D.new()
	t.width = 1024
	t.height = 512
	t.seamless = true
	t.noise = n
	t.color_ramp = ramp
	return t


func _navigation() -> void:
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = Soldier.LAYER_WORLD
	nav.cell_size = .2
	nav.cell_height = .1
	nav.agent_radius = .4
	nav.agent_height = 1.8
	nav.agent_max_climb = .3
	nav.agent_max_slope = 44
	nav.filter_baking_aabb = AABB(Vector3(-HALF_X, -.5, -HALF_Z), Vector3(HALF_X * 2, 6.5, HALF_Z * 2))
	var region := NavigationRegion3D.new()
	add_child(region)
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, self)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	region.navigation_mesh = nav
	for x: float in [-41, -34, -24, -17, -8, 0, 8, 17, 24, 34, 41]:
		for z: float in [-29, -22, -15, -10.5, 0, 7, 11.5, 19, 25, 30]:
			if (absf(x) < 40 or z == 0.0) and Vector2(x, z) != Vector2(0, -15):
				patrol_points.append(Vector3(x, 0, z))
	for x: float in [-10.5, -5, 0, 5, 10.5]:
		patrol_points.append(Vector3(x, 3.2, -6))
	patrol_points.append(Vector3(-28, 0, -3))
	patrol_points.append(Vector3(28, 0, -3))
