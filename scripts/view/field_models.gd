class_name FieldModels
extends RefCounted
## What only Closing Ground has: the transport helicopter, parachutes, the open car, and the small things lying
## about. Built from shapes here, in metres, pointing along -z. The designs are made up.

const OLIVE := Color(.245, .265, .215)
const SAND := Color(.43, .385, .295)
const DARK := Color(.085, .09, .095)
const WHEELS := [Vector3(-.78, .39, -1.27), Vector3(.78, .39, -1.27), Vector3(-.78, .39, 1.25), Vector3(.78, .39, 1.25)]
const WHEEL := .39  ## radius
const RISERS := 1.62  ## height at which a parachute's lines come together, over the feet
const SPAN := .80  ## half the angle a canopy covers, radians
const LINES := 5.6  ## metres


const NOSE := [[-4.35, -.34, .02, .02, 2], [-4.22, -.33, .40, .28, 2.3], [-3.8, -.24, .76, .54, 2.6], [-3.1, .08, 1.0, .92, 2.9], [-2.3, .33, 1.10, 1.19, 3.4], [-1.35, .40, 1.14, 1.28, 4.6]]


## Part of the nose a little larger: from one angle round it to another, in degrees from the right over the top.
static func _pane(from_deg: float, to_deg: float, z0: float, z1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var at := func(z: float, deg: float) -> Vector3:
		var i := 0
		while i < NOSE.size() - 2 and NOSE[i + 1][0] < z:
			i += 1
		var k := inverse_lerp(NOSE[i][0], NOSE[i + 1][0], z)
		var r := range(5).map(func(j: int) -> float: return lerpf(NOSE[i][j], NOSE[i + 1][j], k))
		var v := Vector2.from_angle(deg_to_rad(deg))
		return Vector3(signf(v.x) * pow(absf(v.x), 2.0 / r[4]) * (r[2] + .014), r[1] + pow(absf(v.y), 2.0 / r[4]) * (r[3] + .014), z)
	const N := 7
	for i in N:
		for j in N:
			var p := func(x: int, y: int) -> Vector3: return at.call(lerpf(z0, z1, x / float(N)), lerpf(from_deg, to_deg, y / float(N)))
			for v: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				st.set_color(Materials.vertex(Parts.FACE))
				st.add_vertex(p.call(i + v.x, j + v.y))
	st.index()
	st.generate_normals()
	return st.commit()


## Two open doors with a floor that people stand on, see Royale.DOOR. `rotor` and `tail_rotor` are children to spin.
static func transport() -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := AirModels._coat(OLIVE)
	var dark := AirModels._coat(DARK)
	var inner := AirModels._coat(Color(.16, .165, .15))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.03, .04, .05)
	glass.roughness = .08
	glass.metallic_specular = .9
	# Nose, belly, roof and tail, round an open cabin.
	Parts.add(body, AirModels.hull(NOSE), paint)
	Parts.add(body, AirModels.hull([[-1.36, -.84, 1.14, .14, 5], [1.5, -.84, 1.14, .14, 5]]), paint)
	Parts.add(body, AirModels.hull([[-1.36, 1.50, 1.12, .20, 4], [1.5, 1.50, 1.12, .20, 4]]), paint)
	Parts.add(body, AirModels.hull([[1.45, .40, 1.14, 1.28, 4.6], [2.3, .52, 1.02, 1.12, 3.6], [3.3, .82, .58, .72, 3], [4.4, 1.02, .30, .40, 2.5], [8.3, 1.24, .16, .22, 2.2], [8.5, 1.24, .02, .02, 2]]), paint)
	# Cockpit windows: panes laid just over the nose.
	for pane: Array in [[14, 58, -3.20, -1.75], [122, 166, -3.20, -1.75], [66, 87, -3.72, -2.15], [93, 114, -3.72, -2.15]]:
		Parts.add(body, _pane(pane[0], pane[1], pane[2], pane[3]), glass)
	# Inside: floor, walls towards the cockpit and the tail, benches back to back.
	Parts.add(body, Parts.block(Vector3(2.26, .07, 2.84), .01), inner, Vector3(0, -.665, .07))
	Parts.add(body, Parts.block(Vector3(2.16, 2.05, .06), .01), inner, Vector3(0, .38, -1.36))
	Parts.add(body, Parts.block(Vector3(2.16, 2.05, .06), .01), inner, Vector3(0, .38, 1.50))
	Parts.add(body, Parts.block(Vector3(.74, .07, 2.2), .01), dark, Vector3(0, -.22, .07))
	Parts.add(body, Parts.block(Vector3(.06, .62, 2.2), .01), dark, Vector3(0, .12, .07))
	for z: float in [-.95, .07, 1.09]:
		Parts.add(body, Parts.block(Vector3(.62, .40, .05), .01), dark, Vector3(0, -.44, z))
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.33, 1.47]:  # door posts, with a rail to hold on to
			Parts.add(body, Parts.block(Vector3(.10, 2.0, .10), .015), paint, Vector3(1.06 * side, .38, z))
		Parts.add(body, Parts.block(Vector3(.05, .05, 2.8), .01), dark, Vector3(1.08 * side, 1.30, .07))
		Parts.add(body, Parts.block(Vector3(.045, 1.72, 1.62), .02), paint, Vector3(1.165 * side, .40, 2.42), Vector3(0, .05 * side, 0))  # the door, slid back
		Parts.add(body, Parts.block(Vector3(.05, .50, .56), .02), glass, Vector3(1.178 * side, .76, 2.22), Vector3(0, .05 * side, 0))
		# Engines on the roof, and wheels on struts.
		var e := Parts.add(body, AirModels.hull([[-1.0, 0, .16, .16, 2.4], [-.8, 0, .32, .30, 2.8], [1.1, 0, .34, .32, 2.8], [1.9, 0, .22, .22, 2.4]], 18), paint, Vector3(.58 * side, 1.86, .35))
		e.rotation.y = .03 * side
		Parts.tube(body, dark, .22, .16, Vector3(.58 * side, 1.86, -.66))
		Parts.tube(body, dark, .19, .46, Vector3(.62 * side, 1.87, 2.36), true, 16, .24)
		Parts.add(body, Parts.block(Vector3(.12, .62, .14), .02), paint, Vector3(1.10 * side, -1.10, -1.75), Vector3(0, 0, .30 * side))
		var tyre := Parts.add(body, Parts.turned([[-.11, .20], [-.07, .30], [.07, .30], [.11, .20]], 22), dark, Vector3(1.26 * side, -1.40, -1.75))
		tyre.rotation.y = PI / 2
	Parts.add(body, AirModels.hull([[-1.3, 1.80, .30, .16, 2.6], [-.5, 1.92, .52, .34, 3], [1.4, 1.92, .50, .32, 3], [2.8, 1.55, .20, .18, 2.4]], 20), paint)
	Parts.add(body, Parts.block(Vector3(.08, .5, .08), .01), dark, Vector3(0, .42, 7.0), Vector3(-.2, 0, 0))
	AirModels._fin(body, paint, [[1.2, 7.3], [1.2, 8.35], [3.0, 9.25], [3.0, 8.65]], .14)
	AirModels._wing(body, paint, [[.0, 7.4], [1.75, 7.6], [1.75, 8.15], [.0, 8.3]], .08, Vector3(0, 1.12, 0))
	Parts.tube(body, dark, .08, .7, Vector3(0, 2.35, .25), true, 12)
	body.get_child(-1).rotation = Vector3.ZERO
	Parts.merge(body)
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(.08, .08, .08, .15)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rotor := Node3D.new()
	rotor.name = "rotor"
	rotor.position = Vector3(0, 2.68, .25)
	root.add_child(rotor)
	Parts.add(rotor, Parts.ball(.30, .6), dark)
	for k in 4:
		var blade := Parts.add(rotor, Parts.block(Vector3(7.0, .04, .40), .01), dark)
		blade.transform = Transform3D(Basis(Vector3.UP, TAU * k / 4), Vector3.ZERO) * Transform3D(Basis(Vector3.BACK, .03), Vector3(3.6, 0, 0))
	Parts.merge(rotor)
	Parts.add(rotor, Parts.disc(7.1, 48), haze, Vector3.ZERO, Vector3(-PI / 2, 0, 0), false)
	var tail := Node3D.new()
	tail.name = "tail_rotor"
	tail.position = Vector3(.22, 2.85, 8.95)
	root.add_child(tail)
	for k in 2:
		Parts.add(tail, Parts.block(Vector3(.03, 2.5, .18), .006), dark, Vector3.ZERO, Vector3(PI / 2 * k, 0, 0))
	Parts.merge(tail)
	Parts.add(tail, Parts.disc(1.3, 28), haze, Vector3.ZERO, Vector3(0, PI / 2, 0), false)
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
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.vertex_color_use_as_albedo = true
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_mat.roughness = .95
	cloth_mat.metallic_specular = .2
	cloth_mat.backlight_enabled = true
	cloth_mat.backlight = Color(.06, .06, .055)
	Parts.add(root, st.commit(), cloth_mat)
	var cord := StandardMaterial3D.new()
	cord.albedo_color = Color(.12, .12, .11)
	cord.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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
	Parts.add(root, lines.commit(), cord, Vector3.ZERO, Vector3.ZERO, false)
	return root


