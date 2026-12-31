class_name Growth
extends Node3D
## Trees, bushes, ferns and grass (see README, "Plants"). `use` draws and makes solid what tools/plant_island.tscn planted.
## Plants stand in squares of `CELL` metres, each drawn on its own, and further away in larger ones. Every plant has a kind for near by and one for further
## away, and the one turns into the other bit by bit.
##
## What can hide someone is there at every distance and with every setting for graphics, and stops the eyes of bots
## (`Soldier.LAYER_LEAVES`), though no bullets. Grass and ferns, which come and go, are too low for that.

const CELL := 32.0
const FAR_CELL := 100.0
const PATH := "res://models/plants/%s.glb"
const SHEETS := "res://textures/plants/%s.%s"
## For each kind of plant: its sheet of pictures, its bark, how far from the eye it turns into the kind for further away,
## how far its top moves in the wind, the radius of its trunk, how high that is solid, and the part that hides
## someone behind it: [middle, half its size], or none.
const KINDS := {
	"pine_a": {"sheet": "pine", "bark": "bark", "near": 25.0, "give": 0.42, "trunk": 0.19, "crown": [Vector3(0, 10.4, 0), Vector3(2.1, 3.6, 2.1)]},
	"pine_b": {"sheet": "pine", "bark": "bark", "near": 25.0, "give": 0.38, "trunk": 0.21, "crown": [Vector3(0, 9.2, 0), Vector3(2.1, 3.4, 2.1)]},
	"pine_c": {"sheet": "pine", "bark": "bark", "near": 25.0, "give": 0.4, "trunk": 0.19, "crown": [Vector3(0, 9.4, 0), Vector3(2.1, 3.8, 2.1)]},
	"fir_a": {"sheet": "fir", "bark": "bark", "near": 25.0, "give": 0.3, "trunk": 0.2, "crown": [Vector3(0, 9.8, 0), Vector3(1.8, 4.0, 1.8)]},
	"fir_b": {"sheet": "fir", "bark": "bark", "near": 25.0, "give": 0.28, "trunk": 0.2, "crown": [Vector3(0, 8.2, 0), Vector3(1.7, 3.4, 1.7)]},
	"fir_c": {"sheet": "fir", "bark": "bark", "near": 25.0, "give": 0.28, "trunk": 0.17, "crown": [Vector3(0, 9.2, 0), Vector3(1.5, 2.5, 1.5)]},
	"fir_young": {"sheet": "fir", "bark": "bark", "near": 25.0, "give": .2, "trunk": 0.0, "crown": [Vector3(0, 1.7, 0), Vector3(1.0, 1.6, 1.0)]},
	"rowan_a": {"sheet": "rowan", "bark": "rowan_bark", "near": 27.0, "give": .3, "trunk": .15, "crown": [Vector3(0, 5.6, .4), Vector3(2.0, 1.6, 2.2)]},
	"rowan_b": {"sheet": "rowan", "bark": "rowan_bark", "near": 27.0, "give": .34, "trunk": .15, "crown": [Vector3(.8, 6.2, 0), Vector3(2.1, 1.8, 2.0)]},
	"rowan_c": {"sheet": "rowan", "bark": "rowan_bark", "near": 27.0, "give": .26, "trunk": .17, "crown": [Vector3(0, 4.7, .4), Vector3(2.1, 1.4, 2.2)]},
	"snag_a": {"sheet": "rowan", "bark": "rowan_bark", "bare": true, "near": 27.0, "give": .1, "trunk": .15},  # dead
	"snag_b": {"sheet": "rowan", "bark": "rowan_bark", "bare": true, "near": 27.0, "give": .1, "trunk": .15},
	"thorn_a": {"sheet": "thorn", "bark": "thorn_bark", "near": 30.0, "give": .12, "trunk": .26, "crown": [Vector3(.9, 2.7, 0), Vector3(1.6, .7, 1.4)]},
	"thorn_b": {"sheet": "thorn", "bark": "thorn_bark", "near": 30.0, "give": .12, "trunk": .26, "crown": [Vector3(1.0, 2.5, 0), Vector3(1.6, .6, 1.3)]},
	"bush_a": {"sheet": "bush", "bark": "bush_bark", "near": 24.0, "give": .1, "trunk": 0.0, "crown": [Vector3(0, .72, 0), Vector3(.62, .68, .62)]},
	"bush_b": {"sheet": "bush", "bark": "bush_bark", "near": 24.0, "give": .1, "trunk": 0.0, "crown": [Vector3(0, .6, 0), Vector3(.5, .56, .5)]},
	"bush_c": {"sheet": "bush", "bark": "bush_bark", "near": 24.0, "give": .08, "trunk": 0.0, "crown": [Vector3(0, .5, 0), Vector3(.45, .46, .45)]},
	"fern_a": {"sheet": "low", "near": 32.0, "give": .06, "trunk": 0.0, "alone": true, "crown": [Vector3(0, .2, 0), Vector3(.45, .19, .45)]},
	"fern_b": {"sheet": "low", "near": 32.0, "give": .06, "trunk": 0.0, "alone": true, "crown": [Vector3(0, .2, 0), Vector3(.45, .19, .45)]},
	"nettles": {"sheet": "low", "near": 32.0, "give": .08, "trunk": 0.0, "alone": true, "crown": [Vector3(0, .2, 0), Vector3(.45, .19, .45)]},
	"weeds": {"sheet": "low", "near": 26.0, "give": .05, "trunk": 0.0, "alone": true},
}
const LOOKS := {  ## of the leaves on each sheet: how bright, how loosely they hang, their fresh and dry tints
	"pine": [1.4, .012, Color(.80, .95, .72), Color(1.05, 1.02, .76)],
	"fir": [.92, .012, Color(.72, .84, .84), Color(.95, .96, .84)],
	"rowan": [1.05, .035, Color(.85, 1.0, .75), Color(1.25, 1.08, .68)],
	"thorn": [1.0, .02, Color(.80, .90, .85), Color(1.10, .98, .75)],
	"bush": [1.0, .02, Color(.85, 1.0, .75), Color(1.25, 1.10, .70)],
	"low": [1.0, .012, Color(.85, 1.0, .75), Color(1.20, 1.05, .75)],
}
const BARKS := {"bark": [Color(.72, .74, .74), .55], "rowan_bark": [Color(.9, .9, .88), .5], "thorn_bark": [Color(.62, .62, .62), .7], "bush_bark": [Color(.7, .7, .7), .2]}
const SHADE_CELL := 20.0
const SHADE := 44  ## triangles that cast the shadow of a tree's crown
const PUSHERS := 12

