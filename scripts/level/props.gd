class_name Props
extends RefCounted
## Draws photographed objects from models/props/ (see README, "Photographed objects"). What is
## solid is up to the level: this only draws. Equal things that stand near each other are drawn
## in one go, so a hundred of them cost little more than one of each.

const PATH := "res://models/props/%s"
const REGION := 32.0  ## metres; things further apart than this are drawn, or left out of view, on their own
## How soon a thing is drawn with fewer triangles as it gets further away: 1 is Godot's own choice.
const COARSE := .5
const COARSEST := .05  ## for the wrecks out of reach: always the fewest
const STRETCH := 1.45  ## `fill` makes a thing this much larger at most before it takes one more

static var _meshes := {}  ## name -> Mesh, without materials

var _root: Node3D
var _area: ScannedArea
var _rng := RandomNumberGenerator.new()
var reach := 0.0  ## metres from which the next things are drawn, or 0 for any distance
var _groups := {}  ## [name, whether it casts a shadow, region, reach] -> Array of Transform3D
var _drawn := {}  ## name -> Mesh with this level's materials


func _init(root: Node3D, area: ScannedArea) -> void:
	_root = root
	_area = area
	_rng.seed = 7


static func shape(name: String) -> Mesh:
	if not _meshes.has(name):
		var scene: Node = (load(PATH % name + ".glb") as PackedScene).instantiate()
		_meshes[name] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[name]


static func size(name: String) -> Vector3:
	return shape(name).get_aabb().size


## One of them, standing on the origin of `xf`.
func put(name: String, xf: Transform3D, casts := true) -> void:
	var at := (xf.origin / REGION).round()
	var key := [name, casts, Vector2(at.x, at.z), reach]
	if not _groups.has(key):
		_groups[key] = []
	_groups[key].append(xf)


## One of them on something that moves.
func on(what: Node3D, name: String, xf := Transform3D.IDENTITY) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _dressed(name)
	node.transform = xf
	node.set_meta("prop", name)
	node.visibility_range_end = reach if reach else 0.0
	what.add_child(node)


## Fills a box standing on the origin of `xf` with a tidy stack of them, stretched a little to fit.
## They cast no shadow: give the box a `LevelBuilder.shade`.
func fill(name: String, xf: Transform3D, box: Vector3) -> void:
	var one := size(name)
	var turned := false
	var best := INF
	for t: bool in [false, true]:  # lengthwise or across, whichever needs less stretching
		var d := Vector3(one.z, one.y, one.x) if t else one
		var f := box / d / _count(box, d)
		var off := maxf(maxf(f.x, 1 / f.x), maxf(f.z, 1 / f.z))
		if off < best:
			best = off
			turned = t
	var d := Vector3(one.z, one.y, one.x) if turned else one
	var n := _count(box, d)
	var step := box / n
	var by := step / d
	for i in int(n.x):
		for j in int(n.y):
			for k in int(n.z):
				var yaw := (PI / 2 if turned else 0.0) + (PI if _rng.randf() < .5 else 0.0)
				var at := Vector3((i + .5) * step.x - box.x / 2, j * step.y, (k + .5) * step.z - box.z / 2)
				put(name, xf * Transform3D(Basis.from_scale(by) * Basis(Vector3.UP, yaw), at), false)


func _count(box: Vector3, d: Vector3) -> Vector3:
	return (box / d / STRETCH).ceil()


## Puts everything on screen. Call once, at the end.
func finish() -> void:
	for key: Array in _groups:
		var all: Array = _groups[key]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _dressed(key[0])
		many.instance_count = all.size()
		for i in all.size():
			many.set_instance_transform(i, all[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("prop", key[0])  # for tests/parts
		node.lod_bias = COARSEST if key[0].begins_with("wreck") and not key[1] else COARSE
		if key[3]:
			node.visibility_range_end = key[3] + REGION / 2
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_root.add_child(node)
	_groups.clear()


func _dressed(name: String) -> Mesh:
	if not _drawn.has(name):
		var mesh: Mesh = shape(name).duplicate()
		for i in mesh.get_surface_count():
			var file := PATH % name + ("_%d" % (i + 1) if i else "")
			var m := StandardMaterial3D.new()
			m.albedo_texture = load(file + "_colour.jpg")
			m.normal_enabled = ResourceLoader.exists(file + "_normal.jpg")
			if m.normal_enabled:
				m.normal_texture = load(file + "_normal.jpg")
			m.roughness_texture = load(file + "_arm.jpg")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.metallic = 1.0
			m.metallic_texture = m.roughness_texture
			m.metallic_specular = .4
			mesh.surface_set_material(i, Materials.placed(m, _area))
		_drawn[name] = mesh
	return _drawn[name]
