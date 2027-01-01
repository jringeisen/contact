class_name Effects
extends Node3D
## Short-lived visuals: tracers, flashes, impact dust, bullet marks, shell cases.

const SOIL := {"grass": Color(.27, .22, .15, .8), "leaves": Color(.25, .19, .13, .8), "mud": Color(.17, .13, .09, .85), "gravel": Color(.42, .39, .35, .8), "sand": Color(.62, .54, .42, .85), "hard": Color(.36, .35, .34, .7)}  ## what a bullet throws up there
const SHELL_LIFE := 2.5
const TRAIL_PUFFS := 420
const TRAIL_LIFE := 1.7
## For each kind of muzzle flash: the row of the sheet from ahead, how wide that is, the row from the side, how long that is
## and how wide. The unit is the size that `muzzle_flash` draws it at.
const FLASHES := {"small": [1, 1.25, 2, 1.5, .8], "rifle": [0, 2.0, 2, 2.2, 1.0], "wide": [1, 1.9, 3, 2.4, 1.9]}
const FLASH_OF := {"Sidearm": "small", "Machine pistol": "small", "Submachine gun": "small", "Shotgun": "wide", "Sniper rifle": "wide"}  ## by a gun's class; the rest are rifles
const BLAST_LIFE := 2.1  ## seconds from the bang to the last of the smoke

var marks := HitMarks.new()  ## bullet holes and scorches
var _ripples: Ripples  ## in a level with water
var _tracer_mesh := BoxMesh.new()
var _tracer_mat := StandardMaterial3D.new()
var _flash_mat := StandardMaterial3D.new()
var _flash_meshes := {}  ## four of each kind in FLASHES
var _smoke := {}  ## of guns: one MuzzleSmoke in the sun and one in the shade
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
var _spark_mat := StandardMaterial3D.new()
var _spark_mesh := BoxMesh.new()
var _ember_mesh := BoxMesh.new()
var _dwindle := Curve.new()  ## to nothing
var _cooling := Gradient.new()  ## the colour of something that glows, as it goes out
var _quad := QuadMesh.new()
var _burst_quad := QuadMesh.new()
var _stones: Array[ArrayMesh] = []  ## lumps that a blast throws
var _loose := []  ## pieces lying about: [body, age, what is seen of it], the oldest first
var _trail: MultiMeshInstance3D  ## the smoke behind rockets, all in one
var _trail_puffs := []  ## [where, drift, age, size, a number of its own], one for each instance in turn
var _trail_next := 0
var _leaves_at := 0  ## when leaves were last shot down, in milliseconds


func _ready() -> void:
	_tracer_mesh.size = Vector3(.018, .018, 1)
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(2.6, 1.9, 1.0, .75)
	_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(2.3, 1.8, 1.25)
	_flash_mat.albedo_texture = preload("res://textures/fire/muzzle.png")
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_near_flash = RifleModel.near(_flash_mat)
	for kind: String in FLASHES:
		_flash_meshes[kind] = range(4).map(func(i: int) -> ArrayMesh: return _flash_mesh(kind, i))
	_blast_mat = _flash_mat.duplicate()
	_blast_mat.albedo_color = Color(3.2, 2.1, 1.0)
	_blast_mat.albedo_texture = _spot([0, .12, .3, .6, 1], [Color(1, 1, 1, 1), Color(1, .85, .6, .75), Color(1, .6, .25, .28), Color(1, .4, .1, .06), Color(1, .3, .1, 0)])
	_blast_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_blast_mat.billboard_keep_scale = true
	_flame_mat = _blast_mat.duplicate()
	_flame_mat.albedo_color = Color(2.4, 1.7, 1.0)
	_flame_mat.albedo_texture = _spot([0, .08, .2, .4, .65, 1], [Color(1, 1, 1, 1), Color(1, .9, .7, .7), Color(1, .75, .45, .22), Color(1, .6, .3, .06), Color(1, .5, .2, .012), Color(1, .5, .2, 0)])
	add_child(marks)
	_burst_quad.center_offset = Vector3(0, .46, 0)
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.vertex_color_use_as_albedo = true
	_spark_mat.albedo_color = Color(2.3, 2.3, 2.3)
	_spark_mesh.size = Vector3(.003, .2, .003)
	_spark_mesh.material = _spark_mat
	_dwindle.add_point(Vector2(0, 1))
	_dwindle.add_point(Vector2(1, 0))
	_cooling.offsets = [0.0, .3, 1.0]
	_cooling.colors = [Color(1, .86, .62), Color(1, .5, .16), Color(.5, .09, .01)].map(Materials.vertex)
	_ember_mesh.size = Vector3.ONE * .016
	_ember_mesh.material = _spark_mat
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(.38, .32, .26)
	earth.roughness = 1
	for i in 3:
		_stones.append(_stone(i, earth))
	_shell_mesh.top_radius = .0035
	_shell_mesh.bottom_radius = .0045
	_shell_mesh.height = .036
	_shell_mesh.radial_segments = 8
	_lever_mesh.size = Vector3(.009, .048, .003)
	_lever_mat = Materials.get_material("metal", Color(.45, .45, .44), .2, .8, false)
	_shell_mat = Materials.get_material("metal", Color(1.2, .85, .35), .2, .9, false)


