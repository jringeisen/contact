class_name IslandHouse
extends RefCounted
## What makes a house on Gannet Island look lived in and left (see README, "Houses on Gannet Island"): rendered walls with
## papered rooms inside, a slate roof, frames with the glass broken out of them, doors, gutters, a chimney, and furniture.
## The house itself, and all that is solid about it, is GannetIsland._house. Whatever is added here lies flat against
## that and stops nobody, except the furniture, which is as solid as it looks.
## Everything is given in the house's own metres: x along the front, z out of the front door.

const WALLS := [Color(1.0, .98, .92), Color(.96, .90, .74), Color(.86, .93, .95), Color(1.0, .86, .78)]
const TRIMS := [Color(.16, .30, .26), Color(.12, .22, .34), Color(.42, .13, .10), Color(.30, .33, .33)]
const PAPERS := [Color(.62, .68, .60), Color(.74, .66, .52), Color(.56, .62, .66), Color(.72, .58, .54)]
const SKIN := .012  ## metres that paper and floorboards are thick

var wall: Material
var boards: Material
var _slate: Material
var _paint: Material
var _white: Material
var _brick: Material
var _papers: Array[Material] = []
var _ceiling: Material

var _level: Level
var _shell: LevelBuilder
var _inside: LevelBuilder
var _at: Transform3D
var _w: float
var _d: float
var _floors: int
var _no: int
var _rng := RandomNumberGenerator.new()


func _init(level: Level, at: Transform3D, w: float, d: float, floors: int, no: int) -> void:
	_level = level
	_at = at
	_w = w
	_d = d
	_floors = floors
	_no = no
	_rng.seed = 400 + no
	wall = Materials.get_material("harl", WALLS[no % WALLS.size()])
	boards = Materials.get_material("boards", Color.WHITE)
	_slate = Materials.get_material("slate", Color.WHITE)
	_paint = Materials.get_material("peeling", TRIMS[no % TRIMS.size()])
	_white = Materials.get_material("peeling", Color(.86, .85, .80))
	_ceiling = Materials.get_material("paper", Color(.84, .82, .76))
	_brick = level.brick
	for i in 2:
		_papers.append(Materials.get_material("paper", PAPERS[(no + i * 2 + 1) % PAPERS.size()]))
	var here := Vector2(at.origin.x, at.origin.z)
	_shell = LevelBuilder.new(level)
	_inside = LevelBuilder.new(level)
	_inside.reach = 90.0
	for b: LevelBuilder in [_shell, _inside, level._shell(here), level._detail(here)]:
		b.laid = Transform3D(at.basis, at.origin + Vector3(no * 1.7, 0, no * 2.3))
	level._shell(here).wear = level.b.wear


## Where it stands.
func middle() -> Vector2:
	return Vector2(_at.origin.x, _at.origin.z)


## The room that there is inside: [the middle of its floor, its size].
func room() -> Array:
	return [_at.translated_local(Vector3(0, .05, 0)), Vector3(_w - .24, _floors * 3.0, _d - .24)]


## Ends the house: what is built next in the same square is not part of it.
func roofed(eaves: float, size: Vector3) -> void:
	_roof(eaves, size)
	var here := Vector2(_at.origin.x, _at.origin.z)
	_shell.finish()
	_inside.finish()
	for b: LevelBuilder in [_level._shell(here), _level._detail(here)]:
		b.laid = Transform3D.IDENTITY
	_level._shell(here).wear = null


