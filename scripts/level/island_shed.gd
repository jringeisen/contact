class_name IslandShed
extends RefCounted
## What makes a large shed on Gannet Island look built and used: sheets on its roof, frames and sliding doors, gutters,
## windows with bars, and what was worked on inside. The shed itself is GannetIsland._shed; as with IslandHouse, what is added
## to it stops nobody, except the things that stand inside, which leave the way through and the places for loot free.
## Everything is given in the shed's own metres: x along its ridge, a wide door at each end.

const REACH := 70.0
const DOORS := {"boat": Color(.24, .34, .44), "net": Color(.20, .34, .28), "barn": Color(.42, .16, .12), "farm": Color(.34, .30, .24), "quarry": Color(.50, .42, .20), "hangar": Color(.36, .40, .36), "church": Color(.22, .13, .09)}

var _level: Level
var _at: Transform3D
var _w: float
var _d: float
var _high: float
var _door: float
var _kind: String
var _shell: LevelBuilder
var _inside: LevelBuilder
var _rng := RandomNumberGenerator.new()


func _init(level: Level, at: Transform3D, w: float, d: float, high: float, door: float, kind: String, no: int) -> void:
	_level = level
	_at = at
	_w = w
	_d = d
	_high = high
	_door = door
	_kind = kind
	_rng.seed = 700 + no
	var here := Vector2(at.origin.x, at.origin.z)
	_shell = level.trim(here)
	_inside = level.rooms_of(here)
	for b: LevelBuilder in [_shell, _inside, level._shell(here), level._detail(here)]:
		b.laid = Transform3D(at.basis, at.origin + Vector3(no * 1.3, 0, no * .7))


## The room that there is inside: [the middle of its floor, its size].
func room() -> Array:
	return [_at.translated_local(Vector3(0, .05, 0)), Vector3(_w - .24, _high, _d - .24)]


