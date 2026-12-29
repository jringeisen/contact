class_name AirModels
extends RefCounted
## Things that fly: an attack helicopter, a strike jet, a bomb and a shell. All of them
## point along -z, in metres. The designs are made up, from shapes built here.

const GRIP := Vector3(.115, -.01, .195)  ## the middle of the minigun's right grip
const PAINT := Color(.27, .29, .25)
const DARK := Color(.10, .105, .11)
const JET_GREY := Color(.40, .43, .46)

static var _coats := {}


## Smooth body through cross-sections [z, middle height, half width, half height, squareness].
## Squareness 2 is an ellipse; more is boxier.
static func hull(rings: Array, sides := 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var at := func(r: Array, k: int) -> Vector3:
		var v := Vector2.from_angle(TAU * (k % sides) / sides)
		var p: float = 2.0 / r[4]
		return Vector3(signf(v.x) * pow(absf(v.x), p) * r[2], r[1] + signf(v.y) * pow(absf(v.y), p) * r[3], r[0])
	for i in rings.size() - 1:
		for k in sides:
			var a: Vector3 = at.call(rings[i], k)
			var b: Vector3 = at.call(rings[i], k + 1)
			var c: Vector3 = at.call(rings[i + 1], k + 1)
			var d: Vector3 = at.call(rings[i + 1], k)
			for t: Array in [[a, b, c], [a, c, d]]:
				if (t[1] - t[0]).cross(t[2] - t[0]).length() > 1e-8:
					for v: Vector3 in t:
						st.set_color(Materials.vertex(Parts.FACE))
						st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()


## Matt military paint. The level's own paint is rusty.
static func _coat(color: Color) -> StandardMaterial3D:
	if not _coats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color * 1.5
		m.vertex_color_use_as_albedo = true
		m.roughness = .62
		m.metallic_specular = .35
		_coats[color] = m
	return _coats[color]


## Flat tapered surface such as a wing or fin: corners as (x, z), `thick` in y.
static func wing(corners: PackedVector2Array, thick: float) -> ArrayMesh:
	var flipped := PackedVector2Array()
	for c in corners:
		flipped.append(Vector2(c.y, c.x))  # Parts.plate takes (z, y) and extrudes along x
	return Parts.plate(flipped, thick, thick * .3)


static func _wing(to: Node3D, mat: Material, corners: Array, thick: float, at := Vector3.ZERO, lean := 0.0, sides := [-1.0, 1.0]) -> void:
	for side: float in sides:
		var shape := PackedVector2Array()
		for c: Array in corners:
			shape.append(Vector2(c[0] * side, c[1]))
		var mi := Parts.add(to, wing(shape, thick), mat)
		# The plate's thickness runs along x and its height along y; lay it flat.
		mi.transform = Transform3D(Basis(Vector3.BACK, lean * side) * Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)), Vector3(at.x * side, at.y, at.z))


static func _fin(to: Node3D, mat: Material, corners: Array, thick: float, x := 0.0, lean := 0.0) -> void:
	var shape := PackedVector2Array()
	for c: Array in corners:
		shape.append(Vector2(c[1], c[0]))
	Parts.add(to, Parts.plate(shape, thick, thick * .3), mat, Vector3(x, 0, 0), Vector3(0, 0, lean))


