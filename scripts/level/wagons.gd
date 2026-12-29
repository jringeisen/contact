class_name Wagons
extends RefCounted
## Railway wagons and an engine, built from simple solids: parked ones become part of the level, and
## the cars of a moving Train are built the same way. A wagon lies along z with its front towards -z,
## and its origin is on the ground between the rails.
##
## Each returns what is solid: [Shape3D, place in the wagon's space]. The underframe is solid down to
## .25 m, so nobody fits below, and only the lowest shots pass.

const LONG := 12.4  ## a wagon, without its couplings
const ENGINE_LONG := 14.6
const WIDE := 2.8
const FLOOR := 1.15
const TOP := 4.1  ## nothing is higher


static func build(kind: String, level: Level, b: LevelBuilder, xf: Transform3D, paint: Material) -> Array:
	var w := Wagons.new(level, b, xf)
	match kind:
		"engine":
			w._engine(paint)
		"open":
			w._boxcar(paint, true)
		"tanker":
			w._tanker(paint)
		"low":
			w._low()
		"coal":
			w._coal(paint)
		"container":
			w._container(paint)
		_:
			w._boxcar(paint, false)
	return w._solids


var _l: Level
var _b: LevelBuilder
var _xf: Transform3D
var _solids := []


func _init(level: Level, b: LevelBuilder, xf: Transform3D) -> void:
	_l = level
	_b = b
	_xf = xf


## A box centred on x and z, standing on y.
func _put(mat: Material, x: float, y: float, z: float, size: Vector3) -> void:
	_b.box(mat, _xf * Transform3D(Basis.IDENTITY, Vector3(x, y + size.y / 2, z)), size, false)


