class_name IslandHouse
extends RefCounted
## What makes a house on Gannet Island look lived in and left (see README, "Houses on Gannet Island"): rendered walls with
## papered rooms inside, a slate roof, frames with the glass broken out of them, doors, gutters, a chimney, and furniture.
## The house itself, and all that is solid about it, is GannetIsland._house. Whatever is added here lies flat against
## that and stops nobody, except the furniture, which is as solid as it looks.
## Everything is given in the house's own metres: x along the front, z out of the front door.

const WALLS := [Color(1.0, .98, .92), Color(.96, .90, .74), Color(.86, .93, .95), Color(1.0, .86, .78)]
const TRIMS := [Color(.16, .30, .26), Color(.12, .22, .34), Color(.42, .13, .10), Color(.30, .33, .33)]
const CLOTHS := [Color(.62, .22, .18), Color(.72, .66, .50), Color(.26, .36, .44), Color(.38, .44, .30), Color(.68, .50, .24)]
const PAPERS := [Color(.62, .68, .60), Color(.74, .66, .52), Color(.56, .62, .66), Color(.72, .58, .54)]
## How it is built: walls, roof, and what is under the trims.
const STYLES := {
	"harl": ["harl", "slate", Color.WHITE], "brick": ["", "slate", Color.WHITE],
	"cabin": ["siding", "sheet", Color(.36, .42, .38)], "concrete": ["concrete", "sheet", Color(.42, .44, .42)]}
const CABINS := [Color(.46, .60, .60), Color(.72, .68, .52), Color(.60, .38, .30), Color(.52, .60, .44), Color(.74, .74, .70)]
const REACH := 60.0  ## metres from which furniture is drawn
const SKIN := .012  ## metres that paper and floorboards are thick

var wall: Material
var boards: Material
var _slate: Material
var _paint: Material
var _white: Material
var _brick: Material
var _tiles: Material
var _cloth: Material
var _style: String
var use := ""  ## what it was for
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


