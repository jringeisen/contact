class_name HandModel
extends Node3D
## A gloved hand with fingers that bend: the player's own and every soldier's.
## A hold says where the wrist is on a gun and how far each joint is bent. The holds are
## worked out by tools/pose_hands.py and kept in data/grips.json; a left hand's are kept
## mirrored, as for a right hand on a mirrored gun. The model is CC0, see CREDITS.md.

const SIZE := .95  ## the model against a real gloved hand
const WRIST := Vector3(0, 0, .026)  ## in the hand's own space: fingers along -z, thumb up
const FINGERS := ["Index", "Middle", "Ring", "Little"]
const PARTS := ["Proximal", "Intermediate", "Distal"]
const RELAXED := [0, 0, 0, 0, 0, 0,
		.0, .30, .25, .15, .0, .40, .35, .20, .0, .48, .40, .22, .0, .55, .40, .22, .0, .0, .10, .15, .15]

const FIST := [0, 0, 0, 0, 0, 0,
		.0, 1.05, 1.15, .7, .0, 1.1, 1.2, .7, .0, 1.15, 1.2, .7, .0, 1.2, 1.2, .7, -.2, -.3, .1, .3, .6]

static var _holds := {}
static var _materials := {}

var hold: Array = []  ## what is shown now
var _left: bool
var _skeleton: Skeleton3D
var _mesh: MeshInstance3D
var _side: String
var _near: bool
var _joints := []  ## for each moving bone: its number, its turn at rest, and its place in the hold


func _init(left: bool, side: String, first_person: bool) -> void:
	_left = left
	var end := "_L" if left else "_R"
	var scene: Node = load("res://models/hands/hand_%s%s.gltf" % ["" if first_person else "low_", "l" if left else "r"]).instantiate()
	add_child(scene)
	_skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	var mesh: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	_mesh = mesh
	_side = side
	_near = first_person
	mesh.material_override = glove(side, first_person)
	if first_person:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for f in 4:
		for j in 3:
			_joint(FINGERS[f] + "_" + PARTS[j] + end, 6 + f * 4 + 1 + j)
	_joint("Thumb_Metacarpal" + end, 22)
	_joint("Thumb_Proximal" + end, 25)
	_joint("Thumb_Distal" + end, 26)
	take(RELAXED)


## Puts on gloves that were bought, or the side's own with "".
func wear(bought: String) -> void:
	_mesh.material_override = glove(_side, _near, bought)


func _joint(bone: String, at: int) -> void:
	var i := _skeleton.find_bone(bone)
	_joints.append([i, _skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), at])


## The hold called `what` on a gun, or on "any".
static func on(gun: String, what: String) -> Array:
	if _holds.is_empty():
		_holds = JSON.parse_string(FileAccess.get_file_as_string("res://data/grips.json"))
	return _holds.get(gun, {}).get(what, _holds.any.get(what, RELAXED))


## Part of the way from one hold to another.
static func between(a: Array, b: Array, share: float) -> Array:
	if share <= 0.0:
		return a
	if share >= 1.0:
		return b
	var out := []
	for i in a.size():
		out.append(lerpf(a[i], b[i], share))
	var turn := _turn(a).slerp(_turn(b), share)
	var angle := turn.get_angle()
	var axis := turn.get_axis() * angle if angle > .0001 else Vector3.ZERO
	for i in 3:
		out[3 + i] = axis[i]
	return out


## A hold letting go: the hand stays where it is and the fingers come away.
static func opened(a: Array, share: float) -> Array:
	if share <= 0.0:
		return a
	var out := a.duplicate()
	for i in range(6, a.size()):
		out[i] = lerpf(a[i], RELAXED[i] * .6, share)
	return out


## The same hold somewhere else on the gun. `by` is in the gun's own space.
static func moved(a: Array, by: Vector3, left := false) -> Array:
	var out := a.duplicate()
	out[0] += -by.x if left else by.x
	out[1] += by.y
	out[2] += by.z
	return out


static func _turn(a: Array) -> Quaternion:
	var v := Vector3(a[3], a[4], a[5])
	return Quaternion(v.normalized(), v.length()) if v.length() > .0001 else Quaternion.IDENTITY


## Where a hold puts the hand.
static func place(a: Array, left: bool) -> Transform3D:
	var q := _turn(a)
	var at := Vector3(a[0], a[1], a[2])
	if left:
		q = Quaternion(q.x, -q.y, -q.z, q.w)
		at.x = -at.x
	return Transform3D(Basis(q), at)


## A hand closed round a rung, palm towards the ladder. In a space where the ladder is
## straight ahead (-z); `rung` is where on it.
static func on_rung(rung: Vector3, left: bool) -> Transform3D:
	var inward := 1.0 if left else -1.0
	var turned := Basis(Vector3(0, 0, -inward), Vector3(inward, 0, 0), Vector3(0, -1, 0)) * Basis(Vector3.UP, inward * -.45)
	return Transform3D(turned, rung + turned * Vector3(-inward * .035, 0, .085))


## Moves the hand and bends its fingers.
func take(a: Array) -> void:
	transform = place(a, _left).scaled_local(Vector3.ONE * SIZE)
	bend(a)


## Bends the fingers only.
func bend(a: Array) -> void:
	if a == hold:
		return
	hold = a
	var m := -1.0 if _left else 1.0
	for j: Array in _joints:
		var at: int = j[2]
		var turn: Basis
		if at == 22:
			turn = Basis.from_euler(Vector3(a[22], a[23] * m, a[24] * m), EULER_ORDER_XYZ)
		elif at < 22 and at % 4 == 3:  # a knuckle also spreads
			turn = Basis.from_euler(Vector3(a[at - 1], 0, a[at] * m), EULER_ORDER_XYZ)
		else:
			turn = Basis(Vector3.BACK, a[at] * m)
		_skeleton.set_bone_pose_rotation(j[0], j[1] * turn.get_rotation_quaternion())


## The gloves' material, for the cuffs too.
static func glove(side: String, first_person: bool, bought := "") -> StandardMaterial3D:
	var key := side + str(first_person) + bought
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(Shop.gear(bought).color) if bought else Sides.ALL[side].glove.darkened(.2)
		m.normal_enabled = true
		m.normal_texture = load("res://models/hands/glove_normal.png")
		m.normal_scale = .8
		m.roughness = .9
		m.metallic_specular = .3
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if first_person:
			m = RifleModel.near(m)
		_materials[key] = m
	return _materials[key]
