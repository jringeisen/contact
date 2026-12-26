class_name Wreck
extends RefCounted
## The downed transport helicopter: a cabin to walk through, with two side doors and a
## rear ramp, and a tail boom that broke off. The design is made up. Local axes are those
## of AirModels: the nose along -z, the cabin floor at y 0, in metres.

const OLIVE := Color(.40, .42, .33)
const LINING := Color(.46, .47, .42)
const CABIN := [-3.6, 4.4]  ## where the cabin begins and ends
const DOOR := [-2.4, -.2]  ## the side doors, along z
const DOOR_TOP := 1.95

# Cross-sections as [z, middle height, half width, half height, squareness].
const BODY := [[-7.3, .62, .05, .05, 2.0], [-7.15, .62, .42, .36, 2.2], [-6.7, .70, .80, .70, 2.5], [-6.1, .82, 1.08, .95, 2.9], [-5.4, .95, 1.27, 1.15, 3.3],
		[-4.6, 1.03, 1.38, 1.27, 3.9], [-3.6, 1.05, 1.42, 1.30, 4.4], [4.4, 1.05, 1.42, 1.30, 4.4], [5.2, 1.22, 1.34, 1.12, 4.0], [6.0, 1.45, 1.12, .86, 3.4]]
const BOOM := [[0.0, 0.0, .78, .74, 3.4], [3.5, .02, .66, .62, 3.2], [7.5, .05, .52, .48, 3.0], [10.6, .08, .40, .36, 2.8], [12.6, .1, .24, .28, 2.4], [12.75, .1, .04, .05, 2.0]]

const SIDES := 40


static func _ring(rings: Array, z: float, inset := 0.0) -> PackedVector3Array:
	var i := 0
	while i < rings.size() - 2 and z > rings[i + 1][0]:
		i += 1
	var k := clampf((z - rings[i][0]) / (rings[i + 1][0] - rings[i][0]), 0, 1)
	var r := []
	for j in 5:
		r.append(lerpf(rings[i][j], rings[i + 1][j], k))
	var out := PackedVector3Array()
	for s in SIDES:
		var v := Vector2.from_angle(TAU * s / SIDES)
		var p: float = 2.0 / r[4]
		out.append(Vector3(signf(v.x) * pow(absf(v.x), p) * maxf(.01, r[2] - inset), r[1] + signf(v.y) * pow(absf(v.y), p) * maxf(.01, r[3] - inset), z))
	return out


## A skin with thickness, open where `gone` says so for the middle of a panel. `coat`
## gives the colour at a place, and `glazed` the panels that are glass.
static func _shell(to: Node3D, rings: Array, at_z: Array, paint: Material, inside: Material, glass: Material, thick: float, gone: Callable, glazed: Callable, coat: Callable, xf: Transform3D) -> void:
	var tools := {}
	var tool := func(m: Material) -> SurfaceTool:
		if not tools.has(m):
			tools[m] = SurfaceTool.new()
			tools[m].begin(Mesh.PRIMITIVE_TRIANGLES)
		return tools[m]
	var outer := []
	var inner := []
	for z: float in at_z:
		outer.append(_ring(rings, z))
		inner.append(_ring(rings, z, thick))
	var kept := func(i: int, s: int) -> bool:
		if i < 0 or i >= at_z.size() - 1:
			return false
		s = posmod(s, SIDES)
		var n := (s + 1) % SIDES
		return not gone.call((outer[i][s] + outer[i][n] + outer[i + 1][s] + outer[i + 1][n]) / 4.0)
	# Smooth across panels, from the shape itself.
	var normal := func(side: Array, i: int, s: int) -> Vector3:
		var a: Vector3 = side[i][(s + 1) % SIDES] - side[i][posmod(s - 1, SIDES)]
		var b: Vector3 = side[mini(i + 1, side.size() - 1)][s] - side[maxi(i - 1, 0)][s]
		return a.cross(b).normalized()
	var quad := func(m: Material, p: Array, n: Array, colours: Callable, back := []) -> void:
		var st: SurfaceTool = tool.call(m)
		var face: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]) + (p[2] - p[0]).cross(p[3] - p[0])
		for k: int in ([0, 2, 1, 0, 3, 2] if face.dot(n[0]) > 0 else [0, 1, 2, 0, 2, 3]):
			st.set_color(Materials.vertex((colours.call(p[k]) as Color).srgb_to_linear()))
			st.set_uv(Vector2(p[k].z + (.09 if p[k] in back else 0.0), atan2(p[k].y - 1.0, p[k].x) * 1.3) / 2.4)
			st.set_normal(n[k])
			st.set_tangent(Plane(0, 0, 1, 1))
			st.add_vertex(p[k])
	var plain := func(_p: Vector3) -> Color: return LINING * .9
	for i in at_z.size() - 1:
		for s in SIDES:
			if not kept.call(i, s):
				continue
			var n := (s + 1) % SIDES
			var corners := [outer[i][s], outer[i][n], outer[i + 1][n], outer[i + 1][s]]
			var back := [inner[i][s], inner[i][n], inner[i + 1][n], inner[i + 1][s]]
			var middle: Vector3 = (corners[0] + corners[2]) / 2
			var out := [normal.call(outer, i, s), normal.call(outer, i, n), normal.call(outer, i + 1, n), normal.call(outer, i + 1, s)]
			quad.call(glass if glazed.call(middle) else paint, corners, out, coat)
			quad.call(inside, back, out.map(func(v: Vector3) -> Vector3: return -v), plain)
			for e: Array in [[i - 1, s, 0, 1], [i, s + 1, 1, 2], [i + 1, s, 2, 3], [i, s - 1, 3, 0]]:
				if not kept.call(e[0], e[1]):
					var rim := [corners[e[2]], corners[e[3]], back[e[3]], back[e[2]]]
					var away: Vector3 = ((corners[e[2]] + corners[e[3]]) / 2 - middle).normalized()
					quad.call(paint, rim, [away, away, away, away], coat, back)
	for m: Material in tools:
		var mi := MeshInstance3D.new()
		tools[m].index()
		mi.mesh = tools[m].commit()
		mi.material_override = m
		mi.transform = xf
		to.add_child(mi)