## `rotor` and `tail_rotor` are child nodes to spin, about y and x. With a `gunner` it has a
## door with a minigun on the right, a child node to turn, in place of the wing on that side.
static func helicopter(gunner := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := _coat(PAINT)
	var dark := _coat(DARK)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.03, .04, .05)
	glass.roughness = .08
	glass.metallic_specular = .9
	# Body, narrowing into the tail boom.
	Parts.add(body, hull([[-3.75, -.42, .02, .02, 2], [-3.6, -.42, .26, .24, 2.3], [-3.1, -.36, .42, .42, 2.6], [-2.2, -.22, .52, .62, 3], [-1.0, -.05, .62, .82, 3.2],
			[.3, .05, .68, .88, 3.2], [1.4, .12, .60, .74, 3], [2.3, .28, .36, .44, 2.6], [3.4, .36, .24, .29, 2.3], [5.9, .46, .14, .18, 2.2], [6.1, .46, .02, .02, 2]]), paint)
	# Two canopies, one behind and above the other.
	Parts.add(body, hull([[-3.05, .0, .02, .02, 2], [-2.8, .06, .30, .20, 2.4], [-2.2, .24, .40, .38, 2.6], [-1.65, .30, .42, .42, 2.6], [-1.35, .30, .40, .30, 2.6]]), glass)
	Parts.add(body, hull([[-1.75, .55, .06, .06, 2], [-1.5, .62, .34, .32, 2.5], [-.9, .70, .44, .44, 2.6], [-.35, .72, .42, .40, 2.6], [.05, .72, .30, .20, 2.4]]), glass)
	# Engines on the shoulders, with exhausts.
	for side: float in [-1.0, 1.0]:
		var e := Parts.add(body, hull([[-.55, 0, .20, .22, 2.4], [-.4, 0, .30, .32, 2.6], [.9, 0, .32, .33, 2.6], [1.5, 0, .22, .24, 2.3]], 16), paint, Vector3(.62 * side, .78, .35))
		e.rotation.y = .05 * side
		Parts.tube(body, dark, .23, .12, Vector3(.62 * side, .78, -.24))
		Parts.tube(body, dark, .17, .5, Vector3(.70 * side, .80, 2.0), true, 16, .20)
	Parts.add(body, hull([[-.5, .95, .16, .12, 2.4], [-.1, 1.05, .26, .26, 2.6], [.7, 1.05, .26, .28, 2.6], [1.7, .85, .12, .12, 2.2]], 16), paint)
	# Stub wings with rocket pods and missiles.
	var armed := [-1.0] if gunner else [-1.0, 1.0]
	_wing(body, paint, [[.4, -.25], [2.15, .0], [2.15, .55], [.4, .75]], .10, Vector3(0, -.08, 0), 0.0, armed)
	for side: float in armed:
		Parts.tube(body, dark, .20, 1.35, Vector3(1.35 * side, -.42, .2))
		Parts.add(body, Parts.turned([[-.72, .02], [-.66, .16], [-.5, .20]], 16), paint, Vector3(1.35 * side, -.42, .02))
		Parts.add(body, Parts.block(Vector3(.08, .2, .5), .01), dark, Vector3(1.35 * side, -.2, .2))
		for k in 4:
			var p := Vector3((1.98 + .1 * (1 if k % 2 else -1)) * side, -.30 - .2 * (k / 2), .1)
			Parts.tube(body, paint, .07, 1.25, p, true, 10)
			Parts.add(body, Parts.ball(.07), dark, p + Vector3(0, 0, -.62))
	# Nose gun and sight.
	Parts.add(body, Parts.ball(.24, .8), dark, Vector3(0, -.86, -2.75))
	Parts.tube(body, dark, .045, 1.3, Vector3(0, -.95, -3.35), true, 10)
	Parts.add(body, Parts.ball(.2), glass, Vector3(0, -.36, -3.72))
	if gunner:  # the door, and the arm that carries the minigun
		Parts.add(body, Parts.block(Vector3(.05, .86, .80), .02), dark, Vector3(.625, .10, -.95))
		for z: float in [-1.37, -.53]:
			Parts.add(body, Parts.block(Vector3(.09, .94, .05), .01), paint, Vector3(.63, .10, z))
		Parts.add(body, Parts.block(Vector3(.80, .06, .10), .01), dark, Vector3(.98, -.42, -.95))
		Parts.tube(body, dark, .035, .24, Vector3(1.35, -.32, -.95), true, 12).rotation = Vector3.ZERO
	# Tail.
	_fin(body, paint, [[.4, 5.0], [.4, 5.85], [1.9, 6.75], [1.9, 6.15]], .12)
	_fin(body, paint, [[.4, 5.3], [.4, 5.8], [-.35, 6.05], [-.35, 5.75]], .10)
	_wing(body, paint, [[.0, 4.7], [1.15, 4.95], [1.15, 5.35], [.0, 5.4]], .07, Vector3(0, .5, 0))
	# Wheels on struts.
	for side: float in [-1.0, 1.0]:
		Parts.add(body, Parts.block(Vector3(.09, .75, .12), .015), dark, Vector3(.72 * side, -.95, -1.35), Vector3(0, 0, .35 * side))
		var tyre := Parts.add(body, Parts.turned([[-.09, .17], [-.06, .23], [.06, .23], [.09, .17]], 20), dark, Vector3(.86 * side, -1.32, -1.35))
		tyre.rotation.y = PI / 2
	Parts.tube(body, dark, .06, .5, Vector3(0, 1.45, .25), true, 12)
	body.get_child(-1).rotation = Vector3.ZERO  # the mast stands upright
	Parts.merge(body)
	# Rotors: blades, and a faint disc for the blur.
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(.08, .08, .08, .16)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rotor := Node3D.new()
	rotor.name = "rotor"
	rotor.position = Vector3(0, 1.72, .25)
	root.add_child(rotor)
	Parts.add(rotor, Parts.ball(.24, .6), dark)
	for k in 4:
		var blade := Parts.add(rotor, Parts.block(Vector3(5.6, .035, .30), .008), dark)
		blade.transform = Transform3D(Basis(Vector3.UP, TAU * k / 4), Vector3.ZERO) * Transform3D(Basis(Vector3.BACK, .025), Vector3(2.9, 0, 0))
	Parts.merge(rotor)
	Parts.add(rotor, Parts.disc(5.7, 40), haze, Vector3.ZERO, Vector3(-PI / 2, 0, 0), false)
	var tail := Node3D.new()
	tail.name = "tail_rotor"
	tail.position = Vector3(.2, 1.55, 6.35)
	root.add_child(tail)
	for k in 2:
		Parts.add(tail, Parts.block(Vector3(.03, 2.1, .16), .006), dark, Vector3.ZERO, Vector3(PI / 2 * k, 0, 0))
	Parts.merge(tail)
	Parts.add(tail, Parts.disc(1.08, 28), haze, Vector3.ZERO, Vector3(0, PI / 2, 0), false)
	if gunner:
		var gun := minigun()
		gun.name = "minigun"
		gun.transform = Transform3D(Basis(Vector3.UP, -PI / 2), Support.MOUNT)
		root.add_child(gun)
	return root