const SQUARE := 8.0  ## metres of grass laid out as one
const TUFTS := 640  ## in each, close by
const THIN := [[13.0, 1.0], [22.0, .55], [34.0, .28], [INF, .14]]  ## [metres away, the share of them that is drawn]
const REACH := [24.0, 34.0, 50.0]  ## metres of grass around the eye for each setting for graphics
const SHARE := [.4, .62, 1.0]  ## and how much of it
const SINGLE := [16.0, 28.0, 45.0]  ## metres from which a tree is one or two pictures instead of three
const NEARER := [.55, .80, 1.0]  ## and how much nearer trees and bushes turn into the kind for further away, which hides people just as well

static var _meshes := {}

var wind := Vector2(.86, -.5)  ## the way it blows
var strength := 1.0
var clock := 0.0

var _level: Level
var _solid: Callable  ## makes trunks solid: (place, shape)
var _leaves: StaticBody3D
var _hulls := {}  ## size -> BoxShape3D
var _mats: Array[ShaderMaterial] = []  ## those that give way to people
var _fades := []  ## [material, from how far it turns, whether that depends on the setting for graphics]
var _cache := {}
var _outlines := {}
var _shades := {}  ## square -> [places, foot of the plant, how far it gives and how high it is]
var _grass: ShaderMaterial
var _plants: Array[MultiMeshInstance3D] = []  ## those close by
var _squares: Array[MultiMeshInstance3D] = []
var _beds: Array[MultiMesh] = []
var _corner := Vector2i(1 << 20, 0)
var _quality := 1
var _bushes := {}  ## square of 2 m -> [middle, radius] of each that rustles
var _shown: Node3D  ## while everything is drawn once behind the cover
var _blasts := []  ## [where, how far around, when]