static func _wheel(tyre: Material, rim: Material) -> Node3D:
	var n := Node3D.new()
	var turn := Node3D.new()
	turn.name = "turn"
	n.add_child(turn)
	var t := Parts.add(turn, Parts.lathe([[-.13, .23], [-.14, .34], [-.10, WHEEL], [.10, WHEEL], [.14, .34], [.13, .23]], 28), tyre)
	t.rotation.y = PI / 2
	for i in 16:  # tread, so that it can be seen to roll
		Parts.add(turn, Parts.block(Vector3(.25, .022, .05), .004), tyre, Vector3(0, cos(TAU * i / 16), sin(TAU * i / 16)) * (WHEEL + .004), Vector3(TAU * i / 16, 0, 0))
	var r := Parts.add(turn, Parts.turned([[-.10, .20], [-.09, .24], [.09, .24], [.10, .20], [.06, .10], [.10, .06]], 24), rim)
	r.rotation.y = PI / 2
	for i in 5:
		Parts.add(turn, Parts.block(Vector3(.225, .035, .035), .006), tyre, Vector3(0, cos(TAU * i / 5), sin(TAU * i / 5)) * .13)
	Parts.merge(turn)
	return n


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


## The open car. `wheel0` to `wheel3` are its wheels, front left first, each with a child `turn` that rolls;
## `steer` is the steering wheel.
static func car(sand: bool) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	var paint := AirModels._coat(SAND if sand else OLIVE)
	var dark := AirModels._coat(DARK)
	var seat := AirModels._coat(Color(.155, .15, .135))
	var steel := AirModels._coat(Color(.24, .245, .25))
	Parts.add(body, Parts.block(Vector3(1.50, .09, 3.7), .015), dark, Vector3(0, .40, 0))
	for x: float in [-.42, .42]:
		Parts.add(body, Parts.block(Vector3(.09, .13, 3.7), .015), dark, Vector3(x, .32, 0))
	# Bonnet and grille.
	Parts.add(body, Parts.plate(PackedVector2Array([Vector2(-1.90, .50), Vector2(-1.93, .92), Vector2(-1.82, 1.01), Vector2(-.80, 1.10), Vector2(-.62, 1.10), Vector2(-.62, .50)]), 1.12, .03), paint)
	Parts.add(body, Parts.block(Vector3(.86, .035, .84), .012), paint, Vector3(0, 1.075, -1.26), Vector3(-.088, 0, 0))
	for i in 7:
		Parts.add(body, Parts.block(Vector3(.045, .28, .03), .006), dark, Vector3(-.30 + i * .10, .74, -1.935))
	Parts.add(body, Parts.block(Vector3(1.62, .17, .12), .02), steel, Vector3(0, .50, -2.02))
	Parts.add(body, Parts.block(Vector3(1.62, .15, .10), .02), steel, Vector3(0, .50, 1.98))
	_bar(body, dark, [Vector3(-.50, .56, -2.05), Vector3(-.50, .98, -2.03), Vector3(.50, .98, -2.03), Vector3(.50, .56, -2.05)], .024)
	for side: float in [-1.0, 1.0]:
		# Mudguards over the wheels, a sill between them, and the side of the back.
		for z: float in [-1.27, 1.25]:
			Parts.add(body, Parts.plate(PackedVector2Array([Vector2(z - .60, .66), Vector2(z - .46, .87), Vector2(z - .24, .95), Vector2(z + .24, .95), Vector2(z + .46, .87), Vector2(z + .60, .66), Vector2(z + .56, .62), Vector2(z + .42, .82), Vector2(z + .22, .90), Vector2(z - .22, .90), Vector2(z - .42, .82), Vector2(z - .56, .62)]), .36, .012, 40.0), paint, Vector3(.76 * side, 0, 0))
		Parts.add(body, Parts.block(Vector3(.10, .34, 1.32), .02), paint, Vector3(.80 * side, .52, -.02))
		Parts.add(body, Parts.block(Vector3(.05, .46, 1.36), .015), paint, Vector3(.60 * side, .73, 1.27))
		Parts.add(body, Parts.block(Vector3(.22, .05, 1.10), .012), dark, Vector3(.90 * side, .36, -.02))
		var lamp := Parts.add(body, Parts.turned([[-.03, .085], [.0, .10], [.05, .10]], 20), steel, Vector3(.43 * side, .84, -1.94))
		lamp.name = "lamp"
		Parts.add(body, Parts.turned([[-.012, .05], [.0, .08], [.01, .08]], 18), AirModels._coat(Color(.62, .62, .57)), Vector3(.43 * side, .84, -1.975))
		Parts.add(body, Parts.block(Vector3(.10, .08, .03), .006), AirModels._coat(Color(.34, .04, .03)), Vector3(.66 * side, .70, 1.965))
		# Mirror.
		_bar(body, dark, [Vector3(.66 * side, 1.12, -.66), Vector3(.88 * side, 1.24, -.60)], .010)
		Parts.add(body, Parts.block(Vector3(.16, .12, .03), .01), dark, Vector3(.90 * side, 1.28, -.60))
	Parts.add(body, Parts.block(Vector3(1.24, .50, .05), .015), paint, Vector3(0, .73, 1.93))
	Parts.add(body, Parts.block(Vector3(1.24, .34, .10), .03), dark, Vector3(0, .98, -.56), Vector3(.2, 0, 0))  # dashboard
	# Cage and windscreen frame.
	for side: float in [-1.0, 1.0]:
		_bar(body, dark, [Vector3(.66 * side, .95, -.68), Vector3(.60 * side, 1.62, -.36), Vector3(.60 * side, 1.84, .50), Vector3(.62 * side, 1.82, .62), Vector3(.66 * side, .55, .62)])
		_bar(body, dark, [Vector3(.60 * side, 1.82, .62), Vector3(.62 * side, 1.02, 1.90)])
	for p: Array in [[1.62, -.36], [1.84, .52], [1.06, -.68]]:
		_bar(body, dark, [Vector3(-.60, p[0], p[1]), Vector3(.60, p[0], p[1])])
	for i in 4:
		var c: Vector3 = Car.SEATS[i]
		Parts.add(body, Parts.block(Vector3(.50, .13, .50), .035), seat, Vector3(c.x, c.y + .33, c.z + .06))
		Parts.add(body, Parts.block(Vector3(.48, .60, .11), .035), seat, Vector3(c.x, c.y + .66, c.z + .36), Vector3(.16, 0, 0))
	Parts.add(body, Parts.block(Vector3(.34, .44, .16), .03), paint, Vector3(.40, .88, 2.04))  # a can of fuel
	var spare := Parts.add(body, Parts.lathe([[-.10, .20], [-.11, .32], [-.08, .37], [.08, .37], [.11, .32], [.10, .20]], 24), dark, Vector3(-.26, .92, 2.08))
	spare.scale = Vector3.ONE * .9
	Parts.merge(body)
	var pane := StandardMaterial3D.new()
	pane.albedo_color = Color(.55, .66, .68, .13)
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.roughness = .05
	pane.metallic_specular = .8
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	Parts.add(body, Parts.block(Vector3(1.20, .62, .008), .002), pane, Vector3(0, 1.33, -.52), Vector3(.52, 0, 0), false)
	var steer := Node3D.new()
	steer.name = "steer"
	steer.position = STEER
	steer.rotation.x = -.95
	root.add_child(steer)
	var ring := TorusMesh.new()
	ring.inner_radius = .165
	ring.outer_radius = .195
	ring.rings = 28
	ring.ring_segments = 8
	Parts.add(steer, ring, dark)
	for a: float in [0.0, TAU / 3, TAU * 2 / 3]:
		Parts.add(steer, Parts.block(Vector3(.035, .015, .18), .004), dark, Basis(Vector3.UP, a) * Vector3(0, 0, .09), Vector3(0, a, 0))
	_bar(body, dark, [STEER, STEER + Vector3(0, -.22, -.28)], .02)
	for i in 4:
		var w := _wheel(dark, steel)
		w.name = "wheel%d" % i
		w.position = WHEELS[i]
		root.add_child(w)
	return root


const STEER := Vector3(-.42, 1.07, -.22)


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
