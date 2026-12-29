class_name KestrelYard
extends Level
## A rail freight yard cut into a quarry. 96 x 64 metres, three lanes, mirrored left to
## right so neither team has the better end.
##   north: rail sidings (z -30..-12)   middle: warehouse   south: container yard (z 12..30)


func _init() -> void:
	# Among the containers on each side, and the warehouse.
	points = [[Vector3(-26, 0, 21.5), 4.5], [Vector3.ZERO, 5.0], [Vector3(26, 0, 21.5), 4.5]]


func _build() -> void:
	_rng.seed = 20
	_ground()
	_perimeter()
	_warehouse()
	_rail_lane()
	_container_yard()
	for side: float in [-1.0, 1.0]:
		_office(side)
		_spawn_end(side)
	_midfield()
	_clutter()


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
		b.block(concrete, x, 0, -half.y - .4, Vector3(5.94, 4.6, .8))
		b.block(dark_concrete, x - 3, 0, -half.y - .1, Vector3(.5, 4.9, .7))
	b.block(dark_concrete, 0, 4.6, -half.y - .4, Vector3(97, .3, 1.1))
	# South: concrete panels with a mesh fence and wire on top.
	for i in 24:
		var x := -46.0 + i * 4.0
		b.block(concrete, x, 0, half.y + .15, Vector3(3.94, 3.4, .3))
		b.block(dark_concrete, x - 2, 0, half.y, Vector3(.35, 3.6, .5))
		b.block(steel, x - 2, 3.6, half.y + .1, Vector3(.07, 1.5, .07), 0, false)
	for y: float in [3.75, 4.0, 4.25, 4.5, 4.75, 5.0]:
		b.block(steel, 0, y, half.y + .1, Vector3(96, .02, .02), 0, false)
	# Ends: brick depot fronts with closed roller doors.
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x + .3)
		b.wall(brick, Vector3(x, 0, -half.y - 1), Vector3(x, 0, half.y + 1), 8.0, .6)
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


func _rack(x: float, z: float) -> void:
	for dx: float in [-2.4, 0.0, 2.4]:
		for dz: float in [-.5, .5]:
			b.block(yellow, x + dx, 0, z + dz, Vector3(.1, 4.0, .1))
	for y: float in [.15, 1.55, 2.95]:
		b.block(steel, x, y, z, Vector3(4.9, .1, 1.1))
		for k in 4:
			if _rng.randf() < .8:
				var s := Vector3(_rng.randf_range(.7, 1.05), _rng.randf_range(.5, 1.1), .85)
				_stack(["crate_small", "crate_green", "carton"][_rng.randi() % 3], Transform3D(Basis.IDENTITY, Vector3(x - 1.8 + k * 1.2, y + .1, z)), s)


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
	var desk := Transform3D(Basis.IDENTITY, Vector3(cx - side * .3, 0, zc - 2.8))
	props.put("desk", desk.scaled_local(Vector3(.95, .99, .9)))
	b.solid("metal", desk.translated(Vector3.UP * .39), Vector3(1.9, .78, .85))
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


# --- Photographed objects ----------------------------------------------------
# What they replace had the same solid parts, so the cover is as it was.

## A box full of `name`, as solid and as large as the box.
func _stack(name: String, at: Transform3D, size: Vector3) -> void:
	props.fill(name, at, size)
	var middle := at.translated_local(Vector3.UP * size.y / 2)
	b.solid("wood", middle, size)
	b.shade(wood, middle, size * .94)


func _crate(x: float, y: float, z: float, s: float, yaw: float) -> void:
	_stack("crate_small" if s < 1.05 else "crate", Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z)), Vector3.ONE * s)


func _barrier(x: float, z: float, yaw: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))
	var name := "barrier_striped" if (roundi(absf(x)) + roundi(absf(z))) % 3 == 0 else "barrier"
	var by := Vector3(1.49, 1.0, .62) / Props.size(name)
	for end: float in [-1.0, 1.0]:
		props.put(name, base * Transform3D(Basis(Vector3.UP, PI if end < 0 else 0.0) * Basis.from_scale(by), Vector3(end * .75, 0, 0)), false)
	for part: Array in [[.12, .24, .62], [.32, .2, .42], [.7, .6, .24]]:
		var at := base * Transform3D(Basis.IDENTITY, Vector3(0, part[0], 0))
		b.solid("hard", at, Vector3(3.0, part[1], part[2]))
		b.shade(concrete, at, Vector3(2.9, part[1], part[2] * .9))


func _drum(x: float, z: float, mat: Material) -> void:
	var name: String = "drum_red" if mat == yellow else ["drum_blue", "drum"][roundi(absf(x) * 10) % 2]
	var xf := Transform3D(Basis(Vector3.UP, x + z), Vector3(x, 0, z))
	props.put(name, xf.scaled_local(Vector3(.59, .89, .59) / Props.size(name)))
	var s := CylinderShape3D.new()
	s.radius = .29
	s.height = .88
	b.shape("metal", Transform3D(Basis.IDENTITY, Vector3(x, .44, z)), s)


## One thing, or a pile of `count`, with a box round it that is solid. `yaw` in degrees; at 0 its front is towards +z.
func _thing(name: String, x: float, y: float, z: float, yaw: float, kind: String, count := 1, casts := true) -> void:
	var size := Props.size(name)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	for i in count:
		var askew := Basis(Vector3.UP, sin(i * 2.4 + x) * .12 if i else 0.0)
		props.put(name, Transform3D(turn * askew, Vector3(x, y + i * size.y * .97, z)), casts)
	var tall := size.y * (1 + (count - 1) * .97)
	b.solid(kind, Transform3D(turn, Vector3(x, y + tall / 2, z)), Vector3(size.x * .94, tall, size.z * .94))