## `solid` is called with a place and a shape for each trunk.
func _init(level: Level, solid: Callable) -> void:
	_level = level
	_solid = solid
	name = "Growth"
	level.add_child(self)
	_leaves = StaticBody3D.new()
	_leaves.name = "Leaves"
	_leaves.collision_layer = Soldier.LAYER_LEAVES
	_leaves.collision_mask = 0


static func shape(kind: String) -> Mesh:
	if not _meshes.has(kind):
		var scene: Node = (load(PATH % kind) as PackedScene).instantiate()
		_meshes[kind] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[kind]


## Draws all that `plants` says grows, and makes it solid.
func use(plants: IslandPlants) -> void:
	for group: Array in plants.near:
		_near_by(group[0], group[1])
	for group: Array in plants.far:
		_further(group[0], group[1])
	_finish_shade()
	add_child(_leaves)  # only now: a body in the world is made anew for every shape that it gets


## Something else that bots can't see through. Only before `use`.
func hide_behind(at: Vector3, turn: Basis, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape_ := CollisionShape3D.new()
	shape_.shape = box
	shape_.transform = Transform3D(turn, at)
	_leaves.add_child(shape_)


## The plants of one kind in one square, close by.
func _near_by(kind: String, places: PackedFloat32Array) -> void:
	var about: Dictionary = KINDS[kind]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _dressed(kind)
	many.instance_count = places.size() / 12
	many.buffer = places
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.set_meta("prop", "plant")
	node.name = "Plants"
	node.lod_bias = 100.0
	var box := many.get_aabb()
	node.set_meta("around", Vector2(box.size.x, box.size.z).length() / 2 + 4.0)
	node.set_meta("near", about.near * 1.22)
	node.set_meta("low", about.sheet == "low")
	node.visibility_range_end = node.get_meta("near") + node.get_meta("around")
	_plants.append(node)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if about.trunk <= 0.0:  # no bullet marks on leaves
		node.add_to_group("overlay")
	add_child(node)
	for i in many.instance_count:
		var xf := IslandPlants.read(places, i * 12)
		_make_solid(about, xf)
		if not about.get("alone", false):
			_cast(kind, xf)


func _make_solid(about: Dictionary, xf: Transform3D) -> void:
	var s := xf.basis.get_scale().y
	if about.trunk > 0:
		var trunk := CylinderShape3D.new()
		trunk.radius = about.trunk * s
		trunk.height = 4.0
		_solid.call(Transform3D(Basis.IDENTITY, xf.origin + Vector3.UP * 1.9), trunk)
	if not about.has("crown"):
		return
	if about.trunk <= 0.0:
		var r: float = about.crown[1].x * s + .25
		for x in range(floori((xf.origin.x - r) / 2), floori((xf.origin.x + r) / 2) + 1):
			for z in range(floori((xf.origin.z - r) / 2), floori((xf.origin.z + r) / 2) + 1):
				_bushes.get_or_add(Vector2i(x, z), []).append([xf.origin, r])
	# A box within the round shape. There are many thousands, so they are not nodes, and those of about one size share theirs.
	var size: Vector3 = (about.crown[1] * snappedf(s, .05) * 2 * Vector3(.8, .95, .8)).snappedf(.001)
	if not _hulls.has(size):
		_hulls[size] = BoxShape3D.new()
		_hulls[size].size = size
	PhysicsServer3D.body_add_shape(_leaves.get_rid(), _hulls[size].get_rid(), Transform3D(xf.basis.orthonormalized(), xf * about.crown[0]))


## All plants whose pictures are on one sheet, in one larger square, as they look from further away.
func _further(sheet: String, places: PackedFloat32Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _far_mesh(sheet)
	many.instance_count = places.size() / 16
	many.buffer = places
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.set_meta("prop", "plants")
	node.name = "FarPlants"
	node.lod_bias = 100.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("overlay")
	add_child(node)


## The kinds on a sheet that have a look for further away, in the order that `_far_mesh` numbers them.
static func far_kinds(sheet: String) -> Array:
	return KINDS.keys().filter(func(k: String) -> bool: return KINDS[k].sheet == sheet and not KINDS[k].get("alone", false))


## The four numbers that go with each place in `IslandPlants.far`: which of the kinds it is, where it begins to be
## drawn, and how far it gives.
static func far_numbers(kind: String) -> Color:
	return Color(far_kinds(KINDS[kind].sheet).find(kind), KINDS[kind].near, KINDS[kind].give, 0)


## The far looks of all kinds on a sheet in one mesh, each corner marked with the number of its kind. The shader drops
## all but one of them, so that a wood of many kinds is drawn in one go: they are a dozen triangles each.
func _far_mesh(sheet: String) -> Mesh:
	var key := [sheet, "far"]
	if _cache.has(key):
		return _cache[key]
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	all[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	all[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	all[Mesh.ARRAY_COLOR] = PackedColorArray()
	all[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	all[Mesh.ARRAY_INDEX] = PackedInt32Array()
	var kinds := far_kinds(sheet)
	for n in kinds.size():
		var from := shape(kinds[n] + "_far").surface_get_arrays(0)
		var first: int = all[Mesh.ARRAY_VERTEX].size()
		for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
			all[part].append_array(from[part])
		var mark := PackedVector2Array()
		mark.resize(from[Mesh.ARRAY_VERTEX].size())
		mark.fill(Vector2(n + .95, float(KINDS[kinds[n]].trunk > 0.0)))
		var at: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = from[Mesh.ARRAY_INDEX]
		for t in range(0, order.size(), 3):  # which way each upright picture faces, for the shader to leave out those seen from the side
			var out := (at[order[t + 1]] - at[order[t]]).cross(at[order[t + 2]] - at[order[t]]).normalized()
			if absf(out.y) < .3:
				for k in 3:
					mark[order[t + k]].x = n + fposmod(atan2(out.z, out.x), PI) / PI * .9
		all[Mesh.ARRAY_TEX_UV2].append_array(mark)
		for i: int in from[Mesh.ARRAY_INDEX]:
			all[Mesh.ARRAY_INDEX].append(first + i)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	mesh.surface_set_material(0, _leafy({"sheet": sheet, "near": 0.0, "give": 0.0, "trunk": KINDS[kinds[0]].trunk}, true))
	_cache[key] = mesh
	return mesh


## What casts the shadow of a plant: a few whole triangles in the places of its leaves, and a plain trunk. Leaves with
## holes cut out of them are far dearer to draw in a shadow. All plants of a small square share one mesh, so that
## little is drawn for the shadows close by. [places, how far each gives and flutters]
func _outline(kind: String) -> Array:
	if _outlines.has(kind):
		return _outlines[kind]
	var about: Dictionary = KINDS[kind]
	var from: Mesh = shape(kind)
	var leaves := from.surface_get_arrays(from.get_surface_count() - 1)
	var share := .35 if about.get("bare", false) else 1.0  # twigs give less shade
	var at: PackedVector3Array = leaves[Mesh.ARRAY_VERTEX]
	var bend: PackedColorArray = leaves[Mesh.ARRAY_COLOR]
	var by: PackedInt32Array = leaves[Mesh.ARRAY_INDEX]
	var many := by.size() / 3
	var every := maxf(1.0, many / float(SHADE if about.trunk > 0.0 else SHADE / 2))
	var wide := clampf(sqrt(every * .2), .5, 1.2) * share  # as much shade in all as the leaves give
	var places := PackedVector3Array()
	var gives := PackedFloat32Array()
	var k := 0.0
	while int(k) < many:
		var t := int(k) * 3
		var middle := (at[by[t]] + at[by[t + 1]] + at[by[t + 2]]) / 3
		for j in 3:
			places.append(middle + (at[by[t + j]] - middle) * wide)
			gives.append(about.give * bend[by[t + j]].g)
		k += every
	if about.trunk > 0.0:
		var top: float = about.crown[0].y if about.has("crown") else 4.0
		for i in 4:
			var a: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2) * about.trunk * .6  # well inside the bark, or it would show on it
			var b: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * PI / 2) * about.trunk * .6
			for v: Vector3 in [a, b, Vector3.UP * top]:
				places.append(v)
				gives.append(about.give * v.y / top)
	var moves := PackedVector2Array()
	for i in places.size():
		moves.append(Vector2(gives[i], places[i].y))
	_outlines[kind] = [places, moves]
	return _outlines[kind]


func _cast(kind: String, xf: Transform3D) -> void:
	var key := Vector2i((Vector2(xf.origin.x, xf.origin.z) / SHADE_CELL).floor())
	if not _shades.has(key):
		_shades[key] = [PackedVector3Array(), PackedVector2Array(), PackedVector2Array()]
	var outline := _outline(kind)
	var roots := PackedVector2Array()
	roots.resize(outline[0].size())
	roots.fill(Vector2(xf.origin.x, xf.origin.z))
	_shades[key][0].append_array(xf * outline[0])
	_shades[key][1].append_array(roots)
	_shades[key][2].append_array(Transform2D.IDENTITY.scaled(Vector2(1, xf.basis.y.length())) * outline[1])


func _finish_shade() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/shade.gdshader")
	for all: Array in _shades.values():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = all[0]
		arrays[Mesh.ARRAY_TEX_UV] = all[1]
		arrays[Mesh.ARRAY_TEX_UV2] = all[2]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, m)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.name = "Shade"
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		node.add_to_group("overlay")
		add_child(node)
	_shades.clear()


func _dressed(kind: String) -> Mesh:
	if _cache.has(kind):
		return _cache[kind]
	var about: Dictionary = KINDS[kind]
	var mesh: Mesh = shape(kind).duplicate()
	var n := mesh.get_surface_count()
	if n > 1 or about.get("bare", false):
		mesh.surface_set_material(0, _bark(about))
	if not about.get("bare", false):
		mesh.surface_set_material(n - 1, _leafy(about, false))
	_cache[kind] = mesh
	return mesh


func _leafy(about: Dictionary, further: bool) -> ShaderMaterial:
	var key := ["leaves", about.sheet, about.near, about.give, further]
	if _cache.has(key):
		return _cache[key]
	var look: Array = LOOKS[about.sheet]
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/plant_far.gdshader") if further else preload("res://scripts/view/plant.gdshader")
	m.set_shader_parameter("sheet", load(SHEETS % [about.sheet, "png"]))
	_fades.append([m, 1.0 if further else about.near, about.sheet != "low"])
	m.set_shader_parameter("fade", Vector2(1.0, 1.2) * _fades[-1][1])
	m.set_shader_parameter("give", about.give)
	m.set_shader_parameter("apart", .35 if about.sheet in ["pine", "fir"] else .12)
	m.set_shader_parameter("airy", float(about.trunk > 0.0))
	m.set_shader_parameter("loose", look[1])
	m.set_shader_parameter("bright", look[0])
	m.set_shader_parameter("fresh", _tint(look[2]))
	m.set_shader_parameter("dry", _tint(look[3]))
	if about.trunk <= 0.0 and not further:
		_mats.append(m)
	_cache[key] = m
	return m


static func _tint(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _bark(about: Dictionary) -> ShaderMaterial:
	var bare: bool = about.get("bare", false)
	var key := ["bark", about.bark, about.near, about.give, bare]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/bark.gdshader")
	m.set_shader_parameter("colour_map", load(SHEETS % [about.bark + "_colour", "jpg"]))
	m.set_shader_parameter("normal_map", load(SHEETS % [about.bark + "_normal", "jpg"]))
	_fades.append([m, about.near, true])
	m.set_shader_parameter("fade", Vector2(1.0, 1.2) * about.near)
	m.set_shader_parameter("give", about.give)
	m.set_shader_parameter("tint", _tint(BARKS[about.bark][0] if not bare else Color(1.25, 1.22, 1.16)))
	m.set_shader_parameter("mossy", BARKS[about.bark][1] if not bare else .15)
	m.set_meta("made_of", "wood")
	_cache[key] = m
	return m


# --- Grass --------------------------------------------------------------------

## Grass wherever `cover` says it grows.
func sow(land: IslandGround, map: Texture2D, cover: IslandCover) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/grass.gdshader")
	m.set_shader_parameter("sheet", load(SHEETS % ["low", "png"]))
	var high := Image.create_from_data(IslandGround.N, IslandGround.N, false, Image.FORMAT_RF, land.heights.to_byte_array())
	m.set_shader_parameter("heights", ImageTexture.create_from_image(high))
	m.set_shader_parameter("map", map)
	m.set_shader_parameter("cover", cover.texture)
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("across", IslandGround.HALF * 2)
	m.set_shader_parameter("step_", IslandGround.STEP)
	_grass = m
	_mats.append(m)
	var mesh: Mesh = shape("grass_meadow").duplicate()
	mesh.surface_set_material(0, m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var places: Array[Transform3D] = []
	for i in TUFTS:
		places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf() * SQUARE, 0, rng.randf() * SQUARE)))
	for thin: Array in THIN:
		var bed := MultiMesh.new()
		bed.transform_format = MultiMesh.TRANSFORM_3D
		bed.mesh = mesh
		bed.instance_count = int(TUFTS * thin[1])
		for i in bed.instance_count:
			bed.set_instance_transform(i, places[i])
		_beds.append(bed)
	scale_to(1)


## For a setting for graphics: 0 to 2.
func scale_to(quality: int) -> void:
	_quality = quality
	for f: Array in _fades:
		f[0].set_shader_parameter("fade", Vector2(1.0, 1.2) * f[1] * (NEARER[quality] if f[2] else 1.0))
		f[0].set_shader_parameter("single", SINGLE[quality])
	for node in _plants:
		node.visibility_range_end = node.get_meta("near") * (NEARER[quality] if not node.get_meta("low", false) else 1.0) + node.get_meta("around")
	if _grass == null:
		return
	for s in _squares:
		s.queue_free()
	_squares.clear()
	_corner = Vector2i(1 << 20, 0)
	_grass.set_shader_parameter("reach", REACH[quality])
	for i in _beds.size():
		_beds[i].visible_instance_count = int(_beds[i].instance_count * SHARE[quality])
	var n := ceili(REACH[quality] / SQUARE) * 2 + 1
	for i in n * n:
		var node := MultiMeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_to_group("overlay")
		node.name = "Grass"
		add_child(node)
		_squares.append(node)


func _lay_grass(at: Vector2) -> void:
	var here := Vector2i((at / SQUARE).floor())
	var n := int(sqrt(_squares.size()))
	if here != _corner:
		_corner = here
		var land: IslandGround = _level.land
		for i in _squares.size():
			var k := here + Vector2i(i % n - n / 2, i / n - n / 2)
			var from := Vector2(k) * SQUARE
			var node := _squares[i]
			var middle := from + Vector2.ONE * SQUARE / 2
			node.visible = land.shore(middle) > -4.0
			if not node.visible:
				continue
			node.position = Vector3(from.x, 0, from.y)
			var low := INF
			var high := -INF
			for c: Vector2 in [Vector2.ZERO, Vector2(SQUARE, 0), Vector2(0, SQUARE), Vector2.ONE * SQUARE, Vector2.ONE * SQUARE / 2]:
				var y := land.height(from + c)
				low = minf(low, y)
				high = maxf(high, y)
			node.custom_aabb = AABB(Vector3(-.6, low - 1.0, -.6), Vector3(SQUARE + 1.2, high - low + 2.0, SQUARE + 1.2))
	for i in _squares.size():
		var node := _squares[i]
		if node.visible:
			var from := Vector2(node.position.x, node.position.z)
			var far := at.distance_to(at.clamp(from, from + Vector2.ONE * SQUARE))
			for k in THIN.size():
				if far < THIN[k][0]:
					if node.multimesh != _beds[k]:
						node.multimesh = _beds[k]
					break


# --- Wind, and who pushes plants aside ------------------------------------------

## How hard the wind blows there, 0 to 1. The same sum as in growth.gdshaderinc.
func gust(at: Vector2) -> float:
	var along := at.dot(wind)
	var beside := at.dot(Vector2(-wind.y, wind.x))
	var wave := .5 + .5 * sin(along * .045 - clock * .6 + 1.7 * sin(beside * .03 + clock * .13))
	return strength * lerpf(.3, 1.0, wave * wave)


## Whether someone standing there is in a bush.
func brushes(feet: Vector3) -> bool:
	for b: Array in _bushes.get(Vector2i(floori(feet.x / 2), floori(feet.z / 2)), []):
		if Vector2(feet.x - b[0].x, feet.z - b[0].z).length() < b[1] and absf(feet.y - b[0].y) < 1.5:
			return true
	return false


## Draws one of each kind at a place in view, so that nothing is prepared in a fight.
func rehearse(at: Vector3) -> void:
	if _shown:
		return
	_shown = Node3D.new()
	add_child(_shown)
	_shown.global_position = at
	for key: Variant in _cache:
		if _cache[key] is Mesh:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = _cache[key]
			many.instance_count = 1
			many.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * .3), Vector3.DOWN))
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			_shown.add_child(node)


