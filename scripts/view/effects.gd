class_name Effects
extends Node3D
## Short-lived visuals: tracers, flashes, impact dust, bullet marks, shell cases.

const MAX_MARKS := 80
const SHELL_LIFE := 2.5
const TRAIL_PUFFS := 420
const TRAIL_LIFE := 1.7
const BLAST_LIFE := 2.1  ## seconds from the bang to the last of the smoke

var _marks: Array[Node3D] = []
var _mark_texture: Texture2D
var _mark_flat: StandardMaterial3D  ## for marks without decals
var _tracer_mesh := BoxMesh.new()
var _tracer_mat := StandardMaterial3D.new()
var _flash_mat := StandardMaterial3D.new()
var _blast_mat: StandardMaterial3D
var _flame_mat: StandardMaterial3D
var _puffs := {}
var _bursts := []  ## explosions and dust under way: [node, material, age, how long it lasts, strength]
var _shells: Array = []  ## [node, velocity, spin, age, height of the ground, bounces]
var _shell_mesh := CylinderMesh.new()
var _shell_mat: Material
var _lever_mesh := BoxMesh.new()
var _lever_mat: Material
var _near_flash: StandardMaterial3D  ## for the player's own gun
var _spark_mat := Materials.glow(Color(1, .7, .3), 6)
var _quad := QuadMesh.new()
var _burst_quad := QuadMesh.new()
var _clod_mesh := BoxMesh.new()
var _trail: MultiMeshInstance3D  ## the smoke behind rockets, all in one
var _trail_puffs := []  ## [where, drift, age, size, a number of its own], one for each instance in turn
var _trail_next := 0


func _ready() -> void:
	_tracer_mesh.size = Vector3(.018, .018, 1)
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(2.6, 1.9, 1.0, .75)
	_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(3.2, 2.1, 1.0)
	_flash_mat.albedo_texture = _spot([0, .25, 1], [Color(1, 1, 1, 1), Color(1, .75, .4, .8), Color(1, .4, .1, 0)])
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_near_flash = RifleModel.near(_flash_mat)
	_blast_mat = _flash_mat.duplicate()
	_blast_mat.albedo_texture = _spot([0, .12, .3, .6, 1], [Color(1, 1, 1, 1), Color(1, .85, .6, .75), Color(1, .6, .25, .28), Color(1, .4, .1, .06), Color(1, .3, .1, 0)])
	_blast_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_blast_mat.billboard_keep_scale = true
	_flame_mat = _blast_mat.duplicate()
	_flame_mat.albedo_color = Color(2.4, 1.7, 1.0)
	_flame_mat.albedo_texture = _spot([0, .08, .2, .4, .65, 1], [Color(1, 1, 1, 1), Color(1, .9, .7, .7), Color(1, .75, .45, .22), Color(1, .6, .3, .06), Color(1, .5, .2, .012), Color(1, .5, .2, 0)])
	_burst_quad.center_offset = Vector3(0, .46, 0)
	_clod_mesh.size = Vector3(.045, .03, .04)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(.13, .11, .09)
	earth.roughness = 1
	_clod_mesh.material = earth
	_mark_texture = _spot([0, .28, .42, 1], [Color(.02, .02, .02, 1), Color(.04, .04, .04, .95), Color(.25, .24, .22, .5), Color(.3, .3, .3, 0)])
	_mark_flat = StandardMaterial3D.new()
	_mark_flat.albedo_texture = _mark_texture
	_mark_flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_flat.roughness = 1
	_shell_mesh.top_radius = .0035
	_shell_mesh.bottom_radius = .0045
	_shell_mesh.height = .036
	_shell_mesh.radial_segments = 8
	_lever_mesh.size = Vector3(.009, .048, .003)
	_lever_mat = Materials.get_material("metal", Color(.45, .45, .44), .2, .8, false)
	_shell_mat = Materials.get_material("metal", Color(1.2, .85, .35), .2, .9, false)


## Draws one of everything at a place in view, so that nothing is prepared in a fight.
func rehearse(at: Vector3, right: Vector3) -> void:
	var here := Node3D.new()
	add_child(here)
	here.global_position = at
	muzzle_flash(here, true)
	muzzle_flash(here, false)
	tracer(at - right * 3, at + right * 3)
	for kind: String in ["metal", "wood", "dirt", "hard", "body"]:
		impact(at, Vector3.UP, kind, true, false)
	explode(at)
	eject_shell(Transform3D(Basis.IDENTITY, at))
	for kind: String in ["frag", "smoke", "flash"]:
		var g := GrenadeModel.new()
		g.kind = kind
		here.add_child(g)
	flash(at)
	var cloud := SmokeView.new()
	here.add_child(cloud)
	cloud.rehearse(at)
	here.add_child(RocketModel.new(self))
	Materials.light(here)
	for i in 3:
		trail(at + right * i)
	launch(at, at, right)


