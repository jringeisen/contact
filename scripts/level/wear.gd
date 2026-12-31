class_name Wear
extends RefCounted
## Lays cracks, leaks, stains and road damage on a level's walls and streets (see README, "Worn walls
## and streets"). LevelBuilder tells it of every box. `spread` then picks places by itself, always the
## same ones, cuts each piece to the faces it lies on, and draws them all with one material. Only for show.

const SHADER := preload("res://scripts/view/wear.gdshader")
const SHEET := 2048.0
## Where each piece is in textures/wear/wear.png: x, y, width, height. As in tools/make_wear.py.
const CELLS := {
	"net": Rect2(0, 0, 1024, 1024), "road_a": Rect2(1024, 0, 256, 1024), "road_b": Rect2(1280, 0, 256, 1024), "crack": Rect2(1536, 0, 512, 1024),
	"leak_a": Rect2(0, 1024, 256, 1024), "leak_b": Rect2(256, 1024, 256, 1024), "leak_rust": Rect2(512, 1024, 256, 1024), "tyres": Rect2(768, 1024, 256, 1024),
	"oil": Rect2(1024, 1024, 512, 512), "mould": Rect2(1536, 1024, 512, 512), "hole": Rect2(1024, 1536, 512, 512), "patch": Rect2(1536, 1536, 512, 512)}
## For walls of each set of textures: leaks for each metre of their upper edge, the share of those that are
## rust, cracks for each square metre, and stains for each metre of their foot.
const WALLS := {
	"concrete": {"leaks": .42, "rust": .30, "cracks": .075, "stains": .20},
	"brick": {"leaks": .34, "rust": .15, "cracks": .024, "stains": .16},
	"plaster": {"leaks": .34, "rust": .12, "cracks": .075, "stains": .12},
	"harl": {"leaks": .42, "rust": .22, "cracks": .05, "stains": .30},
}
## For floors, what lies in a square of `STEP` metres: the share of squares that get each.
const FLOORS := {
	"asphalt": {"seam": .25, "net": .19, "patch": .11, "hole": .12, "oil": .12, "tyres": .06},
	"concrete": {"crack": .30, "net": .16, "oil": .14},
}
const STEP := 3.0
const OFF := .003  ## metres clear of the surface; bullet marks lie further out
const REGION := 24.0  ## metres; pieces further apart than this are left out of view on their own

static var _material: ShaderMaterial

var _level: Level
var _rng := RandomNumberGenerator.new()  # its own, so that the level's stays as it was
var _faces := []  ## [set, middle, right, up, half size]
var _planes := {}  ## [way it faces, centimetres out] -> faces
var _tools := {}  ## region -> SurfaceTool
var _drawn: Array[MeshInstance3D] = []


func _init(level: Level) -> void:
	_level = level
	_rng.seed = hash(level.id)


## Notes the faces of a box that are large enough to be worn.
func box(set_name: String, xf: Transform3D, size: Vector3, snowed := false) -> void:
	if not (WALLS.has(set_name) or FLOORS.has(set_name)):
		return
	for axis in 3:
		var a := (axis + 1) % 3
		var c := (axis + 2) % 3
		if minf(size[a], size[c]) < .3:
			continue
		for side: float in [-1.0, 1.0]:
			var n: Vector3 = xf.basis[axis].normalized() * side
			var at: Vector3 = xf.origin + n * size[axis] / 2
			if n.y < -.3 or snowed and n.y > .7 or not _in_sight(at, n):
				continue
			var up := c if absf(xf.basis[c].y) >= absf(xf.basis[a].y) else a
			var v: Vector3 = xf.basis[up].normalized()
			if v.y < 0:
				v = -v
			var face := [set_name, at, v.cross(n), v, Vector2(size[a + c - up], size[up]) / 2]
			_faces.append(face)
			var key := _key(n, at)
			if not _planes.has(key):
				_planes[key] = []
			_planes[key].append(face)