func _put(b: LevelBuilder, mat: Material, on: Transform3D, middle: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	b.box(mat, on * Transform3D(turn, middle), size, false)


## One floor: `on` is the middle of its boards, `front` the openings in the front and back walls as [from, to, low, high].
func floor_done(on: Transform3D, f: int, high: float, front: Array) -> void:
	var h := _w / 2 - .12
	var k := _d / 2 - .12
	var cut := _w / 2 * .3
	_inside.casts = false
	_inside.hollow = true
	# Paper on the walls of both rooms, boards on the floor and plaster overhead.
	for s: float in [-1.0, 1.0]:
		var moved := front.map(func(o: Array) -> Array: return [o[0] - .12, o[1] - .12, o[2], o[3]])
		for room in 2:
			var from := -h if room == 0 else cut + .07
			var to := cut - .07 if room == 0 else h
			var own := []
			for o: Array in moved:
				if o[1] - h > from and o[0] - h < to:
					own.append([o[0] - h - from, o[1] - h - from, o[2], o[3]])
			_inside.wall(_papers[(room + f) % 2], on * Vector3(from, 0, s * (k - SKIN / 2)), on * Vector3(to, 0, s * (k - SKIN / 2)), high, SKIN, own)
		var middle: float = _d - 1.4 if _floors > 1 and s < 0 else _d * .5
		_inside.wall(_papers[(int(s > 0) + f) % 2], on * Vector3(s * (h - SKIN / 2), 0, -k), on * Vector3(s * (h - SKIN / 2), 0, k), high, SKIN, [[middle - .72, middle + .48, .9, 2.5]])
		_inside.wall(_papers[(int(s > 0) + f) % 2], on * Vector3(cut + s * .076, 0, -k), on * Vector3(cut + s * .076, 0, k), high, SKIN, [[k - .55, k + .55, 0.0, 2.1]])
		# A skirting board, and a frame round the door between the rooms.
		for side: float in [-1.0, 1.0]:
			_put(_inside, _white, on, Vector3(cut + s * .09, 1.05, side * .60), Vector3(.03, 2.2, .10))
			_put(_inside, _white, on, Vector3(cut + s * .09, .06, side * (k + .6) / 2), Vector3(.02, .12, k - .6))
		_put(_inside, _white, on, Vector3(cut + s * .09, 2.15, 0), Vector3(.03, .10, 1.3))
	_shell.casts = false
	for y: float in [high + .1]:  # the edge of the floor above does not show
		for s: float in [-1.0, 1.0]:
			_put(_shell, wall, on, Vector3(0, y, s * (_d / 2 + .13)), Vector3(_w + .28, .24, .025))
			_put(_shell, wall, on, Vector3(s * (_w / 2 + .13), y, 0), Vector3(.025, .24, _d + .28))
	_shell.casts = true
	if f == 0:
		_put(_inside, boards, on, Vector3(0, SKIN / 2 - .004, 0), Vector3(h * 2, SKIN, k * 2))
	var under := high - .004
	if f < _floors - 1:
		_put(_inside, _ceiling, on, Vector3(.75, under, 0), Vector3(_w - 1.5 - .24, SKIN, k * 2))
	else:
		_put(_inside, _ceiling, on, Vector3(0, under, 0), Vector3(h * 2, SKIN, k * 2))
	_inside.hollow = false
	_inside.casts = true

	for s: float in [-1.0, 1.0]:
		for o: Array in front:
			var x: float = (o[0] + o[1]) / 2 - _w / 2
			var out := on * Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3(x, 0, s * (_d / 2 + .12)))
			if o[2] > 0:
				_window(out, o[2], o[3])
			else:
				_door(out, o[3], s > 0)
		var middle: float = _d - 1.4 if _floors > 1 and s < 0 else _d * .5
		_window(on * Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(s * (_w / 2 + .12), 0, middle - _d / 2)), .9, 2.5)