func _init(level: Level, at: Transform3D, w: float, d: float, floors: int, no: int, style := "harl") -> void:
	_level = level
	_at = at
	_w = w
	_d = d
	_floors = floors
	_no = no
	_rng.seed = 400 + no
	_style = style
	var how: Array = STYLES[style]
	match style:
		"brick":
			wall = level.brick
		"concrete":
			wall = level.concrete
		"cabin":
			wall = Materials.get_material("siding", CABINS[no % CABINS.size()])
		_:
			wall = Materials.get_material("harl", WALLS[no % WALLS.size()])
	boards = Materials.get_material("boards", Color.WHITE)
	_slate = Materials.get_material(how[1], how[2])
	_tiles = Materials.get_material("tiles", Color.WHITE)
	_paint = Materials.get_material("peeling", TRIMS[no % TRIMS.size()])
	_white = Materials.get_material("peeling", Color(.86, .85, .80))
	_ceiling = Materials.get_material("paper", Color(.84, .82, .76))
	_brick = level.brick
	_cloth = Materials.get_material("fabric", CLOTHS[(no * 3) % CLOTHS.size()])
	for i in 2:
		_papers.append(Materials.get_material("paper", PAPERS[(no + i * 2 + 1) % PAPERS.size()]))
	var here := Vector2(at.origin.x, at.origin.z)
	_shell = level.trim(here)
	_inside = level.rooms_of(here)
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
	for b: LevelBuilder in [_shell, _inside, _level._shell(here), _level._detail(here)]:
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
		if _style != "cabin" and _no % 3 != 1:  # tiles in the kitchen, boards in the other room
			_put(_inside, _tiles, on, Vector3((cut - h) / 2, SKIN / 2 - .004, 0), Vector3(cut + h, SKIN, k * 2))
			_put(_inside, boards, on, Vector3((cut + h) / 2, SKIN / 2 - .004, 0), Vector3(h - cut, SKIN, k * 2))
		else:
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
	if _rng.randf() < .55:  # curtains, drawn back; one may be gone
		_put(_inside, _level.dark_paint, at, Vector3(0, top + .07, -.32), Vector3(wide + .5, .025, .025))
		for s: float in [-1.0, 1.0]:
			if _rng.randf() < .8:
				var long := _rng.randf_range(1.45, 1.75)
				for i in 3:  # in folds
					_put(_inside, _cloth, at, Vector3(s * (wide / 2 + .03 + i * .085), top + .06 - long / 2, -.31 - (i % 2) * .03), Vector3(.095, long, .03), Basis(Vector3.UP, .5 if i % 2 else -.5))
	_shards(at, wide / 2 - .05, low + .04, top - .05, deep)
	if _style == "harl" and _rng.randf() < .6:  # shutters, folded back against the wall; now and then one is gone or hangs by a hinge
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
	if front and _style != "concrete" and _no % 3 != 2:  # a small roof over the step, on two brackets
		var lean := Basis(Vector3.RIGHT, .38)
		_put(_shell, _slate, at, Vector3(0, top + .52, .46), Vector3(1.9, .05, 1.05), lean)
		_put(_inside, _white, at, Vector3(0, top + .34, .94), Vector3(1.9, .12, .04))
		for x: float in [-.85, .85]:
			_put(_inside, _paint, at, Vector3(x, top + .26, .42), Vector3(.07, .07, .95), Basis(Vector3.RIGHT, -.5))
			_put(_inside, _paint, at, Vector3(x, top + .22, .035), Vector3(.07, .75, .07))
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
	if _style == "cabin":  # only a stove pipe
		_shell.hollow = true
		_shell.cylinder(_level.rust, _at * Transform3D(Basis.IDENTITY, Vector3(-_w * .22, eaves + rise * .8, -size.z * .12)), .09, 1.6, false, 10)
		_shell.cylinder(_level.rust, _at * Transform3D(Basis.IDENTITY, Vector3(-_w * .22, eaves + rise * .8 + .86, -size.z * .12)), .16, .06, false, 10)
		_shell.hollow = false
		return
	for s: float in ([-1.0, 1.0] if _no % 2 else [1.0]):
		var at := Vector3(s * (_w / 2 - .36), eaves + rise + .30, 0)
		_shell.box(_brick if _no % 3 or _style != "harl" else wall, _at * Transform3D(Basis.IDENTITY, at), Vector3(.62, 1.5, .95))
		_put(_shell, _level.concrete, _at, at + Vector3(0, .79, 0), Vector3(.74, .10, 1.07))
		for z: float in [-.24, .24]:
			_shell.hollow = true
			_shell.cylinder(_level.brick, _at * Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, z)), .11, .36, false, 10)
			_shell.hollow = false


# --- Furniture ------------------------------------------------------------------

## Furniture: how wide, high and deep each piece is at most.
const PIECES := {
	"stove": Vector3(.62, .92, .64), "kitchen_cabinet": Vector3(1.1, 1.12, .52), "cupboard": Vector3(1.0, 1.9, .5), "bookshelf": Vector3(1.0, 1.9, .5),
	"drawers": Vector3(1.0, .78, .55), "desk": Vector3(1.15, .76, .68), "sofa": Vector3(1.7, .74, .74), "bed_iron": Vector3(.9, .95, 1.9), "bed": Vector3(1.9, .95, .9),
	"iron_stove": Vector3(.52, .84, .52), "shelves": Vector3(1.2, 1.8, .5), "metal_rack": Vector3(1.1, 1.9, .5), "tool_chest": Vector3(.75, .95, .48),
	"rocking_chair": Vector3(.62, .95, .78), "nightstand": Vector3(.42, .56, .42), "dining_table": Vector3(1.5, .78, .85), "table": Vector3(1.3, .78, .62), "bench": Vector3(1.3, .5, .4),
	"crate": Vector3(.7, .6, .7), "drill": Vector3(.36, .9, .55)}

var _floor: Transform3D  ## the one being furnished