## Takes away everything there is, but for smoke that is really there.
func clear() -> void:
	for c in get_children():
		if not c is SmokeView:
			c.queue_free()
	_marks.clear()
	_shells.clear()
	_bursts.clear()
	_trail = null
	_trail_puffs.clear()
	_trail_next = 0


func _spot(offsets: Array, colors: Array) -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(.5, .5)
	t.fill_to = Vector2(1, .5)
	t.width = 64
	t.height = 64
	return t


func muzzle_flash(at: Node3D, first_person: bool, scale_by := 1.0, glow := 1.0) -> void:
	var flash := Node3D.new()
	at.add_child(flash)
	flash.rotation.z = randf() * TAU
	var size := randf_range(.10, .16) * (1.0 if first_person else 2.2) * scale_by
	var mat := _near_flash if first_person else _flash_mat
	for i in 3:
		var m := Parts.add(flash, _quad, mat, Vector3(0, 0, -size * .6 if i < 2 else -.02), Vector3.ZERO, false)
		m.scale = Vector3(size * 1.7, size * .5, 1) if i < 2 else Vector3(size, size, 1)
		if i < 2:
			m.rotation = Vector3(PI / 2 * i, PI / 2, 0)
	var light := OmniLight3D.new()
	light.light_color = Color(1, .72, .38)
	light.light_energy = 2.2 * glow
	light.omni_range = 7
	flash.add_child(light)
	get_tree().create_timer(.035).timeout.connect(flash.queue_free)


func tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 4.0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var dir := (to - from) / length
	var up := Vector3.UP if absf(dir.y) < .98 else Vector3.RIGHT
	var streak := minf(7.0, length * .5)
	mi.look_at_from_position(from + dir * streak / 2, to, up)
	mi.scale = Vector3(1, 1, streak)
	var tw := create_tween()
	tw.tween_property(mi, "global_position", to - dir * streak / 2, length / 420.0)
	tw.tween_callback(mi.queue_free)


func impact(point: Vector3, normal: Vector3, kind: String, bullet := true, heard := true) -> void:
	if kind == "none":
		return
	if kind == "air":  # an aircraft: sparks, and no mark left hanging there
		_sparks(point, normal, 14, 9.0)
		if heard:
			Sfx.play_at("impact_metal", point, -6, 45)
		return
	var tint: Color = {"body": Color(.35, .04, .03, .8), "wood": Color(.45, .34, .22, .7), "metal": Color(.35, .35, .35, .4),
			"dirt": Color(.42, .37, .30, .8)}.get(kind, Color(.62, .60, .56, .75))
	_puff(point, normal, tint, 5 if kind == "body" else 12, .5 if kind == "body" else .9)
	if not bullet:
		return
	match kind:
		"metal":
			_sparks(point, normal)
		"dirt":  # clods thrown up
			_puff(point, normal, Color(.34, .29, .22, .9), 6, .5, 4.5, .45)
		"wood":  # splinters
			_chips(point, normal, Color(.62, .47, .30))
		"hard":
			_chips(point, normal, Color(.60, .58, .54))
	if kind != "body":
		_mark(point, normal)
	if heard:
		Sfx.play_at("impact_" + (kind if kind in ["body", "metal", "wood", "dirt"] else "hard"), point, -9, 32)


## Gives a live grenade a body, and a sound when it bounces.
func show_grenade(g: Grenade) -> void:
	var m := GrenadeModel.new()
	m.kind = g.kind
	m.fly(g)
	g.add_child(m)
	Materials.light(m)
	if g.velocity.length() > 1.0:
		_spring_lever(g)
	g.bounced.connect(func(speed: float) -> void: Sfx.play_at("grenade_bounce", g.global_position, minf(0, speed * 1.5 - 12), 22))


## Gives a rocket a body. `muzzle` is where to show it setting out from, if not from the shooter's eye.
func show_rocket(r: Rocket, muzzle := Vector3.INF) -> void:
	var m := RocketModel.new(self, r)
	if muzzle != Vector3.INF:
		m.off = muzzle - r.global_position
	r.add_child(m)
	Materials.light(m)