## `at` is on the outside of the wall below the middle of it, z pointing out.
func _window(at: Transform3D, low: float, top: float) -> void:
	var wide := 1.2
	var tall := top - low
	var deep := -.14  # how far in the frame sits
	# The frame, and what is left of the glass and the bars.
	for s: float in [-1.0, 1.0]:
		_put(_inside, _paint, at, Vector3(s * (wide / 2 - .025), low + tall / 2, deep), Vector3(.05, tall, .07))
	_put(_inside, _paint, at, Vector3(0, top - .025, deep), Vector3(wide, .05, .07))
	_put(_inside, _paint, at, Vector3(0, low + .02, deep), Vector3(wide, .04, .07))
	# The sill is stone, proud of the wall, with a lintel over it.
	_shell.casts = false
	_put(_shell, _level.concrete, at, Vector3(0, low - .035, -.03), Vector3(wide + .24, .07, .22))
	_put(_shell, _level.concrete, at, Vector3(0, top + .09, .005), Vector3(wide + .3, .18, .03))
	_put(_inside, _white, at, Vector3(0, low - .015, -.29), Vector3(wide + .1, .03, .16))
	_shell.casts = true
	if _rng.randf() < .7:  # a stump of the bar across
		var left := _rng.randf_range(.10, .34)
		var s := -1.0 if _rng.randf() < .5 else 1.0
		_put(_inside, _paint, at, Vector3(s * (wide / 2 - left / 2), low + tall * .52, deep), Vector3(left, .035, .04), Basis(Vector3.BACK, _rng.randf_range(-.12, .12)))
	_shards(at, wide / 2 - .05, low + .04, top - .05, deep)
	if _rng.randf() < .6:  # shutters, folded back against the wall; now and then one is gone or hangs by a hinge
		for s: float in [-1.0, 1.0]:
			if _rng.randf() < .16:
				continue
			var hangs := _rng.randf_range(.05, .11) if _rng.randf() < .22 else 0.0
			var turn := Basis(Vector3.BACK, hangs * s)
			var place := Vector3(s * (wide / 2 + .34), low + tall / 2 - hangs * .6, .025)
			_put(_shell, _paint, at, place, Vector3(.56, tall, .035), turn)
			for y: float in [-.55, .55]:
				_put(_inside, _paint, at, place + Vector3(0, y, .025), Vector3(.5, .09, .02), turn)


## Broken glass round the edges of a frame, none of it where someone climbs through.
func _shards(at: Transform3D, half: float, low: float, top: float, deep: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector2(-half, low), Vector2(half, low), Vector2(half, top), Vector2(-half, top)]
	for i in 4:
		var a: Vector2 = corners[i]
		var c: Vector2 = corners[(i + 1) % 4]
		var n: Vector2 = (c - a).orthogonal().normalized() * -1.0
		var along := 0.0
		var length := a.distance_to(c)
		while along < length:
			var step := _rng.randf_range(.08, .26)
			if _rng.randf() < (.62 if i != 0 else .4):
				var p := a.lerp(c, along / length)
				var q := a.lerp(c, minf(1.0, (along + step) / length))
				var tip := p.lerp(q, _rng.randf_range(.1, .9)) + n * _rng.randf_range(.04, .20 if i != 0 else .09)
				var normal := (at.basis * Vector3(_rng.randf_range(-.04, .04), _rng.randf_range(-.04, .04), 1)).normalized()
				for v: Vector2 in [p, tip, q]:
					st.set_normal(normal)
					st.set_uv(v)
					st.add_vertex(at * Vector3(v.x, v.y, deep))
			along += step
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _glass()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 55.0
	mi.add_to_group("overlay")
	_level.add_child(mi)


static var _dusty: StandardMaterial3D


static func _glass() -> Material:
	if _dusty == null:
		_dusty = StandardMaterial3D.new()
		_dusty.albedo_color = Color(.62, .68, .66, .38)
		_dusty.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dusty.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dusty.roughness = .12
		_dusty.metallic_specular = .8
	return _dusty


## A door stands open, back against the wall. `at` as for a window.
func _door(at: Transform3D, top: float, front: bool) -> void:
	for s: float in [-1.0, 1.0]:
		_put(_inside, _paint, at, Vector3(s * .575, top / 2, -.12), Vector3(.05, top, .12))
	_put(_inside, _paint, at, Vector3(0, top - .025, -.12), Vector3(1.2, .05, .12))
	_put(_shell, _level.concrete, at, Vector3(0, top + .10, .005), Vector3(1.6, .20, .03))
	var s := 1.0 if front else -1.0
	var ajar := Basis(Vector3.UP, s * _rng.randf_range(.02, .10))
	var place := Vector3(s * (.6 + .56), 1.08, .05)
	_put(_shell, _paint, at, place, Vector3(1.08, 2.1, .045), ajar)
	for y: float in [-.8, 0.0, .8]:
		_put(_inside, _paint, at, place + Vector3(0, y, .03), Vector3(1.0, .11, .02), ajar)
	_put(_inside, _level.steel, at, place + Vector3(s * .44, -.02, .05), Vector3(.10, .025, .03), ajar)


