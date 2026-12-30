class_name IslandCover
extends RefCounted
## What covers the ground where Gannet Island has its new look: needles under the trees, paths, wheel tracks and mud,
## and which grass grows (see README, "The ground of Gannet Island"). One picture says it all: the ground is drawn from
## it, grass grows by it, and `kind_at` tells what a step or a bullet there sounds like.

const AREA := Rect2(-78, 54, 170, 128)  ## the part of the island that has it so far
const STEP := .5  ## metres for each pixel
const SOFT := 13.0  ## metres over which it turns into the old ground
## Trodden by people: [half the width, points]
const PATHS := [
	[.55, [Vector2(-34, 67.5), Vector2(-31, 78), Vector2(-37, 92), Vector2(-46, 106), Vector2(-38, 122), Vector2(-21, 134), Vector2(-3, 142)]],
	[.5, [Vector2(-38, 122), Vector2(-44, 136), Vector2(-52, 148.5), Vector2(-61, 152), Vector2(-69, 148)]],
	[.5, [Vector2(34, 67.5), Vector2(31, 78), Vector2(33, 89), Vector2(36, 95)]],
	[.5, [Vector2(38, 122), Vector2(39, 131), Vector2(33, 144), Vector2(20, 152), Vector2(0, 158)]],
	[.45, [Vector2(-70, 67.5), Vector2(-60, 78), Vector2(-37, 92)]],
	[.45, [Vector2(4, 70), Vector2(18, 74), Vector2(31, 78)]],
]
const TRACK := [Vector2(3, 91), Vector2(10, 87.5), Vector2(18, 83), Vector2(27, 83.5), Vector2(33, 88), Vector2(36.4, 95), Vector2(36, 105), Vector2(37, 114), Vector2(38, 123)]  ## driven on, through the gate into the field
const TRACK_GAUGE := .72  ## metres from its middle to each wheel

var area := AREA
var texture: ImageTexture
var _size := Vector2i((AREA.size / STEP).ceil())
var _needles := PackedFloat32Array()
var _bare := PackedFloat32Array()
var _grass := PackedFloat32Array()
var _data: PackedByteArray
var _land: IslandGround
var _noise := FastNoiseLite.new()
var _paths: Array[PackedVector2Array] = []
var _near := {}  ## square of 4 m -> pieces of paths, each from (x, y) to (z, w)


func _init(land: IslandGround) -> void:
	_land = land
	_noise.seed = 31
	_noise.frequency = .12
	_noise.fractal_octaves = 3
	_needles.resize(_size.x * _size.y)
	_bare.resize(_size.x * _size.y)
	_grass.resize(_size.x * _size.y)
	_grass.fill(.62)
	for p: Array in PATHS:
		var line := IslandGround._curve(p[1], 8)
		_keep(line)
		_stroke(line, p[0], .9)
	var track := IslandGround._curve(TRACK, 8)
	_keep(track)
	for side: float in [-TRACK_GAUGE, TRACK_GAUGE]:
		_stroke(_beside(track, side), .2, 1.0)


static func _beside(line: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		out.append(line[i] + way.orthogonal() * by)
	return out


## Metres to the middle of the nearest path or track, up to 4.
func path(p: Vector2) -> float:
	var least := 16.0
	for part: Vector4 in _near.get(Vector2i((p / 4.0).floor()), []):
		least = minf(least, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, Vector2(part.x, part.y), Vector2(part.z, part.w))))
	return sqrt(least)


## Notes every piece of a path in all squares of 4 m that it comes near: thousands of places are asked about.
func _keep(line: PackedVector2Array) -> void:
	_paths.append(line)
	for i in line.size() - 1:
		var box := Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).grow(4.0)
		var from := Vector2i((box.position / 4.0).floor())
		var to := Vector2i((box.end / 4.0).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				_near.get_or_add(Vector2i(x, y), []).append(Vector4(line[i].x, line[i].y, line[i + 1].x, line[i + 1].y))


## Bare earth along a line, ragged at its edges.
func _stroke(line: PackedVector2Array, wide: float, hard: float) -> void:
	for i in line.size() - 1:
		var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / (STEP * .8)))
		for k in n:
			var p := line[i].lerp(line[i + 1], float(k) / n)
			trample(p, wide * (1.0 + .5 * _noise.get_noise_2dv(p * 3.0)), hard)


## Bare earth within `wide` metres, and thinner grass around it.
func trample(p: Vector2, wide: float, hard := .9) -> void:
	_dab(_bare, p, wide, wide + .7, hard)
	_dab(_grass, p, wide + .3, wide + 1.6, .22, true)


## The needles and leaves that a tree drops.
func shed(p: Vector2, wide: float) -> void:
	_dab(_needles, p, wide * .45, wide * 1.25, 1.0)


## Grass of one kind around a place: 0 for a lawn, .5 for a meadow, 1 for dunes.
func grow(p: Vector2, wide: float, kind: float) -> void:
	_dab(_grass, p, wide * .7, wide, kind, true)


func _dab(to: PackedFloat32Array, p: Vector2, full: float, none: float, value: float, mix := false) -> void:
	var at := (p - AREA.position) / STEP
	var r := none / STEP
	for y in range(maxi(0, floori(at.y - r)), mini(_size.y, ceili(at.y + r) + 1)):
		for x in range(maxi(0, floori(at.x - r)), mini(_size.x, ceili(at.x + r) + 1)):
			var d := at.distance_to(Vector2(x + .5, y + .5)) * STEP
			var share := 1.0 - smoothstep(full, none, d)
			var k := y * _size.x + x
			to[k] = lerpf(to[k], value, share) if mix else maxf(to[k], value * share)


## Puts it all in one picture. Call it once everything is noted.
func finish() -> void:
	_data.resize(_size.x * _size.y * 4)
	for y in _size.y:
		for x in _size.x:
			var k := y * _size.x + x
			var edge := minf(minf(x, _size.x - 1 - x), minf(y, _size.y - 1 - y)) * STEP
			_data[k * 4] = int(minf(_needles[k], 1.0) * 255)
			_data[k * 4 + 1] = int(minf(_bare[k], 1.0) * 255)
			_data[k * 4 + 2] = int(clampf(_grass[k], 0, 1) * 255)
			_data[k * 4 + 3] = int(clampf(edge / SOFT, 0, 1) * 255) if edge < SOFT else 255
	texture = ImageTexture.create_from_image(Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _data))


## What the ground there is: "" where it is still the old one.
func kind_at(at: Vector3) -> String:
	var p := Vector2(at.x, at.z)
	var k := Vector2i(((p - AREA.position) / STEP).floor())
	if k.x < 0 or k.y < 0 or k.x >= _size.x or k.y >= _size.y:
		return ""
	var i := (k.y * _size.x + k.x) * 4
	if _data[i + 3] < 128:
		return ""
	var road := _land.road(p)
	if road < 0.0:
		return "hard"
	if road < .7:
		return "gravel"
	if _data[i + 1] > 128:
		return "mud"
	return "leaves" if _data[i] > 128 else "grass"