## Stands a piece against a wall: "back" and "front" are those with the doors, in the left room; "stove" and "hearth" are both ends of
## the wall between the rooms, "left" and "leftmost" the outer wall where there are no stairs; "low" and "tall" are the ends of the
## same wall between the rooms seen from the right one, and "far" and "near" the outer corners there. None is before a window or a door.
func _stand(kind: String, where: String, on_top := []) -> void:
	var size: Vector3 = PIECES[kind]
	var h := _w / 2 - .14
	var k := _d / 2 - .14
	var cut := _w * .15
	var at: Vector3
	var yaw := 0.0
	var room := INF  # how wide it can be
	match where:
		"back", "front":
			var s := -1.0 if where == "back" else 1.0
			room = _w * .32 - 1.36
			at = Vector3(-(_w * .32) / 2, 0, s * (k - size.z / 2))
			yaw = 0.0 if s < 0 else PI
		"stove", "hearth", "low", "tall":
			var s := -1.0 if where in ["stove", "low"] else 1.0
			var side := -1.0 if where in ["stove", "hearth"] else 1.0
			room = k - .95
			at = Vector3(cut + side * (.10 + size.z / 2), 0, s * (k - .1 - minf(size.x, room) / 2))
			yaw = side * PI / 2
		"left", "leftmost":
			var s := -1.0 if where == "left" else 1.0
			room = k - .85
			at = Vector3(-h + size.z / 2, 0, s * (k - .1 - minf(size.x, room) / 2))
			yaw = PI / 2
		"far", "near":
			var s := -1.0 if where == "far" else 1.0
			room = k - .85
			at = Vector3(h - size.z / 2, 0, s * (k - .1 - minf(size.x, room) / 2))
			yaw = -PI / 2
	size.x = minf(size.x, room)
	_lay(kind, Transform3D(Basis(Vector3.UP, yaw), at), size, on_top)


## The same anywhere on the floor. On top of it lie [kind, how far to its right, how far to its front, turn].
func _lay(kind: String, on: Transform3D, size: Vector3, on_top := []) -> void:
	_level.fit(kind, _floor * on, size)
	for t: Array in on_top:
		_drop(t[0], on * Vector3(t[1], size.y, t[2]), on.basis.get_euler().y + t[3])


## Something that lies about; it stops nobody.
func _drop(kind: String, at: Vector3, yaw := 0.0, tilt := 0.0) -> void:
	_level.props.put(kind, _floor * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), at), at.y < .1)


func _hang(kind: String, at: Vector3, yaw: float, crooked := .07) -> void:
	_level.props.put(kind, _floor * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, _rng.randf_range(-crooked, crooked)), at), false)


func _rug(at: Vector3, size: Vector2, yaw: float) -> void:
	_inside.casts = false
	_put(_inside, _cloth, _floor, at + Vector3.UP * .008, Vector3(size.x, .016, size.y), Basis(Vector3.UP, yaw))
	for s: float in [-1.0, 1.0]:
		_put(_inside, _white, _floor, at + Basis(Vector3.UP, yaw) * Vector3(s * (size.x / 2 - .09), .012, 0), Vector3(.04, .017, size.y - .1), Basis(Vector3.UP, yaw))
	_inside.casts = true


## Letters and pages on the floor, as if someone had looked for something in a hurry.
func _papers_about(at: Vector3, n: int) -> void:
	_inside.casts = false
	for i in n:
		_put(_inside, _white, _floor, at + Vector3(_rng.randfn(0, .38), .003 + i * .0006, _rng.randfn(0, .38)), Vector3(.15, .002, .21), Basis(Vector3.UP, _rng.randf() * PI))
	_inside.casts = true


## A chair at each side of a table, one of them knocked over.
func _meal(kind := "dining_chair") -> void:
	var cabin := _w < 7.0
	var x := -_w * (.29 if cabin else .215)
	var size := Vector3(.8, .76, .8) if cabin else Vector3(1.45, .78, .85)
	var on := Transform3D(Basis(Vector3.UP, _rng.randf_range(-.08, .08)), Vector3(x, 0, .25 if not cabin else .1))
	_lay("dining_table" if _no % 2 else "table", on, size, [["tea", 0.0, .05, _rng.randf_range(-.4, .4)], ["jar", .45, -.28, .2]] if _no % 2 else [["pan", -.22, 0.0, .7], ["jar", .25, -.2, 0.0]])
	_drop(kind, on * Vector3(-.3, 0, -size.z / 2 - .22), .15)
	if not cabin:
		_drop(kind, on * Vector3(.35, 0, size.z / 2 + .25), PI + .3)
	_drop(kind, on * Vector3(size.x / 2 + .42, .22, .35), 1.9, -PI / 2)