## Draws one of everything at a place in view, so that nothing is prepared in a fight.
## `sides` are those whose soldiers are to be dressed in all that can be bought; it is enough to do that once.
func rehearse(at: Vector3, right: Vector3, sides := []) -> void:
	var here := Node3D.new()
	add_child(here)
	here.global_position = at
	for kind: String in FLASHES:
		muzzle_flash(here, true, 1.0, 1.0, kind, 60.0)  # until `clear`: a frame takes longer here than a flash lasts
		muzzle_flash(here, false, 1.0, 1.0, kind, 60.0)
	smoulder(here, 1.0)
	tracer(at - right * 3, at + right * 3, 60.0)
	for kind: String in ["metal", "wood", "dirt", "hard", "body", "plate", "helmet"]:
		impact(at, Vector3.UP, kind, true, false)
	marks.rehearse(at)
	splash(at, 1.0, false)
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
	if sides:
		GearView.rehearse(here, sides)
		for finish: String in Materials.FINISHES:
			for near: bool in [true, false]:
				here.add_child(RifleModel.new(near, "glock", {"finish": finish}))
	Materials.light(here)
	for i in 3:
		trail(at + right * i)
	launch(at, at, right)


## Takes away everything there is, but for smoke that is really there.
func clear() -> void:
	for c in get_children():
		if not c is SmokeView and c != marks and c != _ripples:
			c.queue_free()
	marks.clear()
	_shells.clear()
	_loose.clear()
	_bursts.clear()
	_smoke.clear()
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


## A shot from a gun in someone's hands: the flash and a wisp of smoke. `aim` is how far the player looks through the
## sight: then the flash is smaller and there is next to no smoke, as both would hide what is aimed at.
func shot(muzzle: Node3D, gun: WeaponStats, first_person: bool, aim := 0.0) -> void:
	muzzle_flash(muzzle, first_person, 1.0 - .6 * aim, 1.0, FLASH_OF.get(Armory.weapon(gun.id).get("class", ""), "rifle"))
	smoulder(muzzle, 1.0 - .9 * aim)


func smoulder(muzzle: Node3D, strength: float) -> void:
	var at := muzzle.global_position
	var sunny := Fire.in_sun(get_world_3d(), at)
	if not _smoke.has(sunny):
		_smoke[sunny] = MuzzleSmoke.new(sunny)
		add_child(_smoke[sunny])
	(_smoke[sunny] as MuzzleSmoke).puff(muzzle, -muzzle.global_basis.z.normalized(), strength)


## `kind` is one of FLASHES, `lasts` in seconds.
func muzzle_flash(at: Node3D, first_person: bool, scale_by := 1.0, glow := 1.0, kind := "rifle", lasts := .035) -> void:
	var size := randf_range(.10, .16) * (1.0 if first_person else 1.35) * scale_by  # from ahead it must not cover the head of who fires
	var flash := Node3D.new()  # not scaled, for the sake of the light
	at.add_child(flash)
	Parts.add(flash, _flash_meshes[kind].pick_random(), _near_flash if first_person else _flash_mat, Vector3.ZERO, Vector3(0, 0, randf() * TAU), false).scale = Vector3.ONE * size
	var light := OmniLight3D.new()
	light.light_color = Color(1, .72, .38)
	light.light_energy = 2.2 * glow
	light.omni_range = 7
	flash.add_child(light)
	get_tree().create_timer(lasts).timeout.connect(flash.queue_free)