func _put(b: LevelBuilder, mat: Material, middle: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	b.box(mat, _at * Transform3D(turn, middle), size, false)


func dress(rise: float) -> void:
	var h := _w / 2
	var k := _d / 2
	var church := _kind == "church"
	var trim: Material = _level.concrete if church else _level.dark_paint
	var leaf := Materials.get_material("siding" if _kind in ["barn", "farm", "church"] else "sheet", DOORS[_kind])
	var top := minf(_high - .8, 5.0)
	# A foot of concrete, corners, and frames round the doors.
	_shell.casts = false
	_shell.hollow = true
	var small := [_w * .25 - .75, _w * .25 + .75, 0.0, 2.4]
	for s: float in [-1.0, 1.0]:
		var n := s * (k + .13)
		_shell.wall(_level.concrete, _at * Vector3(-h, 0, n), _at * Vector3(h, 0, n), .55, .05, [small])
		n = s * (h + .13)
		_shell.wall(_level.concrete, _at * Vector3(n, 0, -k), _at * Vector3(n, 0, k), .55, .05, [[k - _door / 2 - .15, k + _door / 2 + .15, 0.0, .55]])
		for z: float in [-1.0, 1.0]:
			_put(_shell, trim, Vector3(s * (h + .10), _high / 2, z * (k + .10)), Vector3(.22, _high, .22))
			_put(_shell, trim, Vector3(n, top / 2, z * (_door / 2 + .08)), Vector3(.12, top, .16))
			_put(_inside, trim, Vector3(-_w * .25 + z * .66, 1.12, s * (k + .13)), Vector3(.10, 2.25, .08))
		_put(_shell, trim, Vector3(n, top + .08, 0), Vector3(.12, .16, _door + .32))
		_put(_inside, trim, Vector3(-_w * .25, 2.28, s * (k + .13)), Vector3(1.42, .10, .08))
		# The leaves of the wide door, slid open along a rail, and the small one, folded back.
		var wide := minf(_door / 2, k - _door / 2 - .1)
		if church:
			wide = _door / 2
		if s > 0 or not church:  # the tower stands before the other end of the church
			if not church:
				_put(_inside, _level.steel, Vector3(n + s * .10, top + .24, 0), Vector3(.08, .10, minf(_d - .3, _door + wide * 2 + .3)))
			for z: float in [-1.0, 1.0]:
				var middle := Vector3(n + s * .10, (top + .1) / 2 + .04, z * (_door / 2 + wide / 2 + .02 + _rng.randf_range(-.1, .1) * float(not church)))
				_put(_shell, leaf, middle, Vector3(.06, top + .1, wide))
				for y: float in [-.42, 0.0, .42]:
					_put(_inside, trim, middle + Vector3(s * .035, y * top, 0), Vector3(.03, .12, wide - .1))
		_put(_shell, leaf, Vector3(-_w * .25 + 1.28, 1.08, s * (k + .18)), Vector3(1.1, 2.1, .05), Basis(Vector3.UP, s * -.06))
		# Bars in the high windows, and panes in some of them.
		var from := _w * .1
		var n_panes := maxi(3, roundi(_w * .3 / .9))
		var step := _w * .3 / n_panes
		_put(_shell, _level.concrete, Vector3(_w * .25, _high - 1.64, s * (k + .13)), Vector3(_w * .3 + .2, .08, .20))
		for i in n_panes + 1:
			_put(_inside, trim, Vector3(from + i * step, _high - 1.15, s * k), Vector3(.05, .9, .06))
		_put(_inside, trim, Vector3(_w * .25, _high - 1.15, s * k), Vector3(_w * .3, .04, .05))
		for i in n_panes * 2:
			if _rng.randf() < .55:
				var low := i >= n_panes
				_inside.box(IslandHouse._glass(), _at * Transform3D(Basis.IDENTITY, Vector3(from + (i % n_panes + .5) * step, _high - (1.37 if low else .92), s * k)), Vector3(step - .06, .40, .012), false)
	_shell.casts = true
	_roof(rise)
	_shell.hollow = false
	match _kind:
		"church":
			_church()
		"boat", "net":
			_harbour()
		"hangar":
			_hangar()
		_:
			_farm()
	var here := Vector2(_at.origin.x, _at.origin.z)
	for b: LevelBuilder in [_shell, _inside, _level._shell(here), _level._detail(here)]:
		b.laid = Transform3D.IDENTITY


func _roof(rise: float) -> void:
	var church := _kind == "church"
	var sheets := Materials.get_material("slate", Color.WHITE) if church else Materials.get_material("sheet", {"boat": Color(.46, .50, .52), "net": Color(.40, .34, .30), "barn": Color(.44, .36, .32), "quarry": Color(.50, .46, .40)}.get(_kind, Color(.46, .48, .46)))
	var half := (_d + .8) / 2
	var slope := atan2(rise, half)
	var long := Vector2(half, rise).length()
	var wide := _w + .8
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.RIGHT, s * slope)
		var middle := Vector3(0, _high + rise / 2, s * half / 2) + turn * Vector3(0, .05, s * .06)
		var laid := _shell.laid
		_shell.laid = Transform3D(_at.basis * turn, laid.origin)
		_put(_shell, sheets, middle, Vector3(wide + .2, .06, long + .16), turn)
		if not church:  # sheets of another age, laid over holes, and a few that let in light
			for i in int(_w / 7):
				var patch := Vector3(_rng.randf_range(-.42, .42) * _w, .035, _rng.randf_range(-.28, .28) * long)
				_put(_shell, _level.rust if i % 2 else _level.steel, middle + turn * patch, Vector3(_rng.randf_range(1.0, 2.2), .02, _rng.randf_range(1.2, 2.4)), turn)
		_shell.laid = laid
		for x: float in [-1.0, 1.0]:
			_put(_inside, _level.dark_paint, middle + Vector3(x * (wide / 2 + .08), 0, 0) + turn * Vector3(0, -.10, 0), Vector3(.04, .24, long + .1), turn)
			_put(_inside, _level.dark_paint, Vector3(x * (_w / 2 - .4), _high / 2, s * (_d / 2 + .20)), Vector3(.09, _high - .2, .09))
		_put(_shell, _level.dark_paint, Vector3(0, _high - .03, s * (half + .08)), Vector3(wide + .1, .11, .13), Basis(Vector3.BACK, _rng.randf_range(-.006, .006)))
	_put(_shell, _level.dark_concrete if church else _level.dark_paint, Vector3(0, _high + rise + .07, 0), Vector3(wide + .2, .10, .34))
	if not church:
		for i in maxi(1, int(_w / 9)):  # turning ventilators
			var x := (i + .5) / maxi(1, int(_w / 9)) * _w - _w / 2
			_shell.cylinder(_level.steel, _at * Transform3D(Basis.IDENTITY, Vector3(x, _high + rise + .35, 0)), .20, .5, false, 10)
			_shell.cylinder(_level.steel, _at * Transform3D(Basis.IDENTITY, Vector3(x, _high + rise + .68, 0)), .32, .22, false, 12)


# --- Inside --------------------------------------------------------------------

func _stand(kind: String, x: float, z: float, size: Vector3, yaw := 0.0, y := .05) -> void:
	_level.fit(kind, _at * Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z)), size)