## What each floor was for, room by room. `use` names the ground floor's left room; everybody sleeps upstairs or at the back.
func furnish(what: String) -> void:
	use = what
	_level.props.reach = REACH
	_floor = _at.translated_local(Vector3(0, .05 + SKIN, 0))
	var one := _floors < 2
	var h := _w / 2 - .14
	var k := _d / 2 - .14
	var cut := _w * .15
	match use:
		"kitchen":
			_stand("stove", "back", [["pot" if _no % 2 else "kettle", -.1, 0.0, .4]])
			_stand("kitchen_cabinet", "front", [["jar", -.3, 0.0, 0.0], ["pot", .15, 0.0, .1]])
			_meal()
			_stand("sofa", "hearth")
			_stand("bench" if _no % 2 else "drawers", "stove", [["clock", 0.0, 0.0, .1]])
			_drop("broom", Vector3(cut - .16, 0, .72), -PI / 2, -.10)
			_drop("boots", Vector3(.75, 0, k - .25), .2)
			_drop("basket", Vector3(-.82, 0, -k + .3), .3)
			_hang("wall_clock", Vector3(cut - .10, 1.85, 1.5), -PI / 2, .02)
		"parlour":
			_stand("sofa", "hearth")
			_stand("iron_stove", "stove")
			_stand("rocking_chair", "back")
			_stand("drawers", "front", [["clock", -.2, 0.0, .1], ["lamp", .25, 0.0, 0.0]])
			_rug(Vector3(-_w * .16, 0, .1), Vector2(2.2, 1.5), .12)
			_drop("books", Vector3(-_w * .17, .0, .2), .8)
			_hang("picture", Vector3(cut - .10, 1.5, 1.7), -PI / 2)
			_papers_about(Vector3(-.4, 0, -1.4), 7)
		"shop":
			_stand("shelves", "back", [])
			_stand("shelves", "front", [])
			_stand("shelves", "stove", [])
			_lay("desk", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-_w * .24, 0, .2)), Vector3(1.5, .95, .6), [["till", -.35, 0.0, 0.0], ["books", .4, 0.0, .1]])
			_drop("carton", Vector3(.6, 0, 2.2), .5)
			_drop("carton", Vector3(-1.0, 0, 1.0), 1.2)
			_drop("basket", Vector3(.8, 0, k - .4), .3)
			_drop("fish_crate", Vector3(cut - .4, 0, .85), .1)
			_drop("fish_crate", Vector3(cut - .38, .26, .87), .25)
			_papers_about(Vector3(-.2, 0, .4), 6)
		"workshop":
			_stand("tool_chest", "back", [["toolbox", 0.0, 0.0, .2]])
			_stand("metal_rack", "front")
			_stand("table", "stove", [["vice", -.35, .1, 0.0], ["saw", .2, .05, 1.2]])
			_stand("drill", "hearth")
			_drop("tyre", Vector3(cut - .35, .0, k - .5), .4)
			_drop("jerrycan", Vector3(-.85, 0, k - .3), .5)
			_drop("wheel_rim", Vector3(-_w * .2, 0, .3), .2, -PI / 2)
			_drop("spade", Vector3(cut - .16, 0, .72), -PI / 2, -.12)
			_drop("bucket", Vector3(-.85, 0, -k + .35), .5)
			_hang("axe", Vector3(cut - .11, 1.35, -1.2), -PI / 2, .3)
		"office":
			_stand("desk", "back", [["radio", .15, -.08, .1]])
			_stand("bookshelf", "front")
			_stand("metal_rack", "stove")
			_stand("cupboard", "hearth")
			_drop("chair", Vector3(-_w * .17, 0, -k + 1.35), 2.6)
			_drop("carton", Vector3(-1.0, 0, k - .8), .3)
			_hang("wall_clock", Vector3(cut - .10, 1.95, -.95), -PI / 2, .02)
			_papers_about(Vector3(-.6, 0, -.6), 14)
		"cabin":
			_stand("iron_stove", "back")
			_meal("stool")
			_stand("bench", "hearth", [["life_jacket", 0.0, -.05, 0.0]] if _no % 2 else [])
			_drop("suitcase", Vector3(.75, 0, -1.9), .4)
			_drop("boots", Vector3(.75, 0, k - .25), .2)
			_hang("dartboard" if _no % 2 else "picture", Vector3(cut - .10, 1.55, -1.5), -PI / 2, .02)
	# The other room.
	if use in ["shop", "workshop"]:
		_stand("metal_rack", "low")
		_stand("shelves", "tall")
		_drop("carton", Vector3(h - .4, 0, -k + .5), .2)
		_drop("carton", Vector3(h - .42, .34, -k + .52), .7)
		_drop("carton", Vector3(h - .9, 0, -k + .45), .1)
		_drop("rubbish", Vector3(h - .45, 0, k - .5), .7)
		_drop("broom", Vector3(cut + .16, 0, .72), PI / 2, -.10)
	elif one:
		_bedroom(cut, h, k)
	else:  # a room with a desk
		_stand("desk" if _no % 2 else "drawers", "low", [["television" if _no % 4 < 2 else "radio", 0.0, 0.0, .2]])
		_stand("bookshelf", "tall")
		_drop("chair", Vector3(cut + 1.35, 0, -k + 1.4), 2.4)
		_drop("suitcase", Vector3(cut + 1.4, 0, 1.0), .7)
		_drop("carton", Vector3(h - .4, 0, 1.9), .2)
		_drop("carton", Vector3(h - .42, .34, 1.95), .7)
		_rug(Vector3(cut + 1.6, 0, .2), Vector2(1.9, 1.3), 1.5)
		_hang("picture", Vector3(cut + .10, 1.45, 1.0), PI / 2)
		_papers_about(Vector3(cut + 1.2, 0, -.9), 9)
	if not one:
		_floor = _floor.translated_local(Vector3(0, 3.0, 0))
		_stand("drawers", "stove", [["clock", .2, 0.0, 0.0]])
		_stand("cupboard", "hearth")
		_drop("carton", Vector3(-.7, 0, k - .4), .3)
		_drop("basket", Vector3(.9, 0, -.95), .1)
		_drop("chair", Vector3(-_w * .2, 0, -k + .6), .4)
		_hang("picture", Vector3(cut - .10, 1.45, 1.0), -PI / 2)
		_bedroom(cut, h, k)
	_level.props.reach = 0.0


