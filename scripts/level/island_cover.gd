class_name IslandCover
extends RefCounted
## What covers the ground of Gannet Island: needles under the trees, paths, wheel tracks and mud, ploughed fields, and
## which grass grows (see README, "The ground of Gannet Island"). One picture says it all: the ground is drawn from it,
## grass grows by it, and `kind_at` tells what a step or a bullet there sounds like. tools/plant_island.tscn paints that
## picture, with `trample`, `shed`, `grow` and `plough`; the game only reads it.

const HALF := IslandGround.HALF
const STEP := .5  ## metres for each pixel
const SIZE := 1600  ## pixels along each side
enum {NEEDLES, BARE, GRASS, SOIL}  ## what red, green, blue and alpha say
## Trodden by people: [half the width, points]
const PATHS := [
	[.55, [Vector2(-34, 67.5), Vector2(-31, 78), Vector2(-37, 92), Vector2(-46, 106), Vector2(-38, 122), Vector2(-21, 134), Vector2(-3, 142)]],
	[.5, [Vector2(-38, 122), Vector2(-44, 136), Vector2(-52, 148.5), Vector2(-61, 152), Vector2(-69, 148)]],
	[.5, [Vector2(34, 67.5), Vector2(31, 78), Vector2(33, 89), Vector2(36, 95)]],
	[.5, [Vector2(38, 122), Vector2(39, 131), Vector2(33, 144), Vector2(20, 152), Vector2(0, 158)]],
	[.45, [Vector2(-70, 67.5), Vector2(-60, 78), Vector2(-37, 92)]],
	[.45, [Vector2(4, 70), Vector2(18, 74), Vector2(31, 78)]],
	# From place to place, where the road is the long way round.
	[.55, [Vector2(-69, 148), Vector2(-90, 158), Vector2(-112, 176), Vector2(-124, 200)]],  # on to the west road
	[.5, [Vector2(-114, -140), Vector2(-104, -122), Vector2(-92, -108), Vector2(-88, -90), Vector2(-74, -72), Vector2(-60, -54), Vector2(-54, -38)]],  # radar hill to the town
	[.5, [Vector2(318, -60), Vector2(303, -86), Vector2(284, -108), Vector2(262, -120)]],  # along the cliff
	[.55, [Vector2(-222, 254), Vector2(-232, 270), Vector2(-240, 288), Vector2(-246, 302)]],  # farm to its beach
	[.5, [Vector2(-296, -58), Vector2(-292, -86), Vector2(-276, -114), Vector2(-254, -138), Vector2(-236, -152)]],
	[.5, [Vector2(176, 104), Vector2(196, 112), Vector2(214, 106), Vector2(236, 112), Vector2(258, 124), Vector2(270, 128)]],  # camp to the bay
	[.5, [Vector2(82, 58), Vector2(94, 66), Vector2(98, 76)]],  # town to camp
	[.5, [Vector2(72, 262), Vector2(92, 266), Vector2(118, 262), Vector2(142, 268), Vector2(160, 284)]],  # harbor to the south bay
	[.5, [Vector2(-88, -240), Vector2(-104, -258), Vector2(-122, -276), Vector2(-134, -296)]],
	[.5, [Vector2(150, -262), Vector2(172, -270), Vector2(196, -266), Vector2(222, -254)]],
	[.5, [Vector2(-236, -40), Vector2(-206, -52), Vector2(-178, -74), Vector2(-158, -98), Vector2(-146, -124)]],  # quarry road to radar hill
]
## Driven on, with wheels `GAUGE` metres from the middle.
const TRACKS := [
	[Vector2(3, 91), Vector2(10, 87.5), Vector2(18, 83), Vector2(27, 83.5), Vector2(33, 88), Vector2(36.4, 95), Vector2(36, 105), Vector2(37, 114), Vector2(38, 123)],  # through the gate into the field
	[Vector2(-226, 72), Vector2(-206, 62), Vector2(-186, 48), Vector2(-160, 40), Vector2(-128, 34), Vector2(-100, 20), Vector2(-88, 8)],
	[Vector2(16, -112), Vector2(34, -128), Vector2(58, -134), Vector2(84, -140), Vector2(100, -158), Vector2(112, -180), Vector2(118, -196)],
	[Vector2(214, 90), Vector2(196, 72), Vector2(166, 58), Vector2(146, 34), Vector2(132, 12), Vector2(128, -4)],
	[Vector2(-206, 196), Vector2(-226, 178), Vector2(-250, 172), Vector2(-276, 178)],
]
const GAUGE := .72

var texture: ImageTexture
var lines: Array[PackedVector2Array] = []  ## the middle of each path, then of each track
var _data := PackedByteArray()
var _land: IslandGround
var _noise := FastNoiseLite.new()
var _near := {}  ## square of 4 m -> pieces of paths, each from (x, y) to (z, w)


## `picture` as `packed` gives it, or nothing to begin a new one.
func _init(land: IslandGround, picture := PackedByteArray()) -> void:
	_land = land
	for p: Array in PATHS:
		lines.append(IslandGround._curve(p[1], 8))
	for t: Array in TRACKS:
		lines.append(IslandGround._curve(t, 8))
	for line in lines:
		_keep(line)
	if picture:
		var image := Image.new()
		image.load_png_from_buffer(picture)
		_data = image.get_data()
		texture = ImageTexture.create_from_image(image)