## One that broke up unexploded. A blast is shown by `explode`.
func end_rocket(r: Rocket, how: Rocket.End, normal: Vector3) -> void:
	if how != Rocket.End.DUD:
		return
	_puff(r.global_position, normal, Color(.50, .48, .45, .8), 10, 1.6, 2.6, .9)
	_sparks(r.global_position, normal, 12, 6.0)
	Sfx.play_at("impact_metal", r.global_position, 2, 45, .7)


## Smoke from both ends of a launcher. `back` is its open rear, and `way` is where it points.
func launch(muzzle: Vector3, back: Vector3, way: Vector3) -> void:
	_puff(muzzle, way, Color(.62, .60, .57, .55), 6, 1.7, 2.2, .8)
	_puff(back, -way, Color(.58, .55, .51, .42), 34, 7.5, 13.0, 1.4)
	var flash := flame(0)
	add_child(flash)
	flash.global_position = back - way * .3
	flash.scale = Vector3.ONE * 2.0
	get_tree().create_timer(.05).timeout.connect(flash.queue_free)


## A round glow that always faces the viewer.
func flame(z: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _quad
	m.material_override = _flame_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position.z = z
	return m


## Leaves one puff of a rocket's smoke hanging there.
func trail(at: Vector3) -> void:
	if _trail == null:
		_trail = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true  # its age and a number of its own, see puffs.gdshader
		mm.mesh = _quad
		mm.instance_count = TRAIL_PUFFS
		mm.visible_instance_count = 0
		mm.custom_aabb = AABB(Vector3.ONE * -400, Vector3.ONE * 800)
		_trail.multimesh = mm
		_trail.material_override = Fire.puffs(true, true)
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_trail)
	var puff := [at, Vector3(randf_range(-.3, .3), randf_range(-.1, .4), randf_range(-.3, .3)), 0.0, randf_range(.75, 1.25), randf()]
	if _trail_puffs.size() < TRAIL_PUFFS:
		_trail_puffs.append(puff)
	else:
		_trail_puffs[_trail_next] = puff
		_trail_next = (_trail_next + 1) % TRAIL_PUFFS


func _drift(delta: float) -> void:
	if _trail_puffs.is_empty():
		return
	var mm := _trail.multimesh
	var left := false
	for i in _trail_puffs.size():
		var p: Array = _trail_puffs[i]
		p[2] += delta
		var k := minf(1.0, p[2] / TRAIL_LIFE)
		left = left or k < 1.0
		p[0] += p[1] * delta
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(.75, 2.5, sqrt(k)) * p[3]), p[0]))
		mm.set_instance_custom_data(i, Color(0, k, p[4], 0))
		mm.set_instance_color(i, Materials.vertex(Color(.60, .58, .56, .42 * (1 - k) * (1 - k))))
	mm.visible_instance_count = _trail_puffs.size() if left else 0
	if not left:
		_trail_puffs.clear()
		_trail_next = 0


## A trail of smoke behind something burning.
func smoke(at: Vector3) -> void:
	_puff(at, Vector3.UP, Color(.12, .12, .12, .8), 3, 7.0, 1.5, 1.6)


## Size 1 is a frag grenade. In the air it throws up no dirt.
func explode(at: Vector3, size := 1.0, ground := true) -> void:
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 3.4 * size * size
	flash.mesh = q
	flash.material_override = _blast_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = at + Vector3.UP * .5
	var light := OmniLight3D.new()
	light.light_color = Color(1, .66, .34)
	light.light_energy = 9
	light.omni_range = 14 * size
	flash.add_child(light)
	var tw := create_tween()
	tw.tween_property(flash, "transparency", 1.0, .07)
	tw.parallel().tween_property(light, "light_energy", 3.0, .12)
	tw.tween_property(light, "light_energy", 0.0, .34)  # the fire goes on for a moment
	tw.tween_callback(flash.queue_free)
	var wide := 5.6 * size  # not wider, and gone soon, so that nobody can hide in it
	_burst("blast", at - Vector3.UP * (.1 if ground else wide * .2), wide, BLAST_LIFE, Color(.17, .16, .15), .95, 1)
	if ground:
		_burst("dust", at - Vector3.UP * .1, wide * 1.05, BLAST_LIFE * .75, Color(.36, .31, .25), .6, 0)  # dirt thrown up
		_clods(at, size)
	_sparks(at + Vector3.UP * .1, Vector3.UP, 26, 16.0)
	var down := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * .1, at + Vector3.DOWN * .6, Soldier.LAYER_WORLD))
	if down:
		_mark(down.position, down.normal, 2.4 * size)


