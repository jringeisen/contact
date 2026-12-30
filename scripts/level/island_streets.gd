class_name IslandStreets
extends RefCounted
## What lies along and on the roads of Gannet Island: paint, sidewalks with curbs in the town, drains, and the marks on
## the runway. All of it is flat, so nothing here stops a foot or a wheel.

const WALK := 1.5  ## metres that a sidewalk is wide
const HIGH := .06
const RUNWAY := 12  ## in IslandGround.ROADS
const DIGITS := {"0": "abcdef", "9": "abcdfg", "2": "abged", "7": "abc"}  ## strokes, as on a pocket calculator
const STROKES := {"a": [0, 1, 1, 1], "b": [1, .5, 1, 1], "c": [1, 0, 1, .5], "d": [0, 0, 1, 0], "e": [0, 0, 0, .5], "f": [0, .5, 0, 1], "g": [0, .5, 1, .5]}

var _level: GannetIsland
var _land: IslandGround
var _rng := RandomNumberGenerator.new()
var _slab: Material
var _curb: Material


func _init(level: GannetIsland) -> void:
	_level = level
	_land = level.land
	_rng.seed = 61
	_slab = Materials.get_material("concrete", Color(.50, .49, .46))
	_curb = Materials.get_material("concrete", Color(.62, .61, .58))


func build() -> void:
	_middle_lines()
	_runway()
	for r: Array in _level.roads:
		if r[0] < 4.0:
			_sidewalks(r[1], r[0])