func rehearsed() -> void:
	if _shown:
		_shown.queue_free()
		_shown = null


## A blast lays the plants round it down for a moment.
func blow(at: Vector3, reach: float) -> void:
	_blasts.append([at, reach, clock])
	if _blasts.size() > 4:
		_blasts.pop_front()


func _process(delta: float) -> void:
	clock = fmod(clock + delta, 7200.0)
	RenderingServer.global_shader_parameter_set("gusts", Vector4(wind.x, wind.y, strength, clock))
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	RenderingServer.global_shader_parameter_set("eye", at)
	if _grass:
		_lay_grass(Vector2(at.x, at.z))
	_push(at)


func _push(eye: Vector3) -> void:
	var near := []
	for n: Node3D in get_tree().get_nodes_in_group("pushes"):
		if not n.is_visible_in_tree():
			continue
		var p := n.global_position
		var far := p.distance_squared_to(eye)
		if far < 60.0 * 60.0:
			near.append([far, Vector4(p.x, p.z, p.y, n.get_meta("pushes", .8))])
	for n: Node3D in get_tree().get_nodes_in_group("washes"):  # helicopters: the closer to the ground, the harder
		var p := n.global_position
		var land: IslandGround = _level.land
		var floor_ := land.height(Vector2(p.x, p.z))
		var low := 1.0 - (p.y - floor_) / 28.0
		if n.is_visible_in_tree() and low > 0.0 and Vector2(p.x - eye.x, p.z - eye.z).length() < 90.0:
			near.append([1.0, Vector4(p.x, p.z, floor_, 13.0 * low * (.85 + .15 * sin(clock * 9.0)))])
	for b: Array in _blasts:
		var age: float = clock - b[2]
		if age >= 0.0 and age < 1.2:
			near.append([0.0, Vector4(b[0].x, b[0].z, b[0].y, b[1] * sin(PI * sqrt(age / 1.2)))])
	near.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	var spots: Array[Vector4] = []
	for i in mini(near.size(), PUSHERS):
		spots.append(near[i][1])
	for m in _mats:
		m.set_shader_parameter("pushing", spots.size())
		if spots:
			m.set_shader_parameter("pushers", spots)
