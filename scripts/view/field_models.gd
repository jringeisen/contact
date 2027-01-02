class_name FieldModels
extends RefCounted
## What only Closing Ground has: the transport helicopter and the armoured truck, which are models by others (see CREDITS.md),
## and parachutes and the small things lying about, built from shapes here. In metres, pointing along -z.

const DARK := Color(.085, .09, .095)
const WHEELS := [Vector3(-.862, .529, -1.628), Vector3(.862, .529, -1.628), Vector3(-.862, .529, 1.422), Vector3(.862, .529, 1.422)]
const WHEEL := .529  ## radius
const STEER := Vector3(-.386, 1.265, -.518)
const STEER_TILT := .84  ## how far its axis leans back from straight up
const STEER_AXIS := Vector3(0, .667, .745)
const TINT := Color(.92, .92, .88)  ## of the truck, whose paint is rather pale under our sky
const ROTOR := Vector3(0, 2.484, -.235)
const TAIL_ROTOR := Vector3(.467, 2.38, 10.30)
const RISERS := 1.62  ## height at which a parachute's lines come together, over the feet
const SPAN := .80  ## half the angle a canopy covers, radians

## Kept, as what the graphics card has prepared for a material goes with the last one of its kind.
static var _cloth: StandardMaterial3D
static var _cord: StandardMaterial3D
const LINES := 5.6  ## metres
const VEHICLES := "res://models/vehicles/%s"

static var _paints := {}  ## name of a surface -> its material


## A model from models/vehicles (made by tools/make_vehicles.py): each of its parts as a child of that name.
static func _model(file: String) -> Dictionary:
	var scene: Node = (load(VEHICLES % file) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var n := MeshInstance3D.new()
		n.mesh = mi.mesh
		for i in mi.mesh.get_surface_count():
			n.set_surface_override_material(i, _paint(mi.mesh.surface_get_material(i).resource_name))
		out[str(mi.name)] = n
	scene.free()
	return out


static func _paint(name: String) -> Material:
	if _paints.has(name):
		return _paints[name]
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # much of it is a single sheet
	m.roughness = .7
	m.metallic_specular = .4
	match name:
		"dark":
			m.albedo_color = Color(.075, .08, .08)
		"seats":
			m.albedo_color = Color(.20, .185, .145)
			m.roughness = .95
		"glass":
			m.albedo_color = Color(.035, .045, .05, .72)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = .06
			m.metallic_specular = .9
		"tiger_glass":
			var pane := ShaderMaterial.new()
			pane.shader = preload("res://scripts/view/cracked.gdshader")
			_paints[name] = pane
			return pane
		"tiger_hull", "tiger_gear":  # can be dented
			var skin := ShaderMaterial.new()
			skin.shader = preload("res://scripts/view/dented.gdshader")
			skin.set_shader_parameter("tint", TINT)
			skin.set_shader_parameter("colour_map", load(VEHICLES % (name + "_colour.jpg")))
			skin.set_shader_parameter("arm_map", load(VEHICLES % (name + "_arm.jpg")))
			_paints[name] = skin
			return skin
		_:
			var pictures := VEHICLES % ("transport" if name == "hull" else name)
			if name.begins_with("tiger"):
				m.albedo_color = TINT
			m.albedo_texture = load(pictures + "_colour.jpg")
			m.roughness_texture = load(pictures + "_arm.jpg")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.roughness = 1.0
			m.metallic = 1.0
			m.metallic_texture = m.roughness_texture
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_paints[name] = m
	return m


## Two open doors with a floor whose edge people sit on, see Royale.DOOR. `rotor` and `tail_rotor` are children to spin.
static func transport() -> Node3D:
	var root := Node3D.new()
	var parts := _model("transport.glb")
	root.add_child(parts.body)
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(.08, .08, .08, .15)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	for row: Array in [["rotor", ROTOR, 8.1, Vector3(-PI / 2, 0, 0)], ["tail_rotor", TAIL_ROTOR, 1.5, Vector3(0, PI / 2, 0)]]:
		var n := Node3D.new()
		n.name = row[0]
		n.position = row[1]
		root.add_child(n)
		n.add_child(parts[row[0]])
		Parts.add(n, Parts.disc(row[2], 48), haze, Vector3.ZERO, row[3], false)
	return root


## An open canopy over someone whose feet are at the origin, and its lines. `cloth` and `trim` colour its cells.
static func canopy(cloth: Color, trim: Color) -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	const CELLS := 9
	# From the nose over the top to the tail and back underneath: [z, height].
	var section := [[-1.40, .02], [-1.25, .22], [-.75, .36], [.0, .30], [.8, .14], [1.45, .0], [.8, .0], [.0, -.02], [-.75, -.02], [-1.28, -.06]]
	var rib := func(k: float) -> Transform3D:
		var a := lerpf(-SPAN, SPAN, k / CELLS)
		return Transform3D(Basis(Vector3.BACK, -a), Vector3(sin(a) * LINES, cos(a) * LINES + RISERS, 0))
	for c in CELLS:
		for half in 2:  # cells bulge between their ribs
			var a: Transform3D = rib.call(c + half * .5)
			var b: Transform3D = rib.call(c + half * .5 + .5)
			st.set_color(Materials.vertex(trim if c % 4 == 0 else cloth))
			for i in section.size():
				var p: Array = section[i]
				var q: Array = section[(i + 1) % section.size()]
				if i == section.size() - 1:
					continue  # the nose is open
				var puff := func(at: Array, edge: bool) -> Vector3: return Vector3(0, at[1] * (1.0 if edge else 1.28) + (0.0 if edge else .03), at[0])
				var v := [a * puff.call(p, half == 0), b * puff.call(p, half == 1), b * puff.call(q, half == 1), a * puff.call(q, half == 0)]
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(v[k])
	st.index()
	st.generate_normals()
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.vertex_color_use_as_albedo = true
		_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cloth.roughness = .95
		_cloth.metallic_specular = .2
		_cloth.backlight_enabled = true
		_cloth.backlight = Color(.06, .06, .055)
	Parts.add(root, st.commit(), _cloth)
	if _cord == null:
		_cord = StandardMaterial3D.new()
		_cord.albedo_color = Color(.12, .12, .11)
		_cord.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	for c in range(0, CELLS + 1):
		var at: Transform3D = rib.call(c)
		for z: float in [-1.1, -.35, .45, 1.2]:
			lines.add_vertex(at * Vector3(0, 0, z))
			lines.add_vertex(Vector3(-.20 if c < CELLS / 2.0 else .20, RISERS + .35, .02 + z * .03))
	for side: float in [-1.0, 1.0]:
		lines.add_vertex(Vector3(.20 * side, RISERS + .35, .02))
		lines.add_vertex(Vector3(.17 * side, RISERS - .20, .02))
	Parts.add(root, lines.commit(), _cord, Vector3.ZERO, Vector3.ZERO, false)
	return root


static func _bar(to: Node3D, mat: Material, points: Array, r := .028) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r
		c.height = a.distance_to(b) + r
		c.radial_segments = 10
		c.rings = 1
		var mi := Parts.add(to, c, mat)
		var y := (b - a).normalized()
		var x := y.cross(Vector3(.3, .2, .9)).normalized()
		mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2)