## Lays paint on the ground out of quads, each given as its middle, the way it runs, its length and its width.
func _paint(name: String, quads: Array, colour: Color, much: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for q: Array in quads:
		var way: Vector2 = q[1]
		var side: Vector2 = way.orthogonal() * q[3] / 2
		var n := maxi(1, ceili(q[2]))  # short enough to follow the ground
		for i in n:
			var a: Vector2 = q[0] + way * q[2] * (float(i) / n - .5)
			var c: Vector2 = a + way * q[2] / n
			for p: Vector2 in [a - side, a + side, c + side, a - side, c + side, c - side]:
				st.add_vertex(_land.on(p) + Vector3.UP * .025)
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	node.add_to_group("overlay")
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/road_paint.gdshader")
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("colour", Vector3(colour.r, colour.g, colour.b))
	m.set_shader_parameter("much", much)
	node.material_override = m
	_level.add_child(node)


## What is left of the broken line down the middle of the wider roads.
func _middle_lines() -> void:
	var quads := []
	for r: Array in _level.roads:
		if r[0] < 3.0 or r[0] > 5.0:
			continue
		var line: PackedVector2Array = r[1]
		var gone := 0.0
		for i in line.size() - 1:
			var way := (line[i + 1] - line[i]).normalized()
			var long := line[i].distance_to(line[i + 1])
			var on := 0.0
			while on < long:
				var by := minf(.5, long - on)
				if fmod(gone + on, 6.0) < 2.5:
					quads.append([line[i] + way * (on + by / 2), way, by, .11])
				on += .5
			gone += long
	_paint("RoadPaint", quads, Color(.34, .33, .29), .75)


func _runway() -> void:
	var from: Vector2 = IslandGround.ROADS[RUNWAY][1][0]
	var to: Vector2 = IslandGround.ROADS[RUNWAY][1][1]
	var half: float = IslandGround.ROADS[RUNWAY][0]
	var way := (to - from).normalized()
	var side := way.orthogonal()
	var long := from.distance_to(to)
	var white := []
	var on := 34.0
	while on < long - 34.0:
		white.append([from + way * (on + 4.0), way, 8.0, .45])
		on += 14.0
	for s: float in [-1.0, 1.0]:
		white.append([(from + to) / 2 + side * s * (half - .7), way, long, .3])
	var rubber := []
	for end in 2:
		var at := from if end == 0 else to
		var inward := way if end == 0 else -way
		var right := inward.orthogonal()  # seen by whoever lands here
		for i in 8:
			white.append([at + inward * 6.0 + right * (i - 3.5) * 1.7, inward, 9.0, .8])
		var text := "09" if end == 0 else "27"
		for k in 2:
			for stroke: String in DIGITS[text[k]]:
				var s: Array = STROKES[stroke]
				var a: Vector2 = at + inward * (15.0 + s[1] * 6.0) + right * ((k * 3.4 - 2.9 + s[0] * 2.2) * -1.0)
				var c: Vector2 = at + inward * (15.0 + s[3] * 6.0) + right * ((k * 3.4 - 2.9 + s[2] * 2.2) * -1.0)
				white.append([(a + c) / 2, (c - a).normalized(), a.distance_to(c) + .6, .6])
		for i in 34:  # where wheels touch down
			var far := _rng.randf_range(16, 62)
			rubber.append([at + inward * far + right * (_rng.randfn(0.0, .5) + 1.7 * [-1, 1][i % 2]), inward.rotated(_rng.randf_range(-.02, .02)), _rng.randf_range(5, 16), _rng.randf_range(.2, .45)])
	_paint("RunwayRubber", rubber, Color(.012, .012, .012), .5)
	_paint("RunwayPaint", white, Color(.55, .55, .52), .9)


## Slabs behind a curb on both sides of a street, as far as the town goes, and a drain in the gutter now and then.
func _sidewalks(line: PackedVector2Array, half: float) -> void:
	var town: Array = IslandGround.PLACES["Town"]
	var fine := PackedVector2Array()
	for i in line.size() - 1:
		var n := maxi(1, roundi(line[i].distance_to(line[i + 1]) / 2.0))
		for k in n:
			fine.append(line[i].lerp(line[i + 1], float(k) / n))
	fine.append(line[-1])
	var ways := []
	for i in fine.size():
		ways.append((fine[mini(i + 1, fine.size() - 1)] - fine[maxi(i - 1, 0)]).normalized())
	for s: float in [-1.0, 1.0]:
		var since := 6.0
		for i in fine.size() - 1:
			var a: Vector2 = fine[i] + ways[i].orthogonal() * s * (half + .05)
			var c: Vector2 = fine[i + 1] + ways[i + 1].orthogonal() * s * (half + .05)
			var middle := (a + c) / 2
			var out: Vector2 = (ways[i] + ways[i + 1]).normalized().orthogonal() * s
			if IslandGround.out_of(town, middle) > .92 or _land.road(middle + out * .6) < .35 or _land.road(middle + out * WALK) < .9 or a.distance_to(c) < .5:
				continue
			if absf(_land.road(middle)) > .8 or not _level._free(middle + out * WALK, .3):
				continue
			var b := _level._detail(middle)
			b.casts = false
			var on := _between(a, c)
			var long := a.distance_to(c) + .04
			var dips := _rng.randf_range(-.012, .012)
			b.box(_curb, on * Transform3D(Basis.IDENTITY, Vector3(0, HIGH / 2 - .1 + .025, .08 * _facing(on, out))), Vector3(long - .02, HIGH + .2, .16), false)
			var tilt := Basis(Vector3.RIGHT, dips) * Basis(Vector3.BACK, dips * .6)
			b.box(_level.dark_concrete if _rng.randf() < .12 else _slab, on * Transform3D(tilt, Vector3(0, HIGH / 2 - .1, (.16 + WALK / 2) * _facing(on, out))), Vector3(long, HIGH + .2, WALK), false)
			b.casts = true
			since += long
			if since > 19.0:
				since = 0.0
				_drain(_between(a, c).translated_local(Vector3(0, 0, -.28 * _facing(on, out))), b)


## A place halfway between two others on the ground, x along the way there and y up.
func _between(a: Vector2, c: Vector2) -> Transform3D:
	var p := _land.on(a)
	var q := _land.on(c)
	var way := (q - p).normalized()
	var side := way.cross(Vector3.UP).normalized()
	return Transform3D(Basis(way, side.cross(way), side), (p + q) / 2)


## 1 if z of a place looks `out`, -1 if it looks back.
func _facing(on: Transform3D, out: Vector2) -> float:
	return signf(Vector2(on.basis.z.x, on.basis.z.z).dot(out))


func _drain(on: Transform3D, b: LevelBuilder) -> void:
	b.casts = false
	b.box(_level.dark_paint, on.translated_local(Vector3(0, -.03, 0)), Vector3(.62, .08, .42), false)
	for i in 6:
		b.box(_level.steel, on.translated_local(Vector3(-.25 + i * .1, .006, 0)), Vector3(.045, .03, .38), false)
	b.casts = true