## Nobody sees the far side of what stands round the edge.
func _in_sight(at: Vector3, n: Vector3) -> bool:
	return absf(n.y) > .7 or not ((absf(at.x) > _level.half.x and at.x * n.x > .01) or (absf(at.z) > _level.half.y and at.z * n.z > .01))


func _key(n: Vector3, at: Vector3, further := 0) -> Array:
	return [(n * 200).round(), roundi(n.dot(at) * 100) + further]


## Picks the places and draws everything. Call once, when all is built.
func spread(amount := 1.0) -> void:
	for face: Array in _faces:
		var n: Vector3 = face[2].cross(face[3])
		if n.y > .7:
			if FLOORS.has(face[0]) and minf(face[4].x, face[4].y) > .75:
				_floor(face, amount)
		elif absf(n.y) < .3 and WALLS.has(face[0]):
			_wall(face, amount)
	_finish()


## Low graphics go without.
func show(on: bool) -> void:
	for mi in _drawn:
		mi.visible = on


## How many, when there are `mean` on average.
func _some(mean: float) -> int:
	return int(mean + _rng.randf())


func _wall(face: Array, amount: float) -> void:
	var rates: Dictionary = WALLS[face[0]]
	var h: Vector2 = face[4]
	if h.x < .25:
		return
	for i in _some(h.x * 2 * rates.leaks * amount):  # from the upper edge, which may be a sill
		var size := Vector2(_rng.randf_range(.6, 1.9), minf(_rng.randf_range(1.2, 3.8), h.y * 3))
		var kind: String = "leak_rust" if _rng.randf() < rates.rust else ["leak_a", "leak_b"][_rng.randi() % 2]
		_lay(kind, face, Vector2(_rng.randf_range(-h.x, h.x), h.y - size.y / 2), size, 0, _rng.randf_range(.55, 1.0))
	for i in _some(h.x * h.y * 4 * rates.cracks * amount):
		var at := Vector2(_rng.randf_range(-h.x, h.x), _rng.randf_range(-h.y, h.y))
		if _rng.randf() < .4:
			_lay("net", face, at, Vector2.ONE * _rng.randf_range(.9, 1.9), _rng.randf() * TAU, _rng.randf_range(.5, .8))
		else:
			var wide := _rng.randf_range(.7, 1.5)
			_lay("crack", face, at, Vector2(wide, wide * 2), _rng.randf_range(-.6, .6), _rng.randf_range(.7, 1.0))
	if h.y > .5:
		for i in _some(h.x * 2 * rates.stains * amount):
			var size := _rng.randf_range(.8, 1.9)
			_lay("mould", face, Vector2(_rng.randf_range(-h.x, h.x), -h.y + size * _rng.randf_range(.2, .6)), Vector2.ONE * size, _rng.randf_range(-.4, .4), _rng.randf_range(.5, .9))


func _floor(face: Array, amount: float) -> void:
	var h: Vector2 = face[4]
	var shares: Dictionary = FLOORS[face[0]]
	var n := (h * 2 / STEP).ceil()
	for i in int(n.x):
		for j in int(n.y):
			var at := -h + Vector2(i + _rng.randf(), j + _rng.randf()) * h * 2 / n
			var filled: float = h.x * h.y * 4 / n.x / n.y / STEP / STEP  # small floors have small squares
			var pick := _rng.randf() / amount / filled
			for kind: String in shares:
				pick -= shares[kind]
				if pick < 0:
					_damage(kind, face, at)
					break