## One picture from ahead and two crossed ones from the side, out of textures/fire/muzzle.png. Its rows are in FLASHES.
func _flash_mesh(kind: String, which: int) -> ArrayMesh:
	var f: Array = FLASHES[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = f[1] / 2
	_picture(st, [Vector3(-half, half, -.02), Vector3(half, half, -.02), Vector3(half, -half, -.02), Vector3(-half, -half, -.02)], f[0], which)
	half = f[4] / 2
	for side: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		var back := Vector3(0, 0, f[3] * .05)  # the muzzle is a little way into the picture
		var ahead := Vector3(0, 0, -f[3] * .95)
		_picture(st, [back + side * half, ahead + side * half, ahead - side * half, back - side * half], f[2], (which + int(side.y)) % 4)
	return st.commit()


## Corners go round from the top left.
func _picture(st: SurfaceTool, corners: Array, row: int, column: int) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv((Vector2(column, row) + [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][i]) / 4.0)
		st.add_vertex(corners[i])


## `lasts` is in seconds; without it the speed of a bullet decides.
func tracer(from: Vector3, to: Vector3, lasts := 0.0) -> void:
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
	tw.tween_property(mi, "global_position", to - dir * streak / 2, lasts if lasts else length / 420.0)
	tw.tween_callback(mi.queue_free)


func impact(point: Vector3, normal: Vector3, kind: String, bullet := true, heard := true) -> void:
	if kind == "none":
		return
	if kind == "air":  # an aircraft: sparks, and no mark left hanging there
		_sparks(point, normal, 14, 9.0)
		if heard:
			Sfx.play_at("impact_metal", point, -6, 45)
		return
	if kind in ["body", "plate", "helmet"]:
		_hit_someone(point, normal, kind)
		kind = "body"
	else:
		var what := marks.hole(point, normal, kind) if bullet else HitMarks.BY_KIND.get(kind, "concrete") as String
		var look: Array = HitMarks.LOOKS[what]
		var earth := Sfx.earth(kind, point)
		_dust_off(point, normal, SOIL.get(earth, look[3]))
		if not bullet:
			return
		match what:
			"metal":
				_sparks(point, normal)
			"gravel", "sand", "snow", "slush":  # clods thrown up
				_puff(point, normal, Color((SOIL.get(earth, look[3]) as Color).darkened(.2), .9), 6, .5, 4.5, .45)
				if earth == "leaves":
					_chips(point, normal, Color(.34, .24, .13))
			"wood", "boards", "peeling":  # splinters
				_chips(point, normal, Color(.62, .47, .30))
				_bits(point, normal, Color(.16, .12, .09), 4, Vector3(.030, .010, .016), 2.6, Vector3.ZERO, .7)  # and bark or old paint
			"fabric":
				pass
			_:
				_chips(point, normal, look[2])
	if not bullet:
		return
	if heard:
		var earth := Sfx.earth(kind, point)
		if earth in ["gravel", "sand"]:
			kind = earth
		Sfx.play_at("impact_" + (kind if kind in ["body", "metal", "wood", "dirt", "gravel", "sand"] else "dirt" if kind == "snow" else "hard"), point, -9, 32)


## Dust that leaves a surface fast, then hangs for a moment. No wider or longer than half a metre and .6 s, as it must not
## hide anyone.
func _dust_off(point: Vector3, normal: Vector3, tint: Color) -> void:
	_puff(point, normal, Color(tint, minf(1.0, tint.a * 1.15)), 7, .42, 6.0, .2, 13)
	_puff(point, normal, tint, 9, .85, 1.5, .6, 38)


## What a bullet does to someone: dust and a little blood from cloth, grey chips from an armor plate, sparks from a helmet.
func _hit_someone(point: Vector3, normal: Vector3, kind: String) -> void:
	match kind:
		"plate":
			_puff(point, normal, Color(.46, .46, .45, .7), 7, .5, 3.0, .35, 40)
			_bits(point, normal, Color(.34, .35, .35), 9, Vector3(.020, .006, .014), 4.0, Vector3.ZERO, .5)
		"helmet":
			_puff(point, normal, Color(.42, .41, .38, .6), 4, .34, 2.6, .35, 40)
			_sparks(point, normal, 7, 7.0)
			_puff(point, normal, Color(.22, .025, .02, .8), 3, .36)
		_:
			_puff(point, normal, Color(.44, .40, .33, .55), 5, .5, 2.2, .45, 40)
			_puff(point, normal, Color(.22, .025, .02, .85), 5, .42, 3.0, .5, 30)


## A bullet that goes through a bush or the top of a tree brings some leaves down.
func through_leaves(from: Vector3, to: Vector3) -> void:
	var eye := get_viewport().get_camera_3d()
	var now := Time.get_ticks_msec()
	if eye == null or now - _leaves_at < 90:
		return
	var ray := PhysicsRayQueryParameters3D.create(from.move_toward(to, 1.5), to, Soldier.LAYER_LEAVES)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or eye.global_position.distance_to(hit.position) > 45.0:
		return
	_leaves_at = now
	var at: Vector3 = hit.position + (to - from).normalized() * .35
	Sfx.play_at("bush", at, -14, 22, 1.15)
	for i in 2:
		_bits(at, Vector3.UP, [Color(.17, .20, .06), Color(.26, .20, .08)][i], 4, Vector3(.045, .003, .030), .7, (to - from).normalized() * .8, 1.6, -2.2)


## For a level with water, before the first splash.
func wet(level: Level) -> void:
	_ripples = Ripples.new(level)
	add_child(_ripples)


## Rings and drops where something goes into the water. Size 1 is someone wading at a run.
func splash(at: Vector3, size := 1.0, heard := true) -> void:
	if _ripples == null:
		return
	_ripples.ring(at, size)
	if heard:
		Sfx.play_at("splash", at, -6 + minf(6, size * 1.5), 30 + size * 8, 1.25 - minf(.5, size * .1))
	var eye := get_viewport().get_camera_3d()
	if size >= .5 and (size > 2.0 or eye == null or eye.global_position.distance_to(at) < 35.0):
		_ripples.drops(at, size)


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
	g.plunged.connect(func() -> void: splash(g.global_position, .8))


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


## From under the hood of a damaged car: thin and pale at first, thick and dark later.
func engine_smoke(at: Vector3, heavy: bool) -> void:
	if heavy:
		_puff(at, Vector3.UP, Color(.09, .09, .09, .8), 4, 7.5, 1.8, 1.9)
	else:
		_puff(at, Vector3.UP, Color(.62, .62, .62, .34), 2, 5.0, 1.4, 1.3)


## A car running into something solid that hard, 0 to 1.
func crash(at: Vector3, normal: Vector3, surface: String, strength: float, going: Vector3) -> void:
	var on := going.slide(normal) * .25
	match surface:
		"wood":
			_bits(at, normal, Color(.62, .47, .30), int(lerpf(6, 26, strength)), Vector3(.11, .012, .022), 2.5 + 5 * strength, on)
			_puff(at, normal, Color(.42, .34, .25, .55), int(lerpf(6, 16, strength)), lerpf(1.2, 3.4, strength), 2.6, 1.0)
		"metal", "car":
			_sparks(at, normal, int(lerpf(10, 40, strength)), 6 + 8 * strength)
			_bits(at, normal, Color(.24, .25, .22), int(lerpf(3, 12, strength)), Vector3(.05, .006, .04), 2.5 + 4 * strength, on)
		"dirt", "snow":
			_puff(at, normal, Color(.36, .32, .25, .6), int(lerpf(8, 20, strength)), lerpf(1.6, 4.0, strength), 3.0, 1.1)
			_bits(at, normal, Color(.16, .13, .10), int(lerpf(4, 16, strength)), Vector3(.05, .035, .05), 2.5 + 4 * strength, on)
		_:
			_puff(at, normal, Color(.60, .58, .54, .65), int(lerpf(8, 22, strength)), lerpf(1.4, 4.2, strength), 3.0, 1.2)
			_bits(at, normal, Color(.58, .56, .52), int(lerpf(4, 20, strength)), Vector3(.05, .035, .045), 2.5 + 4 * strength, on)
			_sparks(at, normal, int(lerpf(4, 22, strength)), 5 + 6 * strength)
	if strength > .3 and surface != "dirt":  # flakes of its own paint
		_bits(at, normal, Color(.20, .22, .15), int(10 * strength), Vector3(.03, .004, .025), 3 + 3 * strength, on)


## Something dragged along a surface, for a moment.
func scrape(at: Vector3, normal: Vector3, surface: String, going: Vector3) -> void:
	if surface == "wood":
		_bits(at, normal, Color(.62, .47, .30), 2, Vector3(.06, .008, .014), 2.0, going * .3)
	elif surface in ["dirt", "snow"]:
		_puff(at, normal, Color(.36, .32, .25, .4), 2, 1.4, 1.5, .7)
	else:
		_sparks(at, (normal * .5 - going.normalized()).normalized(), 7, 4.0 + minf(9.0, going.length() * .5))


## Glass flying out of a lamp or a windshield.
func glass(at: Vector3, normal: Vector3, amount: int) -> void:
	_bits(at, normal, Color(.80, .86, .88), amount, Vector3(.022, .003, .018), 3.2, Vector3.ZERO)


## A crate or a stall falling to pieces, hit at that speed.
func shatter(what: Breakable, going: Vector3) -> void:
	var size := what.size
	if not _puffs.has(what.color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = what.color
		mat.roughness = .9
		_puffs[what.color] = mat
	for i in 7:
		var plank := MeshInstance3D.new()
		plank.mesh = BoxMesh.new()
		plank.mesh.size = Vector3(clampf(size.x * randf_range(.4, .8), .3, 1.5), .025, randf_range(.09, .16))
		plank.material_override = _puffs[what.color]
		add_child(plank)
		plank.global_transform = Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, 0)), what.middle + Vector3(randf_range(-.4, .4) * size.x, randf_range(-.3, .4) * size.y, randf_range(-.4, .4) * size.z))
		toss(plank, plank.get_aabb(), going * randf_range(.35, .95) + Vector3(randf_range(-2, 2), randf_range(1.5, 4.5), randf_range(-2, 2)), 9.0)
		plank.queue_free()
	_bits(what.middle, Vector3.UP, what.color, 22, Vector3(.12, .012, .025), 5.0, going * .4)
	_puff(what.middle, Vector3.UP, Color(.45, .38, .30, .5), 10, 2.4, 2.4, 1.0)