## Six barrels on a mount, held by two upright grips at the back. It turns about its own
## middle; `barrels` is a child to spin about z, and `muzzle` the end of the one that fires.
static func minigun() -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := _coat(PAINT)
	var dark := _coat(DARK)
	var steel := _coat(Color(.17, .175, .18))
	# Housing, motor, and the yoke on the mount.
	Parts.add(body, Parts.turned([[-.16, .074], [-.15, .082], [.10, .082], [.13, .070], [.15, .040]], 28), steel)
	Parts.tube(body, dark, .034, .20, Vector3(0, .085, .05), true, 16)
	Parts.add(body, Parts.block(Vector3(.05, .05, .16), .006), dark, Vector3(0, .085, .05))
	for side: float in [-1.0, 1.0]:
		Parts.add(body, Parts.block(Vector3(.014, .17, .07), .003), paint, Vector3(.094 * side, -.055, 0))
	Parts.add(body, Parts.block(Vector3(.20, .016, .09), .003), paint, Vector3(0, -.14, 0))
	# Feed chute, curving away down to the left.
	for i in 9:
		var a := i / 8.0
		Parts.add(body, Parts.block(Vector3(.040, .062, .085), .004), steel if i % 2 else dark, Vector3(-.09 - .20 * a, -.02 - .34 * a * a, .02 + .10 * a), Vector3(0, .2 * a, -.25 - .9 * a))
	# Grips, with the trigger between them.
	Parts.add(body, Parts.block(Vector3(.25, .022, .022), .004), dark, Vector3(0, .055, .19))
	Parts.add(body, Parts.block(Vector3(.25, .022, .022), .004), dark, Vector3(0, -.075, .19))
	Parts.add(body, Parts.block(Vector3(.07, .15, .06), .008), dark, Vector3(0, -.01, .165))
	for side: float in [-1.0, 1.0]:
		var grip := Parts.add(body, Parts.turned([[-.068, .014], [-.062, .0175], [.062, .0175], [.068, .014]], 18), dark, Vector3(GRIP.x * side, GRIP.y, GRIP.z))
		grip.rotation.x = PI / 2
	Parts.add(body, Parts.block(Vector3(.012, .05, .012), .002), _coat(Color(.42, .05, .04)), Vector3(0, .02, .20))
	# A ring sight.
	Parts.add(body, Parts.block(Vector3(.008, .07, .008), .001), dark, Vector3(0, .115, -.10))
	Parts.merge(body)
	var barrels := Node3D.new()
	barrels.name = "barrels"
	root.add_child(barrels)
	for k in 6:
		var off := Vector2.from_angle(TAU * k / 6) * .043
		Parts.tube(barrels, steel, .0125, .62, Vector3(off.x, off.y, -.46), true, 10)
	for z: float in [-.40, -.70]:
		Parts.add(barrels, Parts.turned([[-.012, .060], [-.009, .063], [.009, .063], [.012, .060]], 24), dark, Vector3(0, 0, z))
	Parts.merge(barrels)
	var muzzle := Node3D.new()
	muzzle.name = "muzzle"
	muzzle.position = Vector3(0, .043, -.78)
	root.add_child(muzzle)
	return root