## Paint that takes its colour from the mesh.
static func _skin(set_name: String) -> StandardMaterial3D:
	var m: StandardMaterial3D = Materials.get_material(set_name, Color(1.25, 1.25, 1.25), 1.0).duplicate()
	m.albedo_texture = load(Materials.SCANS % [set_name, "colour"])
	m.normal_texture = load(Materials.SCANS % [set_name, "normal"])
	m.roughness_texture = load(Materials.SCANS % [set_name, "arm"])
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = false
	m.uv1_scale = Vector3.ONE
	m.vertex_color_use_as_albedo = true
	m.metallic_specular = .35
	return m


static func _soot() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = .35
	n.fractal_octaves = 3
	return n


## The body, resting on its belly. `xf` puts the middle of the cabin floor.
static func body(level: Level, xf: Transform3D) -> void:
	var b := level.b
	var dark := Materials.get_material("metal", Color(.13, .13, .13), 1.0, .4)
	var steel := Materials.get_material("metal", Color(.34, .34, .33), 1.0, .6)
	var green := Materials.get_material("paint", Color(.24, .27, .20), 2.0)
	var webbing := Materials.get_material("fabric", Color(.34, .31, .20), .5)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.035, .045, .05)
	glass.roughness = .12
	glass.metallic_specular = .9
	var soot := _soot()
	var coat := func(p: Vector3) -> Color:
		var burnt := smoothstep(4.6, 1.2, p.distance_to(Vector3(.6, 2.7, 1.8)) + soot.get_noise_3dv(p * 2.0) * 2.6)
		burnt = maxf(burnt, smoothstep(4.9, 6.0, p.z + soot.get_noise_3dv(p * 3.0)))
		var dusty := smoothstep(.75, -.2, p.y + soot.get_noise_3dv(p * 1.5) * .4) * .6
		return OLIVE.lerp(Color(.50, .42, .31), dusty).lerp(Color(.035, .033, .03), burnt * .95)
	var at_z := [-7.3, -7.15, -6.9, -6.5, -6.1, -5.7, -5.3, -4.9, -4.5, -4.05, -3.6, -3.2, -2.8, DOOR[0], -1.95, -1.5, -1.05, -.6, DOOR[1], .2, .6, 1.0, 1.4, 1.8, 2.2, 2.6, 3.0, 3.4, 3.8, 4.1, 4.4, 4.7, 5.0, 5.3, 5.6, 5.9]
	var gone := func(p: Vector3) -> bool:
		if absf(p.x) > 1.2 and p.y > .02 and p.y < DOOR_TOP and p.z > DOOR[0] and p.z < DOOR[1]:
			return true
		if p.z > CABIN[1] and p.y < 1.9:  # the ramp's opening
			return absf(p.x) < 1.15 or p.z > 5.0
		if p.z > 5.0 + 1.6 * soot.get_noise_2d(atan2(p.y - 1.0, p.x) * 9.0, 3.0):  # torn, but all in one piece
			return true
		# Round windows shot out, and a hole where the rotor came through the roof.
		if absf(p.x) > 1.2 and p.y > 1.15 and p.y < 1.6 and (absf(p.z - 1.2) < .2 or absf(p.z - 2.8) < .2):
			return true
		return p.y > 2.2 and Vector2(p.x + .5, p.z - 3.1).length() < .55 + soot.get_noise_3dv(p * 5.0) * .4
	var glazed := func(p: Vector3) -> bool:
		return p.z > -6.75 and p.z < -4.3 and p.y > 1.02 and p.y < 2.05
	_shell(level, BODY, at_z, _skin("paint"), _skin("paint"), glass, .09, gone, glazed, coat, xf)
	for k: int in [6, 8, 10, 12, 14]:  # the bars between the windscreen's panes
		var last := Vector3.INF
		for z: float in [-6.75, -6.4, -6.0, -5.6, -5.2, -4.8, -4.4]:
			var p := xf * _ring(BODY, z, -.012)[k]
			if last != Vector3.INF and _ring(BODY, z)[k].y > .95:
				b.bar(green, last, p, .06)
			last = p

	var put := func(mat: Material, at: Vector3, size: Vector3, solid := false, turn := Vector3.ZERO) -> void:
		b.box(mat, xf * Transform3D(Basis.from_euler(turn), at), size, solid)
	var block := func(at: Vector3, size: Vector3, turn := Vector3.ZERO) -> void:
		b.solid("metal", xf * Transform3D(Basis.from_euler(turn), at), size)
	# What people and bullets meet: floor, sides around the doors, roof, nose and bulkhead.
	block.call(Vector3(0, -.14, .4), Vector3(2.7, .28, 8.0))
	for side: float in [-1.0, 1.0]:
		block.call(Vector3(1.36 * side, 1.0, (CABIN[0] + DOOR[0]) / 2), Vector3(.12, 2.3, DOOR[0] - CABIN[0]))
		block.call(Vector3(1.36 * side, .55, (DOOR[1] + CABIN[1]) / 2), Vector3(.12, 1.2, CABIN[1] - DOOR[1]))
		block.call(Vector3(1.36 * side, 1.9, (DOOR[1] + CABIN[1]) / 2), Vector3(.12, .6, CABIN[1] - DOOR[1]))
		for z: Array in [[-.2, 1.0], [1.4, 2.6], [3.0, 4.4]]:
			block.call(Vector3(1.36 * side, 1.38, (z[0] + z[1]) / 2), Vector3(.12, .5, z[1] - z[0]))
		block.call(Vector3(1.36 * side, 2.12, (DOOR[0] + DOOR[1]) / 2), Vector3(.12, .3, DOOR[1] - DOOR[0]))
	block.call(Vector3(0, 2.26, .4), Vector3(2.6, .16, 8.0))
	block.call(Vector3(0, 1.0, -4.3), Vector3(2.6, 2.4, 1.3))
	block.call(Vector3(0, .85, -5.6), Vector3(2.2, 1.9, 1.4))
	block.call(Vector3(0, .65, -6.7), Vector3(1.4, 1.2, .9))
	block.call(Vector3(0, 2.0, 5.0), Vector3(2.4, .5, 1.2))

	b.casts = false
	# Cabin: floor plates, bulkhead, ribs, folding seats, a handrail and cable runs.
	put.call(steel, Vector3(0, -.01, .4), Vector3(2.6, .03, 8.0))
	for z: float in [-2.6, -1.3, 0.0, 1.3, 2.6, 3.9]:
		put.call(dark, Vector3(0, .008, z), Vector3(2.5, .01, .04))
	put.call(green, Vector3(0, 1.05, -3.58), Vector3(2.6, 2.3, .08))
	put.call(dark, Vector3(0, .95, -3.53), Vector3(.75, 1.75, .04))
	for z: float in [-3.1, .0, .85, 1.65, 2.35, 3.25, 4.2]:
		for side: float in [-1.0, 1.0]:
			put.call(green, Vector3(1.28 * side, 1.1, z), Vector3(.07, 2.0, .07))
		put.call(green, Vector3(0, 2.2, z), Vector3(2.5, .07, .07))
	for side: float in [-1.0, 1.0]:
		put.call(steel, Vector3(1.02 * side, .43, 2.15), Vector3(.42, .03, 4.2))
		put.call(webbing, Vector3(1.02 * side, .46, 2.15), Vector3(.40, .03, 4.1))
		put.call(webbing, Vector3(1.24 * side, .85, 2.15), Vector3(.03, .6, 4.1))
		for k in 5:
			put.call(steel, Vector3(.84 * side, .21, .3 + k * .92), Vector3(.03, .42, .03))
		put.call(dark, Vector3(.55 * side, 2.12, .6), Vector3(.04, .04, 7.2))
		# Door frames, with one door hanging from its rail.
		put.call(green, Vector3(1.42 * side, 1.0, DOOR[0] - .04), Vector3(.10, 2.0, .09))
		put.call(green, Vector3(1.42 * side, 1.0, DOOR[1] + .04), Vector3(.10, 2.0, .09))
		put.call(green, Vector3(1.42 * side, DOOR_TOP + .02, (DOOR[0] + DOOR[1]) / 2), Vector3(.10, .09, 2.3))
		put.call(steel, Vector3(1.47 * side, 2.08, .9), Vector3(.05, .05, 4.6))
	b.casts = true
	b.solid("dirt", xf * Transform3D(Basis.IDENTITY, Vector3(-1.05, .25, 2.15)), Vector3(.5, .5, 4.2))
	b.solid("dirt", xf * Transform3D(Basis.IDENTITY, Vector3(1.05, .25, 2.15)), Vector3(.5, .5, 4.2))
	put.call(green, Vector3(-1.50, .98, 1.15), Vector3(.06, 1.85, 2.0), false, Vector3(.05, 0, 0))
	# Ammunition boxes, just inside and spilt out of the ramp.
	put.call(green, Vector3(.45, .2, -3.1), Vector3(1.0, .4, .5), true)
	put.call(green, Vector3(-.5, .17, -3.2), Vector3(.7, .34, .4), true, Vector3(0, .3, 0))

	# The ramp, down on the ground, and the sills of the side doors.
	b.ramp(steel, xf * Vector3(0, 0, 4.3), Vector3((xf * Vector3(0, 0, 6.6)).x, -.02, (xf * Vector3(0, 0, 6.6)).z), 2.1, .10)
	# Sponsons with their wheels, and engines on the roof, one torn open.
	for side: float in [-1.0, 1.0]:
		var pod := AirModels.hull([[.2, 0, .05, .08, 2.4], [.6, 0, .36, .34, 3], [3.4, 0, .40, .38, 3], [4.3, 0, .1, .15, 2.4]], 20)
		b.mesh(green, pod, xf * Transform3D(Basis.IDENTITY, Vector3(1.62 * side, .22, 0)))
		block.call(Vector3(1.66 * side, .22, 2.1), Vector3(.72, .72, 3.6))
		b.cylinder(dark, xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(1.95 * side, .05, 2.2)), .42, .26, false)
		var cowl := AirModels.hull([[-2.0, 0, .24, .24, 2.2], [-1.7, 0, .38, .36, 2.6], [.8, 0, .40, .38, 2.8], [1.6, 0, .28, .28, 2.4]], 20)
		var lies := Transform3D(Basis.IDENTITY, Vector3(.68 * side, 2.66, .3)) if side < 0 else Transform3D(Basis.from_euler(Vector3(.10, -.22, .3)), Vector3(.82, 2.62, .5))
		b.mesh(green if side < 0 else dark, cowl, xf * lies)
		b.cylinder(dark, xf * lies * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, 1.7)), .24, .5, false)
		b.cylinder(steel, xf * lies * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -2.0)), .20, .12, false)
	block.call(Vector3(0, 2.68, .2), Vector3(2.1, .72, 3.6))
	b.mesh(green, AirModels.hull([[-2.4, 0, .1, .06, 2.4], [-1.6, 0, .34, .34, 2.6], [.8, 0, .36, .36, 2.6], [1.8, 0, .1, .1, 2.2]], 20), xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.72, 0)))
	# Rotor: a bent mast, the hub, one drooping blade and three stumps.
	var hub := xf * Transform3D(Basis.from_euler(Vector3(.06, 0, -.16)), Vector3(0, 3.28, -.4))
	b.cylinder(steel, hub * Transform3D(Basis.IDENTITY, Vector3(0, -.25, 0)), .13, .7, false)
	b.cylinder(dark, hub, .38, .20, false)
	b.cylinder(steel, hub * Transform3D(Basis.IDENTITY, Vector3(0, .16, 0)), .20, .14, false)
	for k in 5:
		var arm := hub * Transform3D(Basis(Vector3.UP, TAU * k / 5 + .5), Vector3.ZERO)
		b.box(steel, arm * Transform3D(Basis.IDENTITY, Vector3(.6, 0, 0)), Vector3(.7, .10, .16), false)
		blade(b, arm * Transform3D(Basis.IDENTITY, Vector3(.9, 0, 0)), [7.2, 1.1, 3.6, .7, 2.4][k], [.62, .1, .42, -.1, .3][k])


