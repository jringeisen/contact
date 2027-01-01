class_name GearView
extends RefCounted
## Puts bought gear on a SoldierBody. Covers and masks are cut out of the soldier's own model
## and laid a few millimetres over it, on the same skeleton, so they fit any soldier and move
## with him. Patches are small plates on the upper arms.

## Where the helmet and the lower face are on each model, as modelled standing: heights, and
## for the face how far back it goes. `front` leaves out what is further forward (goggles). `skip` leaves out what is as dark as that (a microphone).
const CUTS := {
	"paratrooper": {"helmet": {"surface": 0, "low": 1.668, "high": 9.0}, "face": {"surface": 1, "low": 1.500, "high": 1.628, "back": .02, "skip": .16}},
	"spetsnaz": {"helmet": {"surface": 0, "low": 1.70, "high": 9.0}, "face": {"surface": 0, "low": 1.475, "high": 1.625, "back": .02}},
	"operator_us": {"helmet": {"surface": 0, "low": 1.712, "high": 9.0, "front": -.165}, "face": {"surface": 0, "low": 1.545, "high": 1.640, "back": -.03}},
	"operator_russia": {"helmet": {"surface": 0, "low": 1.722, "high": 9.0, "front": -.165}, "face": {"surface": 0, "low": 1.565, "high": 1.655, "back": -.03}},
}
const OFF := {"helmet": .004, "face": .005}
const TILE := .22  ## metres a pattern covers on a helmet
const FACE_WIDE := .135  ## metres a mask's print covers from side to side
const FACE_LEAST := .03  ## a piece of a mask goes this far to both sides
const PATCH_SIZE := .062

static var _meshes := {}
static var _looks := {}


## Dresses a body in {kind: id}. Gives back what was added, to be freed when that changes.
static func dress(body: SoldierBody, gear: Dictionary) -> Array[Node]:
	var out: Array[Node] = []
	for hand in body.hands:
		hand.wear(gear.get("gloves", ""))
	for kind: String in ["helmet", "face"]:
		if gear.has(kind):
			var on := MeshInstance3D.new()
			on.mesh = _shell(body, kind)
			on.material_override = _look(gear[kind])
			on.custom_aabb = body.mesh.custom_aabb
			body.mesh.get_parent().add_child(on)
			on.skin = body.mesh.skin
			on.skeleton = body.mesh.skeleton
			out.append(on)
	if gear.has("patch"):
		for i in 2:
			out.append(_patch(body, i, _look(gear.patch)))
	return out


## Dresses a soldier of each side and loads the look of everything there is to buy, or the first one to turn up in a fight
## would hold up the picture: a cover is cut out of the soldier's model the first time.
static func rehearse(into: Node3D, sides: Array) -> void:
	for side: String in sides:
		var all := {}
		for row: Dictionary in Shop.table().gear:
			all[row.kind] = row.id
			if row.kind != "gloves":
				_look(row.id)
		var body := SoldierBody.new(side)
		into.add_child(body)
		body.wear(all)


static func _look(id: String) -> StandardMaterial3D:
	if not _looks.has(id):
		var row := Shop.gear(id)
		var m := StandardMaterial3D.new()
		if row.has("pattern") or row.has("print"):
			m.albedo_texture = load(Materials.PATTERNS % row.get("pattern", row.get("print")))
		else:
			m.albedo_color = Color(row.color)
		m.normal_enabled = true
		m.normal_texture = load("res://textures/fabric_normal.png")
		m.normal_scale = .6
		m.roughness = .95
		m.metallic_specular = .3
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_looks[id] = m
	return _looks[id]