## The number of `lines` that are footpaths.
static func paths() -> int:
	return PATHS.size()


## What covers the ground there, 0 to 1.
func at(p: Vector2, what: int) -> float:
	var k := ((p + Vector2.ONE * HALF) / STEP).floor()
	if k.x < 0 or k.y < 0 or k.x >= SIZE or k.y >= SIZE or _data.is_empty():
		return 0.0
	return _data[(int(k.y) * SIZE + int(k.x)) * 4 + what] / 255.0


## How far a place is among trees, 0 to 1: those some way off count too.
func among_trees(p: Vector2) -> float:
	var sum := at(p, NEEDLES)
	for i in 8:
		sum += at(p + Vector2.from_angle(i * PI / 4) * (5.0 if i % 2 else 10.0), NEEDLES)
	return clampf(sum / 9.0 * 1.5, 0, 1)


func kind_at(place: Vector3) -> String:
	var p := Vector2(place.x, place.z)
	var road := _land.road(p)
	if road < 0.0:
		return "hard"
	if road < .7:
		return "gravel"
	if at(p, BARE) > .5 or at(p, SOIL) > .5:
		return "mud"
	if place.y < .02:
		return "shallows"
	if place.y < 1.7:
		return "sand"
	for id: String in IslandGround.PLACES:
		var about: Array = IslandGround.PLACES[id]
		if about[3] > .4 and IslandGround.out_of(about, p) < .95:
			return "gravel"
	return "leaves" if at(p, NEEDLES) > .5 else "grass"


# --- Painting it, for tools/plant_island.gd ---------------------------------------

func begin() -> void:
	_noise.seed = 31
	_noise.frequency = .12
	_noise.fractal_octaves = 3
	_data.resize(SIZE * SIZE * 4)
	for i in lines.size():
		if i < PATHS.size():
			_stroke(lines[i], PATHS[i][0], .9)
		else:
			for side: float in [-GAUGE, GAUGE]:
				_stroke(_beside(lines[i], side), .2, 1.0)


func packed() -> PackedByteArray:
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, _data).save_png_to_buffer()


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
	_dab(BARE, p, wide, wide + .7, hard)
	_dab(GRASS, p, wide + .3, wide + 1.6, .22, true)


## The needles and leaves that a tree drops.
func shed(p: Vector2, wide: float) -> void:
	_dab(NEEDLES, p, wide * .45, wide * 1.25, 1.0)


## Grass of one kind around a place: 0 for a lawn, .5 for a meadow, 1 for dunes.
func grow(p: Vector2, wide: float, kind: float) -> void:
	_dab(GRASS, p, wide * .7, wide, kind, true)


## The same, for each pixel: `kind` is asked for the grass at its middle.
func grow_all(kind: Callable) -> void:
	for y in SIZE:
		for x in SIZE:
			_data[(y * SIZE + x) * 4 + GRASS] = int(clampf(kind.call((Vector2(x, y) + Vector2.ONE * .5) * STEP - Vector2.ONE * HALF), 0, 1) * 255)


## Tilled soil within a turned rectangle, a little ragged at its edges.
func plough(middle: Vector2, turn: float, size: Vector2) -> void:
	var r := int(size.length() / 2 / STEP) + 2
	var from := Vector2i(((middle + Vector2.ONE * HALF) / STEP).floor())
	for y in range(from.y - r, from.y + r):
		for x in range(from.x - r, from.x + r):
			var p := (Vector2(x, y) + Vector2.ONE * .5) * STEP - Vector2.ONE * HALF
			var q := (p - middle).rotated(-turn).abs()
			var inside := minf(size.x / 2 - q.x, size.y / 2 - q.y) + _noise.get_noise_2dv(p * 1.5) * 1.2
			_data[(y * SIZE + x) * 4 + SOIL] = int(clampf(inside / 1.2, 0, 1) * 255)


## No grass where a building stands: a green edge would come through its floor. Marked as trodden earth.
func clear(at: Transform3D, size: Vector2) -> void:
	var r := int(size.length() / 2 / STEP) + 2
	var from := Vector2i(((Vector2(at.origin.x, at.origin.z) + Vector2.ONE * HALF) / STEP).floor())
	for y in range(from.y - r, from.y + r):
		for x in range(from.x - r, from.x + r):
			var p := (Vector2(x, y) + Vector2.ONE * .5) * STEP - Vector2.ONE * HALF
			var q := (Vector3(p.x, at.origin.y, p.y) * at).abs()
			if q.x < size.x / 2 + .1 and q.z < size.y / 2 + .1:
				_data[(y * SIZE + x) * 4 + BARE] = 255


func _dab(what: int, p: Vector2, full: float, none: float, value: float, mix := false) -> void:
	var at_ := (p + Vector2.ONE * HALF) / STEP
	var r := none / STEP
	for y in range(maxi(0, floori(at_.y - r)), mini(SIZE, ceili(at_.y + r) + 1)):
		for x in range(maxi(0, floori(at_.x - r)), mini(SIZE, ceili(at_.x + r) + 1)):
			var share := 1.0 - smoothstep(full, none, at_.distance_to(Vector2(x + .5, y + .5)) * STEP)
			if share <= 0.0:
				continue
			var k := (y * SIZE + x) * 4 + what
			var old := _data[k] / 255.0
			_data[k] = int(clampf(lerpf(old, value, share) if mix else maxf(old, value * share), 0, 1) * 255)
