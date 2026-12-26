class_name LevelBuilder
extends RefCounted
## Collects simple solids, then emits one mesh per material and one collision
## body per surface kind. Keeps draw calls low without hand-made assets.

const SURFACE_KIND := {"paint": "metal", "metal": "metal", "wood": "wood", "gravel": "dirt", "rock": "dirt", "sand": "dirt", "fabric": "dirt"}

var root: Node3D
var casts := true  ## whether the next pieces cast a shadow; turn off for flat trim on something that does
var scanned: ScannedArea  ## where pieces are drawn with photographed surfaces, if anywhere
var _tools := {}
var _trim := {}  ## the same, for pieces that cast none
var _shades := {}  ## seen by nothing but the sun
var _bodies := {}
var _axis := 0  ## world axis the current face looks along


func _init(p_root: Node3D) -> void:
	root = p_root


func _tool(mat: Material, at: Vector3) -> SurfaceTool:
	if scanned:
		mat = scanned.swap(mat, at)
	return _tool_in(_tools if casts else _trim, mat)


func _tool_in(tools: Dictionary, mat: Material) -> SurfaceTool:
	if not tools.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(mat)
		tools[mat] = st
	return tools[mat]


func body(kind: String) -> StaticBody3D:
	if not _bodies.has(kind):
		var b := StaticBody3D.new()
		b.collision_layer = Soldier.LAYER_WORLD
		b.collision_mask = 0
		b.set_meta("surface", kind)
		b.name = "Solid_" + kind
		root.add_child(b)
		_bodies[kind] = b
	return _bodies[kind]


func _kind(mat: Material) -> String:
	var tex: Texture2D = mat.albedo_texture if mat is StandardMaterial3D else null
	if tex:
		return SURFACE_KIND.get(tex.resource_path.get_file().get_slice("_", 0), "hard")
	return "hard"


## A box centred on xf.
func box(mat: Material, xf: Transform3D, size: Vector3, collide := true) -> void:
	_draw_box(mat, xf, size)
	if collide:
		solid(_kind(mat), xf, size)


## Cuts a long square-on box where the scanned area begins, so that each part gets its own surface.
func _draw_box(mat: Material, xf: Transform3D, size: Vector3) -> void:
	if scanned and size[size.max_axis_index()] > 7.0 and xf.basis.is_equal_approx(Basis.IDENTITY.rotated(Vector3.UP, snappedf(xf.basis.get_euler().y, PI / 2))):
		var whole := xf * AABB(-size / 2, size)
		for axis: int in [0, 2]:
			for edge: float in [scanned.area.position[axis], scanned.area.end[axis]]:
				if _crosses(whole) and edge > whole.position[axis] + .01 and edge < whole.end[axis] - .01:
					var near := whole
					near.size[axis] = edge - whole.position[axis]
					var far := whole
					far.position[axis] = edge
					far.size[axis] = whole.end[axis] - edge
					for part: AABB in [near, far]:
						_draw_box(mat, Transform3D(Basis.IDENTITY, part.get_center()), part.size)
					return
	_box(_tool(mat, xf.origin), xf, size)


func _crosses(whole: AABB) -> bool:
	var area := scanned.area
	return whole.end.x > area.position.x and whole.position.x < area.end.x and whole.end.z > area.position.z and whole.position.z < area.end.z


## The shadow of a box, without the box: a cheap stand-in for something round drawn with `casts` off.
func shade(mat: Material, xf: Transform3D, size: Vector3) -> void:
	_box(_tool_in(_shades, mat), xf, size)


