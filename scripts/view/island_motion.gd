class_name IslandMotion
extends Node3D
## What moves on Gannet Island by itself: boats and buoys on the swell, signs and swings in the wind, the lamp of the
## lighthouse, birds over the coast, and what drifts through the air. Only for the eye: nothing here is solid, so it
## may differ a little from one computer to the next. Things far away are left as they are.

const NEAR := 180.0
## Where birds circle: [middle, height, how wide, how many, whether they are gannets]
const FLOCKS := [[Vector2(12, 318), 19.0, 26.0, 11, 0], [Vector2(352, -62), 30.0, 30.0, 12, 1], [Vector2(-382, -40), 24.0, 28.0, 9, 1], [Vector2(-242, 312), 17.0, 24.0, 7, 0], [Vector2(275, 140), 18.0, 28.0, 7, 0],
	[Vector2(70, -370), 26.0, 40.0, 7, 1], [Vector2(-5, 20), 34.0, 38.0, 6, 0], [Vector2(-120, 372), 22.0, 45.0, 6, 1], [Vector2(-236, 210), 24.0, 30.0, 5, 0]]
const TURN := .55  ## how fast the lamp turns, in radians a second

var hums: Array[Vector3] = []  ## transformers
var masts: Array[Vector3] = []  ## flagpoles, whose ropes knock
var bells: Array[Vector3] = []  ## buoys
var creaks: Array[Vector3] = []  ## signs and swings
var boats: Array[Vector3] = []
var shutters: Array[Vector3] = []
var cranes: Array[Vector3] = [Vector3(-20, 18, 296), Vector3(22, 18, 296), Vector3(-306, 9, -20)]

var _level: GannetIsland
var _afloat := []  ## [node, where, turn, how far it leans]
var _swings := []  ## [node, basis, how far, its own time, whether it hangs like a pendulum]
var _lamp: Node3D
var _drift: MultiMeshInstance3D
var _look := 0.0


func _init(level: GannetIsland) -> void:
	_level = level
	name = "Motion"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## `sizes`: a small or a narrow thing rocks more.
func float_(node: Node3D, at: Vector3, yaw: float, wide: float, lean := 1.0) -> void:
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)
	add_child(node)
	_afloat.append([node, at, deg_to_rad(yaw), lean * .045 / sqrt(wide)])
	if lean <= 1.0:
		boats.append(at)


func swing(node: Node3D, far: float, pendulum := false) -> void:
	add_child(node)
	_swings.append([node, node.transform.basis, far, _swings.size() * 1.7, pendulum])
	creaks.append(node.position)


func lamp(at: Vector3) -> void:
	_lamp = Node3D.new()
	_lamp.position = at
	add_child(_lamp)
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(.9, .86, .70)
	lens.emission_enabled = true
	lens.emission = Color(1.0, .90, .66)
	lens.emission_energy_multiplier = 2.2
	lens.roughness = .15
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(.36, .28, .12)
	frame.metallic = .8
	frame.roughness = .35
	for s: float in [0.0, PI]:
		var node := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = .62
		m.bottom_radius = .62
		m.height = .16
		m.radial_segments = 20
		m.rings = 1
		node.mesh = m
		node.material_override = lens
		node.transform = Transform3D(Basis(Vector3.UP, s) * Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, .5).rotated(Vector3.UP, s))
		_lamp.add_child(node)
		for y: float in [-.78, .78]:
			var bar := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(1.3, .09, 1.1)
			bar.mesh = b
			bar.material_override = frame
			bar.position = Vector3(0, y, 0)
			if s == 0.0:
				_lamp.add_child(bar)
			else:
				bar.free()


func _ready() -> void:
	_birds()
	_specks()