func _roof(eaves: float, size: Vector3) -> void:
	# Slates on both slopes, that stand out over the walls all round; under them boards at the gables.
	var half := size.z / 2
	var rise := size.y
	var slope := atan2(rise, half)
	var long := Vector2(half, rise).length()
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.RIGHT, s * slope)
		var middle := Vector3(0, eaves + rise / 2, s * half / 2) + turn * Vector3(0, .05, s * .05)
		var laid := _shell.laid
		_shell.laid = Transform3D(_at.basis * turn, laid.origin)
		_put(_shell, _slate, _at, middle, Vector3(size.x + .16, .06, long + .14), turn)
		_shell.laid = laid
		for x: float in [-1.0, 1.0]:
			_put(_inside, _white, _at, middle + Vector3(x * (size.x / 2 + .04), 0, 0) + turn * Vector3(0, -.10, 0), Vector3(.03, .18, long + .06), turn)
		# The gutter, sagging here and there, and a pipe down one corner.
		var sag := _rng.randf_range(-.014, .014)
		var edge := Vector3(0, eaves - .02, s * (half + .10))
		_put(_shell, _level.dark_paint, _at, edge, Vector3(size.x + .1, .09, .11), Basis(Vector3.BACK, sag))
		var x := (_w / 2 - .12) * (1 if (_no + int(s > 0)) % 2 else -1)
		var foot := .1
		_put(_inside, _level.dark_paint, _at, Vector3(x, (eaves - .3 + foot) / 2, s * (_d / 2 + .17)), Vector3(.075, eaves - .3 - foot, .075))
		var bend := Vector3(x, eaves - .18, s * (_d / 2 + .24))
		_put(_inside, _level.dark_paint, _at, bend, Vector3(.07, .07, .36), Basis(Vector3.RIGHT, s * -.55))
	_put(_shell, _level.dark_concrete, _at, Vector3(0, eaves + rise + .06, 0), Vector3(size.x + .16, .10, .24))
	# The chimney, on one gable or both.
	for s: float in ([-1.0, 1.0] if _no % 2 else [1.0]):
		var at := Vector3(s * (_w / 2 - .36), eaves + rise + .30, 0)
		_shell.box(_brick if _no % 3 else wall, _at * Transform3D(Basis.IDENTITY, at), Vector3(.62, 1.5, .95))
		_put(_shell, _level.concrete, _at, at + Vector3(0, .79, 0), Vector3(.74, .10, 1.07))
		for z: float in [-.24, .24]:
			_shell.hollow = true
			_shell.cylinder(_level.brick, _at * Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, z)), .11, .36, false, 10)
			_shell.hollow = false


# --- Furniture ------------------------------------------------------------------

## A piece of furniture that fills a box standing on `at`, in place of a plain one. `low` tells a chest from a cupboard.
func stand(at: Transform3D, size: Vector3, low: bool, f: int) -> void:
	var kind: String = ["drawers", "desk", "drawers"][(_no + f) % 3] if low else ["bookshelf", "cupboard"][(_no + f) % 2]
	fit(kind, at, size, PI / 2)


## A thing stretched to fill a box, turned first, and as solid as that box.
func fit(kind: String, at: Transform3D, size: Vector3, yaw := 0.0) -> void:
	var own := Props.size(kind)
	var turn := Basis(Vector3.UP, yaw)
	var seen := (turn * own).abs()
	var by := size / seen
	_level.props.put(kind, at * Transform3D(Basis.from_scale(by) * turn, Vector3.ZERO))
	_level._detail(Vector2(at.origin.x, at.origin.z)).solid("wood", at * Transform3D(Basis.IDENTITY, Vector3.UP * size.y / 2), size)