## The part of the model that a cover or mask goes over, moved out a little.
static func _shell(body: SoldierBody, kind: String) -> ArrayMesh:
	var key := body.model + kind
	if _meshes.has(key):
		return _meshes[key]
	var cut: Dictionary = CUTS[body.model][kind]
	var from := body.mesh.mesh.surface_get_arrays(cut.surface)
	var at: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = from[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = from[Mesh.ARRAY_WEIGHTS]
	var colors: Variant = from[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = from[Mesh.ARRAY_INDEX]
	var per := bones.size() / at.size()
	var head := body.bone_in_skin("head")
	var takes := PackedByteArray()
	takes.resize(at.size())
	var out := {}  ## place -> the sum of the normals there, so that hard edges do not come apart
	for i in at.size():
		var p := at[i]
		if p.y < cut.low - .02 or p.y > cut.high + .02:
			continue
		var share := 0.0
		for k in per:
			if bones[i * per + k] == head:
				share += weights[i * per + k]
		if share < .5 or p.z > cut.get("back", 9.0) or p.z < cut.get("front", -9.0):
			continue
		if colors != null and cut.has("skip") and colors[i].get_luminance() < cut.skip:
			continue
		takes[i] = 1 if p.y >= cut.low and p.y <= cut.high else 2
		var spot := p.snapped(Vector3.ONE * .0005)
		out[spot] = out.get(spot, Vector3.ZERO) + normals[i]
	if kind == "face":
		_drop_small(at, index, takes)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if per == 8:
		st.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
	var middle := Vector3(0, 0, .015)
	for t in range(0, index.size(), 3):
		var three := [index[t], index[t + 1], index[t + 2]]
		if three.any(func(i: int) -> bool: return takes[i] == 0) or not three.any(func(i: int) -> bool: return takes[i] == 1):
			continue
		var turn := INF
		for i: int in three:
			var p := at[i]
			var uv: Vector2
			if kind == "face":
				uv = Vector2(.5 - p.x / FACE_WIDE, (cut.high - p.y) / (cut.high - cut.low))
			else:
				var a := atan2(p.x - middle.x, p.z - middle.z)
				if turn == INF:
					turn = a
				a = turn + wrapf(a - turn, -PI, PI)  # all three corners on the same side of the join
				uv = Vector2(a * .11, -p.y) / TILE
			var side: Vector3 = (out[p.snapped(Vector3.ONE * .0005)] as Vector3).normalized()
			st.set_uv(uv)
			st.set_normal(normals[i])
			st.set_bones(bones.slice(i * per, i * per + per))
			st.set_weights(weights.slice(i * per, i * per + per))
			st.add_vertex(p + side * OFF[kind])
	st.index()
	st.generate_tangents()
	_meshes[key] = st.commit()
	return _meshes[key]


## Leaves out pieces that do not reach across the face, such as a microphone.
static func _drop_small(at: PackedVector3Array, index: PackedInt32Array, takes: PackedByteArray) -> void:
	var group := {}  # place -> another in the same piece, or itself
	var root := func(p: Vector3) -> Vector3:
		while group.get(p, p) != p:
			p = group[p]
		return p
	for t in range(0, index.size(), 3):
		if takes[index[t]] and takes[index[t + 1]] and takes[index[t + 2]]:
			var a: Vector3 = root.call(at[index[t]].snapped(Vector3.ONE * .0005))
			for k: int in [1, 2]:
				group[root.call(at[index[t + k]].snapped(Vector3.ONE * .0005))] = a
			group[a] = a
	var reach := {}  # piece -> how far it goes to either side
	for p: Vector3 in group:
		var r: Vector3 = root.call(p)
		var sides: Vector2 = reach.get(r, Vector2(p.x, p.x))
		reach[r] = Vector2(minf(sides.x, p.x), maxf(sides.y, p.x))
	for i in at.size():
		if takes[i]:
			var sides: Vector2 = reach.get(root.call(at[i].snapped(Vector3.ONE * .0005)), Vector2.ZERO)
			if sides.x > -FACE_LEAST or sides.y < FACE_LEAST:
				takes[i] = 0


static func _patch(body: SoldierBody, i: int, mat: Material) -> Node:
	var out := -1.0 if i == 0 else 1.0
	var hold := BoneAttachment3D.new()
	hold.bone_name = "upper_arm" + ("_l" if i == 0 else "_r")
	body.skeleton.add_child(hold)
	if not _meshes.has("patch"):
		_meshes["patch"] = _plate()
	var on := MeshInstance3D.new()
	on.mesh = _meshes["patch"]
	on.material_override = mat
	hold.add_child(on)
	# Facing out from the arm, and leaning with it.
	var at: Transform3D = Transform3D(Basis(Vector3.UP, out * PI / 2) * Basis(Vector3.RIGHT, -.30), PATCH_AT[body.model] * Vector3(out, 1, 1))
	on.transform = body.skeleton.get_bone_global_rest(body.skeleton.find_bone(hold.bone_name)).affine_inverse() * at
	return hold


## A square facing +z, bent back a little at its sides, with its picture upright.
static func _plate() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	for x in n + 1:
		for y in 2:
			var u := float(x) / n
			var bend := (u - .5) * .9
			st.set_uv(Vector2(u, 1 - y))
			st.set_normal(Vector3(sin(bend), 0, cos(bend)))
			st.add_vertex(Vector3(sin(bend) / .9, y - .5, (cos(bend) - 1) / .9) * PATCH_SIZE)
	for x in n:
		for k: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(x * 2 + k)
	st.generate_tangents()
	return st.commit()


const PATCH_AT := {"paratrooper": Vector3(.300, 1.410, .014), "spetsnaz": Vector3(.312, 1.410, .014), "operator_us": Vector3(.297, 1.385, .014), "operator_russia": Vector3(.315, 1.390, .014)}