## The truck. `body` holds what a crash can bend or tear off, each part in the truck's own space; `wheel0` to `wheel3` are its wheels, front left first, each with a child `turn` that rolls;
## `steer` is the steering wheel.
static func car() -> Node3D:
	var root := Node3D.new()
	var parts := _model("tiger.glb")
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	for part: String in parts:
		if part != "wheel":
			parts[part].name = "shell" if part == "body" else part
			body.add_child(parts[part])
	# What is seen under the hood once it is gone.
	var engine := Node3D.new()
	var iron := AirModels._coat(Color(.09, .09, .085))
	for block: Array in [[Vector3(.34, .34, .62), Vector3(0, .82, -1.0)], [Vector3(.12, .12, .50), Vector3(-.22, .94, -1.0)], [Vector3(.60, .46, .06), Vector3(0, .80, -1.40)], [Vector3(.20, .16, .22), Vector3(.24, .92, -.78)], [Vector3(.30, .05, .54), Vector3(0, 1.01, -1.0)]]:
		Parts.add(engine, Parts.block(block[0], .02), iron, block[1])
	Parts.merge(engine)
	var lump := engine.get_child(engine.get_child_count() - 1)
	engine.remove_child(lump)
	engine.free()
	lump.name = "engine"
	lump.position = Vector3(0, .28, -.65)
	body.add_child(lump)
	# Theirs is empty inside: what those in the hatch stand on, and a wheel to hold on to.
	Parts.add(body, Parts.block(Vector3(1.30, .05, .55), .01), iron, Vector3(0, .91, .55)).name = "stand"
	var steer := Node3D.new()
	steer.name = "steer"
	steer.position = STEER
	root.add_child(steer)
	var rim := TorusMesh.new()
	rim.inner_radius = .165
	rim.outer_radius = .195
	rim.rings = 24
	rim.ring_segments = 8
	Parts.add(steer, rim, iron, Vector3.ZERO, Vector3(STEER_TILT, 0, 0))
	for i in 4:
		var w := Node3D.new()
		w.name = "wheel%d" % i
		w.position = WHEELS[i]
		root.add_child(w)
		var turn := Node3D.new()
		turn.name = "turn"
		w.add_child(turn)
		var one: MeshInstance3D = parts.wheel.duplicate()
		one.rotation.y = PI if i % 2 else 0.0  # made for the left side
		turn.add_child(one)
	parts.wheel.free()
	return root