## A flash grenade going off: white light, sparks and a little smoke.
func flash(at: Vector3) -> void:
	var spot := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 3.0
	spot.mesh = q
	spot.material_override = _blast_mat
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spot)
	spot.global_position = at + Vector3.UP * .3
	var light := OmniLight3D.new()
	light.light_color = Color(.92, .96, 1)
	light.light_energy = 14
	light.omni_range = 16
	spot.add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, .14)
	tw.parallel().tween_property(spot, "transparency", 1.0, .10)
	tw.tween_callback(spot.queue_free)
	_sparks(at + Vector3.UP * .1, Vector3.UP, 30, 11.0)
	_puff(at, Vector3.UP, Color(.72, .72, .72, .7), 10, 3.0, 3.0, 1.6)


func show_smoke(s: Smoke, game: Match) -> void:
	var v := SmokeView.new()
	v.setup(s, game)
	add_child(v)


## One simulated explosion or cloud of dust, `wide` metres across once it is over, standing at `foot`.
func _burst(sheet: String, foot: Vector3, wide: float, life: float, tint: Color, strength: float, order: int) -> void:
	var look := Fire.look(Fire.BURST, sheet, float(Fire.in_sun(get_world_3d(), foot + Vector3.UP * wide * .3)))
	look.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	look.set_shader_parameter("mirrored", 1.0 if randf() < .5 else -1.0)
	look.set_shader_parameter("glow", 5.0)
	look.set_shader_parameter("strength", strength)
	look.render_priority = order
	var mi := MeshInstance3D.new()
	mi.mesh = _burst_quad
	mi.material_override = look
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3(-.8, -.8, -.8), Vector3(1.6, 2.2, 1.6))
	add_child(mi)
	mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * wide * randf_range(.92, 1.08)), foot)
	_bursts.append([mi, look, 0.0, life, strength])


## Moves the explosions on. The moments on a sheet are close together at first (see tools/make_fire.py).
func _burn(delta: float) -> void:
	for b: Array in _bursts:
		b[2] += delta
		var k: float = b[2] / b[3]
		if k >= 1.0:
			b[0].queue_free()
			continue
		b[1].set_shader_parameter("moment", 63.0 * (sqrt(1.0 + 24.0 * k) - 1.0) / 4.0)
		b[1].set_shader_parameter("strength", b[4] * smoothstep(-.01, .05, k) * (1.0 - .55 * smoothstep(.16, .34, k)) * (1.0 - smoothstep(.3, .95, k)))
	_bursts = _bursts.filter(func(b: Array) -> bool: return b[2] < b[3])


