class_name SoldierBody
extends Node3D
## One of Jon's soldier models on a skeleton. Built by tools/make_soldiers.py, or by
## tools/make_baked_soldier.py from a Blender version; both share the same joints. SoldierView works out where each part of the body goes, and this moves
## the bones there.

## The figure's proportions, in metres, in the terms SoldierView poses with.
const HIP_Y := .955
const HIP := Vector3(.095, -.05, .010)
const THIGH := .4215
const SHIN := .3634
const ANKLE := Vector3(0, .14, .02)
const NECK := Vector3(0, .47, .02)
const SHOULDER := Vector3(.195, .39, .01)
const UPPER_ARM := .3098
const FOREARM := .2540
const STOCK := Vector3(.140, .455, -.060)  ## where the rifle meets the shoulder

# Joints of the figure as modelled: standing straight, arms hanging.
const PELVIS := Vector3(0, .97, 0)
const TORSO := Vector3(0, 1.05, 0)
const HEAD := Vector3(0, 1.52, .02)
const LEG := [Vector3(.095, .92, .010), Vector3(.120, .50, -.015), Vector3(.130, .14, .020)]
const ARM := [Vector3(.195, 1.44, .010), Vector3(.270, 1.14, .030), Vector3(.315, .90, -.040)]

const TONE := Color(.86, .86, .86)  ## takes the paratrooper's pale colours down to those of real cloth

static var _materials := {}  ## model -> one material per surface

var model: String  ## its name in models/
var hands: Array[HandModel] = []  ## left, right
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var _gear: Array[Node] = []
var _bones := {}
var _undo := {}  ## bone -> takes a point from the modelled pose into that bone's own space


func _init(p_side: String) -> void:
	model = Sides.ALL[p_side].model
	var scene: Node = load("res://models/%s.glb" % model).instantiate()
	add_child(scene)
	skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	mesh = scene.find_children("*", "MeshInstance3D", true, false)[0]
	if not _materials.has(model):
		_materials[model] = [_baked(model)] if ResourceLoader.exists("res://models/%s_color.png" % model) else [Materials.file_colours(_cloth()), Materials.file_colours(_smooth()), _patches(model)]
	for i in mesh.mesh.get_surface_count():
		mesh.set_surface_override_material(i, _materials[model][i])
	mesh.custom_aabb = AABB(Vector3(-1.2, -.3, -1.2), Vector3(2.4, 2.6, 2.4))  # the pose moves well outside the modelled box

	_undo["pelvis"] = Transform3D(Basis.IDENTITY, PELVIS)
	_undo["torso"] = Transform3D(Basis.IDENTITY, TORSO)
	_undo["head"] = Transform3D(Basis.IDENTITY, HEAD)
	for i in 2:
		var side: String = "_l" if i == 0 else "_r"
		var out := Vector3(-1 if i == 0 else 1, 1, 1)
		_undo["thigh" + side] = along(LEG[0] * out, LEG[1] * out, Vector3.FORWARD)
		_undo["shin" + side] = along(LEG[1] * out, LEG[2] * out, Vector3.FORWARD)
		_undo["foot" + side] = Transform3D(Basis.IDENTITY, Vector3(LEG[2].x * out.x, 0, 0))
		_undo["upper_arm" + side] = along(ARM[0] * out, ARM[1] * out, Vector3.BACK)
		_undo["forearm" + side] = along(ARM[1] * out, ARM[2] * out, Vector3.BACK)
		# The figure's own mitten-like hands are left out of the model; these have fingers.
		var hand := HandModel.new(i == 0, p_side, false)
		add_child(hand)
		hands.append(hand)
		hand.basis = Basis.looking_at((ARM[2] - ARM[1]) * out, Vector3.FORWARD).scaled(Vector3.ONE * HandModel.SIZE)
		put_hand(i, ARM[2] * out)
	for bone: String in _undo:
		_undo[bone] = (_undo[bone] as Transform3D).affine_inverse()


## Puts on {kind: id} in place of what was bought before.
func wear(gear: Dictionary) -> void:
	for n in _gear:
		n.queue_free()
	_gear = GearView.dress(self, gear)


## The number that the model's corners know a bone by.
func bone_in_skin(bone: String) -> int:
	for i in mesh.skin.get_bind_count():
		if mesh.skin.get_bind_name(i) == bone or (mesh.skin.get_bind_name(i) == "" and mesh.skin.get_bind_bone(i) == _bones[bone]):
			return i
	return -1


## Puts a bone where `to` says, given in this node's space.
func place(bone: String, to: Transform3D) -> void:
	var i: int = _bones[bone]
	skeleton.set_bone_pose(i, to * _undo[bone] * skeleton.get_bone_rest(i))


## A limb segment hanging down -y from `from`, with `front` as its -z side.
static func along(from: Vector3, to: Vector3, front: Vector3) -> Transform3D:
	var y := (from - to).normalized()
	var x := y.cross(-front).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), from)


## The two halves of a limb that goes from `from` to `to`, or as far as it can, bent towards `bend`.
static func reach(from: Vector3, to: Vector3, bend: Vector3, l1: float, l2: float) -> Array[Transform3D]:
	var d := to - from
	var dist := clampf(d.length(), .05, l1 + l2 - .002)
	var dir := d.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
	var h := sqrt(maxf(0, l1 * l1 - a * a))
	var out := (bend - dir * bend.dot(dir)).normalized()
	var joint := from + dir * a + out * h
	return [along(from, joint, out), along(joint, from + dir * dist, out)]


## Moves a hand so that its wrist is at a point, keeping its turn.
func put_hand(i: int, wrist: Vector3) -> void:
	hands[i].position = wrist - hands[i].basis * HandModel.WRIST


static func _cloth() -> StandardMaterial3D:
	var m := _smooth()
	m.normal_enabled = true
	m.normal_texture = load("res://textures/fabric_normal.png")
	m.roughness = .95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _smooth() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = TONE
	m.roughness = .6
	m.metallic_specular = .35
	return m


static func _patches(model: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://models/%s_patches.png" % model)
	m.albedo_color = TONE
	m.roughness = .95
	m.metallic_specular = .3
	return m


## A soldier made from a Blender version: his colors and folds are in pictures of their own.
static func _baked(model: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://models/%s_color.png" % model)
	m.albedo_color = Color.WHITE  # his cloth is dark enough as it is
	m.normal_enabled = true
	m.normal_texture = load("res://models/%s_normal.png" % model)
	m.roughness = .85
	m.metallic_specular = .35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m