func _drop(kind: String, x: float, z: float, yaw := 0.0, y := .05, tilt := 0.0) -> void:
	_level.props.put(kind, _at * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), Vector3(x, y, z)), y < .1)


## Something on a wall: `s` says which of the two long ones.
func _hang(kind: String, x: float, y: float, s: float, turn := 0.0) -> void:
	_level.props.put(kind, _at * Transform3D(Basis(Vector3.UP, PI if s > 0 else 0.0) * Basis(Vector3.BACK, turn), Vector3(x, y, s * (_d / 2 - .20))), false)


## Crates, stacked against a wall in a heap as solid as it looks.
func _stack(x: float, z: float, s := 1.0) -> void:
	_stand("crate", x, z, Vector3(1.1, .95, 1.0))
	_stand("crate", x + 1.2, z + .05, Vector3(1.0, .9, 1.0), .06)
	_stand("crate_small", x + .5, z - s * .02, Vector3(.95, .8, .85), .15, 1.0)


func _harbour() -> void:
	_level.props.reach = REACH
	var k := _d / 2 - .15
	var wide := _w / 26.0
	for i in 3:
		_stand("metal_rack", (-1.6 + i * 1.7) * wide, -k + .35, Vector3(1.5, 2.1, .55))
		for y: float in [.55, 1.15]:
			_drop("carton" if (i + int(y)) % 2 else "fish_crate", (-1.9 + i * 1.7) * wide, -k + .35, i * .3, y)
			_drop("fish_crate", (-1.3 + i * 1.7) * wide, -k + .35, i * -.2, y)
	_stack(4.4 * wide, -k + .75, -1.0)
	_stand("table", -.6 * wide, k - .5, Vector3(2.2, .85, .8), PI)
	_drop("vice", .2 * wide, k - .5, PI, .90)
	_drop("toolbox", -1.0 * wide, k - .5, PI + .2, .90)
	for i in 7:  # crates for fish, stacked, one tower fallen over
		_drop("fish_crate", 2.4 * wide + (i % 2) * .48, k - .4, .04 * i, .05 + int(i / 2.0) * .262)
	_level._detail(Vector2(_at.origin.x, _at.origin.z)).solid("wood", _at * Transform3D(Basis.IDENTITY, Vector3(2.4 * wide + .24, .5, k - .4)), Vector3(.9, 1.0, .45))
	_drop("fish_crate", 3.7 * wide, k - .8, .7, .28, PI / 2)
	_drop("broom", -2.3 * wide, k - .1, PI, .05, -.10)
	for i in 4:
		_hang("lifebuoy" if i % 2 else "life_jacket", (-1.8 + i * 1.3) * wide, 1.55, 1.0, _rng.randf_range(-.1, .1))
	_level.props.reach = 0.0


func _farm() -> void:
	_level.props.reach = REACH
	var k := _d / 2 - .15
	if _kind == "barn":  # bales in the bay beside the way through
		var straw := Materials.get_material("fabric", Color(.72, .60, .32))
		var by: LevelBuilder = _level._detail(Vector2(_at.origin.x, _at.origin.z))
		for i in 7:
			var row := int(i >= 4)
			by.box(straw, _at * Transform3D(Basis(Vector3.UP, _rng.randf_range(-.06, .06)), Vector3(-1.9 + (i - row * 4) * 1.25 + row * .6, .33 + row * .56, -k + .75)), Vector3(1.18, .55, .95))
	else:
		_stand("table", -.2, -k + .45, Vector3(1.9, .85, .75))
		_drop("vice", .5, -k + .45, 0.0, .90)
		_drop("toolbox", -.5, -k + .4, .2, .90)
	_stand("tool_chest", 1.2, k - .3, Vector3(.8, .95, .48), PI)
	_stand("drill" if _kind == "quarry" else "metal_rack", 0.0, k - .35, Vector3(.45, 1.0, .6) if _kind == "quarry" else Vector3(1.1, 1.8, .5), PI)
	_stand("drum", -.95, k - .4, Vector3(.6, .88, .6))
	_drop("spade", 2.0, k - .1, PI, .05, -.12)
	_drop("broom", 2.4, k - .1, PI, .05, -.10)
	_drop("jerrycan", -.4, k - 1.0, .5)
	_drop("bucket", 1.9, k - .6, .5)
	_drop("wheel_rim", 2.0, -k + 1.3, .2, .12, -PI / 2)
	_hang("axe", .3, 1.6, -1.0, .4)
	_hang("saw", 1.0, 1.6, -1.0, .2)
	_level.props.reach = 0.0


