class_name LevelBuilder
extends RefCounted
## Collects simple solids, then emits one mesh per material and one collision
## body per surface kind. Keeps draw calls low without hand-made assets.

const SURFACE_KIND := {"paint": "metal", "metal": "metal", "wood": "wood", "gravel": "dirt", "rock": "dirt", "sand": "dirt", "snow": "snow", "slush": "snow", "fabric": "dirt", "boards": "wood", "peeling": "wood"}

var root: Node3D
var casts := true  ## whether the next pieces cast a shadow; turn off for flat trim on something that does
var snow: Material  ## lies on every upper side, if set; not under a roof
var scanned: ScannedArea  ## draws the pieces with photographed surfaces, if set
var region := 0.0  ## metres; if set, each square of this size gets meshes of its own, above and below the ground. For a level with many lamps: Intel Macs light a mesh with eight at most.
var reach := 0.0  ## metres from which its pieces are drawn, or 0 for any distance
var wear: Wear  ## told of every box, if set, to lay cracks and stains on
var hollow := false  ## the next pieces are only drawn, and stop nobody
var laid := Transform3D.IDENTITY  ## textures are laid along the axes of this, for a building that is turned, and from its origin
var _tools := {}
var _trim := {}  ## the same, for pieces that cast none
var _shades := {}  ## seen by nothing but the sun
var _bodies := {}
var _here := Vector3i.ZERO  ## the square of the piece being added
var _axis := 0  ## world axis the current face looks along


func _init(p_root: Node3D) -> void:
	root = p_root
	scanned = root.scanned if root is Level else null


func _tool(mat: Material, from_above := false) -> SurfaceTool:
	if from_above and snow:
		mat = snow
	if scanned:
		mat = scanned.swap(mat, from_above)
	return _tool_in(_tools if casts else _trim, mat)


func _tool_in(tools: Dictionary, mat: Material) -> SurfaceTool:
	var key := [mat, _here]
	if not tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(mat)
		tools[key] = st
	return tools[key]


func _go_to(at: Vector3) -> void:
	if region > 0:
		_here = Vector3i(floori(at.x / region), 0 if at.y > -.25 else -1, floori(at.z / region))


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
	return SURFACE_KIND.get(mat.get_meta("set", ""), "hard")


## A box centred on xf.
func box(mat: Material, xf: Transform3D, size: Vector3, collide := true) -> void:
	_go_to(xf.origin)
	_box(_tool(mat), xf, size, _tool(mat, true))
	if wear:
		wear.box(mat.get_meta("set", ""), xf, size, snow != null)
	if collide and not hollow:
		solid(_kind(mat), xf, size)


## The shadow of a box, without the box: a cheap stand-in for something round drawn with `casts` off.
func shade(mat: Material, xf: Transform3D, size: Vector3) -> void:
	_go_to(xf.origin)
	_box(_tool_in(_shades, mat), xf, size)


func _box(sides: SurfaceTool, xf: Transform3D, size: Vector3, top: SurfaceTool = null) -> void:
	var h := size / 2
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var st := top if top and (xf.basis * n).y > .7 else sides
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
	n = n * laid.basis
	_axis = n.abs().max_axis_index()
	var way: Vector3 = laid.basis * [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(1, 0, 0)][_axis]
	st.set_tangent(Plane(way, signf(n[_axis])))


func _corner(st: SurfaceTool, p: Vector3) -> void:
	var q := (p - laid.origin) * laid.basis
	st.set_uv([Vector2(-q.z, -q.y), Vector2(q.x, q.z), Vector2(q.x, -q.y)][_axis])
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
	if collide and not hollow:
		var s := CylinderShape3D.new()
		s.radius = radius
		s.height = length
		shape(_kind(mat), xf, s)


func mesh(mat: Material, m: Mesh, xf: Transform3D) -> void:
	# Take only positions and normals; the texture is laid the same way as on boxes.
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_go_to(xf.origin)
	var st := _tool(mat)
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
	var side := along.cross(Vector3.RIGHT if absf(along.y) > .999 else Vector3.UP).normalized()
	box(mat, Transform3D(Basis(along, side.cross(along), side), (p + q) / 2), Vector3(p.distance_to(q), thick, thick), false)


func finish() -> void:
	_emit(_tools, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_emit(_trim, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_emit(_shades, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func _emit(tools: Dictionary, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	for key: Array in tools:
		var mat: Material = key[0]
		var mi := MeshInstance3D.new()
		mi.cast_shadow = shadow
		var st: SurfaceTool = tools[key]
		st.index()
		if mat is StandardMaterial3D and mat.uv1_triplanar:
			mat = mat.duplicate()
			mat.uv1_triplanar = false
			st.set_material(mat)
		mi.mesh = st.commit()
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mi.visibility_range_end = reach
		root.add_child(mi)
	tools.clear()