## Lets a piece fly as a thing of its own that falls and lies there for a while. `box` is its size in its own space.
## The piece itself is taken away.
func toss(what: MeshInstance3D, box: AABB, speed: Vector3, spin: float) -> void:
	var t := Tuning.crash()
	if t.most_debris < 1:
		what.hide()
		return
	while _loose.size() >= int(t.most_debris):
		_loose.pop_front()[0].queue_free()
	var b := RigidBody3D.new()
	b.collision_layer = 0
	b.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	b.mass = 4.0
	b.angular_damp = 1.0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size.max(Vector3.ONE * .05)
	b.add_child(shape)
	add_child(b)
	b.global_transform = what.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, box.get_center())
	b.reset_physics_interpolation()
	var piece: MeshInstance3D = what.duplicate()
	b.add_child(piece)
	piece.transform = Transform3D(Basis.IDENTITY, -box.get_center())
	b.linear_velocity = speed
	b.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spin
	what.hide()
	_loose.append([b, 0.0, piece])


## Kicked up by a wheel.
func dust(at: Vector3) -> void:
	_puff(at, Vector3.UP, Color(.36, .32, .25, .45), 2, 7.0, 1.2, 1.1)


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
		_ring(at, size)
	_embers(at, size)
	_sparks(at + Vector3.UP * .1, Vector3.UP, 26, 16.0)
	marks.scorch(at, size)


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
	for stone in _stones:
		var p := _particles(8, 1.1, Vector3.UP, 62, 4 * size, 11 * size, stone)
		p.angle_max = 360
		p.scale_amount_min = .4
		p.scale_amount_max = 1.7
		_let_go(p, at + Vector3.UP * .1)


