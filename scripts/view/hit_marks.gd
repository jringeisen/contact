class_name HitMarks
extends MultiMeshInstance3D
## Bullet holes and scorches, on whatever is drawn where they are. All of them together are one
## thing to draw. When there are enough, the oldest go. The sheet of pictures is made by
## tools/make_hit_marks.py.

const HOLES := 400  ## bullet holes at once
const SCORCHES := 12
const GRID := 8  ## a scorch is this many pieces across, so that it stops at edges and bends with the ground
const PIECES := GRID * GRID
const OFF := .006  ## metres clear of the surface. The wear on walls lies between.
const REACH := .45  ## how far what is drawn may be from what is solid
const CROWDED := 48  ## a new hole takes the place of one that it would cover, among this many of the last

## The row of the sheet for each kind of surface, how wide a picture of it is in metres, and
## the colour of what is broken out and of the dust.
const LOOKS := {
	"concrete": [0, .19, Color(.74, .72, .68), Color(.62, .60, .56, .75)],
	"floor": [0, .17, Color(.72, .70, .67), Color(.62, .60, .56, .75)],
	"plaster": [0, .25, Color(.98, .88, .73), Color(.74, .66, .53, .85)],
	"brick": [0, .19, Color(.62, .42, .33), Color(.56, .37, .28, .75)],
	"asphalt": [0, .17, Color(.60, .59, .58), Color(.36, .35, .34, .7)],
	"rock": [0, .20, Color(.70, .62, .52), Color(.60, .53, .44, .75)],
	"metal": [1, .17, Color.WHITE, Color(.35, .35, .35, .4)],
	"wood": [2, .16, Color(.68, .66, .64), Color(.45, .34, .22, .7)],
	"gravel": [3, .24, Color(.56, .52, .47), Color(.42, .37, .30, .8)],
	"sand": [3, .26, Color(1.0, .83, .60), Color(.64, .52, .37, .85)],
	"snow": [3, .22, Color(1.0, 1.0, 1.0), Color(.86, .89, .94, .85)],
	"slush": [3, .24, Color(.90, .90, .90), Color(.74, .75, .76, .85)],
	"harl": [0, .24, Color(.86, .84, .78), Color(.70, .67, .60, .8)],
	"paper": [0, .24, Color(.98, .92, .82), Color(.74, .68, .58, .85)],
	"slate": [0, .17, Color(.55, .58, .62), Color(.40, .42, .45, .7)],
	"boards": [2, .16, Color(.68, .66, .64), Color(.40, .33, .26, .7)],
	"peeling": [2, .16, Color(.68, .66, .64), Color(.45, .34, .22, .7)],
	"stones": [0, .20, Color(.70, .66, .60), Color(.56, .52, .46, .75)],
	"glass": [4, .34, Color.WHITE, Color(.80, .84, .86, .4)],
	"fabric": [5, .17, Color.WHITE, Color(.50, .43, .32, .7)],
}
## For photographed objects, which do not say what they are made of: by the kind of the solid.
const BY_KIND := {"hard": "concrete", "metal": "metal", "wood": "wood", "dirt": "fabric", "snow": "snow"}
## The four ways a wall can end within a piece of a scorch: the two corners off it, the two
## across from them, along x or y, and which way.
const ENDS := [[0, 1, 2, 3, 1, 1.0], [2, 3, 0, 1, 1, -1.0], [0, 2, 1, 3, 0, -1.0], [1, 3, 0, 2, 0, 1.0]]
const SOFT := ["gravel", "sand", "snow", "slush"]

static var _shaders := {}

var _drawn: DrawnSurfaces
var _next := 0
var _scorch := 0
var _holes: PackedVector3Array = []  ## where each hole is; INF for none
var _burnt := []  ## [middle, normal] of each scorch
var _waiting := []  ## scorches still to be laid, one after another
var _burning := false
var _round := 0  ## goes up with each `clear`, so that a scorch half worked out is dropped
var _last := Transform3D()  ## what was drawn last, for the tests


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = HOLES + SCORCHES * PIECES  # scorches first, so that holes lie over them
	multimesh.custom_aabb = AABB(Vector3.ONE * -400, Vector3.ONE * 800)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	clear()


## Before the first mark: the level they are in.
func use(level: Level) -> void:
	_drawn = DrawnSurfaces.of(level)
	var plain := "ROOMS" if level.scanned.rooms else "" if level.scanned.known() else "PLAIN_LIGHT"
	if not _shaders.has(plain):
		var s := Shader.new()
		s.code = "shader_type spatial;\n%s#include \"res://scripts/view/hit_marks.gdshaderinc\"\n" % ("#define %s\n" % plain if plain else "")
		_shaders[plain] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[plain]
	m.render_priority = -1  # over the wear on walls, under smoke and dust
	m.set_shader_parameter("colour_map", load("res://textures/hit_marks_colour.png"))
	m.set_shader_parameter("shape_map", load("res://textures/hit_marks_shape.png"))
	level.scanned.light(m)
	material_override = m