## A rotor blade from its root along x, bending down by `droop` radians on the way.
static func blade(b: LevelBuilder, from: Transform3D, length: float, droop: float) -> void:
	var dark := Materials.get_material("paint", Color(.13, .14, .13), 2.0)
	var n := maxi(1, ceili(length / .9))
	var at := from
	for i in n:
		var step := length / n
		b.box(dark, at * Transform3D(Basis.IDENTITY, Vector3(step / 2, 0, 0)), Vector3(step + .03, .05, .50), false)
		at = at * Transform3D(Basis(Vector3.BACK, -droop / n * 1.4), Vector3(step, 0, 0))


## The tail boom, dug into the ground at `from` and leaning on a roof at `to`. One can
## walk up its back, which is what runs between the two points.
static func boom(level: Level, from: Vector3, to: Vector3) -> void:
	var b := level.b
	var dark := Materials.get_material("metal", Color(.13, .13, .13), 1.0, .4)
	var green := Materials.get_material("paint", Color(.24, .27, .20), 2.0)
	var along := (to - from).normalized()
	var side := Vector3.UP.cross(along).normalized()
	var up := along.cross(side)
	var length := from.distance_to(to)
	# `xf` runs along the middle of the boom, +z towards the tail.
	var xf := Transform3D(Basis(side, up, along), from - up * .60)
	var soot := _soot()
	var coat := func(p: Vector3) -> Color:
		var burnt := smoothstep(3.4, .4, p.z + soot.get_noise_3dv(p * 2.0) * 2.0)
		return OLIVE.lerp(Color(.035, .033, .03), burnt * .95).lerp(Color(.50, .42, .31), smoothstep(.2, .7, soot.get_noise_3dv(p + Vector3.ONE * 9)) * .35)
	var at_z := []
	for i in 31:
		at_z.append(-.6 + i * .443)
	var skin := _skin("paint")
	var no := func(_p: Vector3) -> bool: return false
	_shell(level, BOOM, at_z, skin, skin, skin, .05, func(p: Vector3) -> bool: return p.z < .1 + 1.2 * soot.get_noise_2d(atan2(p.y, p.x) * 9.0, 8.0), no, coat, xf)
	# Its back is not quite flat, so the way up is a slab along the top.
	b.solid("metal", xf * Transform3D(Basis(Vector3.RIGHT, -.012), Vector3(0, .02, length / 2)), Vector3(1.4, 1.16, length))
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, .05, length + .8)), Vector3(.8, .8, 1.6))
	# Tread plates, then the fin, tailplane and tail rotor.
	b.casts = false
	for i in 12:
		b.box(dark, xf * Transform3D(Basis.IDENTITY, Vector3(0, lerpf(.76, .50, i / 11.0), .9 + i * .82)), Vector3(lerpf(.62, .34, i / 11.0), .025, .5), false)
	b.casts = true
	var fin := AirModels.wing(PackedVector2Array([Vector2(.2, 0), Vector2(1.0, .15), Vector2(2.6, 1.25), Vector2(2.6, 2.05), Vector2(.2, 1.7)]), .2)
	b.mesh(green, fin, xf * Transform3D(Basis.IDENTITY, Vector3(0, .1, 11.2)))
	b.box(green, xf * Transform3D(Basis(Vector3.BACK, .12), Vector3(.9, .25, 11.0)), Vector3(1.9, .09, .75), false)
	var tail := xf * Transform3D(Basis.IDENTITY, Vector3(.34, 2.2, 12.5))
	b.cylinder(dark, tail * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO), .16, .3, false)
	for k in 4:
		b.box(dark, tail * Transform3D(Basis(Vector3.RIGHT, TAU * k / 4 + .3), Vector3(.1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, [.75, .35, .6, .22][k], 0)), Vector3(.04, [1.4, .6, 1.1, .35][k], .22), false)
