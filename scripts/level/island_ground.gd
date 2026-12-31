class_name IslandGround
extends RefCounted
## The shape of Gannet Island: how high the ground is anywhere, where the roads run, and the pieces it is
## drawn and stood on. Everything here is worked out from the outlines below, the same on every computer.
## Metres, x to the east and z to the south, the sea at y 0.

const HALF := 400.0
const STEP := 2.0  ## between the heights that are kept
const N := 401  ## heights along each side
const PIECE := 50  ## heights along each side of a piece of ground, so 100 m
const COARSE := 5  ## a far piece is drawn with every fifth height
const NEAR := 190.0  ## metres to the middle of a piece within which it is drawn in full
const MAP := 800  ## pixels along each side of the picture that tells the shader about roads and yards
const REACH := 4.0  ## metres either side of a road's edge that the picture can tell apart

## Points of the coast, joined by curves.
const COAST: Array[Vector2] = [Vector2(-375, -35), Vector2(-335, -165), Vector2(-235, -255), Vector2(-105, -315), Vector2(35, -345), Vector2(165, -315),
		Vector2(265, -245), Vector2(325, -135), Vector2(375, -65), Vector2(345, 25), Vector2(285, 95), Vector2(255, 195), Vector2(165, 295), Vector2(35, 335),
		Vector2(-55, 305), Vector2(-125, 345), Vector2(-235, 305), Vector2(-315, 215), Vector2(-355, 95)]
## Level places: [middle, radius along x and z, height, how much gravel lies there, how wide its edge is as a share of it]
const PLACES := {
	"Airfield": [Vector2(35, -280), Vector2(115, 48), 7.0, .15, .5],
	"Fuel depot": [Vector2(190, -100), Vector2(42, 40), 8.0, 1.0, .5],
	"Lighthouse": [Vector2(328, -48), Vector2(20, 20), 9.0, .4, .6],
	"Holiday camp": [Vector2(132, 98), Vector2(48, 44), 6.0, .25, .5],
	"Harbor": [Vector2(12, 268), Vector2(66, 34), 2.4, 1.0, .5],
	"Farm": [Vector2(-222, 222), Vector2(44, 40), 7.0, .5, .5],
	"Quarry": [Vector2(-292, -14), Vector2(38, 44), 2.6, 1.0, .28],
	"Radar hill": [Vector2(-125, -150), Vector2(22, 20), 31.0, .6, .5],
	"Town": [Vector2(-5, 8), Vector2(82, 66), 8.0, .45, .5],
}
## [half the width, points]
const ROADS := [
	[3.4, [Vector2(-235, -25), Vector2(-225, 75), Vector2(-185, 145), Vector2(-125, 205), Vector2(-65, 226), Vector2(-15, 222), Vector2(75, 208), Vector2(172, 160), Vector2(228, 65),
			Vector2(265, -25), Vector2(262, -95), Vector2(215, -148), Vector2(125, -200), Vector2(35, -222), Vector2(-85, -232), Vector2(-185, -195), Vector2(-232, -120), Vector2(-235, -25)]],
	[3.4, [Vector2(-235, -25), Vector2(-125, 4), Vector2(-5, 5), Vector2(135, -10), Vector2(265, -25)]],
	[3.4, [Vector2(-15, 222), Vector2(2, 115), Vector2(-5, 5), Vector2(10, -75), Vector2(20, -155), Vector2(35, -222)]],
	[2.6, [Vector2(265, -25), Vector2(312, -45)]],
	[2.6, [Vector2(-15, 222), Vector2(5, 264)]],
	[2.2, [Vector2(-165, 170), Vector2(-212, 212)]],
	[2.6, [Vector2(-235, -25), Vector2(-285, -14)]],
	[2.2, [Vector2(-85, -232), Vector2(-62, -190), Vector2(-85, -145), Vector2(-120, -147)]],
	[2.4, [Vector2(-52, 5), Vector2(-52, 46), Vector2(-3, 46), Vector2(48, 46), Vector2(48, 0)]],
	[2.4, [Vector2(-52, 5), Vector2(-52, -34), Vector2(3, -34), Vector2(48, -34), Vector2(48, 0)]],
	[2.4, [Vector2(172, -118), Vector2(222, -142)]],
	[2.2, [Vector2(172, 160), Vector2(140, 105)]],
	[8.0, [Vector2(-50, -292), Vector2(122, -292)]],
	[4.0, [Vector2(35, -222), Vector2(35, -286)]],
]

var coast: PackedVector2Array
var heights := PackedFloat32Array()
var _shore := PackedFloat32Array()  ## metres to the coast on a coarse grid, below 0 in the sea
var _road := PackedFloat32Array()  ## metres to the edge of the nearest road, up to 30, for each height
var _road_y := PackedFloat32Array()
var _noise := FastNoiseLite.new()

const COARSE_STEP := 8.0
const COARSE_N := 101


