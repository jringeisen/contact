class_name Parts
extends RefCounted
## Small modelling helpers: bevelled plates and tubes, for guns and gear.


static func add(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, rot := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## While this is on, meshes made here are kept for the next time the same is asked for, and must not be changed.
## The guns turn it on: the same ones are built again and again in the middle of a fight.
static var keeping := false
static var _kept := {}


const FACE := Color(.62, .62, .62)  ## flat areas
const EDGE := Color(1, 1, 1)  ## bevels catch light and wear first


## Side profile given as (z, y) points, extruded to `width` in x with bevelled edges.
## Corners shallower than `smooth_deg` are shaded as one curved surface.
static func plate(profile: PackedVector2Array, width: float, bevel := 0.002, smooth_deg := 28.0) -> ArrayMesh:
	if keeping:
		var key := ["plate", profile, width, bevel, smooth_deg]
		if not _kept.has(key):
			_kept[key] = _plate(profile, width, bevel, smooth_deg)
		return _kept[key]
	return _plate(profile, width, bevel, smooth_deg)


static func _plate(profile: PackedVector2Array, width: float, bevel := 0.002, smooth_deg := 28.0) -> ArrayMesh:
	if Geometry2D.is_polygon_clockwise(profile):
		profile = profile.duplicate()
		profile.reverse()
	var n := profile.size()
	var inset := PackedVector2Array()
	var normals := PackedVector2Array()  # outward, per edge
	for i in n:
		var d := (profile[(i + 1) % n] - profile[i]).normalized()
		normals.append(Vector2(d.y, -d.x))
	for i in n:
		var n0 := -normals[(i + n - 1) % n]
		var m := (n0 - normals[i]).normalized()
		inset.append(profile[i] + m * bevel / maxf(0.4, m.dot(n0)))
	var tri := Geometry2D.triangulate_polygon(inset)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := width / 2
	var limit := cos(deg_to_rad(smooth_deg))
	# Shading normal at the start (0) or end (1) of edge i.
	var shade := func(i: int, end: int) -> Vector2:
		var other := (i + 1) % n if end == 1 else (i + n - 1) % n
		return (normals[i] + normals[other]).normalized() if normals[i].dot(normals[other]) > limit else normals[i]
	var put := func(points: Array, norms: Array, color: Color) -> void:
		var facing := ((points[1] - points[0]) as Vector3).cross(points[2] - points[0])
		var order := [0, 2, 1] if facing.dot(norms[0]) > 0 else [0, 1, 2]  # front faces wind clockwise
		for k: int in order:
			st.set_color(Materials.vertex(color))
			st.set_normal(norms[k])
			st.add_vertex(points[k])
	for s: float in [-1.0, 1.0]:
		var side := Vector3(s, 0, 0)
		for i in range(0, tri.size(), 3):
			var q := []
			for k in 3:
				q.append(Vector3(s * h, inset[tri[i + k]].y, inset[tri[i + k]].x))
			put.call(q, [side, side, side], FACE)
		for i in n:
			var j := (i + 1) % n
			var a := Vector3(s * h, inset[i].y, inset[i].x)
			var b := Vector3(s * h, inset[j].y, inset[j].x)
			var c := Vector3(s * (h - bevel), profile[j].y, profile[j].x)
			var d := Vector3(s * (h - bevel), profile[i].y, profile[i].x)
			var e0: Vector2 = shade.call(i, 0)
			var e1: Vector2 = shade.call(i, 1)
			var o0 := Vector3(s, e0.y, e0.x).normalized()
			var o1 := Vector3(s, e1.y, e1.x).normalized()
			put.call([a, b, c], [o0, o1, o1], EDGE)
			put.call([a, c, d], [o0, o1, o0], EDGE)
	for i in n:
		var j := (i + 1) % n
		var w := h - bevel
		var e0: Vector2 = shade.call(i, 0)
		var e1: Vector2 = shade.call(i, 1)
		var o0 := Vector3(0, e0.y, e0.x)
		var o1 := Vector3(0, e1.y, e1.x)
		var a := Vector3(-w, profile[i].y, profile[i].x)
		var b := Vector3(-w, profile[j].y, profile[j].x)
		put.call([a, b, Vector3(w, b.y, b.z)], [o0, o1, o1], FACE)
		put.call([a, Vector3(w, b.y, b.z), Vector3(w, a.y, a.z)], [o0, o1, o0], FACE)
	return st.commit()


## Cross-section given as (x, y) points, extruded along z between two ends.
static func sweep(parent: Node3D, section: PackedVector2Array, mat: Material, z0: float, z1: float, bevel := .001, shadows := true) -> MeshInstance3D:
	return add(parent, plate(section, absf(z1 - z0), bevel), mat, Vector3(0, 0, (z0 + z1) / 2), Vector3(0, -PI / 2, 0), shadows)


## Closed outline of (z, radius) points spun round the z axis: tubes, caps, lens housings.
static func lathe(outline: Array, sides := 40) -> ArrayMesh:
	if keeping:
		var key := ["lathe", outline.duplicate(true), sides]
		if not _kept.has(key):
			_kept[key] = _lathe(outline, sides)
		return _kept[key]
	return _lathe(outline, sides)


static func _lathe(outline: Array, sides := 40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area := 0.0
	for i in outline.size():
		var p: Array = outline[i]
		var q: Array = outline[(i + 1) % outline.size()]
		area += p[0] * q[1] - q[0] * p[1]
	for i in outline.size():
		var p: Array = outline[i]
		var q: Array = outline[(i + 1) % outline.size()]
		var d := Vector2(q[0] - p[0], q[1] - p[1])
		if d.length() < 1e-6 or (p[1] < 1e-6 and q[1] < 1e-6):
			continue
		var out := Vector2(d.y, -d.x).normalized() * signf(area)  # (z, r)
		var color := EDGE if d.length() < .0022 and absf(out.x) > .2 and absf(out.y) > .2 else FACE
		for k in sides:
			var r0 := Vector2.from_angle(TAU * k / sides)
			var r1 := Vector2.from_angle(TAU * (k + 1) / sides)
			var a := Vector3(r0.x * p[1], r0.y * p[1], p[0])
			var b := Vector3(r1.x * p[1], r1.y * p[1], p[0])
			var c := Vector3(r1.x * q[1], r1.y * q[1], q[0])
			var e := Vector3(r0.x * q[1], r0.y * q[1], q[0])
			var n0 := Vector3(r0.x * out.y, r0.y * out.y, out.x)
			var n1 := Vector3(r1.x * out.y, r1.y * out.y, out.x)
			for t: Array in [[a, b, c, n0, n1, n1], [a, c, e, n0, n1, n0]]:
				var f := ((t[1] - t[0]) as Vector3).cross(t[2] - t[0])
				if f.length() < 1e-14:
					continue
				for m: int in ([0, 2, 1] if f.dot(n0 + n1) > 0 else [0, 1, 2]):
					st.set_color(Materials.vertex(color))
					st.set_normal(t[3 + m])
					st.add_vertex(t[m])
	return st.commit()


## Solid turned part from (z, radius) points, closed on the axis.
static func turned(points: Array, sides := 32) -> ArrayMesh:
	var o := points.duplicate()
	o.push_front([points[0][0], 0.0])
	o.push_back([points[-1][0], 0.0])
	return lathe(o, sides)


## Bevelled box of the given size.
static func block(size: Vector3, bevel := 0.003) -> ArrayMesh:
	var z := size.z / 2
	var y := size.y / 2
	return plate(PackedVector2Array([
		Vector2(-z + bevel, -y), Vector2(z - bevel, -y), Vector2(z, -y + bevel), Vector2(z, y - bevel),
		Vector2(z - bevel, y), Vector2(-z + bevel, y), Vector2(-z, y - bevel), Vector2(-z, -y + bevel)]), size.x, bevel)


## Tube along z.
static func tube(parent: Node3D, mat: Material, radius: float, length: float, at: Vector3, shadows := true, sides := 20, end_radius := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius if end_radius < 0 else end_radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = sides
	c.rings = 1
	return add(parent, c, mat, at, Vector3(-PI / 2, 0, 0), shadows)


static func ball(radius: float, squash := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2 * squash
	s.radial_segments = 24
	s.rings = 12
	return s


static func pill(radius: float, length: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = length + radius * 2
	c.radial_segments = 16
	c.rings = 5
	return c


## Joins a node's direct mesh children into one mesh per material, to save draw calls.
static func merge(parent: Node3D, keep: Array = []) -> void:
	if keeping and keep.is_empty():
		_merge_kept(parent)
		return
	var tools := {}
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in parent.get_children():
		if c is MeshInstance3D and c not in keep:
			var mat: Material = c.material_override
			if not tools.has(mat):
				tools[mat] = SurfaceTool.new()
				tools[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
			_append(tools[mat], c.mesh, c.transform)
			shadow = c.cast_shadow
			parent.remove_child(c)
			c.queue_free()
	for mat: Material in tools:
		tools[mat].index()
		add(parent, tools[mat].commit(), mat, Vector3.ZERO, Vector3.ZERO, shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


## The same with what was joined the last time, if it was made of the same meshes in the same places.
static func _merge_kept(parent: Node3D) -> void:
	var mats: Array[Material] = []
	var pieces: Array[MeshInstance3D] = []
	var key := ["merge"]
	for c in parent.get_children():
		if c is MeshInstance3D:
			if not c.material_override in mats:
				mats.append(c.material_override)
			pieces.append(c)
			key.append_array([c.mesh, c.transform, mats.find(c.material_override)])
	if pieces.is_empty():
		return
	if not _kept.has(key):
		var made: Array[ArrayMesh] = []
		for mat in mats:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for c in pieces:
				if c.material_override == mat:
					_append(st, c.mesh, c.transform)
			st.index()
			made.append(st.commit())
		_kept[key] = made
	var shadows := pieces[-1].cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in pieces:
		parent.remove_child(c)
		c.free()
	for i in mats.size():
		add(parent, _kept[key][i], mats[i], Vector3.ZERO, Vector3.ZERO, shadows)


## Adds a mesh as plain triangles (positions and normals), indexed or not.
static func _append(st: SurfaceTool, mesh: Mesh, xf: Transform3D) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors = arrays[Mesh.ARRAY_COLOR]
	var order = arrays[Mesh.ARRAY_INDEX]
	if order == null or order.is_empty():
		order = range(verts.size())
	for i: int in order:
		st.set_color(colors[i] if colors else Materials.vertex(FACE))
		st.set_normal((xf.basis * normals[i]).normalized())
		st.add_vertex(xf * verts[i])


## Flat round pane facing +z, with a texture mapped across it.
static func disc(radius: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for k in sides:
		for p: Vector2 in [Vector2.ZERO, Vector2.from_angle(TAU * (k + 1) / sides), Vector2.from_angle(TAU * k / sides)]:
			st.set_uv(Vector2(.5 + p.x * .5, .5 - p.y * .5))
			st.add_vertex(Vector3(p.x, p.y, 0) * radius)
	return st.commit()