## Glowing bits that sail out of a blast and go out as they fall.
func _embers(at: Vector3, size: float) -> void:
	var p := _particles(14, 1.15, Vector3.UP, 70, 2.5 * size, 7.5 * size, _ember_mesh)
	p.gravity = Vector3(0, -6.5, 0)
	p.damping_min = .5
	p.damping_max = 2.0
	p.scale_amount_min = .5
	p.scale_amount_curve = _dwindle
	p.color_ramp = _cooling
	_let_go(p, at + Vector3.UP * .2)


## Dust driven outwards along the ground. It stays below the knee and is gone in .3 s, so that it hides nobody.
func _ring(at: Vector3, size: float) -> void:
	var p := _particles(20, .3, Vector3.RIGHT, 180, 9 * size, 13 * size, _quad)
	p.flatness = 1.0
	p.gravity = Vector3.ZERO
	p.damping_min = 22 * size
	p.damping_max = 30 * size
	p.scale_amount_min = .3
	p.scale_amount_max = .5
	p.anim_offset_max = 1.0
	var tint := Materials.vertex(Color(.42, .37, .30, .5))
	var fade := Gradient.new()
	fade.set_color(0, tint)
	fade.set_color(1, Color(tint, 0))
	p.color_ramp = fade
	p.material_override = Fire.puffs(Fire.in_sun(get_world_3d(), at + Vector3.UP * .2), true)
	_let_go(p, at + Vector3.UP * .12)