## Tyres lying on each other.
func _tyres(x: float, z: float, count: int) -> void:
	for i in count:
		var lying := Basis(Vector3.UP, i * 1.3 + z) * Basis(Vector3.RIGHT, PI / 2)
		# Its foot is at the rim: once it lies down, half its width is below the middle.
		props.put("tyre", Transform3D(lying, Vector3(x, .083 + i * .16, z) - lying * Vector3(0, .3, 0)))
	var s := CylinderShape3D.new()
	s.radius = .29
	s.height = .16 * count
	b.shape("dirt", Transform3D(Basis.IDENTITY, Vector3(x, s.height / 2, z)), s)


## Things standing about. They keep to nooks and the ends of things: the lanes, windows, doors and
## the long walls to run along stay clear. The same on both sides, so neither team gains by it.
func _clutter() -> void:
	for side: float in [-1.0, 1.0]:
		var put := func(name: String, x: float, z: float, yaw: float, kind: String, count := 1, y := 0.0) -> void:
			_thing(name, side * x, y, z, side * yaw, kind, count)
		# Round the office.
		put.call("cabinet", 23.6, -1.4, -90, "metal")
		put.call("aircon", 23.66, -5.5, -90, "metal")
		put.call("aircon", 32.34, -2.7, 90, "metal")
		put.call("fuse_box", 23.68, 1.7, -90, "metal", 1, 1.25)
		put.call("gas", 27.8, -6.6, 20, "metal")
		put.call("gas", 28.2, -6.55, 130, "metal")
		put.call("rubbish", 32.5, 1.5, 40, "dirt")
		put.call("rubbish", 32.45, 2.05, 200, "dirt")
		_tyres(side * 28.0, 2.7, 3)
		put.call("chair", 28.4, -5.6, 15, "wood")
		put.call("carton", 31.4, 1.5, 80, "wood", 2)
		# Container yard.
		put.call("crate_military", 25.7, 15.5, 0, "wood", 2)
		put.call("jerrycan", 24.75, 15.35, 25, "metal")
		put.call("jerrycan", 24.45, 21.05, 60, "metal")
		put.call("jerrycan", 24.3, 21.3, 100, "metal")
		put.call("crate_green", 25.9, 21.75, 35, "wood")
		put.call("generator", 23.9, 28.3, -80, "metal")
		put.call("cement", 33.7, 24.3, 80, "dirt", 4)
		put.call("rubbish", 19.4, 31.2, 0, "dirt")
		put.call("carton", 20.0, 31.3, 30, "wood")
		# Rail lane.
		put.call("crate_green", 10.7, -28.9, 5, "wood", 2)
		put.call("crate_green_open", 10.6, -27.9, -25, "wood")
		_tyres(side * 14.8, -28.8, 4)
		put.call("cement", 25.8, -16.1, 10, "dirt", 5)
		put.call("jerrycan", 20.1, -12.8, 100, "metal")
		put.call("jerrycan", 20.15, -12.45, 80, "metal")
		# In the warehouse, out of the way.
		put.call("crate_military", 11.8, 8.35, 0, "wood", 2)
		put.call("hand_truck", 12.4, 7.0, -90, "metal")
		put.call("fuse_box", 5.0, -8.62, 0, "metal", 1, 1.3)
		put.call("carton", 6.4, -8.4, 0, "wood", 2)
		put.call("carton", 6.9, -8.45, 20, "wood")
		put.call("tool_chest", .95, -6.75, 0, "metal", 1, 1.13)
		# Between the lanes.
		_tyres(side * 22.25, 8.5, 3)
		_drum(side * 20.1, -9.9, dark_paint)
		# Against the depot behind each spawn, and a car under its cover.
		var car := Transform3D(Basis(Vector3.UP, side * .04), Vector3(side * 45.9, 0, 10.4))
		props.put("car", car)
		b.solid("metal", car.translated(Vector3.UP * .42), Vector3(1.7, .84, 4.25))
		b.solid("metal", car.translated(Vector3.UP * 1.05), Vector3(1.4, .62, 2.1))
		put.call("cabinet", 46.9, .6, -90, "metal")
		put.call("cabinet", 46.9, -.5, -90, "metal")
		put.call("aircon", 46.95, -1.9, -90, "metal")
		put.call("crate_military", 46.8, -16.2, -90, "wood", 3)
		put.call("crate_green", 46.0, -17.0, 60, "wood")
		put.call("rubbish", 46.9, 30.9, 0, "dirt")
		put.call("rubbish", 46.3, 31.2, 90, "dirt")
		put.call("generator", 46.8, 20.0, -90, "metal")
		_tyres(side * 46.9, 18.9, 4)
		_drum(side * 46.8, -29.0, dark_paint)
		_drum(side * 46.9, -28.3, yellow)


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


# --- Light and ways ---------------------------------------------------------

func _light() -> void:
	_daylight()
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


func _patrol() -> void:
	for x: float in [-41, -34, -24, -17, -8, 0, 8, 17, 24, 34, 41]:
		for z: float in [-29, -22, -15, -10.5, 0, 7, 11.5, 19, 25, 30]:
			if (absf(x) < 40 or z == 0.0) and Vector2(x, z) != Vector2(0, -15):
				patrol_points.append(Vector3(x, 0, z))
	for x: float in [-10.5, -5, 0, 5, 10.5]:
		patrol_points.append(Vector3(x, 3.2, -6))
	patrol_points.append(Vector3(-28, 0, -3))
	patrol_points.append(Vector3(28, 0, -3))