func _box(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var h := size / 2
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = side
			var c := n * h
			_lay_texture(st, xf.basis * n)
			var q := [c - u * h - v * h, c + u * h - v * h, c + u * h + v * h, c - u * h + v * h]
			st.set_normal((xf.basis * n).normalized())
			for i: int in [0, 2, 1, 0, 3, 2]:
				_corner(st, xf * q[i])


## Picks which way the texture is laid on the next face: flat along the nearest
## world axis. This matches triplanar mapping on square-on faces, at a third of
## the texture reads.
func _lay_texture(st: SurfaceTool, n: Vector3) -> void:
	_axis = n.abs().max_axis_index()
	st.set_tangent([Plane(0, 0, -1, signf(n.x)), Plane(1, 0, 0, signf(n.y)), Plane(1, 0, 0, signf(n.z))][_axis])


func _corner(st: SurfaceTool, p: Vector3) -> void:
	st.set_uv([Vector2(-p.z, -p.y), Vector2(p.x, p.z), Vector2(p.x, -p.y)][_axis])
	st.add_vertex(p)


## Collision with no visible part.
func solid(kind: String, xf: Transform3D, size: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = size
	shape(kind, xf, s)


func shape(kind: String, xf: Transform3D, s: Shape3D) -> void:
	var c := CollisionShape3D.new()
	c.shape = s
	c.transform = xf
	body(kind).add_child(c)


## Upright box standing on y, optionally turned.
func block(mat: Material, x: float, y: float, z: float, size: Vector3, yaw := 0.0, collide := true) -> void:
	box(mat, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y + size.y / 2, z)), size, collide)


func cylinder(mat: Material, xf: Transform3D, radius: float, length: float, collide := true, sides := 20) -> void:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = length
	m.radial_segments = sides
	m.rings = 1
	mesh(mat, m, xf)
	if collide:
		var s := CylinderShape3D.new()
		s.radius = radius
		s.height = length
		shape(_kind(mat), xf, s)


func mesh(mat: Material, m: Mesh, xf: Transform3D) -> void:
	# Take only positions and normals; the texture is laid the same way as on boxes.
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var st := _tool(mat, xf.origin)
	var order = arrays[Mesh.ARRAY_INDEX]
	if order == null or order.is_empty():
		order = PackedInt32Array(range(verts.size()))
	for t in range(0, order.size(), 3):
		_lay_texture(st, xf.basis * (normals[order[t]] + normals[order[t + 1]] + normals[order[t + 2]]))
		for k in 3:
			var i: int = order[t + k]
			st.set_normal((xf.basis * normals[i]).normalized())
			_corner(st, xf * verts[i])


## Straight wall from a to b (ground points) with openings, each
## [start, end, bottom, top] in metres along and up the wall.
func wall(mat: Material, a: Vector3, b: Vector3, height: float, thick: float, openings := []) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var put := func(s: float, e: float, lo: float, hi: float) -> void:
		if e - s > 0.01 and hi - lo > 0.01:
			box(mat, Transform3D(basis, a + along * (s + e) / 2 + Vector3.UP * (lo + hi) / 2), Vector3(e - s, hi - lo, thick))
	var cuts := [0.0, length]
	for o: Array in openings:
		cuts.append_array([o[0], o[1]])
	cuts.sort()
	for i in cuts.size() - 1:
		var mid: float = (cuts[i] + cuts[i + 1]) / 2
		var column := openings.filter(func(o: Array) -> bool: return o[0] < mid and mid < o[1])
		column.sort_custom(func(p: Array, q: Array) -> bool: return p[2] < q[2])
		var y := 0.0
		for o: Array in column:
			put.call(cuts[i], cuts[i + 1], y, o[2])
			y = o[3]
		put.call(cuts[i], cuts[i + 1], y, height)


## A slope whose top surface runs from a to b.
func ramp(mat: Material, a: Vector3, b: Vector3, width: float, thick: float, visible := true) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var up := side.cross(along)
	var xf := Transform3D(Basis(along, up, side), (a + b) / 2 - up * thick / 2)
	var size := Vector3(a.distance_to(b), thick, width)
	if visible:
		box(mat, xf, size)
	else:
		solid("metal", xf, size)


## A bar between two points, with no collision.
func bar(mat: Material, p: Vector3, q: Vector3, thick: float) -> void:
	var along := (q - p).normalized()
	var side := along.cross(Vector3.UP).normalized()
	box(mat, Transform3D(Basis(along, side.cross(along), side), (p + q) / 2), Vector3(p.distance_to(q), thick, thick), false)


func finish() -> void:
	_emit(_tools, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_emit(_trim, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_emit(_shades, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func _emit(tools: Dictionary, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	for mat: Material in tools:
		var mi := MeshInstance3D.new()
		mi.cast_shadow = shadow
		var st: SurfaceTool = tools[mat]
		st.index()
		if mat is StandardMaterial3D and mat.uv1_triplanar:
			mat = mat.duplicate()
			mat.uv1_triplanar = false
			st.set_material(mat)
		mi.mesh = st.commit()
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		root.add_child(mi)
	tools.clear()