## Things left as they were when the people went, in the two rooms of each floor.
func furnish() -> void:
	var floor_ := _at.translated_local(Vector3(0, .05 + SKIN, 0))
	var put := func(kind: String, x: float, y: float, z: float, yaw := 0.0, tilt := 0.0) -> void:
		_level.props.put(kind, floor_ * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), Vector3(x, y, z)))
	# The kitchen: a table that was left in the middle of a meal, one chair knocked over, the stove against the back wall.
	fit("table", floor_ * Transform3D(Basis(Vector3.UP, .06), Vector3(-2.05, 0, .35)), Vector3(1.5, .78, .85))
	for c: Array in [[-2.45, -.52, 3.2, 0.0], [-1.6, 1.12, .25, 0.0]]:
		put.call("dining_chair", c[0], 0.0, c[1], c[2], c[3])
	put.call("dining_chair", -.92, .22, .15, 1.9, -PI / 2)
	put.call("pan", -2.4, .78, .3, .7)
	put.call("jar", -1.65, .78, .15)
	put.call("pot", -2.0, .78, .55, 2.0)
	fit("stove", floor_ * Transform3D(Basis.IDENTITY, Vector3(-1.55, 0, -3.24)), Vector3(.62, .92, .66))
	put.call("pot", -1.62, .92, -3.2, .4)
	put.call("bucket", -1.05, 0.0, -3.35, .5)
	put.call("basket", -.86, 0.0, 3.38, .3)
	put.call("boots", 1.0, 0.0, 3.3, .15)
	fit("sofa", floor_ * Transform3D(Basis.IDENTITY, Vector3(.98, 0, -2.1)), Vector3(.74, .72, 1.75), PI / 2)
	put.call("carton", -1.7, 0.0, 3.3, .4)
	# Beside it, the room with the desk.
	put.call("television", 1.92, .76, -3.0, PI / 2 + .3)
	put.call("chair", 2.9, 0.0, -2.2, 2.4)
	put.call("suitcase", 3.0, 0.0, 1.2, .7)
	put.call("carton", 4.25, 0.0, 1.9, .2)
	put.call("carton", 4.2, .34, 1.95, .7)
	put.call("rubbish", 4.3, 0.0, -1.5, .7)
	if _floors < 2:
		return
	var up := floor_.translated_local(Vector3(0, 3.0, 0))
	put = func(kind: String, x: float, y: float, z: float, yaw := 0.0, tilt := 0.0) -> void:
		_level.props.put(kind, up * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), Vector3(x, y, z)))
	# Upstairs a bedroom, with drawers pulled out and a bag half packed.
	fit("bed", up * Transform3D(Basis.IDENTITY, Vector3(3.55, 0, 1.35)), Vector3(1.95, 1.0, .95))
	fit("nightstand", up * Transform3D(Basis.IDENTITY, Vector3(4.33, 0, .58)), Vector3(.42, .56, .42), PI)
	put.call("lamp", 4.33, .56, .58)
	put.call("suitcase", 3.2, .52, 1.3, .3)
	put.call("boots", 2.6, 0.0, .55, 1.2)
	put.call("carton", -.6, 0.0, 3.2, .3)
	put.call("chair", -1.9, 0.0, -3.1, .4)
	put.call("basket", .95, 0.0, -3.2)
	for p: Array in [[floor_, 1.33, 1.35, 1.7, -PI / 2], [floor_, -4.60, 1.4, 2.4, PI / 2], [up, 1.33, 1.3, -1.9, -PI / 2], [up, 1.52, 1.3, 1.9, PI / 2]]:
		_level.props.put("picture", p[0] * Transform3D(Basis(Vector3.UP, p[4]) * Basis(Vector3.BACK, _rng.randf_range(-.09, .09)), Vector3(p[1], p[2], p[3])), false)