func clear() -> void:
	_holes.resize(HOLES)
	_holes.fill(Vector3.INF)
	_burnt.clear()
	_burnt.resize(SCORCHES)
	_waiting.clear()
	_burning = false
	_round += 1
	_next = 0
	_scorch = 0
	for i in multimesh.instance_count:
		_hide(i)


func _hide(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


## A hole where a bullet struck something solid of this `kind`. Returns what was struck, a key of LOOKS.
func hole(point: Vector3, normal: Vector3, kind: String) -> String:
	var by_kind: String = BY_KIND.get(kind, "concrete")
	var hit := _drawn.meet(point + normal * REACH, point - normal * REACH) if _drawn else {}
	if hit.is_empty():
		return by_kind
	var what := _what(hit.made_of, by_kind)
	var look: Array = LOOKS[what]
	var n: Vector3 = hit.normal
	var wide: float = look[1] * randf_range(.85, 1.2)
	var turn := randf() * TAU
	if what == "wood":  # along the grain, which goes up walls, and mostly along the boards of crates
		turn = randf_range(-.06, .06) + (PI if randf() < .5 else 0.0) + (PI / 2 if hit.made_of == "" else 0.0)
	var flat := _facing(n) * Basis(Vector3.BACK, turn)
	wide *= _room(hit.position, flat, wide * .32)
	var i := _place_for(hit.position, wide * .16)
	_holes[i] = hit.position
	_put(SCORCHES * PIECES + i, Transform3D(flat.scaled_local(Vector3(wide, wide, 1)), hit.position + n * OFF),
			Vector2(randi() % 4 * .25, look[0] * .125), Vector2(.25, .125), look[2])
	return what


func _what(made_of: String, by_kind: String) -> String:
	if made_of == "paint":
		return "metal"
	return made_of if LOOKS.has(made_of) else by_kind


## x to the right, y up and z out of the surface.
static func _facing(n: Vector3) -> Basis:
	var right := (Vector3.UP if absf(n.y) < .9 else Vector3.BACK).cross(n).normalized()
	return Basis(right, n.cross(right), n)


## How much of its size a hole may have so that it does not stick out over an edge.
func _room(at: Vector3, flat: Basis, reach: float) -> float:
	for part: float in [1.0, .55]:
		var fits := true
		for corner: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
			var p := at + (flat.x * corner.x + flat.y * corner.y) * reach * part
			if _drawn.meet(p + flat.z * .02, p - flat.z * .025).is_empty():
				fits = false
				break
		if fits:
			return part
	return .35


## A free place, that of a hole this close by, or that of the oldest.
func _place_for(at: Vector3, close: float) -> int:
	for k in range(1, CROWDED + 1):
		var i := posmod(_next - k, HOLES)
		if _holes[i].distance_squared_to(at) < close * close:
			return i
	var free := _next
	_next = (_next + 1) % HOLES
	return free


func _put(i: int, xf: Transform3D, corner: Vector2, part: Vector2, tint: Color) -> void:
	_last = xf
	multimesh.set_instance_transform(i, xf)
	multimesh.set_instance_custom_data(i, Color(corner.x, corner.y, part.x, part.y))
	multimesh.set_instance_color(i, tint.srgb_to_linear())


## What a blast at `at` burns: the ground under it, and up to two walls beside it.
func scorch(at: Vector3, size: float) -> void:
	if _drawn == null:
		return
	at += Vector3.UP * .12
	var near := []
	for way: Vector3 in [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
		var reach := (.8 if way == Vector3.DOWN else 1.3) * size
		var hit := _drawn.meet(at, at + way * reach)
		if hit and hit.made_of in ["", "fabric"]:
			continue  # crates, sandbags and the like are too uneven to lay one on
		if hit and hit.normal.dot(-way) > .5:
			near.append([at.distance_to(hit.position) / reach * (.1 if way == Vector3.DOWN else 1.0), hit])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row: Array in near.slice(0, 3):
		_waiting.append([at, row[1], 2.9 * size * randf_range(.9, 1.1) * (1.0 - .5 * row[0])])


func _process(_delta: float) -> void:
	if _waiting and not _burning:
		_burn.callv(_waiting.pop_front())


## Looks for the ground a row at a time, one each frame, as it would hold one frame up too long.
func _burn(blast: Vector3, hit: Dictionary, wide: float) -> void:
	var n: Vector3 = hit.normal
	var during := _round
	_burning = true
	var k := _scorch
	for i in SCORCHES:  # one on top of another would only get blacker
		if _burnt[i] and _burnt[i][0].distance_to(hit.position) < wide * .3 and _burnt[i][1].dot(n) > .9:
			k = i
	if k == _scorch:
		_scorch = (_scorch + 1) % SCORCHES
	_burnt[k] = [hit.position, n]
	var flat := _facing(n) * Basis(Vector3.BACK, randf() * TAU if absf(n.y) > .7 else randi() % 4 * PI / 2)  # upright on walls, along their edges
	var space := get_world_3d().direct_space_state
	var corners := []  # where the corner of each piece lies, or null
	for j in GRID + 1:
		for i in GRID + 1:
			var p: Vector3 = hit.position + (flat.x * (i / float(GRID) - .5) + flat.y * (.5 - j / float(GRID))) * wide
			var on := _drawn.meet(p + n * .3, p - n * .3)
			# Something stands there, or in the way: the ground goes on as it was, and is hidden behind it.
			var open: bool = space.intersect_ray(PhysicsRayQueryParameters3D.create(blast, (on.position if on else p) + n * .06, Soldier.LAYER_WORLD)).is_empty()
			var clear: bool = on and open and on.normal.dot(n) > .9
			corners.append([(on.position if clear else p), clear] if on or not open else null)
		await get_tree().process_frame
		if _round != during:
			return
	_burning = false
	var soft: bool = hit.made_of in SOFT
	for j in GRID:
		for i in GRID:
			var slot := k * PIECES + j * GRID + i
			if Vector2(i - (GRID - 1) / 2.0, j - (GRID - 1) / 2.0).length() > GRID * .53:
				_hide(slot)  # nothing is burnt in the corners of the picture
				continue
			var four := [corners[j * (GRID + 1) + i], corners[j * (GRID + 1) + i + 1], corners[(j + 1) * (GRID + 1) + i], corners[(j + 1) * (GRID + 1) + i + 1]]
			var from := Vector2.ZERO  # the part of the piece that is drawn, if the wall ends in it
			var size := Vector2.ONE
			if four.count(null) == 2:
				for side: Array in ENDS:
					if four[side[0]] == null and four[side[1]] == null:
						var axis: int = side[4]
						var step: Vector3 = (flat.y if axis else flat.x) * wide / GRID * side[5]
						var part := _until((four[side[2]][0] + four[side[3]][0]) / 2, step, n)
						four[side[0]] = [four[side[2]][0] + step * part, true]
						four[side[1]] = [four[side[3]][0] + step * part, true]
						size[axis] = part
						from[axis] = 1.0 - part if side[0] == 0 else 0.0
						break
			if null in four or not four.any(func(c: Array) -> bool: return c[1]):
				_hide(slot)
				continue
			var at := four.map(func(c: Array) -> Vector3: return c[0])
			var right: Vector3 = (at[1] - at[0] + at[3] - at[2]) / 2
			var up: Vector3 = (at[0] - at[2] + at[1] - at[3]) / 2
			var out := right.cross(up).normalized()
			if out.dot(n) < .97:  # a step or a kerb between them: stay on the lower side
				var low: float = at.map(func(c: Vector3) -> float: return c.dot(n)).min()
				at = at.map(func(c: Vector3) -> Vector3: return c + n * (low - c.dot(n)))
				right = at[1] - at[0]
				up = at[0] - at[2]
				out = n
			_put(slot, Transform3D(Basis(right, up, out), (at[0] + at[1] + at[2] + at[3]) / 4 + out * OFF),
					Vector2((.5 if soft else 0.0) + (i + from.x) * .5 / GRID, .75 + (j + from.y) * .25 / GRID), size * Vector2(.5, .25) / GRID, Color.WHITE)


## How far along `step` from `at` the wall goes on, from 0 to 1.
func _until(at: Vector3, step: Vector3, n: Vector3) -> float:
	var low := 0.0
	var high := 1.0
	for i in 5:
		var mid := (low + high) / 2
		if _drawn.meet(at + step * mid + n * .05, at + step * mid - n * .05):
			low = mid
		else:
			high = mid
	return maxf(low, .01)


## Draws one of each in the air, so that nothing is prepared in a fight.
func rehearse(at: Vector3) -> void:
	_put(0, Transform3D(Basis.IDENTITY, at), Vector2.ZERO, Vector2(.25, .125), Color.WHITE)