func _init() -> void:
	_noise.seed = 4
	_noise.frequency = 1.0 / 90
	_noise.fractal_octaves = 3
	coast = _curve(COAST, 4, true)
	_shore.resize(COARSE_N * COARSE_N)
	for j in COARSE_N:
		for i in COARSE_N:
			var p := Vector2(i, j) * COARSE_STEP - Vector2.ONE * HALF
			var near := INF
			var a := coast[-1]
			for c in coast:
				near = minf(near, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, c)))
				a = c
			_shore[j * COARSE_N + i] = sqrt(near) * (1.0 if Geometry2D.is_point_in_polygon(p, coast) else -1.0)
	_lay_roads()
	heights.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			var h := _wild(Vector2(i, j) * STEP - Vector2.ONE * HALF)
			if _road[k] < 12.0:
				h = lerpf(_road_y[k], h, smoothstep(1.5, 12.0, _road[k]))
			heights[k] = h


## Points along a smooth line through some.
static func _curve(through: Array, parts: int, closed := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := through.size()
	for i in n if closed else n - 1:
		var before: Vector2 = through[posmod(i - 1, n)] if closed else through[maxi(i - 1, 0)]
		var after: Vector2 = through[(i + 2) % n] if closed else through[mini(i + 2, n - 1)]
		for k in parts:
			out.append((through[i] as Vector2).cubic_interpolate(through[(i + 1) % n], before, after, float(k) / parts))
	if not closed:
		out.append(through[-1])
	return out


static func _read(from: PackedFloat32Array, n: int, step: float, p: Vector2) -> float:
	var at := ((p + Vector2.ONE * HALF) / step).clamp(Vector2.ZERO, Vector2.ONE * (n - 1.001))
	var i := int(at.x)
	var j := int(at.y)
	var k := j * n + i
	return lerpf(lerpf(from[k], from[k + 1], at.x - i), lerpf(from[k + n], from[k + n + 1], at.x - i), at.y - j)


## Metres to the coast, below 0 in the sea.
func shore(p: Vector2) -> float:
	return _read(_shore, COARSE_N, COARSE_STEP, p)


## Metres to the edge of the nearest road, below 0 on one, at most 30.
func road(p: Vector2) -> float:
	return _read(_road, N, STEP, p)


## How far out of a place a point is: 1 at its edge.
static func out_of(place: Array, p: Vector2) -> float:
	return ((p - place[0]) / place[1]).length()


## The least of those for all places.
static func from_places(p: Vector2) -> float:
	var least := INF
	for id: String in PLACES:
		least = minf(least, out_of(PLACES[id], p))
	return least


## The ground before roads are cut into it.
func _wild(p: Vector2) -> float:
	var s := shore(p)
	if s < 0.0:
		return maxf(-2.4, s * .075)
	var h := 1.6 * smoothstep(0.0, 22.0, s) + 6.0 * smoothstep(14.0, 95.0, s) + _noise.get_noise_2dv(p) * 5.5 * smoothstep(20.0, 80.0, s)
	h = maxf(h, .02 * minf(s, 20.0))
	h += 25.0 * exp(-((p - Vector2(-125, -150)) / Vector2(62, 52)).length_squared())
	for id: String in PLACES:
		var place: Array = PLACES[id]
		var d := out_of(place, p)
		if d < 1.0 + place[4]:
			h = lerpf(place[2], h, smoothstep(1.0, 1.0 + place[4], d))
	return h


## Notes for every height near a road how far its edge is and how high it runs there.
func _lay_roads() -> void:
	_road.resize(N * N)
	_road.fill(30.0)
	_road_y.resize(N * N)
	for r: Array in ROADS:
		var line := _curve(r[1], 12)
		var fine := PackedVector2Array()
		for i in line.size() - 1:
			var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / 3.0))
			for k in n:
				fine.append(line[i].lerp(line[i + 1], float(k) / n))
		fine.append(line[-1])
		var rough := PackedFloat32Array()
		for p in fine:
			rough.append(_wild(p))
		var even := PackedFloat32Array()
		for i in fine.size():
			var sum := 0.0
			var reach := mini(6, mini(i, fine.size() - 1 - i))  # the ends stay where they are, to meet other roads
			for k in range(i - reach, i + reach + 1):
				sum += rough[k]
			even.append(sum / (reach * 2 + 1))
		for i in fine.size():
			var at := ((fine[i] + Vector2.ONE * HALF) / STEP).round()
			var wide := ceili((r[0] + 13.0) / STEP)
			for y in range(maxi(0, int(at.y) - wide), mini(N, int(at.y) + wide + 1)):
				for x in range(maxi(0, int(at.x) - wide), mini(N, int(at.x) + wide + 1)):
					var p := Vector2(x, y) * STEP - Vector2.ONE * HALF
					var d: float = p.distance_to(fine[i]) - r[0]
					if i > 0:
						d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, fine[i - 1], fine[i])) - r[0])
					var k := y * N + x
					if d < _road[k]:
						_road[k] = d
						_road_y[k] = even[i]