func _birds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A body, a tail, and two wings of two parts, 1.3 m across.
	var ring := [Vector3(0, .07, 0), Vector3(.07, 0, 0), Vector3(0, -.06, 0), Vector3(-.07, 0, 0)]
	for i in 4:
		var a: Vector3 = ring[i]
		var c: Vector3 = ring[(i + 1) % 4]
		for q: Array in [[a + Vector3(0, 0, -.12), c + Vector3(0, 0, -.12), Vector3(0, 0, -.44)], [a + Vector3(0, 0, -.12), Vector3(0, 0, .30), c + Vector3(0, 0, -.12)]]:
			for v: Vector3 in q:
				st.add_vertex(v)
	for q: Array in [[Vector3(-.03, 0, .22), Vector3(.03, 0, .22), Vector3(.09, 0, .44)], [Vector3(-.03, 0, .22), Vector3(.09, 0, .44), Vector3(-.09, 0, .44)]]:
		for v: Vector3 in q:
			st.add_vertex(v)
	for s: float in [-1.0, 1.0]:
		for part: Array in [[Vector3(.04, .02, -.14), Vector3(.34, .02, -.20), Vector3(.34, .02, .00), Vector3(.04, .02, .10)], [Vector3(.34, .02, -.20), Vector3(.52, .02, -.14), Vector3(.52, .02, .00), Vector3(.34, .02, .00)], [Vector3(.52, .02, -.14), Vector3(.74, .02, .02), Vector3(.74, .02, .02), Vector3(.52, .02, .00)]]:
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(part[k] * Vector3(s, 1, 1))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = st.commit()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var all := []
	for f: Array in FLOCKS:
		for i in f[3]:
			var turn := 1.0 if rng.randf() < .7 else -1.0
			all.append([Vector3(f[0].x + rng.randf_range(-6, 6), f[1] + rng.randf_range(-6, 9), f[0].y + rng.randf_range(-6, 6)),
					Color(rng.randf(), turn * rng.randf_range(7.0, 10.5), f[2] * rng.randf_range(.5, 1.35), f[4]), rng.randf_range(.9, 1.15) * (1.35 if f[4] else 1.0)])
	many.instance_count = all.size()
	for i in all.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, all[i][0]))
		many.set_instance_custom_data(i, all[i][1])
	var node := MultiMeshInstance3D.new()
	node.name = "Birds"
	node.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/view/birds.gdshader")
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-470, 0, -470), Vector3(940, 60, 940))
	node.add_to_group("overlay")
	add_child(node)


func _specks() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = 150
	var rng := RandomNumberGenerator.new()
	rng.seed = 10
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf() * .5 + (.5 if i >= 60 else 0.0)))
	_drift = MultiMeshInstance3D.new()
	_drift.name = "Drift"
	_drift.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/view/drift.gdshader")
	_drift.material_override = mat
	_drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drift.custom_aabb = AABB(Vector3(-470, -20, -470), Vector3(940, 200, 940))
	_drift.add_to_group("overlay")
	add_child(_drift)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var growth := _level.growth
	var t := growth.clock
	if _lamp:
		_lamp.rotation.y = fmod(t * TURN, TAU)
	for a: Array in _afloat:
		if at.distance_squared_to(a[1]) > NEAR * NEAR:
			continue
		var own: float = a[1].x * .37 + a[1].z * .21
		a[0].transform = Transform3D(Basis(Vector3.UP, a[2] + .012 * sin(t * .31 + own)) * Basis(Vector3.BACK, a[3] * sin(t * 1.15 + own)) * Basis(Vector3.RIGHT, a[3] * .5 * sin(t * .83 + own * 2.0)),
				a[1] + Vector3.UP * (.045 * sin(t * .7) + .05 * sin(t * .95 + own)))
	for s: Array in _swings:
		if at.distance_squared_to(s[0].position) > 90.0 * 90.0:
			continue
		var blows := growth.gust(Vector2(s[0].position.x, s[0].position.z))
		s[0].transform.basis = s[1] * Basis(Vector3.RIGHT, s[2] * blows * sin(t * (1.8 if s[4] else 2.6) + s[3]))
	_look -= delta
	if _look <= 0.0:
		_look = .25
		_drift.visible = Settings.quality > 0 and _level.air.roofed < .5
		var p := Vector2(at.x, at.z)
		var low := 1.0 - smoothstep(8.0, 20.0, at.y - _level.land.height(p))
		var mat := _drift.material_override as ShaderMaterial
		mat.set_shader_parameter("leaves", _level.cover.among_trees(p) * low)
		mat.set_shader_parameter("specks", low)