static func jet() -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var grey := _coat(JET_GREY)
	var dark := _coat(DARK)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.05, .06, .07)
	glass.roughness = .1
	Parts.add(body, hull([[-8.2, -.1, .02, .02, 2], [-7.0, -.05, .32, .30, 2], [-5.0, .05, .62, .62, 2.2], [-3.0, .1, .95, .75, 2.6], [0, .1, 1.35, .72, 3.2], [4.0, .1, 1.30, .66, 3.2], [6.6, .1, 1.05, .5, 2.8]]), grey)
	Parts.add(body, hull([[-6.1, .45, .05, .05, 2], [-5.4, .68, .36, .34, 2.2], [-4.3, .82, .44, .46, 2.2], [-3.0, .78, .30, .22, 2]]), glass)
	_wing(body, grey, [[1.1, -2.4], [5.2, 2.2], [5.2, 3.5], [1.1, 3.6]], .16, Vector3(0, .1, 0))
	_wing(body, grey, [[.9, 4.6], [3.0, 6.5], [3.0, 7.4], [.9, 6.7]], .12, Vector3(0, .1, 0))
	for side: float in [-1.0, 1.0]:
		_fin(body, grey, [[.5, 3.8], [.5, 6.4], [2.9, 7.3], [2.9, 6.1]], .12, .95 * side, -.22 * side)
		Parts.tube(body, dark, .50, 1.1, Vector3(.55 * side, .1, 7.0), true, 20, .40)
		Parts.add(body, hull([[-1.2, 0, .02, .02, 2], [-.8, 0, .16, .16, 2], [.8, 0, .17, .17, 2], [1.3, 0, .05, .05, 2]], 12), dark, Vector3(2.9 * side, -.3, 1.6))
		Parts.add(root, Parts.ball(.36), Materials.glow(Color(1, .55, .2), 5), Vector3(.55 * side, .1, 7.4), Vector3.ZERO, false)
	Parts.merge(body)
	return root


## A bomb, or a slimmer shell.
static func bomb(shell := false) -> Node3D:
	var root := Node3D.new()
	var skin := _coat(Color(.22, .24, .20))
	var r := .11 if shell else .21
	var l := .45 if shell else 1.1
	Parts.add(root, hull([[-l, 0, .01, .01, 2], [-l * .75, 0, r * .7, r * .7, 2], [-l * .3, 0, r, r, 2], [l * .35, 0, r, r, 2], [l * .85, 0, r * .45, r * .45, 2]], 14), skin)
	if not shell:
		for k in 2:
			Parts.add(root, Parts.block(Vector3(.62, .02, .32), .004), skin, Vector3(0, 0, l * .85), Vector3(0, 0, PI / 4 + PI / 2 * k))
	Parts.merge(root)
	return root