## What a car turns into: burnt, on its rims, with nothing left that turns.
static func burn(n: Node3D) -> void:
	var soot := AirModels._coat(Color(.035, .032, .03))
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is StandardMaterial3D and mi.material_override.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			mi.hide()
		else:
			mi.material_override = soot
	for i in 4:
		var w: Node3D = n.get_node("wheel%d" % i)
		w.scale = Vector3(.8, .78, .78)
		w.position.y -= .09
		w.rotation = Vector3(0, .3 * (i - 1), .12 * (1 if i % 2 else -1))
	n.get_node("body").position.y = -.10
	n.get_node("body").rotation = Vector3(.02, 0, .03)


## Something to pick up that is not a gun, lying at the origin.
static func thing(kind: String) -> Node3D:
	var root := Node3D.new()
	var olive := AirModels._coat(Color(.23, .25, .16))
	var dark := AirModels._coat(DARK)
	match kind:
		"tag":  # two plates on a chain
			var tin := AirModels._coat(Color(.55, .56, .55))
			_bar(root, dark, [Vector3(-.05, .006, -.10), Vector3(-.075, .006, 0), Vector3(-.02, .008, .06), Vector3(.05, .006, .02), Vector3(.045, .006, -.09), Vector3(-.05, .006, -.10)], .0022)
			for i in 2:
				Parts.add(root, Parts.block(Vector3(.03, .003, .052), .001), tin, Vector3(-.02 + .035 * i, .006 + .003 * i, .085)).rotation.y = .3 - .8 * i
		"crate":  # what comes down by parachute
			var wood := AirModels._coat(Color(.36, .30, .19))
			Parts.add(root, Parts.block(Vector3(.95, .62, .70), .015), wood, Vector3(0, .36, 0))
			for x: float in [-.3, .3]:
				Parts.add(root, Parts.block(Vector3(.09, .66, .74), .006), dark, Vector3(x, .36, 0))
				Parts.add(root, Parts.block(Vector3(.10, .06, .74), .006), wood, Vector3(x, .03, 0))
			Parts.add(root, Parts.block(Vector3(.30, .20, .72), .004), AirModels._coat(Color(.80, .42, .12)), Vector3(0, .40, 0))
		"radio":  # a set on a crate, with a tall aerial
			var wood := AirModels._coat(Color(.34, .27, .17))
			Parts.add(root, Parts.block(Vector3(.62, .46, .44), .012), wood, Vector3(0, .23, 0))
			Parts.add(root, Parts.block(Vector3(.46, .30, .26), .016), olive, Vector3(0, .61, 0))
			Parts.add(root, Parts.block(Vector3(.40, .22, .02), .004), dark, Vector3(0, .61, .135))
			for i in 3:
				Parts.add(root, Parts.turned([[-.012, .022], [.012, .018]], 12), olive, Vector3(-.12 + i * .09, .56, .152)).rotation.x = PI / 2
			_bar(root, dark, [Vector3(.17, .76, -.08), Vector3(.19, 1.6, -.09), Vector3(.24, 2.5, -.12)], .007)
			_bar(root, dark, [Vector3(-.10, .77, .05), Vector3(-.16, .80, .10), Vector3(-.20, .78, .14)], .018)
		"ammo":
			Parts.add(root, Parts.block(Vector3(.16, .17, .28), .008), olive, Vector3(0, .085, 0))
			Parts.add(root, Parts.block(Vector3(.17, .025, .29), .006), olive, Vector3(0, .182, 0))
			_bar(root, dark, [Vector3(0, .195, -.07), Vector3(0, .225, -.055), Vector3(0, .225, .055), Vector3(0, .195, .07)], .006)
			Parts.add(root, Parts.block(Vector3(.168, .035, .12), .002), AirModels._coat(Color(.62, .50, .16)), Vector3(0, .10, 0))
			for i in 5:
				var round_ := Parts.add(root, Parts.turned([[-.028, .0055], [.010, .0055], [.016, .004], [.030, .0008]], 10), AirModels._coat(Color(.55, .40, .16)), Vector3(.14, .007, -.08 + i * .035))
				round_.rotation.y = .5 + i * .7
		"armor":
			Parts.add(root, AirModels.wing(PackedVector2Array([Vector2(-.125, .15), Vector2(-.125, -.06), Vector2(-.07, -.15), Vector2(.07, -.15), Vector2(.125, -.06), Vector2(.125, .15)]), .030), AirModels._coat(Color(.16, .17, .17))).transform = Transform3D(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)), Vector3(0, .025, 0))
			Parts.add(root, Parts.block(Vector3(.17, .006, .05), .001), AirModels._coat(Color(.20, .38, .60)), Vector3(0, .043, .03))
		"frag":
			for i in 2:
				var ball := Parts.add(root, AirModels.hull([[-.045, 0, .012, .012, 2], [-.035, 0, .026, .026, 2], [0, 0, .033, .033, 2], [.033, 0, .026, .026, 2], [.05, 0, .014, .014, 2], [.075, 0, .012, .012, 2]], 14), olive, Vector3(-.05 + .11 * i, .034, .02 * i))
				ball.rotation.y = .6 + i * 1.9
				ball.scale = Vector3.ONE * 1.1
	Parts.merge(root)
	return root
