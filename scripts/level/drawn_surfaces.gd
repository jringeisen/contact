class_name DrawnSurfaces
extends RefCounted
## Finds what is drawn at a place in a level, triangle by triangle. What is solid is simpler
## than what is drawn (a crate's box, a barrel's cylinder), so a mark put where a bullet stops
## would hang in the air or be buried. Only for show: the rules never ask it.
##
## Meshes in the group "overlay" (paint and wear laid on a wall) are left out.

const CELL := 8.0  ## metres
const WIDE := 24.0  ## what is larger than this is looked at wherever the ray is

var _wide := []  ## each a drawn mesh: [bounds, into it, out of it, TriangleMesh, what it is made of]
var _cells := {}  ## Vector2i -> the same, for what reaches into that cell


## Takes about a tenth of a second for a level, so the level keeps it.
static func of(level: Level) -> DrawnSurfaces:
	if not level.has_meta("drawn"):
		level.set_meta("drawn", DrawnSurfaces.new(level))
	return level.get_meta("drawn")


func _init(level: Level) -> void:
	var room := AABB(Vector3(-level.half.x, level.low - 2, -level.half.y), Vector3(level.half.x * 2, level.lid - level.low + 12, level.half.y * 2)).grow(2)
	var known := {}  # mesh -> TriangleMesh
	for n: GeometryInstance3D in level.find_children("*", "GeometryInstance3D", true, false):
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or n.is_in_group("overlay") or not n.visible or (level.train and level.train.is_ancestor_of(n)):
			continue
		if n is MeshInstance3D and n.mesh:
			_add(n.mesh, n.global_transform, n.get_active_material(0), room, known)
		elif n is MultiMeshInstance3D and n.multimesh:
			var many: MultiMesh = n.multimesh
			for i in many.instance_count:
				_add(many.mesh, n.global_transform * many.get_instance_transform(i), many.mesh.surface_get_material(0), room, known)


func _add(mesh: Mesh, xf: Transform3D, mat: Material, room: AABB, known: Dictionary) -> void:
	var bounds := (xf * mesh.get_aabb()).grow(.01)
	if not bounds.intersects(room) or is_zero_approx(xf.basis.determinant()):
		return
	if mat is StandardMaterial3D and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		return
	if not known.has(mesh):
		known[mesh] = mesh.generate_triangle_mesh()
	if known[mesh] == null:
		return
	var row := [bounds, xf.affine_inverse(), xf, known[mesh], mat.get_meta("made_of", mat.get_meta("set", "")) if mat else ""]
	if bounds.size.x > WIDE or bounds.size.z > WIDE:
		_wide.append(row)
		return
	var low := _cell(bounds.position)
	var high := _cell(bounds.end)
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			if not _cells.has(Vector2i(x, z)):
				_cells[Vector2i(x, z)] = []
			_cells[Vector2i(x, z)].append(row)


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## The first thing drawn on a short way between two points: {"position", "normal", "made_of"}, or
## nothing. `made_of` is a set of textures as in ScannedArea.LOOKS, "glass", or "" for an object.
func meet(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var nearest := from.distance_squared_to(to)
	var rows := [_wide, _cells.get(_cell(from), [])]
	if _cell(to) != _cell(from):
		rows.append(_cells.get(_cell(to), []))
	for some: Array in rows:
		for row: Array in some:
			if not row[0].has_point(from) and not row[0].intersects_segment(from, to):
				continue
			var a: Vector3 = row[1] * from
			var hit: Dictionary = row[3].intersect_segment(a, row[1] * to)
			if hit.is_empty():
				continue
			var at: Vector3 = row[2] * hit.position
			var far := from.distance_squared_to(at)
			if far < nearest:
				nearest = far
				var normal: Vector3 = (hit.normal * row[1].basis).normalized()  # turned as normals are, also when stretched
				best = {"position": at, "normal": normal if normal.dot(to - from) < 0 else -normal, "made_of": row[4]}
	return best