## Drawers pulled out and a bag half packed.
func _bedroom(cut: float, h: float, k: float) -> void:
	if _no % 2:
		_lay("bed", Transform3D(Basis.IDENTITY, Vector3(h - 1.0, 0, k * .37)), Vector3(1.85, .95, .9), [])
	else:
		_lay("bed_iron", Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(h - 1.0, 0, k * .37)), Vector3(.88, .95, 1.85), [])
		_inside.box(_cloth, _floor * Transform3D(Basis(Vector3.UP, .05), Vector3(h - 1.05, .50, k * .37)), Vector3(1.6, .10, .80), false)
	_stand("drawers" if _no % 3 else "cupboard", "low", [["lamp", -.2, 0.0, 0.0]] if _no % 3 else [])
	_stand("cupboard" if _no % 3 else "bookshelf", "tall")
	if _w > 7:
		_lay("nightstand", Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(h - .25, 0, -k + .5)), PIECES.nightstand, [["lamp", 0.0, 0.0, 0.0]])
	_drop("suitcase", Vector3(h - 1.3, .56, k * .35), .3)
	_drop("boots", Vector3(cut + .45, 0, .85), 1.2)
	_rug(Vector3(h - 1.1, 0, -.15), Vector2(1.3, .8), .1)
	_hang("picture", Vector3(cut + .10, 1.35, -.95), PI / 2)