func _damage(kind: String, face: Array, at: Vector2) -> void:
	var turn := _rng.randf() * TAU
	var strong := _rng.randf_range(.6, .95)
	match kind:
		"seam":  # a long crack, in pieces that run into each other
			for i in _rng.randi_range(1, 4):
				var size := Vector2(.95, 3.8) * _rng.randf_range(.75, 1.05)
				_lay(["road_a", "road_a", "road_b"][_rng.randi() % 3], face, at, size, turn, strong)
				at += Vector2.from_angle(turn + PI / 2) * size.y * .82
				turn += _rng.randf_range(-.16, .16)
		"net":
			_lay("net", face, at, Vector2.ONE * _rng.randf_range(1.8, 3.4), turn, strong)
		"crack":
			var wide := _rng.randf_range(1.0, 2.0)
			_lay("crack", face, at, Vector2(wide, wide * 2), turn, strong)
		"patch":  # cut along the road
			_lay("patch", face, at, Vector2(_rng.randf_range(1.0, 3.2), _rng.randf_range(.9, 1.8)), _rng.randf_range(-.04, .04), strong * .9)
		"hole":
			_lay("hole", face, at, Vector2.ONE * _rng.randf_range(.8, 1.9), turn, 1.0)
			if _rng.randf() < .6:
				_lay("net", face, at, Vector2.ONE * _rng.randf_range(1.8, 2.6), turn, .8)
		"oil":
			_lay("oil", face, at, Vector2(1, _rng.randf_range(.7, 1.0)) * _rng.randf_range(.6, 1.8), turn, strong)
		"tyres":
			turn = PI / 2 + _rng.randf_range(-.5, .5)
			var long := _rng.randf_range(4.0, 8.0)
			for side: float in [-.75, .75]:
				_lay("tyres", face, at + Vector2.from_angle(turn) * side, Vector2(.24, long), turn, strong * .8)


## One piece, `at` metres right of and above the middle of a face, cut to all faces that are level with it.
func _lay(kind: String, face: Array, at: Vector2, size: Vector2, turn: float, strong: float) -> void:
	var right: Vector3 = face[2]
	var up: Vector3 = face[3]
	var n := right.cross(up)
	var middle: Vector3 = face[1] + right * at.x + up * at.y
	if absf(middle.x) > _level.half.x + 1 or absf(middle.z) > _level.half.y + 1:
		return
	var piece := Transform2D(turn, at)
	var h := size / 2
	var cell: Rect2 = CELLS[kind].grow(-3)
	var mirrored := _rng.randf() < .5
	var back := piece.affine_inverse()
	var outline: PackedVector2Array = piece * PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
	var region := (middle / REGION).round()
	for further in [-1, 0, 1]:
		for on: Array in _planes.get(_key(n, face[1], further), []):
			var out: float = n.dot(on[1] - face[1])
			var off: Vector3 = on[1] - middle
			if absf(out) > .004 or off.length() > on[4].length() + h.length():
				continue
			var c := Vector2((on[1] - face[1]).dot(right), (on[1] - face[1]).dot(up))
			var u: Vector2 = Vector2(on[2].dot(right), on[2].dot(up)) * on[4].x
			var v: Vector2 = Vector2(on[3].dot(right), on[3].dot(up)) * on[4].y
			for part: PackedVector2Array in Geometry2D.intersect_polygons(outline, PackedVector2Array([c - u - v, c + u - v, c + u + v, c - u + v])):
				if Geometry2D.is_polygon_clockwise(part):
					part.reverse()
				var st := _tool(region)
				for i in range(1, part.size() - 1):
					for p: Vector2 in [part[0], part[i + 1], part[i]]:
						var q := back * p / size + Vector2(.5, .5)
						if mirrored:
							q.x = 1 - q.x
						st.set_color(Color(1, 1, 1, strong))
						st.set_uv((cell.position + Vector2(q.x, 1 - q.y) * cell.size) / SHEET)
						st.add_vertex(face[1] + right * p.x + up * p.y + n * (out + OFF))


func _tool(region: Vector3) -> SurfaceTool:
	var key := Vector2(region.x, region.z)
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	return _tools[key]


func _finish() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter("map", load("res://textures/wear/wear.png"))
		_material.render_priority = -2  # under bullet marks, smoke and glass
	for st: SurfaceTool in _tools.values():
		st.index()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.add_to_group("overlay")  # not part of the wall itself: bullet marks look through it
		_level.add_child(mi)
		_drawn.append(mi)
	_tools.clear()
	_faces.clear()
	_planes.clear()
