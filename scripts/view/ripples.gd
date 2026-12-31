class_name Ripples
extends MultiMeshInstance3D
## Rings that spread on the water, all of them one thing to draw, and drops thrown up. Only for show.

const RINGS := 72
const LIFE := 1.5

var _surface := 0.0
var _next := 0
var _look := ShaderMaterial.new()
var _drop := QuadMesh.new()
var _now := 0.0  ## rather than TIME in the shader, so that it stops while the game is paused


func _init(level: Level) -> void:
	_surface = level.surface()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 2
	multimesh.mesh = flat
	multimesh.instance_count = RINGS
	multimesh.custom_aabb = AABB(Vector3(-level.half.x, _surface - 1, -level.half.y), Vector3(level.half.x * 2, 2, level.half.y * 2))
	for i in RINGS:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		multimesh.set_instance_custom_data(i, Color(-99, 0, 0, 0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look.shader = preload("res://scripts/view/ripples.gdshader")
	_look.render_priority = 1  # over the water, which is partly clear too
	level.scanned.light(_look)
	material_override = _look
	_drop.size = Vector2(.018, .05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.62, .68, .68, .55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = .2
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_drop.material = m


func _process(delta: float) -> void:
	_now += delta
	_look.set_shader_parameter("now", _now)


func ring(at: Vector3, size: float) -> void:
	var wide := .55 + .55 * size
	multimesh.set_instance_transform(_next, Transform3D(Basis.from_scale(Vector3(wide, 1, wide)), Vector3(at.x, _surface + .012 + _next * .0001, at.z)))
	multimesh.set_instance_custom_data(_next, Color(_now, LIFE * (.7 + .2 * size), minf(1.0, .45 + size * .4), randf()))
	_next = (_next + 1) % RINGS


func drops(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = .95
	p.amount = int(clampf(7 * size, 5, 40))
	p.lifetime = .35 + .1 * minf(size, 5)
	p.direction = Vector3.UP
	p.spread = 38
	p.initial_velocity_min = 1.0 + .5 * minf(size, 6)
	p.initial_velocity_max = 2.0 + 1.0 * minf(size, 6)
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = .3
	p.scale_amount_max = .8 + .25 * size
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = .12 * size
	p.mesh = _drop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(p)
	p.global_position = Vector3(at.x, _surface + .02, at.z)
	p.emitting = true
	get_tree().create_timer(p.lifetime + .3).timeout.connect(p.queue_free)