func _solid(x: float, y: float, z: float, size: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = size
	_solids.append([s, Transform3D(Basis.IDENTITY, Vector3(x, y + size.y / 2, z))])


func _rod(mat: Material, at: Vector3, along: Vector3, radius: float, length: float, sides := 12) -> void:
	_b.cylinder(mat, _xf * Transform3D(Basis(Quaternion(Vector3.UP, along)), at), radius, length, false, sides)


## Wheels, underframe, buffers and brake gear, `long` metres of it.
func _frame(long: float) -> void:
	var bogie := long / 2 - 2.0
	_put(_l.rust, 0, .85, 0, Vector3(2.5, .3, long))
	_solid(0, .25, 0, Vector3(WIDE, FLOOR - .25, long))
	for e: float in [-1.0, 1.0]:
		for dz: float in [-.85, .85]:
			for x: float in [-.75, .75]:
				_rod(_l.steel, Vector3(x, .47, e * bogie + dz), Vector3.RIGHT, .44, .13, 16)
			_rod(_l.steel, Vector3(0, .47, e * bogie + dz), Vector3.RIGHT, .08, 1.5, 8)
		for x: float in [-1.0, 1.0]:
			_put(_l.dark_paint, x, .34, e * bogie, Vector3(.16, .36, 2.5))
		_put(_l.steel, 0, .78, e * (long / 2 + .28), Vector3(.22, .24, .6))
	_b.casts = false
	_put(_l.dark_paint, 0, .32, 0, Vector3(1.7, .5, bogie * 2 - 3.4))
	_put(_l.dark_paint, .95, .42, -.6, Vector3(.5, .42, 1.3))
	_put(_l.dark_paint, -.95, .42, .6, Vector3(.5, .42, 1.3))
	_b.casts = true


func _boxcar(paint: Material, open: bool) -> void:
	const H := 2.7
	_frame(LONG)
	var half := LONG / 2
	var x := WIDE / 2 - .06
	if open:
		_put(_l.wood, 0, FLOOR - .06, 0, Vector3(WIDE - .1, .07, LONG))
		_put(paint, 0, FLOOR + H - .1, 0, Vector3(WIDE, .1, LONG))
		_solid(0, FLOOR + H - .1, 0, Vector3(WIDE, .1, LONG))
		for e: float in [-1.0, 1.0]:
			_put(paint, 0, FLOOR, e * (half - .06), Vector3(WIDE - .2, H, .12))
			_solid(0, FLOOR, e * (half - .06), Vector3(WIDE, H, .12))
			for s: float in [-1.0, 1.0]:
				var long := half - 1.4
				_put(paint, s * x, FLOOR, e * (1.4 + long / 2), Vector3(.12, H, long))
				_solid(s * x, FLOOR, e * (1.4 + long / 2), Vector3(.12, H, long))
		for s: float in [-1.0, 1.0]:  # the doors, slid back
			_put(_l.dark_paint, s * (x + .1), FLOOR + .05, s * 2.75, Vector3(.07, H - .15, 2.7))
	else:
		_put(paint, 0, FLOOR, 0, Vector3(WIDE, H, LONG))
		_solid(0, FLOOR, 0, Vector3(WIDE, H, LONG))
	_put(_l.roof, 0, FLOOR + H, 0, Vector3(WIDE + .12, .1, LONG + .1))
	_solid(0, FLOOR + H, 0, Vector3(WIDE + .12, .1, LONG))
	_b.casts = false
	_put(_l.roof, 0, FLOOR + H + .1, 0, Vector3(.7, .06, LONG))
	for s: float in [-1.0, 1.0]:
		for i in 15:
			var z := -half + .3 + i * (LONG - .6) / 14
			if absf(z) > 1.5:
				_put(paint, s * (WIDE / 2 + .02), FLOOR, z, Vector3(.07, H, .1))
		if not open:
			_put(paint, s * (WIDE / 2 + .03), FLOOR + .05, 0, Vector3(.1, H - .2, 2.7))
			_put(_l.steel, s * (WIDE / 2 + .1), FLOOR + .9, 1.1, Vector3(.05, .7, .07))
		for y: float in [FLOOR, FLOOR + H - .12]:
			_put(_l.steel, s * (WIDE / 2 + .07), y, 0, Vector3(.1, .09, 5.6))
		for i in 7:  # a ladder at one end of each side
			_put(_l.steel, s * (WIDE / 2 + .08), FLOOR + .15 + i * .38, s * (half - .45), Vector3(.04, .04, .45))
	_b.casts = true


func _tanker(paint: Material) -> void:
	_frame(LONG)
	const R := 1.28
	var middle := Vector3(0, FLOOR + .1 + R, 0)
	_rod(paint, middle, Vector3.BACK, R, LONG - 1.2, 24)
	for e: float in [-1.0, 1.0]:
		_rod(paint, middle + Vector3(0, 0, e * (LONG / 2 - .5)), Vector3.BACK, R * .86, .3, 24)
		_put(_l.dark_paint, 0, FLOOR - .1, e * 3.6, Vector3(2.2, .7, .5))
	for z: float in [-3.6, 0.0, 3.6]:
		_rod(_l.dark_paint, middle + Vector3(0, 0, z), Vector3.BACK, R + .03, .14, 24)
	_rod(_l.steel, Vector3(0, FLOOR + .1 + R * 2, 0), Vector3.UP, .38, .3, 14)
	_b.casts = false
	_put(_l.steel, 0, FLOOR + .16 + R * 2, 1.9, Vector3(.6, .05, 3.0))
	for s: float in [-1.0, 1.0]:
		for i in 8:
			_put(_l.steel, s * 1.36, FLOOR + i * .33, .3, Vector3(.04, .04, .45))
		_put(_l.steel, s * 1.36, FLOOR, .52, Vector3(.05, 2.7, .05))
		_put(_l.steel, s * 1.36, FLOOR, .08, Vector3(.05, 2.7, .05))
	_b.casts = true
	var c := CylinderShape3D.new()
	c.radius = R
	c.height = LONG - .8
	_solids.append([c, Transform3D(Basis(Vector3.RIGHT, PI / 2), middle)])
	_solid(0, FLOOR, 0, Vector3(2.2, .5, LONG - 1.0))


## A flat wagon with timber at its ends: chest high, open above.
func _low() -> void:
	_frame(LONG)
	_put(_l.wood, 0, FLOOR - .06, 0, Vector3(WIDE, .07, LONG))
	for e: float in [-1.0, 1.0]:
		_put(_l.steel, 0, FLOOR, e * (LONG / 2 - .05), Vector3(WIDE, .5, .1))
		for i in 3:
			for k in 6:
				_put(_l.wood, -1.02 + k * .41, FLOOR + .03 + i * .3, e * 4.6, Vector3(.36, .26, 2.4))
		_solid(0, FLOOR, e * 4.6, Vector3(2.5, .92, 2.4))
		for s: float in [-1.0, 1.0]:
			for z: float in [3.7, 5.5]:
				_put(_l.steel, s * 1.3, FLOOR - .2, e * z, Vector3(.08, 1.2, .1))


func _coal(paint: Material) -> void:
	_frame(LONG)
	const H := 1.75
	_put(paint, 0, FLOOR, 0, Vector3(WIDE, H, LONG))
	_solid(0, FLOOR, 0, Vector3(WIDE, H + .2, LONG))
	for i in 5:
		_b.box(_l.gravel, _xf * Transform3D(Basis(Vector3.UP, .3 * (i % 3 - 1)) * Basis(Vector3.BACK, .12 * (i % 2 * 2 - 1)), Vector3(0, FLOOR + H, -4.6 + i * 2.3)), Vector3(2.0, .6, 1.9), false)
	_b.casts = false
	for s: float in [-1.0, 1.0]:
		_put(paint, s * (WIDE / 2 + .02), FLOOR + H - .14, 0, Vector3(.12, .18, LONG))
		for i in 11:
			_put(paint, s * (WIDE / 2 + .03), FLOOR, -LONG / 2 + .3 + i * (LONG - .6) / 10, Vector3(.12, H, .14))
	_b.casts = true


func _container(paint: Material) -> void:
	_frame(LONG)
	const H := 2.6
	_put(_l.steel, 0, FLOOR - .08, 0, Vector3(WIDE - .3, .1, LONG))
	_put(paint, 0, FLOOR + .03, 0, Vector3(2.44, H, LONG - .5))
	_solid(0, FLOOR, 0, Vector3(2.5, H, LONG - .5))
	_b.casts = false
	for s: float in [-1.0, 1.0]:
		for i in 38:
			_put(paint, s * 1.22, FLOOR + .15, -LONG / 2 + .6 + i * (LONG - 1.2) / 37, Vector3(.08, H - .25, .16))
		for e: float in [-1.0, 1.0]:
			_put(_l.steel, s * .4, FLOOR + .1, e * (LONG / 2 - .23), Vector3(.05, H - .15, .05))
	_b.casts = true


## A diesel engine, its cab at the front.
func _engine(paint: Material) -> void:
	const L := ENGINE_LONG
	_frame(L)
	var front := -L / 2
	_put(_l.dark_paint, 0, FLOOR - .05, 0, Vector3(WIDE, .16, L))
	# The nose, the cab behind it, and the long hood over the engine.
	_put(paint, 0, FLOOR + .1, front + 1.0, Vector3(2.3, 1.35, 1.9))
	_put(paint, 0, FLOOR + .1, front + 3.1, Vector3(WIDE, 2.65, 2.3))
	_put(_l.roof, 0, FLOOR + 2.75, front + 3.1, Vector3(WIDE + .1, .12, 2.5))
	_put(paint, 0, FLOOR + .1, 2.05, Vector3(1.9, 2.4, L - 4.6))
	_put(_l.roof, 0, FLOOR + 2.5, 2.05, Vector3(1.6, .2, L - 5.0))
	for z: float in [1.0, 3.2, 5.4]:
		_rod(_l.dark_paint, Vector3(0, FLOOR + 2.74, z), Vector3.UP, .6, .12, 18)
	_solid(0, FLOOR, front + 1.0, Vector3(2.4, 1.45, 1.9))
	_solid(0, FLOOR, front + 3.1, Vector3(WIDE, 2.9, 2.4))
	_solid(0, FLOOR, 2.05, Vector3(2.0, 2.6, L - 4.6))
	_b.casts = false
	# Windows, stripes on the nose, a snow plough, grilles, steps and hand rails.
	for x: float in [-.62, .62]:
		_put(_l.glass, x, FLOOR + 1.75, front + 1.93, Vector3(1.0, .72, .06))
	for s: float in [-1.0, 1.0]:
		_put(_l.glass, s * 1.4, FLOOR + 1.65, front + 3.0, Vector3(.05, .8, 1.3))
		for i in 5:
			_put(_l.dark_paint, s * .96, FLOOR + .5, .2 + i * 1.6, Vector3(.05, 1.7, 1.2))
		for i in 9:
			_put(_l.yellow, s * 1.36, FLOOR + .1, front + 4.7 + i * 1.18, Vector3(.045, 1.0, .045))
		_put(_l.yellow, s * 1.36, FLOOR + 1.06, 2.05, Vector3(.05, .05, L - 4.9))
		_put(_l.yellow, s * 1.41, FLOOR - .06, 0, Vector3(.03, .18, L))
	for i in 4:
		_put(_l.yellow if i % 2 == 0 else _l.dark_paint, 0, FLOOR + .15 + i * .24, front + .03, Vector3(2.32, .24, .06))
	_put(_l.yellow, 0, .25, front - .1, Vector3(2.5, .62, .12))
	_b.casts = true