## A quadcopter with a charge under it, half a metre across. `rotors` holds four nodes to spin about y.
static func drone(size := 1.0) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := _coat(PAINT)
	var dark := _coat(DARK)
	Parts.add(body, hull([[-.17, 0, .01, .01, 2.5], [-.15, 0, .05, .03, 2.8], [-.05, .005, .075, .045, 3.2], [.10, .005, .07, .045, 3.2], [.16, 0, .03, .02, 2.5]], 16), paint)
	Parts.add(body, Parts.ball(.028), dark, Vector3(0, -.03, -.15))
	Parts.tube(body, dark, .035, .22, Vector3(0, -.075, 0), true, 12)
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(.1, .1, .1, .22)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rotors := Node3D.new()
	rotors.name = "rotors"
	root.add_child(rotors)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Parts.add(body, Parts.block(Vector3(.022, .018, .26), .004), dark, Vector3(x * .10, .01, z * .10), Vector3(0, atan2(x, z), 0))
			var r := Node3D.new()
			r.position = Vector3(x * .19, .045, z * .19)
			rotors.add_child(r)
			Parts.add(r, Parts.block(Vector3(.22, .004, .018), .001), dark)
			Parts.add(r, Parts.disc(.115, 18), haze, Vector3.ZERO, Vector3(-PI / 2, 0, 0), false)
	Parts.merge(body)
	Parts.add(root, Parts.ball(.012), Materials.glow(Color(1, .1, .05), 6), Vector3(0, .03, .16), Vector3.ZERO, false)
	root.scale = Vector3.ONE * size
	return root


## The same in large, two metres across, with a minigun under it: what a helicopter is outdoors.
static func gun_drone(gunner := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := _coat(PAINT)
	var dark := _coat(DARK)
	Parts.add(body, hull([[-.72, -.05, .02, .02, 2.5], [-.66, -.04, .20, .10, 2.8], [-.35, 0, .34, .19, 3.4], [.35, 0, .34, .19, 3.4], [.62, 0, .22, .12, 3], [.70, 0, .02, .02, 2.5]], 20), paint)
	Parts.add(body, Parts.ball(.10), dark, Vector3(0, -.10, -.62))
	var mast := Node3D.new()  # hidden from whoever looks along the gun
	mast.name = "mast"
	root.add_child(mast)
	Parts.tube(mast, dark, .06, .40, Vector3(0, -.40, -.2), true, 14).rotation = Vector3.ZERO
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(.08, .08, .08, .18)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rotors := Node3D.new()
	rotors.name = "rotors"
	root.add_child(rotors)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var hub := Vector3(x * .78, .10, z * .70)
			Parts.add(body, Parts.block(Vector3(.07, .06, .95), .01), dark, Vector3(x * .42, .04, z * .38), Vector3(0, atan2(x * .78, z * .70), 0))
			var guard := TorusMesh.new()
			guard.inner_radius = .43
			guard.outer_radius = .47
			guard.rings = 28
			guard.ring_segments = 6
			Parts.add(body, guard, dark, hub)
			var r := Node3D.new()
			r.position = hub
			rotors.add_child(r)
			Parts.add(r, Parts.block(Vector3(.82, .012, .06), .003), dark)
			Parts.add(r, Parts.disc(.42, 28), haze, Vector3.ZERO, Vector3(-PI / 2, 0, 0), false)
	if not gunner:
		Parts.tube(body, dark, .045, .7, Vector3(0, -.62, -.4), true, 12)
	Parts.merge(body)
	Parts.add(root, Parts.ball(.03), Materials.glow(Color(1, .1, .05), 6), Vector3(0, .18, .5), Vector3.ZERO, false)
	if gunner:
		var gun := minigun()
		gun.name = "minigun"
		gun.transform = Transform3D(Basis(Vector3.UP, -PI / 2), Support.DRONE_MOUNT)
		root.add_child(gun)
	return root