## A rough stone of eight faces, about 5 cm across.
func _stone(which: int, mat: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + which
	var at := []
	for way: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN]:
		at.append((way + Vector3(rng.randf_range(-.35, .35), rng.randf_range(-.35, .35), rng.randf_range(-.35, .35))) * rng.randf_range(.016, .032))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in 4:
		var a: Vector3 = at[1 + i]
		var b: Vector3 = at[1 + (i + 1) % 4]
		for corner: Vector3 in [at[0], a, b, at[5], b, a]:
			st.add_vertex(corner)
	st.generate_normals()
	st.set_material(mat)
	return st.commit()


## Particles that all leave at once, not yet let go. They are in their own space, or they would come out at the middle of the level.
func _particles(amount: int, life: float, way: Vector3, spread: float, slowest: float, fastest: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = 1
	p.amount = amount
	p.lifetime = life
	p.direction = way
	p.spread = spread
	p.initial_velocity_min = slowest
	p.initial_velocity_max = fastest
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _let_go(p: CPUParticles3D, at: Vector3) -> void:
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + .3).timeout.connect(p.queue_free)


func _puff(point: Vector3, normal: Vector3, tint: Color, amount: int, size: float, speed := 2.6, life := .7, spread := -1.0) -> void:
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
	p.spread = spread if spread >= 0.0 else 32.0 if speed < 3 else 75.0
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
	_bits(point, normal, color, 6, Vector3(.018, .006, .010), 4.5, Vector3.ZERO, .45)


## Small pieces that fly off and fall. `along` is the speed they have anyway.
func _bits(point: Vector3, normal: Vector3, color: Color, amount: int, size: Vector3, speed: float, along: Vector3, life := .9, pull := -9.8) -> void:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = 1
	p.amount = maxi(1, amount)
	p.lifetime = life
	var way := normal * speed * .7 + along
	p.direction = way.normalized()
	p.spread = 40
	p.initial_velocity_min = way.length() * .45
	p.initial_velocity_max = way.length() * 1.4
	p.gravity = Vector3(0, pull, 0)
	p.angle_max = 360
	p.scale_amount_min = .5
	p.scale_amount_max = 1.3
	var m := BoxMesh.new()
	m.size = size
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
	get_tree().create_timer(life + .35).timeout.connect(p.queue_free)


## Streaks that point the way they fly, get shorter and turn from white to orange. A few fall slowly after.
func _sparks(point: Vector3, normal: Vector3, amount := 9, speed := 8.0) -> void:
	var p := _particles(amount, .28, normal, 55, 3, speed, _spark_mesh)
	p.particle_flag_align_y = true
	p.scale_amount_min = .5
	p.scale_amount_curve = _dwindle
	p.color_ramp = _cooling
	_let_go(p, point + normal * .02)
	var slow := _particles(maxi(2, amount / 4), .6, normal, 65, 1.0, 3.0, _ember_mesh)
	slow.scale_amount_min = .25
	slow.scale_amount_max = .5
	slow.scale_amount_curve = _dwindle
	slow.color_ramp = _cooling
	_let_go(slow, point + normal * .02)


## The lever springs off as the grenade leaves the hand.
func _spring_lever(g: Grenade) -> void:
	eject_shell(Transform3D(Basis.IDENTITY, g.global_position))
	var s: Array = _shells[-1]
	s[0].mesh = _lever_mesh
	s[0].material_override = _lever_mat
	s[1] = g.velocity * .35 + Vector3(randf_range(-1, 1), randf_range(1, 2), randf_range(-1, 1))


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
	for l: Array in _loose:
		l[1] += delta
		if l[1] > Tuning.crash().debris_time:  # sinks away
			l[2].scale = Vector3.ONE * maxf(.02, 1.0 - (l[1] - Tuning.crash().debris_time) * 2.0)
	while _loose and _loose[0][1] > Tuning.crash().debris_time + .5:
		_loose.pop_front()[0].queue_free()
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