## Lumps of earth and rubble that fly out of a blast on the ground and fall back.
func _clods(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = 1
	p.amount = 22
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 62
	p.initial_velocity_min = 4 * size
	p.initial_velocity_max = 11 * size
	p.angle_max = 360
	p.scale_amount_min = .4
	p.scale_amount_max = 1.6
	p.mesh = _clod_mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at + Vector3.UP * .1
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


func _puff(point: Vector3, normal: Vector3, tint: Color, amount: int, size: float, speed := 2.6, life := .7) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true  # otherwise they come out at the middle of the level
	p.one_shot = true
	p.explosiveness = .95 if size < 2 else 1.0
	if size > 2:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = size * .07
	p.amount = ceili(amount * .6)  # each is a whole little cloud
	p.lifetime = life
	p.direction = normal
	p.spread = 32 if speed < 3 else 75
	p.initial_velocity_min = speed * .23
	p.initial_velocity_max = speed
	p.damping_min = 2.5
	p.damping_max = 4
	p.gravity = Vector3(0, -.8, 0)
	p.scale_amount_min = .5
	p.scale_amount_max = 1.2
	p.anim_offset_max = 1.0  # the number of its own that puffs.gdshader turns it by
	var curve := Curve.new()
	curve.add_point(Vector2(0, .25 if size < 2 else .5))
	curve.add_point(Vector2(1, 1))
	p.scale_amount_curve = curve
	tint = Materials.vertex(tint)
	var fade := Gradient.new()
	fade.set_color(0, tint)
	fade.set_color(1, Color(tint, 0))
	p.color_ramp = fade
	p.mesh = _quad
	p.material_override = Fire.puffs(Fire.in_sun(get_world_3d(), point + normal * .1), size > 1.5)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_transform = Transform3D(Basis.IDENTITY, point + normal * .03)
	p.scale_amount_min *= .42 * size
	p.scale_amount_max *= .42 * size
	p.emitting = true
	get_tree().create_timer(life + .5).timeout.connect(p.queue_free)


func _chips(point: Vector3, normal: Vector3, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = 1
	p.amount = 6
	p.lifetime = .45
	p.direction = normal
	p.spread = 40
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.5
	p.angle_max = 360
	var m := BoxMesh.new()
	m.size = Vector3(.018, .006, .010)
	if not _puffs.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_puffs[color] = mat
	m.material = _puffs[color]
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = point + normal * .02
	p.emitting = true
	get_tree().create_timer(.8).timeout.connect(p.queue_free)


func _sparks(point: Vector3, normal: Vector3, amount := 9, speed := 8.0) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true  # otherwise they come out at the middle of the level
	p.one_shot = true
	p.explosiveness = 1
	p.amount = amount
	p.lifetime = .28
	p.direction = normal
	p.spread = 55
	p.initial_velocity_min = 3
	p.initial_velocity_max = speed
	var m := BoxMesh.new()
	m.size = Vector3(.006, .006, .006)
	m.material = _spark_mat
	p.mesh = m
	add_child(p)
	p.global_position = point + normal * .02
	p.emitting = true
	get_tree().create_timer(.6).timeout.connect(p.queue_free)


func _mark(point: Vector3, normal: Vector3, width := .11) -> void:
	var flat := Materials.simple()
	var d: Node3D
	if _marks.size() >= MAX_MARKS:
		d = _marks.pop_front()
	else:
		d = _flat_mark() if flat else _decal()
		add_child(d)
	_marks.append(d)
	var seen_to := 28.0 if width < 1 else 70.0
	if flat:
		((d as MeshInstance3D).mesh as PlaneMesh).size = Vector2(width, width)
		d.visibility_range_end = seen_to + 10
		point += normal * .004  # clear of the wall, or the two flicker
	else:
		d.size = Vector3(width, .12, width)
		d.distance_fade_begin = seen_to
	var side := normal.cross(Vector3.UP if absf(normal.y) < .9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(side, normal, side.cross(normal)), point).rotated_local(Vector3.UP, randf() * TAU)


## The lever springs off as the grenade leaves the hand.
func _spring_lever(g: Grenade) -> void:
	eject_shell(Transform3D(Basis.IDENTITY, g.global_position))
	var s: Array = _shells[-1]
	s[0].mesh = _lever_mesh
	s[0].material_override = _lever_mat
	s[1] = g.velocity * .35 + Vector3(randf_range(-1, 1), randf_range(1, 2), randf_range(-1, 1))


func _decal() -> Decal:
	var d := Decal.new()
	d.texture_albedo = _mark_texture
	d.distance_fade_enabled = true
	return d


## Lies on the surface, where a decal is painted onto it.
func _flat_mark() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PlaneMesh.new()
	mi.material_override = _mark_flat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func eject_shell(at: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _shell_mesh
	mi.material_override = _shell_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = at
	mi.rotate_object_local(Vector3.RIGHT, PI / 2)
	var v := at.basis * Vector3(randf_range(1.6, 2.4), randf_range(1.0, 1.7), randf_range(.1, .6))
	var down := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at.origin + v * .25, at.origin + v * .25 + Vector3.DOWN * 5, Soldier.LAYER_WORLD))
	_shells.append([mi, v, Vector3(randf(), randf(), randf()) * 18, 0.0, down.position.y + .006 if down else -INF, 0])


func _process(delta: float) -> void:
	_drift(delta)
	_burn(delta)
	for s: Array in _shells:
		s[3] += delta
		s[1].y -= 9.8 * delta
		s[0].global_position += s[1] * delta
		s[0].rotate_x(s[2].x * delta)
		s[0].rotate_z(s[2].z * delta)
		if s[0].global_position.y < s[4] and s[1].y < 0.0:
			s[0].global_position.y = s[4]
			if s[5] == 0:
				Sfx.play_at("shell", s[0].global_position, -16, 9)
			s[5] += 1
			s[1] = Vector3(s[1].x * .45, -s[1].y * .32 if s[5] < 3 else 0.0, s[1].z * .45)
			s[2] = s[2] * .5 if s[5] < 3 else Vector3.ZERO
		if s[3] > SHELL_LIFE:
			s[0].queue_free()
	_shells = _shells.filter(func(s: Array) -> bool: return s[3] <= SHELL_LIFE)