func _hangar() -> void:
	_level.props.reach = REACH
	var k := _d / 2 - .15
	_stand("tool_chest", -1.6, -k + .3, Vector3(.85, 1.0, .5))
	_stand("table", .4, -k + .45, Vector3(2.4, .88, .8))
	_drop("vice", 1.2, -k + .45, 0.0, .93)
	_drop("radio", -.1, -k + .4, .2, .93)
	_drop("toolbox", .55, -k + .5, -.3, .93)
	_stand("drill", 2.3, -k + .4, Vector3(.45, 1.0, .65))
	for i in 3:
		_stand("metal_rack", 3.7 + i * 1.5, -k + .35, Vector3(1.4, 2.1, .55))
		_drop("carton", 3.5 + i * 1.5, -k + .35, i * .4, .60)
	_stand("compressor", -1.2, k - 1.0, Vector3(2.0, 1.25, 1.2), .1)
	for i in 4:
		_stand(["drum", "drum_red", "drum_blue", "drum"][i], 1.0 + (i % 2) * .7, k - .5 - int(i / 2.0) * .68, Vector3(.6, .88, .6), i)
	_stack(3.2, k - .8)
	_drop("wheel_rim", 5.6, k - .7, .3, .12, -PI / 2)
	_drop("tyre", 6.4, k - .6, .3)
	_drop("tyre", 6.45, k - .62, 1.3, .25)
	_level.props.reach = 0.0


## Pews on both sides of the aisle, a table at the far end, and tall blind windows on the outside.
func _church() -> void:
	_level.props.reach = REACH
	for i in 5:
		for s: float in [-1.0, 1.0]:
			_stand("bench", -2.2 + i * 1.35, s * 2.35, Vector3(2.1, .82, .5), PI / 2 + _rng.randf_range(-.03, .03) + (.35 if i == 3 and s > 0 else 0.0))
	_inside.casts = false
	_inside.hollow = true
	var lime := Materials.get_material("harl", Color(.96, .94, .88))
	var h := _w / 2 - .13
	var k := _d / 2 - .13
	for s: float in [-1.0, 1.0]:
		_inside.wall(lime, _at * Vector3(-h, 0, s * k), _at * Vector3(h, 0, s * k), _high, .02, [[_w * .25 - .73, _w * .25 + .47, 0.0, 2.2], [_w * .6 - .13, _w * .9 - .13, _high - 1.6, _high - .7]])
		_inside.wall(lime, _at * Vector3(s * h, 0, -k), _at * Vector3(s * h, 0, k), _high, .02, [[k - _door / 2, k + _door / 2, 0.0, minf(_high - .8, 5.0)]])
	_put(_inside, Materials.get_material("boards", Color.WHITE), Vector3(0, _high - .02, 0), Vector3(h * 2, .02, k * 2))
	_put(_inside, Materials.get_material("tiles", Color.WHITE), Vector3(0, .045, 0), Vector3(h * 2, .02, k * 2))
	_inside.hollow = false
	_inside.casts = true
	_drop("books", -2.15, 2.0, .3, .60)
	_stand("table", 6.9, 2.35, Vector3(1.6, .92, .7), PI / 2)
	_drop("lamp", 6.9, 2.0, 0.0, .97)
	_drop("books", 6.9, 2.6, 1.2, .97)
	_level.props.reach = 0.0
	var dark := _level.dark_paint
	_shell.casts = false
	_shell.hollow = true
	for s: float in [-1.0, 1.0]:
		for x: float in [-6.4, 0.0, 2.4, 4.8]:
			var z := s * (_d / 2 + .125)
			_put(_shell, _level.concrete, Vector3(x, 2.45, z), Vector3(1.10, 2.3, .06))
			_put(_shell, dark, Vector3(x, 2.5, z + s * .02), Vector3(.78, 2.1, .05))
			for part: Array in [[_level.concrete, .55, .06, 0.0], [dark, .39, .05, .02]]:
				_shell.cylinder(part[0], _at * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 3.56, z + s * part[3])), part[1], part[2], false, 20)
			_put(_inside, _level.concrete, Vector3(x, 2.65, z + s * .05), Vector3(.06, 2.4, .03))
			for y: float in [1.9, 2.6, 3.3]:
				_put(_inside, _level.concrete, Vector3(x, y, z + s * .05), Vector3(.78, .04, .03))
	_shell.casts = true
	for y: Array in [[.55, .16, 1.3], [.85, .9, .16]]:  # a cross on the gable
		_put(_shell, _level.concrete, Vector3(_w / 2 + .1, _high + _d * .22 + y[0], 0), Vector3(.16, y[2], y[1]))
	_shell.hollow = false