## How high the ground is, exactly as it is drawn and stood on.
func height(p: Vector2) -> float:
	var at := ((p + Vector2.ONE * HALF) / STEP).clamp(Vector2.ZERO, Vector2.ONE * (N - 1.001))
	var i := int(at.x)
	var j := int(at.y)
	var x := at.x - i
	var y := at.y - j
	var k := j * N + i
	# Each square is two triangles that meet from its corner at north-west to that at south-east.
	if x > y:
		return heights[k] + (heights[k + 1] - heights[k]) * x + (heights[k + N + 1] - heights[k + 1]) * y
	return heights[k] + (heights[k + N] - heights[k]) * y + (heights[k + N + 1] - heights[k + N]) * x


func on(p: Vector2) -> Vector3:
	return Vector3(p.x, height(p), p.y)


func normal(p: Vector2) -> Vector3:
	return Vector3(height(p - Vector2(2, 0)) - height(p + Vector2(2, 0)), 4.0, height(p - Vector2(0, 2)) - height(p + Vector2(0, 2))).normalized()


## For the shader: red is how far the edge of a road is, green how much gravel lies there.
func picture() -> ImageTexture:
	var data := PackedByteArray()
	data.resize(MAP * MAP * 2)
	for j in MAP:
		for i in MAP:
			var p := (Vector2(i, j) + Vector2.ONE * .5) * (HALF * 2 / MAP) - Vector2.ONE * HALF
			data[(j * MAP + i) * 2] = roundi(clampf(road(p) / REACH * .5 + .5, 0, 1) * 255)
	for id: String in PLACES:
		var place: Array = PLACES[id]
		var from := Vector2i(place[0] - place[1] * 1.3 + Vector2.ONE * HALF).clampi(0, MAP)
		var to := Vector2i(place[0] + place[1] * 1.3 + Vector2.ONE * HALF).clampi(0, MAP)
		for j in range(from.y, to.y):
			for i in range(from.x, to.x):
				var d := out_of(place, Vector2(i, j) + Vector2.ONE * .5 - Vector2.ONE * HALF)
				data[(j * MAP + i) * 2 + 1] = roundi(255 * place[3] * (1.0 - smoothstep(.8, 1.25, d)))
	return ImageTexture.create_from_image(Image.create_from_data(MAP, MAP, false, Image.FORMAT_RG8, data))


## Draws the ground and makes it solid. Pieces with no land and no shallows are left out.
func build(to: Node3D, solid: StaticBody3D, mat: Material) -> void:
	for pj in int((N - 1) / PIECE):
		for pi in int((N - 1) / PIECE):
			var i := pi * PIECE
			var j := pj * PIECE
			var top := -INF
			for y in range(j, j + PIECE + 1, 5):
				for x in range(i, i + PIECE + 1, 5):
					top = maxf(top, heights[y * N + x])
			if top < -2.0:
				continue
			var near := _piece(i, j, 1, mat)
			near.visibility_range_end = NEAR
			to.add_child(near)
			var far := _piece(i, j, COARSE, mat)
			far.visibility_range_begin = NEAR
			to.add_child(far)
			var c := CollisionShape3D.new()
			c.shape = near.mesh.create_trimesh_shape()
			solid.add_child(c)


## One piece. The far kind has a skirt, so that no gap shows where it meets a near one.
func _piece(i: int, j: int, by: int, mat: Material) -> MeshInstance3D:
	var n := PIECE / by + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for y in n:
		for x in n:
			var gi := i + x * by
			var gj := j + y * by
			var h := heights[gj * N + gi]
			verts.append(Vector3(gi * STEP - HALF, h, gj * STEP - HALF))
			var w := heights[gj * N + maxi(gi - 1, 0)] - heights[gj * N + mini(gi + 1, N - 1)]
			var u := heights[maxi(gj - 1, 0) * N + gi] - heights[mini(gj + 1, N - 1) * N + gi]
			normals.append(Vector3(w, STEP * 2, u).normalized())
	for y in n - 1:
		for x in n - 1:
			var k := y * n + x
			order.append_array([k, k + 1, k + n + 1, k, k + n + 1, k + n])
	if by > 1:
		var rim: Array[int] = []
		for x in n - 1: rim.append(x)
		for y in n - 1: rim.append(y * n + n - 1)
		for x in n - 1: rim.append(n * n - 1 - x)
		for y in n - 1: rim.append((n - 1 - y) * n)
		var first := verts.size()
		for k in rim:
			verts.append(verts[k] + Vector3.DOWN * 3.0)
			normals.append(normals[k])
		for r in rim.size():
			var s := (r + 1) % rim.size()
			order.append_array([rim[r], first + r, rim[s], rim[s], first + r, first + s])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
