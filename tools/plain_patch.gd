extends SceneTree
## Paints over the flag on the right sleeve of models/spetsnaz.glb, in models/spetsnaz_color.png, so that it is a plain
## piece of cloth. The soldier that tools/make_baked_soldier.py makes has a flag there, so run this after it, then import again
## and draw his card with tests/lineup.tscn.
## Run: godot --headless --path . -s res://tools/plain_patch.gd

const SOLDIER := "res://models/spetsnaz.glb"
const PICTURE := "res://models/spetsnaz_color.png"
const AT := Vector3(.278, 1.402, .012)  ## the middle of the flag, a part of its own
const CLOTH := Color8(69, 67, 47)  ## as on the back of the badge on his other sleeve
const MARGIN := 6  ## pixels painted round it, as the picture is blurred when he is far away


func _init() -> void:
	var soldier: Node = load(SOLDIER).instantiate()
	var body: MeshInstance3D = soldier.find_children("*", "MeshInstance3D", true, false)[0]
	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var flag := _part_at(points, corners)
	var picture := Image.load_from_file(ProjectSettings.globalize_path(PICTURE))
	var size := Vector2(picture.get_size())
	var mine := {}
	var others := {}
	for t in range(0, corners.size(), 3):
		_fill(others if not flag.has(t) else mine, uv[corners[t]] * size, uv[corners[t + 1]] * size, uv[corners[t + 2]] * size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var painted := {}
	for p: Vector2i in mine:
		for y in range(-MARGIN, MARGIN + 1):
			for x in range(-MARGIN, MARGIN + 1):
				var q := p + Vector2i(x, y)
				if not painted.has(q) and (q == p or not others.has(q)) and Rect2i(Vector2i.ZERO, picture.get_size()).has_point(q):
					painted[q] = true
					var c := CLOTH * rng.randf_range(.93, 1.07)
					picture.set_pixelv(q, Color(c.r, c.g, c.b))
	picture.save_png(PICTURE)
	print("%d triangles of the flag, %d pixels painted" % [flag.size(), painted.size()])
	soldier.free()
	quit()


## The first corner of every triangle of the part whose middle is nearest to AT.
func _part_at(points: PackedVector3Array, corners: PackedInt32Array) -> Dictionary:
	var up := PackedInt32Array(range(points.size()))
	var top := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	var join := func(a: int, b: int) -> void:
		var low: int = top.call(a)
		var high: int = top.call(b)
		if low != high:
			up[maxi(low, high)] = mini(low, high)
	var seen := {}
	for i in points.size():
		var spot := points[i].snapped(Vector3.ONE * .00002)
		if seen.has(spot):
			join.call(i, seen[spot])
		seen[spot] = i
	for t in range(0, corners.size(), 3):
		join.call(corners[t], corners[t + 1])
		join.call(corners[t + 1], corners[t + 2])
	var parts := {}
	var boxes := {}
	for t in range(0, corners.size(), 3):
		var part: int = top.call(corners[t])
		if not parts.has(part):
			parts[part] = {}
			boxes[part] = AABB(points[corners[t]], Vector3.ZERO)
		parts[part][t] = true
		for k in 3:
			boxes[part] = boxes[part].expand(points[corners[t + k]])
	var best := -1
	for part: int in parts:
		if best < 0 or boxes[part].get_center().distance_to(AT) < boxes[best].get_center().distance_to(AT):
			best = part
	assert(boxes[best].get_center().distance_to(AT) < .01, "the flag has moved")
	return parts[best]


## Notes every pixel that a triangle touches.
func _fill(into: Dictionary, a: Vector2, b: Vector2, c: Vector2) -> void:
	var low := a.min(b).min(c).floor()
	var high := a.max(b).max(c).floor()
	for y in range(int(low.y), int(high.y) + 1):
		for x in range(int(low.x), int(high.x) + 1):
			var p := Vector2(x + .5, y + .5)
			if Geometry2D.point_is_inside_triangle(p, a, b, c) or p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < .75 \
					or p.distance_to(Geometry2D.get_closest_point_to_segment(p, b, c)) < .75 or p.distance_to(Geometry2D.get_closest_point_to_segment(p, c, a)) < .75:
				into[Vector2i(x, y)] = true
