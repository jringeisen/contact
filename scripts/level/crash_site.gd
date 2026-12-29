class_name CrashSite
extends Level
## "Talon Down": a transport helicopter has come down in the square of a desert town.
## 96 x 66 metres, three lanes. Walls and cover are the same turned half round, so neither
## team has the better end; the wreck in the middle is the exception.
##   north: street (z -33..-20)   middle: square with the wreck   south: street (z 20..33)
## Two roofs overlook the square: one by the tail boom, one by a fallen slab.

const FLOOR_H := 3.3  ## to the underside of a flat roof
const SLAB := .2
const PARAPET := .75

var plaster: Material
var ochre: Material
var pale: Material
var clay: Material
var sand: Material
var dirt: Material
var road: Material
var trim: Material
var cloth: Array
var teal: Material
var white: Material
var mustard: Material
var bags: Material
var leaves: Material
var trunk: Material
var _bag: SphereMesh


func _init() -> void:
	half = Vector2(48, 33)
	circle = Vector3(33, 21, 22)
	# The two ruins, and the wreck.
	points = [[Vector3(-22, 0, 26.5), 5.0], [Vector3.ZERO, 6.0], [Vector3(22, 0, -26.5), 5.0]]


func _surfaces() -> void:
	scanned.damp = 0.0


func _build() -> void:
	_rng.seed = 7
	plaster = Materials.get_material("plaster", Color(1.02, .98, .90), 3.4)
	ochre = Materials.get_material("plaster", Color(.98, .82, .60), 3.4)
	pale = Materials.get_material("plaster", Color(.84, .86, .84), 3.4)
	clay = Materials.get_material("plaster", Color(.84, .66, .50), 3.4)
	sand = Materials.get_material("sand", Color(1.0, .98, .95), 5.0)
	dirt = Materials.get_material("sand", Color(.78, .74, .70), 3.2)
	road = Materials.get_material("asphalt", Color(1.75, 1.6, 1.42), 5.0)
	trim = Materials.get_material("concrete", Color(.78, .74, .68), 3.0)
	cloth = [Materials.get_material("fabric", Color(.62, .22, .16), 1.6), Materials.get_material("fabric", Color(.24, .38, .50), 1.6),
			Materials.get_material("fabric", Color(.80, .66, .38), 1.6)]
	teal = Materials.get_material("paint", Color(.20, .40, .42), 2.0)
	white = Materials.get_material("paint", Color(.86, .84, .78), 2.0)
	mustard = Materials.get_material("paint", Color(.74, .56, .28), 2.0)
	bags = Materials.get_material("fabric", Color(.78, .68, .50), .8)
	leaves = Materials.get_material("fabric", Color(.24, .33, .13), 1.2).duplicate()
	(leaves as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	trunk = Materials.get_material("wood", Color(.52, .42, .32), 1.4)
	_bag = SphereMesh.new()
	_bag.radius = .5
	_bag.height = 1.0
	_bag.radial_segments = 10
	_bag.rings = 5

	_ground()
	_edges()
	for s: float in [1.0, -1.0]:
		_corner_house(_at(s, -24, -9), [plaster, ochre][int(s < 0)])
		_garage(_at(s, 24.5, -9), [clay, pale][int(s < 0)])
		_shops(_at(s, -10, -16.5), [ochre, plaster][int(s < 0)])
		_garden(_at(s, 10, -17), s)
		_street_house(_at(s, -22, -29), [pale, clay][int(s < 0)])
		_ruin(_at(s, 22, -28.5))
		_spawn_end(s)
		_streets(s)
		_clutter(s)
	_crash()


## Somewhere on the map, or with `s` -1 the same place turned half round.
func _at(s: float, x: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + (0.0 if s > 0 else PI)), Vector3(x * s, 0, z * s))


func _put(mat: Material, xf: Transform3D, x: float, y: float, z: float, size: Vector3, collide := true, turn := Vector3.ZERO) -> void:
	b.box(mat, xf * Transform3D(Basis.from_euler(turn), Vector3(x, y + size.y / 2, z)), size, collide)


func _walls(mat: Material, xf: Transform3D, from: Vector2, to: Vector2, high: float, thick: float, holes := []) -> void:
	b.wall(mat, xf * Vector3(from.x, 0, from.y), xf * Vector3(to.x, 0, to.y), high, thick, holes)


# --- Ground and edges -------------------------------------------------------

func _ground() -> void:
	b.box(sand, Transform3D(Basis.IDENTITY, Vector3(0, -.5, 0)), Vector3(110, 1, 80))
	b.casts = false
	# Worn asphalt down the middle and along both streets, half buried.
	for s: float in [1.0, -1.0]:
		for k in 5:
			_put(road, _at(s, 0, 0), -44 + k * 6.6, 0, .3 * (k % 2), Vector3(6.6, .012 + .002 * (k % 2), 6.2 - .5 * (k % 3)), false)
		for k in 12:
			_put(road, _at(s, 0, 0), -44 + k * 8, 0, -24.6 + .25 * (k % 3), Vector3(8, .012 + .002 * (k % 2), 5.6), false)
	b.casts = true


## Closed fronts of the houses all round.
func _edges() -> void:
	var coats := [plaster, ochre, pale, clay]
	for side: Array in [[Vector3(-48, 0, -33), Vector3.RIGHT, 96.0], [Vector3(48, 0, 33), Vector3.LEFT, 96.0], [Vector3(-48, 0, 33), Vector3.FORWARD, 66.0], [Vector3(48, 0, -33), Vector3.BACK, 66.0]]:
		var along: Vector3 = side[1]
		var out := Vector3.UP.cross(along) * -1.0
		if out.dot(side[0]) < 0:
			out = -out
		var done := 0.0
		var n := 0
		while done < side[2] - .01:
			var wide := minf(_rng.randf_range(7.0, 11.5), side[2] - done)
			if side[2] - done - wide < 4.0:
				wide = side[2] - done
			var tall: float = [4.4, 6.9, 3.9, 5.2, 7.4][n % 5] + _rng.randf_range(-.2, .3)
			# `xf` stands at the foot of the front, x along it and z out of the level.
			var xf := Transform3D(Basis(out.cross(Vector3.UP) * -1.0, Vector3.UP, out), side[0] + along * (done + wide / 2))
			_front(xf, wide, tall, coats[(n + int(side[2])) % 4], n)
			done += wide
			n += 1
	for x: float in [-1.0, 1.0]:  # the fronts only touch at the corners
		for z: float in [-1.0, 1.0]:
			b.block(plaster, x * (half.x + 2.45), 0, z * (half.y + 2.45), Vector3(4.95, 5.6, 4.95))


func _front(xf: Transform3D, wide: float, tall: float, mat: Material, n: int) -> void:
	_put(mat, xf, 0, 0, 2.5, Vector3(wide, tall, 5))
	b.casts = false
	_put(trim, xf, 0, 0, -.03, Vector3(wide, .45, .08), false)
	b.casts = true
	_put(trim, xf, 0, tall, 2.4, Vector3(wide + .1, .16, 5.2), false)
	# A door or a shutter, and windows with shutters or bars.
	var x := -wide / 2 + 1.7
	var k := n
	while x < wide / 2 - 1.2:
		match k % 3:
			0:
				_put(dark_paint, xf, x, 0, -.02, Vector3(1.15, 2.2, .08), false)
				_put([teal, wood][k % 2], xf, x, .04, -.06, Vector3(1.0, 2.08, .06), false)
				_put(trim, xf, x, 2.2, -.08, Vector3(1.5, .16, .22), false)
			1:
				_window(xf, x, 1.25, k)
			2:
				_put(dark_concrete, xf, x + .4, 0, -.02, Vector3(2.5, 2.55, .06), false)
				b.casts = false
				for r in 12:
					_put(roof, xf, x + .4, .05 + r * .205, -.06, Vector3(2.3, .17, .06), false)
				b.casts = true
				x += .8
		k += 1
		x += 2.6
	x = -wide / 2 + 1.8
	while tall > 5.5 and x < wide / 2 - 1.2:
		_window(xf, x, 4.2, k)
		k += 1
		x += 2.7
	if n % 3 == 1:  # an air conditioner with its stain
		_furnish("aircon", xf, wide / 2 - 1.3, 2.75, -.2, 180, "", Vector3(1.0, .55, .36))
	if n % 4 == 2:
		b.cylinder(teal, xf * Transform3D(Basis.IDENTITY, Vector3(wide * .2, tall + .85, 2.6)), .62, 1.4, false, 14)


func _window(xf: Transform3D, x: float, y: float, k: int) -> void:
	_put(trim, xf, x, y - .12, -.07, Vector3(1.4, .10, .24), false)
	_put(glass, xf, x, y, -.015, Vector3(1.1, 1.2, .05), false)
	b.casts = false
	if k % 2:
		for i in 5:
			_put(dark_paint, xf, x - .44 + i * .22, y, -.09, Vector3(.025, 1.2, .025), false)
	else:
		for side: float in [-1.0, 1.0]:
			_put([teal, wood, rust][k % 3], xf, x + side * .82, y, -.05, Vector3(.54, 1.2, .05), false)
	b.casts = true


# --- Buildings to go into ----------------------------------------------------

## A flat roof over -hx..hx, -hz..hz, open at `hole` [x0, x1, z0, z1], with a parapet
## that has gaps, each [side, from, to] with side n, s, e or w.
func _flat_roof(mat: Material, xf: Transform3D, hx: float, hz: float, hole := [], gaps := []) -> void:
	var parts := [[-hx, hx, -hz, hz]]
	if hole:
		parts = [[-hx, hole[0], -hz, hz], [hole[1], hx, -hz, hz], [hole[0], hole[1], -hz, hole[2]], [hole[0], hole[1], hole[3], hz]]
	for p: Array in parts:
		if p[1] - p[0] > .02 and p[3] - p[2] > .02:
			_put(trim, xf, (p[0] + p[1]) / 2, FLOOR_H, (p[2] + p[3]) / 2, Vector3(p[1] - p[0], SLAB, p[3] - p[2]))
	for side: Array in [["n", Vector2(-hx, -hz), Vector2(hx, -hz)], ["s", Vector2(-hx, hz), Vector2(hx, hz)], ["w", Vector2(-hx, -hz), Vector2(-hx, hz)], ["e", Vector2(hx, -hz), Vector2(hx, hz)]]:
		var a: Vector2 = side[1]
		var to: Vector2 = side[2]
		var length := a.distance_to(to)
		var cuts := [[0.0, length]]
		for g: Array in gaps:
			if g[0] == side[0]:
				var last: Array = cuts.pop_back()
				cuts.append_array([[last[0], g[1]], [g[2], last[1]]])
		for c: Array in cuts:
			if c[1] - c[0] < .05:
				continue
			var mid := a.lerp(to, (c[0] + c[1]) / 2 / length)
			var flat: bool = side[0] in ["n", "s"]
			_put(mat, xf, mid.x, FLOOR_H + SLAB, mid.y, Vector3(c[1] - c[0], PARAPET, .22) if flat else Vector3(.22, PARAPET, c[1] - c[0]))
			_put(trim, xf, mid.x, FLOOR_H + SLAB + PARAPET, mid.y, Vector3(c[1] - c[0] + .1, .07, .32) if flat else Vector3(.32, .07, c[1] - c[0] + .1), false)


## Four walls, each a list of openings [from, to, bottom, top] measured from the west or north.
func _room(mat: Material, xf: Transform3D, hx: float, hz: float, holes: Dictionary) -> void:
	_walls(mat, xf, Vector2(-hx, -hz), Vector2(hx, -hz), FLOOR_H, .3, holes.get("n", []))
	_walls(mat, xf, Vector2(-hx, hz), Vector2(hx, hz), FLOOR_H, .3, holes.get("s", []))
	_walls(mat, xf, Vector2(-hx, -hz), Vector2(-hx, hz), FLOOR_H, .3, holes.get("w", []))
	_walls(mat, xf, Vector2(hx, -hz), Vector2(hx, hz), FLOOR_H, .3, holes.get("e", []))
	b.casts = false
	_put(dark_concrete, xf, 0, 0, 0, Vector3(hx * 2 - .3, .018, hz * 2 - .3), false)
	for side: Array in [["n", Vector2(0, -hz), 0.0], ["s", Vector2(0, hz), 0.0], ["w", Vector2(-hx, 0), 1.0], ["e", Vector2(hx, 0), 1.0]]:
		for o: Array in holes.get(side[0], []):
			var m: float = (o[0] + o[1]) / 2 - (hx if side[2] == 0.0 else hz)
			var w: float = o[1] - o[0]
			var at := Vector2(m, side[1].y) if side[2] == 0.0 else Vector2(side[1].x, m)
			for y: float in ([o[3]] if o[2] < .1 else [o[3], o[2] - .1]):
				_put(trim, xf, at.x, y, at.y, Vector3(w + .3, .12, .40) if side[2] == 0.0 else Vector3(.40, .12, w + .3), false)
	b.casts = true


## Two doors, windows on every side, and stairs up through the roof.
func _corner_house(xf: Transform3D, mat: Material) -> void:
	const HX := 5.0
	const HZ := 4.5
	_room(mat, xf, HX, HZ, {
		"s": [[1.4, 3.6, 1.0, 2.3], [6.8, 8.2, 0.0, 2.3]],
		"n": [[6.8, 8.6, 1.0, 2.3]],
		"w": [[5.4, 6.8, 0.0, 2.3], [2.6, 4.2, 1.0, 2.3]],
		"e": [[1.0, 2.8, 1.0, 2.3], [5.4, 7.6, 1.0, 2.3]]})
	_flat_roof(mat, xf, HX, HZ, [-2.1, 1.7, -4.3, -2.7], [["s", 3.4, 5.2]])
	var top := FLOOR_H + SLAB
	b.ramp(trim, xf * Vector3(-4.1, 0, -3.5), xf * Vector3(1.7, top, -3.5), 1.5, .16)
	for i in 18:
		var k := (i + .5) / 18
		_put(trim, xf, lerpf(-4.1, 1.7, k), top * k - .12, -3.5, Vector3(.32, .14, 1.5), false)
	for i in 5:  # a rail beside the opening in the roof
		_put(steel, xf, -2.1 + i * .95, top, -2.62, Vector3(.05, .95, .05), false)
	_put(steel, xf, -.2, top + .92, -2.62, Vector3(3.9, .05, .05))
	# Half a wall inside, a table and a cupboard.
	_put(mat, xf, .6, 0, .3, Vector3(.2, 2.5, 2.9))
	_table(xf, -2.6, 2.4)
	_furnish("stool", xf, -1.4, 0, 2.9, 30, "wood")
	_furnish("cupboard", xf, 4.45, 0, 3.0, -90, "wood", Vector3(1.3, 1.95, .6))
	_furnish("jar", xf, 4.5, 0, 1.9, 0, "hard")
	_put(cloth[0], xf, 2.8, .012, 1.0, Vector3(2.4, .012, 1.6), false)
	# On the roof: a water tank, a dish and washing.
	b.cylinder(teal, xf * Transform3D(Basis.IDENTITY, Vector3(3.6, top + .75, -3.1)), .62, 1.5, true, 16)
	_cooler(xf, -3.7, top, 2.9, Vector3(1.0, .8, .7))
	_dish(xf * Transform3D(Basis(Vector3.UP, .6), Vector3(4.2, top + PARAPET, 3.9)))
	b.bar(steel, xf * Vector3(-4.6, top + 1.75, -1.6), xf * Vector3(4.6, top + 1.75, -1.6), .015)
	for i in 4:
		_put(cloth[i % 3], xf, -3.3 + i * 1.25, top + .95, -1.6, Vector3(.8, .8, .015), false)


## An open workshop with a way through and a car over a pit.
func _garage(xf: Transform3D, mat: Material) -> void:
	const HX := 5.5
	const HZ := 4.5
	_room(mat, xf, HX, HZ, {
		"w": [[.8, 4.4, 0.0, 2.8]],
		"e": [[4.6, 8.2, 0.0, 2.8]],
		"s": [[1.2, 3.0, 1.0, 2.3], [7.6, 9.0, 0.0, 2.3]],
		"n": [[2.2, 4.2, 1.0, 2.3], [7.0, 9.0, 1.0, 2.3]]})
	_flat_roof(mat, xf, HX, HZ, [], [["n", 7.0, 9.4]])
	_car(xf * Transform3D(Basis(Vector3.UP, PI / 2 + .1), Vector3(.2, 0, .1)), rust, true)
	_put(wood, xf, -2.6, 0, 3.9, Vector3(3.4, .95, .7))
	_furnish("tool_chest", xf, -3.6, .95, 3.95, 180, "metal")
	_furnish("jerrycan", xf, -1.6, .95, 3.95, 70, "metal")
	_furnish("jerrycan", xf, -1.35, .95, 3.9, 100, "metal")
	for x: float in [3.5, 4.3]:  # shelves full of boxes
		props.put("metal_rack", xf * Transform3D(Basis.from_scale(Vector3(.8, 1.8, .6) / Props.size("metal_rack")), Vector3(x, 0, -3.9)))
		for y: float in [.34, .82, 1.3]:
			props.fill("carton", xf * Transform3D(Basis.IDENTITY, Vector3(x, y, -3.9)), Vector3(.7, .36, .5))
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(3.9, .9, -3.9)), Vector3(1.6, 1.8, .6))
	for d: Array in [[-4.8, 3.8, teal], [-4.7, 3.1, dark_paint], [4.8, -2.6, rust]]:
		_drum_at(xf, d[0], d[1], d[2])
	for x: float in [4.9, 4.3]:  # tyres
		var foot := xf * Vector3(x, 0, 3.9 - (x - 4.3) * .3)
		_tyres(foot.x, foot.z, 5)
	# A crate behind it, to climb to the roof from.
	_crate_at(xf, 2.7, -5.4, 1.35)
	_cooler(xf, -3.4, FLOOR_H + SLAB, -2.0, Vector3(1.2, .85, .8))
	_cooler(xf, 2.2, FLOOR_H + SLAB, 1.6, Vector3(1.6, .95, 1.0))


## A row of shops with a doorway through the middle, open to the square and the street.
func _shops(xf: Transform3D, mat: Material) -> void:
	const HX := 7.0
	const HZ := 3.0
	_room(mat, xf, HX, HZ, {
		"s": [[1.0, 2.4, 0.0, 2.3], [4.0, 6.2, 1.0, 2.4], [9.4, 11.6, 1.0, 2.4], [12.1, 13.3, 0.0, 2.3]],
		"n": [[5.6, 7.0, 0.0, 2.3], [10.6, 12.2, 1.3, 2.3]]})
	var top := FLOOR_H + SLAB
	# The gap is where the boom, or the slab, comes over the edge.
	_flat_roof(mat, xf, HX, HZ, [], [["s", 6.2, 8.8], ["n", 11.0, 12.6]])
	_put(mat, xf, 1.2, 0, -1.2, Vector3(.2, FLOOR_H, 3.4))
	_put(wood, xf, -2.4, 0, .6, Vector3(3.0, 1.0, .6))
	for z: float in [-1.9, -.7]:
		_furnish("cupboard", xf, -6.55, 0, z, 90, "wood", Vector3(1.2, 1.95, .55))
	for g: Array in [["basket", -3.4, 20], ["jar", -2.7, 0], ["pan", -1.9, 40], ["pot", -1.4, 0]]:
		_furnish(g[0], xf, g[1], 1.0, .6, g[2], "")
	_put(wood, xf, 5.0, 0, .2, Vector3(2.4, 1.0, .6))
	for x: float in [2.67, 3.8, 4.93]:
		_furnish("shelves", xf, x, 0, -2.6, -90, "wood", Vector3(.45, 1.9, 1.13))
	for g: Array in [["carton", 4.2, 10], ["pan", 5.0, 0], ["basket", 5.7, 80]]:
		_furnish(g[0], xf, g[1], 1.0, .2, g[2], "")
	_cooler(xf, -5.2, top, -1.4, Vector3(1.4, .95, 1.0))
	_cooler(xf, 5.2, top, .8, Vector3(1.1, .85, .8))
	b.cylinder(teal, xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, top + .7, -2.1)), .6, 1.4, true, 16)
	_dish(xf * Transform3D(Basis(Vector3.UP, -.5), Vector3(6.4, top + PARAPET, -2.6)))
	# Awnings over the square, on poles.
	for k in 2:
		_awning(xf, [-2.0, 3.6][k], HZ + 1.0, 2.6, 1.9, cloth[k])


## Walls to vault or run along, round a well and a palm.
func _garden(xf: Transform3D, s: float) -> void:
	const HX := 8.0
	const HZ := 3.6
	const H := 2.3
	var a := func(from: Vector2, to: Vector2) -> void:
		_walls(clay, xf, from, to, H, .3)
		var flat := from.y == to.y
		_put(trim, xf, (from.x + to.x) / 2, H, (from.y + to.y) / 2, Vector3(from.distance_to(to) + .1, .08, .42) if flat else Vector3(.42, .08, from.distance_to(to) + .1), false)
	a.call(Vector2(-HX, -HZ), Vector2(1.2, -HZ))
	a.call(Vector2(3.4, -HZ), Vector2(HX, -HZ))
	a.call(Vector2(-HX, HZ), Vector2(-5.2, HZ))
	a.call(Vector2(-3.0, HZ), Vector2(4.0, HZ))
	a.call(Vector2(-HX, -HZ), Vector2(-HX, .6))
	a.call(Vector2(-HX, 2.6), Vector2(-HX, HZ))
	a.call(Vector2(HX, -HZ), Vector2(HX, -1.4))
	# Knocked down at one corner: the helicopter came this way, or the wall was old.
	_put(clay, xf, 5.0, 0, HZ, Vector3(2.0, 1.05, .3))
	_put(clay, xf, HX, 0, .2, Vector3(.3, 1.1, 2.0))
	_rubble(xf * Transform3D(Basis.IDENTITY, Vector3(7.1, 0, 2.9)), 1.5, clay)
	b.cylinder(trim, xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, .45, -.2)), .95, .9, true, 18)
	b.cylinder(dark_paint, xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, .905, -.2)), .72, .01, false, 18)
	for dx: float in [-.85, .85]:
		_put(wood, xf, -1.4 + dx, 0, -.2, Vector3(.1, 2.1, .1), false)
	_put(wood, xf, -1.4, 2.1, -.2, Vector3(2.0, .1, .12), false)
	_palm(xf * Vector3(-6.4, 0, -2.4), 6.2, .3)
	_palm(xf * Vector3(3.0, 0, 1.6), 5.2, 2.0 + s)
	_crate_at(xf, 5.6, -2.7, 1.2)
	_crate_at(xf, 4.3, -2.8, .9)
	_sandbags(xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(2.2, 0, .1)), 5, 4)


## Against the edge of the level, with a way through along the street.
func _street_house(xf: Transform3D, mat: Material) -> void:
	const HX := 5.0
	const HZ := 4.0
	_room(mat, xf, HX, HZ, {
		"s": [[1.6, 3.8, 1.0, 2.3], [6.2, 8.4, 1.0, 2.3]],
		"w": [[4.8, 6.2, 0.0, 2.3]],
		"e": [[2.4, 3.8, 0.0, 2.3]]})
	_flat_roof(mat, xf, HX, HZ, [], [["s", 7.4, 9.4]])
	_put(mat, xf, 0, 0, -1.4, Vector3(.2, 2.5, 5.0))
	_table(xf, 2.7, 1.6)
	_furnish("stool", xf, 2.3, 0, 2.5, 10, "wood")
	_furnish("bed", xf, -2.6, 0, -3.3, 0, "wood")
	_furnish("cupboard", xf, 4.4, 0, -2.6, -90, "wood")
	_furnish("jar", xf, -4.4, 0, -3.4, 0, "hard")
	_crate_at(xf, 3.4, HZ + .95, 1.3)
	_cooler(xf, -2.8, FLOOR_H + SLAB, .6, Vector3(1.3, .9, .9))
	b.cylinder(teal, xf * Transform3D(Basis.IDENTITY, Vector3(-.6, FLOOR_H + SLAB + .7, -2.4)), .6, 1.4, true, 16)


## What a shell left of a house.
func _ruin(xf: Transform3D) -> void:
	var broken := func(from: Vector2, to: Vector2, heights: Array) -> void:
		for i in heights.size():
			if heights[i] > 0.0:
				_walls(clay, xf, from.lerp(to, float(i) / heights.size()), from.lerp(to, float(i + 1) / heights.size()), heights[i], .32)
	broken.call(Vector2(-6, 3.6), Vector2(6, 3.6), [2.9, 3.3, 2.4, 1.1, 0.0, 0.0, 1.0, 1.9, 2.7, 3.0])
	broken.call(Vector2(-6, -4.4), Vector2(-6, 3.6), [3.3, 3.0, 2.2, 0.0, 0.0, 2.6, 3.1])
	broken.call(Vector2(6, -4.4), Vector2(6, 3.6), [3.3, 2.7, 0.0, 0.0, 1.2, 2.3, 3.0])
	broken.call(Vector2(.4, -4.4), Vector2(.4, 1.0), [3.0, 2.8, 2.0, 1.2])
	_put(trim, xf, -3.4, 1.0, -1.6, Vector3(3.6, .2, 3.0), true, Vector3(.0, .15, .42))  # a fallen piece of roof
	_rubble(xf * Transform3D(Basis.IDENTITY, Vector3(-4.4, 0, 1.5)), 1.3, clay)
	_rubble(xf * Transform3D(Basis.IDENTITY, Vector3(3.6, 0, -2.6)), 1.6, clay)
	for i in 5:  # bare steel bars
		b.bar(rust, xf * Vector3(.4, 2.6, -3.6 + i * .3), xf * Vector3(.4 + .3 * (i % 3), 3.5 + .2 * (i % 2), -3.7 + i * .34), .02)


# --- Streets and ends --------------------------------------------------------

func _spawn_end(s: float) -> void:
	# Houses hide each spawn. The ways between them lead to every lane.
	var coats := [clay, pale, plaster, ochre, clay]
	var i := 0
	for z: float in [-24.2, -12.0, 0.0, 12.0, 24.2]:
		var wide: float = [7.0, 6.4, 7.0, 6.4, 7.0][i]
		var tall: float = [3.6, 2.7, 4.6, 2.7, 3.6][i]
		var xf := _at(s, -37.4, z)
		_put(coats[i], xf, 0, 0, 0, Vector3(3.2, tall, wide))
		_put(trim, xf, 0, tall, 0, Vector3(3.4, .14, wide + .2), true)
		for side: float in [-1.0, 1.0]:
			var face := xf * Transform3D(Basis(Vector3.UP, side * -PI / 2), Vector3(1.6 * side, 0, 0))
			_put([wood, teal][i % 2], face, -1.6, 0, -.02, Vector3(1.05, 2.1, .08), false)
			_window(face, 1.0, 1.2, i)
		i += 1
	_sandbags(_at(s, -33.2, -5.4, PI / 2 + .1), 5, 4)
	_sandbags(_at(s, -33.0, 6.0, PI / 2), 5, 4)
	_car(_at(s, -32.0, -17.2, .5), [teal, dark_paint][int(s < 0)])
	_sandbags(_at(s, -32.6, 17.8, 1.2), 5, 4)
	_palm(_at(s, -34.6, 16.6).origin, 6.6, 1.0)
	for z: float in [-27.5, -18.0, -7.0, 5.0, 16.0, 28.5]:
		for x: float in [44.8, 42.6]:
			spawns[0 if s > 0 else 1].append(Transform3D(Basis(Vector3.UP, -PI / 2 * s), Vector3(-x * s, .05, z * s)))


func _streets(s: float) -> void:
	_bus(_at(s, -2.5, -26.6, .07), [Color(.62, .56, .44), Color(.30, .42, .40)][int(s < 0)])
	_car(_at(s, 11.2, -24.0, 1.2), [rust, white][int(s < 0)])
	_car(_at(s, -14.6, -22.2, PI / 2 - .12), [white, rust][int(s < 0)])
	_concrete(_at(s, 5.8, -29.6, .3))
	_concrete(_at(s, -11.4, -29.4, PI / 2))
	_concrete(_at(s, 32.0, -23.2, PI / 2 - .1))
	_pallets_at(_at(s, 14.6, -30.8))
	# Market tables on the edge of the square, and a checkpoint on the road.
	_stall(_at(s, -13.2, 9.4, .1), 0)
	_stall(_at(s, -8.4, 10.2, -.08), 1)
	_sandbags(_at(s, -17.2, -2.8, PI / 2 - .2), 5, 4)
	_concrete(_at(s, -16.6, 3.2, PI / 2 + .25))
	_car(_at(s, -26.0, .8, PI / 2 + .3), [mustard, teal][int(s < 0)])
	_crate_at(_at(s, 0, 0), -17.4, 13.4, 1.3)
	_crate_at(_at(s, 0, 0), -30.0, -11.4, 1.2)
	_crate_at(_at(s, 0, 0), -1.1, -18.4, 1.2)
	_drum_at(_at(s, 0, 0), .9, -13.4, rust)
	_drum_at(_at(s, 0, 0), 1.5, -13.9, teal)
	_sandbags(_at(s, .2, -21.6), 4, 4)
	# A long wall in the alley behind the corner house, to run along on either side.
	var alley := _at(s, -23.8, -19.2)
	_put([ochre, pale][int(s < 0)], alley, 0, 0, 0, Vector3(9.2, 2.9, .35))
	_put(trim, alley, 0, 2.9, 0, Vector3(9.4, .08, .48), false)
	_kiosk(_at(s, -12.2, -.7, .12))
	_sandbags(_at(s, -12.0, -7.4, .5), 5, 4)
	_crate_at(_at(s, 0, 0), -31.6, -27.6, 1.25)
	_concrete(_at(s, -31.0, -30.4, .4))
	if s > 0:  # on the other side the furrow gives cover
		_sandbags(_at(s, -9.6, 5.6, .9), 4, 4)
	# At the spawns.
	_crate_at(_at(s, 0, 0), -44.0, -12.4, 1.3)
	_concrete(_at(s, -42.8, -22.6, .2))
	_pallets_at(_at(s, -44.2, -1.2))
	_concrete(_at(s, -43.4, 10.6, -.2))
	_crate_at(_at(s, 0, 0), -44.4, 22.4, 1.2)
	# Poles with sagging wires.
	var last := Vector3.INF
	for x: float in [-31.0, -16.4, 0.0, 17.6, 31.0]:
		var foot := _at(s, x, -20.9 if x != 0.0 else -22.6).origin
		b.cylinder(trunk, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 3.6), .11, 7.2, true, 8)
		b.box(trunk, Transform3D(Basis(Vector3.UP, 0), foot + Vector3.UP * 6.7), Vector3(.1, .1, 1.7), false)
		if last != Vector3.INF:
			b.casts = false
			for dz: float in [-.75, 0.0, .75]:
				var before := last + Vector3(0, 6.78, dz)
				for k in 6:
					var t := (k + 1) / 6.0
					var next := (last + Vector3(0, 6.78, dz)).lerp(foot + Vector3(0, 6.78, dz), t) + Vector3.DOWN * sin(t * PI) * .8
					b.bar(dark_paint, before, next, .022)
					before = next
			b.casts = true
		last = foot


# --- The crash ----------------------------------------------------------------

func _crash() -> void:
	# The nose points south-west; it came over the garden from the north-east.
	var lies := Transform3D(Basis(Vector3.UP, 2.18) * Basis.from_euler(Vector3(-.022, 0, .045)), Vector3(0, .20, 0))
	Wreck.body(self, lies)
	var roof_top := FLOOR_H + SLAB
	Wreck.boom(self, Vector3(-4.0, -.02, -4.4), Vector3(-9.7, roof_top + .02, -13.75))
	# Across the square, a slab of the other roof has come down to the ground.
	b.ramp(trim, Vector3(6.6, 0, 6.6), Vector3(9.7, roof_top, 13.7), 2.1, .24)
	for i in 7:
		var foot := Vector3(6.6, 0, 6.6).lerp(Vector3(5.7, .1, 6.9), i / 6.0) + Vector3(.45, .05, -.2)
		b.bar(rust, foot, foot + Vector3(-.3 - .1 * (i % 3), .12 + .16 * (i % 2), -.55), .02)
	_rubble(Transform3D(Basis(Vector3.UP, .4), Vector3(10.4, 0, 11.6)), 1.3, trim)
	_rubble(Transform3D(Basis(Vector3.UP, 1.4), Vector3(6.9, 0, 11.0)), 1.1, trim)
	# The furrow it dug, with earth thrown up along both sides.
	b.casts = false
	var tail := Vector3(5.6, 0, -3.9)
	var from := Vector3(16.4, 0, -11.6)
	var way := (tail - from).normalized()
	var yaw := atan2(-way.z, way.x)
	b.block(dirt, 11, 0, -7.75, Vector3(14.5, .016, 3.4), yaw, false)
	b.block(dirt, 0, 0, 0, Vector3(12.0, .02, 4.6), yaw, false)
	b.casts = true
	var across := way.cross(Vector3.UP)
	for side: float in [-1.0, 1.0]:
		_berm(PackedVector3Array([from + across * side * 1.9, from.lerp(tail, .35) + across * side * 2.5, from.lerp(tail, .7) + across * side * 2.3, tail + across * side * 2.7 - way * .4]), 1.6, .98)
	# And pushed up in front of the nose.
	var nose := lies * Vector3(0, 0, -7.6)
	_berm(PackedVector3Array([nose - way * 2.4 + across * 3.1, nose - way * .3 + across * 2.0, nose + way * .7, nose - way * .3 - across * 2.0, nose - way * 2.4 - across * 3.1]), 1.6, .86)
	# Banks beside the foot of the boom, so that one steps on to it from the end.
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(-4.0, 0, -4.4) + Vector3(.86, 0, -.52) * side * 1.45
		_berm(PackedVector3Array([foot + Vector3(.2, 0, .34), foot + Vector3(-.95, 0, -1.55), foot + Vector3(-2.0, 0, -3.3)]), 1.1, .9)
	# Pieces thrown clear.
	var olive := Materials.get_material("paint", Color(.24, .27, .20), 2.0)
	for p: Array in [[8.8, -8.9, .5, 1.5], [12.4, -6.0, 2.0, 1.1], [3.4, -8.4, 1.1, .9], [-8.6, -.6, .2, 1.0], [2.2, 7.6, .9, 1.3], [-11.0, 5.0, 2.6, .8], [14.4, -2.2, .3, .9]]:
		b.box([olive, dark_paint][int(p[3] > 1.2)], Transform3D(Basis.from_euler(Vector3(.12, p[2], .2)), Vector3(p[0], .13, p[1])), Vector3(p[3], .05, p[3] * .6), false)
	# One blade stands in the ground and another lies on the roof it broke.
	Wreck.blade(b, Transform3D(Basis(Vector3.UP, .7) * Basis(Vector3.BACK, 1.25), Vector3(9.4, -.2, 3.4)), 4.6, -.25)
	Wreck.blade(b, Transform3D(Basis(Vector3.UP, 2.5), Vector3(13.4, roof_top + .08, 15.2)), 5.0, .02)
	b.solid("metal", Transform3D(Basis.IDENTITY, Vector3(9.8, 1.5, 3.05)), Vector3(.45, 3.4, .45))
	# Cover on the side the boom does not reach.
	_sandbags(Transform3D(Basis(Vector3.UP, .5), Vector3(1.4, 0, 9.6)), 5, 4)
	_crate_at(Transform3D.IDENTITY, -1.6, -9.4, 1.25)
	_crate_at(Transform3D.IDENTITY, -.5, -10.2, .9)

	var fire := Blaze.new()
	add_child(fire)
	var engine := lies * Vector3(.9, 2.85, 1.9)
	fire.flames([[engine, 1.5], [lies * Vector3(.4, 2.9, .9), 1.0], [lies * Vector3(1.1, 2.4, 2.9), .9], [Vector3(-3.4, .05, -3.5), .8], [Vector3(9.4, .02, -5.4), .7], [Vector3(9.9, .02, -5.9), .5]])
	fire.smoke(engine + Vector3.UP * .5, 30, Vector3(9, 0, -5))
	fire.glow(engine + Vector3(0, .6, 0), 8.0, 2.2)
	fire.crackle(engine, 0.0, 34.0)


## A bank of loose earth along a line of points: something to vault, and to lie behind.
func _berm(line: PackedVector3Array, wide: float, high: float) -> void:
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = .55
	var curve := Curve3D.new()
	for i in line.size():
		var by := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) / 6.0
		curve.add_point(line[i], -by, by)
	var length := curve.get_baked_length()
	var steps := ceili(length / .35)
	const ACROSS := 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var grid := []
	for i in steps + 1:
		var t := length * i / steps
		var here := curve.sample_baked(t)
		var side := (curve.sample_baked(minf(t + .1, length)) - curve.sample_baked(maxf(t - .1, 0))).cross(Vector3.UP).normalized()
		var ends := sqrt(clampf(minf(t, length - t) / 1.1, 0, 1))
		var row := []
		for j in ACROSS + 1:
			var u := j * 2.0 / ACROSS - 1.0
			var at := here + side * u * wide * (.75 + .25 * ends) + side * n.get_noise_2d(t * 1.3, 40) * .3
			var bump := 1.0 + .5 * n.get_noise_2d(at.x * 1.4, at.z * 1.4) + .3 * n.get_noise_2d(at.x * 5, at.z * 5)
			at.y = high * ends * bump * pow(maxf(0, cos(u * PI / 2)), 1.5) - .03
			row.append(at)
		grid.append(row)
	for i in steps:
		for j in ACROSS:
			for p: Vector3 in [grid[i][j], grid[i + 1][j + 1], grid[i][j + 1], grid[i][j], grid[i + 1][j], grid[i + 1][j + 1]]:
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	b.mesh(dirt, st.commit(), Transform3D.IDENTITY)
	var parts := ceili(length / 1.2)
	for i in parts:
		var p := curve.sample_baked(length * i / parts)
		var q := curve.sample_baked(length * (i + 1) / parts)
		if minf(i, parts - 1 - i) < .5:  # the ends run out to nothing
			continue
		b.solid("dirt", Transform3D(Basis(Vector3.UP, atan2(-(q - p).z, (q - p).x)), (p + q) / 2 + Vector3.UP * high * .42), Vector3(p.distance_to(q) + .1, high * .84, wide * .7))


# --- Props --------------------------------------------------------------------

## A photographed object at x, y, z of `xf`. `yaw` in degrees; at 0 its front is towards +z.
func _furnish(name: String, xf: Transform3D, x: float, y: float, z: float, yaw: float, kind: String, size := Vector3.ZERO) -> void:
	_place(name, xf * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, y, z)), kind, size)


## Two outdoor units of an air conditioner, back to back.
func _cooler(xf: Transform3D, x: float, y: float, z: float, size: Vector3) -> void:
	for back: float in [0.0, 180.0]:
		_furnish("aircon", xf, x, y, z + (-size.z if back else size.z) / 4, back, "", Vector3(size.x, size.y, size.z / 2))
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(x, y + size.y / 2, z)), size)


## A table with a crate kept under it.
func _table(xf: Transform3D, x: float, z: float) -> void:
	props.put("table", xf * Transform3D(Basis.from_scale(Vector3(1.8, .79, .9) / Props.size("table")), Vector3(x, 0, z)))
	b.solid("wood", xf * Transform3D(Basis.IDENTITY, Vector3(x, .755, z)), Vector3(1.8, .07, .9))
	_stack("crate_small", xf * Transform3D(Basis.IDENTITY, Vector3(x, 0, z)), Vector3(1.2, .6, .4))
	_furnish("jar", xf, x + .5, .79, z + .1, 0, "")
	_furnish("pan", xf, x - .3, .79, z - .1, 50, "")


## Things standing about, against walls and in nooks: doors, windows and the ways through stay clear.
func _clutter(s: float) -> void:
	var here := _at(s, 0, 0)
	var put := func(name: String, x: float, z: float, yaw: float, kind: String, y := 0.0) -> void:
		_furnish(name, here, x, y, z, yaw, kind)
	var tyres := func(x: float, z: float, count: int) -> void:
		_tyres(x * s, z * s, count)
	# Round the corner house and the garage.
	put.call("bench", -24.1, -4.05, 0, "wood")
	put.call("jar", -23.1, -4.05, 0, "hard")
	put.call("bin", -28.0, -13.98, 180, "metal")
	put.call("rubbish", -29.35, -14.0, 40, "dirt")
	put.call("jar", -29.4, -5.2, 0, "hard")
	put.call("pot", -29.4, -5.6, 0, "hard")
	tyres.call(24.4, -4.0, 3)
	put.call("jerrycan", 23.8, -4.1, 20, "metal")
	put.call("bin", 29.2, -4.0, 0, "metal")
	put.call("compressor", 30.55, -12.2, 0, "metal")
	put.call("gas", 30.4, -10.8, 0, "metal")
	# Round the shops.
	put.call("carton", -14.4, -19.95, 5, "wood")
	put.call("carton", -14.4, -19.95, 25, "wood", .34)
	put.call("carton", -13.9, -20.0, -10, "wood")
	put.call("bin", -8.5, -20.0, 180, "metal")
	put.call("rubbish", -7.3, -19.95, 0, "dirt")
	put.call("basket", -12.4, -13.1, 0, "wood")
	put.call("basket", -11.9, -13.12, 15, "wood")
	put.call("jar", -11.4, -13.1, 0, "hard")
	put.call("pot", -6.9, -13.1, 0, "hard")
	put.call("pot", -6.5, -13.12, 0, "hard")
	# In the garden.
	put.call("bucket", 7.35, -16.6, 30, "wood")
	put.call("jar", 8.0, -13.8, 0, "hard")
	put.call("jar", 8.35, -13.85, 0, "hard")
	put.call("pot", 8.75, -13.8, 0, "hard")
	put.call("pot", 17.5, -20.1, 0, "hard")
	put.call("jar", 17.1, -20.15, 0, "hard")
	# Along the street.
	put.call("bench", -22.0, -24.5, 0, "wood")
	put.call("pot", -21.1, -24.55, 0, "hard")
	put.call("bin", -5.8, -32.5, 0, "metal")
	put.call("crate_military", 8.6, -32.55, 0, "wood")
	put.call("crate_military", 8.6, -32.55, 6, "wood", .45)
	tyres.call(-13.6, -32.5, 4)
	put.call("chair", 23.2, -32.3, 35, "wood")
	put.call("stool", 24.3, -32.1, 10, "wood")
	# At the edge behind the spawn. The backs of the houses stay clear, to run along.
	put.call("bin", -47.5, 15.2, 90, "metal")
	put.call("rubbish", -47.5, 16.5, 0, "dirt")
	put.call("generator", -47.4, 2.0, 90, "metal")
	put.call("jerrycan", -47.5, 2.9, 10, "metal")
	put.call("cabinet", -47.6, -7.6, 90, "metal")
	put.call("bench", -47.6, 25.4, 90, "wood")
	put.call("basket", -47.6, 26.4, 10, "wood")
	put.call("crate_green", -47.3, -25.6, 90, "wood")
	put.call("crate_green", -47.3, -25.6, 94, "wood", .29)
	put.call("bin", -47.5, -19.6, 90, "metal")
	put.call("table", -47.2, -12.6, 90, "wood")
	put.call("basket", -47.2, -12.2, 0, "", .96)
	put.call("jar", -47.2, -13.0, 0, "", .96)
	tyres.call(-47.5, 20.2, 4)
	var car := here * Transform3D(Basis(Vector3.UP, .05), Vector3(-46.7, 0, 10.6))
	props.put("car", car)
	b.solid("metal", car.translated(Vector3.UP * .42), Vector3(1.7, .84, 4.25))
	b.solid("metal", car.translated(Vector3.UP * 1.05), Vector3(1.4, .62, 2.1))

func _crate_at(xf: Transform3D, x: float, z: float, s: float) -> void:
	var at := xf * Vector3(x, 0, z)
	_crate(at.x, 0, at.z, s, x * .37)


func _drum_at(xf: Transform3D, x: float, z: float, mat: Material) -> void:
	var at := xf * Vector3(x, 0, z)
	_drum(at.x, at.z, mat)


func _concrete(xf: Transform3D) -> void:
	_barrier(xf.origin.x, xf.origin.z, xf.basis.get_euler().y)


func _pallets_at(xf: Transform3D) -> void:
	_pallets(xf.origin.x, xf.origin.z)


func _rubble(xf: Transform3D, r: float, mat: Material) -> void:
	for i in 13:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r * .85
		var size := Vector3(_rng.randf_range(.3, .85), _rng.randf_range(.15, .4), _rng.randf_range(.3, .6)) * (1.25 - d / r * .5)
		var at := Vector3(cos(a) * d, maxf(.08, (1 - d / r) * r * .5), sin(a) * d)
		b.box([mat, mat, dark_concrete][i % 3], xf * Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-.5, .5), a, _rng.randf_range(-.5, .5))), at), size, false)
	for i in 3:
		props.put("boulder", xf * Transform3D(Basis(Vector3.UP, i * 2.3 + r), Vector3(cos(i * 2.1) * r * .75, -.12, sin(i * 2.1) * r * .75)).scaled_local(Vector3.ONE * (.6 + .12 * i)))
	b.solid("hard", xf * Transform3D(Basis.IDENTITY, Vector3(0, r * .24, 0)), Vector3(r * 1.35, r * .55, r * 1.35))


## Courses of filled bags, `n` long and `high` up: waist-high cover.
func _sandbags(xf: Transform3D, n: int, high: int) -> void:
	b.casts = false
	for y in high:
		for i in n - (y % 2):
			var x := (i - (n - 1) / 2.0 + .5 * (y % 2)) * .58
			for z: float in ([-.17, .17] if y < 2 else [0.0]):
				b.mesh(bags, _bag, xf * Transform3D(Basis(Vector3.UP, _rng.randf_range(-.09, .09)) * Basis.from_scale(Vector3(.64, .28, .40)), Vector3(x, .12 + y * .225, z + _rng.randf_range(-.02, .02))))
	b.casts = true
	b.shade(bags, xf * Transform3D(Basis.IDENTITY, Vector3(0, high * .1125 - .01, 0)), Vector3(n * .58 - .12, high * .225 - .02, .40))
	b.solid("dirt", xf * Transform3D(Basis.IDENTITY, Vector3(0, high * .1125 + .01, 0)), Vector3(n * .58 + .04, high * .225 + .04, .55))


func _awning(xf: Transform3D, x: float, z: float, wide: float, deep: float, mat: Material) -> void:
	b.box(mat, xf * Transform3D(Basis(Vector3.RIGHT, .16), Vector3(x, 2.52, z)), Vector3(wide, .03, deep), false)
	for side: float in [-1.0, 1.0]:
		_put(wood, xf, x + side * (wide / 2 - .06), 0, z + deep / 2 - .08, Vector3(.07, 2.36, .07), false)


## A market table under an awning.
func _stall(xf: Transform3D, k: int) -> void:
	_put(wood, xf, 0, .82, 0, Vector3(2.7, .06, 1.1))
	_put(wood, xf, 0, 0, -.42, Vector3(2.6, .82, .07))
	_put(wood, xf, 0, 0, .42, Vector3(2.6, .82, .07))
	var goods: Array = [[["basket", -1.1, .25], ["basket", -1.1, -.2], ["pan", -.6, .2], ["pan", -.55, -.22], ["jar", -.1, .2], ["jar", .1, -.15], ["pot", .45, .3], ["pot", .5, -.05], ["basket", .95, .1]],
			[["carton", -1.0, .05], ["pot", -.5, .3], ["pot", -.45, -.05], ["pot", -.5, -.35], ["basket", .0, .2], ["basket", .05, -.2], ["jar", .5, .1], ["carton", 1.0, .0]]][k]
	for g: Array in goods:
		_furnish(g[0], xf, g[1], .88, g[2], g[1] * 70 + 90, "")
	for x: float in [-1.3, 1.3]:
		for z: float in [-.7, .7]:
			_put(wood, xf, x, 0, z, Vector3(.06, 2.2 + .2 * signf(z), .06), false)
	b.box(cloth[(k + 2) % 3], xf * Transform3D(Basis(Vector3.RIGHT, -.14), Vector3(0, 2.32, 0)), Vector3(3.0, .03, 1.9), false)


## A closed stall: tall cover on the open side of the square.
func _kiosk(xf: Transform3D) -> void:
	_put(teal, xf, 0, 0, 0, Vector3(1.9, 2.45, 2.7))
	_put(trim, xf, 0, 2.45, 0, Vector3(1.94, .10, 2.74))
	b.casts = false
	for side: float in [-1.0, 1.0]:
		_put(dark_paint, xf, .96 * side, 1.0, 0, Vector3(.03, 1.15, 2.1), false)
		for i in 5:
			_put(white, xf, .975 * side, 1.05 + i * .215, 0, Vector3(.03, .17, 2.0), false)
		_put(wood, xf, 1.05 * side, .9, 0, Vector3(.3, .05, 2.2), false)
	b.casts = true


func _dish(xf: Transform3D) -> void:
	b.cylinder(steel, xf * Transform3D(Basis.IDENTITY, Vector3(0, .25, 0)), .025, .5, false, 6)
	b.mesh(pale, Parts.turned([[-.02, .38], [.03, .40], [.10, .22], [.13, .02]], 18), xf * Transform3D(Basis(Vector3.RIGHT, .6), Vector3(0, .55, 0)))


func _palm(foot: Vector3, tall: float, turn: float) -> void:
	var at := foot
	var lean := Vector3(cos(turn), 0, sin(turn)) * .10
	for i in 7:
		var up := (Vector3.UP + lean * i * .5).normalized()
		var next := at + up * tall / 7
		var side := up.cross(Vector3.BACK).normalized()
		b.cylinder(trunk, Transform3D(Basis(side, up, side.cross(up)), (at + next) / 2), .19 - i * .012, tall / 7 + .06, false, 9)
		at = next
	b.solid("wood", Transform3D(Basis.IDENTITY, foot + Vector3.UP * tall / 2), Vector3(.36, tall, .36))
	for i in 13:
		var a := turn + TAU * i / 13
		var along := Vector3(cos(a), .75 - .5 * (i % 3), sin(a)).normalized()
		var p := at
		for k in 5:  # a frond bends down along its length
			var next := p + along * .62
			var side: Vector3 = along.cross(Vector3.UP).normalized()
			var wide: float = [.10, .26, .30, .24, .10][k]
			for f: float in [-1.0, 1.0]:  # the two halves hang down from the middle
				var across := (side * f + Vector3.DOWN * .35).normalized()
				b.box(leaves, Transform3D(Basis(along, across.cross(along).normalized(), across), (p + next) / 2 + across * wide / 2), Vector3(.64, .012, wide), false)
			p = next
			along = (along + Vector3.DOWN * .30).normalized()


## A saloon car, long along z. Burnt out unless it is `whole`.
func _car(xf: Transform3D, mat: Material, whole := false) -> void:
	var body := PackedVector2Array([Vector2(-2.1, .34), Vector2(2.08, .34), Vector2(2.14, .62), Vector2(2.06, .90), Vector2(1.25, .97), Vector2(-.95, .98), Vector2(-2.0, .82), Vector2(-2.16, .58)])
	var cabin := PackedVector2Array([Vector2(-.95, .94), Vector2(1.35, .94), Vector2(.98, 1.44), Vector2(-.28, 1.47)])
	b.mesh(mat, Parts.plate(body, 1.72, .07), xf)
	b.mesh(mat, Parts.plate(cabin, 1.46, .07), xf)
	b.casts = false
	var panes := PackedVector2Array([Vector2(-.72, .99), Vector2(1.12, .99), Vector2(.86, 1.36), Vector2(-.22, 1.38)])
	b.mesh(glass, Parts.plate(panes, 1.485, .01), xf)
	_put(mat, xf, 0, .98, .25, Vector3(1.50, .42, .08), false)
	b.box(glass, xf * Transform3D(Basis(Vector3.RIGHT, .905), Vector3(0, 1.20, -.635)), Vector3(1.26, .02, .62), false)
	b.box(glass, xf * Transform3D(Basis(Vector3.RIGHT, -.93), Vector3(0, 1.20, 1.185)), Vector3(1.26, .02, .52), false)
	for side: float in [-1.0, 1.0]:
		_put(pale if whole else dark_paint, xf, .62 * side, .62, -2.12, Vector3(.34, .15, .06), false)
		_put(rust, xf, .66 * side, .66, 2.10, Vector3(.28, .14, .06), false)
	_put(dark_paint, xf, 0, .38, -2.13, Vector3(1.6, .16, .1), false)
	_put(dark_paint, xf, 0, .38, 2.12, Vector3(1.6, .16, .1), false)
	b.casts = true
	for z: float in [-1.35, 1.32]:
		for side: float in [-1.0, 1.0]:
			var flat := 0.0 if whole else .05
			b.cylinder(dark_paint, xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(.80 * side, .32 - flat, z)), .32, .2, false, 16)
			b.cylinder(steel, xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(.88 * side, .32 - flat, z)), .19, .07, false, 12)
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, .5, 0)), Vector3(1.74, .96, 4.24))
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.2, .3)), Vector3(1.44, .5, 1.75))


## A bus, long along x: a wall to run along, and too tall to see over.
func _bus(xf: Transform3D, colour: Color) -> void:
	var mat := Materials.get_material("paint", colour, 2.4)
	var turned := xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
	var body := PackedVector2Array([Vector2(-4.6, .38), Vector2(4.6, .38), Vector2(4.7, 1.0), Vector2(4.6, 2.75), Vector2(4.35, 2.95), Vector2(-4.4, 2.95), Vector2(-4.65, 2.7), Vector2(-4.75, 1.2)])
	b.mesh(mat, Parts.plate(body, 2.4, .10), turned)
	b.casts = false
	for side: float in [-1.0, 1.0]:
		for i in 7:
			_put(glass, turned, 1.2 * side, 1.55, -3.3 + i * 1.12, Vector3(.03, .82, .96), false)
		_put(dark_paint, turned, 1.2 * side, .95, .0, Vector3(.03, .10, 9.0), false)
		_put(cloth[1] if colour.r > .5 else trim, turned, 1.2 * side, 1.1, .0, Vector3(.025, .22, 9.1), false)
	_put(dark_paint, turned, 1.21, .45, -4.1, Vector3(.03, 2.0, .75), false)
	b.box(glass, turned * Transform3D(Basis(Vector3.RIGHT, -.065), Vector3(0, 1.95, -4.72)), Vector3(2.1, 1.05, .04), false)
	b.box(glass, turned * Transform3D(Basis(Vector3.RIGHT, .055), Vector3(0, 2.0, 4.67)), Vector3(1.9, .75, .04), false)
	for side: float in [-1.0, 1.0]:
		_put(pale, turned, .85 * side, .75, -4.68, Vector3(.32, .2, .08), false)
	b.casts = true
	for x: float in [-2.9, 2.6]:
		for side: float in [-1.0, 1.0]:
			b.cylinder(dark_paint, turned * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(1.08 * side, .44, x)), .46, .3, false, 16)
	_put(rust, turned, 0, 2.95, .8, Vector3(1.7, .10, 5.0), false)
	b.solid("metal", turned * Transform3D(Basis.IDENTITY, Vector3(0, 1.55, 0)), Vector3(2.42, 2.82, 9.35))


# --- Out of reach -------------------------------------------------------------

func _backdrop() -> void:
	var far := LevelBuilder.new(self)
	far.box(sand, Transform3D(Basis.IDENTITY, Vector3(0, -.62, 0)), Vector3(420, 1, 420), false)
	var coats := [plaster, ochre, pale, clay]
	# The rest of the town.
	for i in 90:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(1.12, 2.3)
		var at := Vector3(cos(a) * 62 * d, 0, sin(a) * 48 * d)
		if absf(at.x) < 58 and absf(at.z) < 43:
			continue
		var size := Vector3(_rng.randf_range(7, 13), _rng.randf_range(3.5, 9.5), _rng.randf_range(7, 12))
		far.block(coats[i % 4], at.x, 0, at.z, size, _rng.randf_range(-.15, .15), false)
		far.block(trim, at.x, size.y, at.z, Vector3(size.x * .3, 1.6, size.z * .3), 0, false)
		for k in 3:
			for side: float in [-1.0, 1.0]:
				far.block(glass, at.x + (k - 1) * size.x * .28, size.y * .55, at.z + side * size.z / 2, Vector3(1.0, 1.3, .3), 0, false)
	# A water tower, to find one's way by.
	for dx: float in [-2.2, 2.2]:
		for dz: float in [-2.2, 2.2]:
			far.bar(steel, Vector3(30 + dx, 0, -47 + dz), Vector3(30 + dx * .7, 15, -47 + dz * .7), .35)
	for y: float in [5.0, 10.0]:
		for q: Array in [[Vector3(-2, y, -2), Vector3(2, y, -2)], [Vector3(-2, y, 2), Vector3(2, y, 2)], [Vector3(-2, y, -2), Vector3(-2, y, 2)], [Vector3(2, y, -2), Vector3(2, y, 2)]]:
			far.bar(steel, Vector3(30, 0, -47) + q[0], Vector3(30, 0, -47) + q[1], .18)
	far.cylinder(teal, Transform3D(Basis.IDENTITY, Vector3(30, 17.6, -47)), 3.4, 5.0, false, 24)
	far.mesh(roof, Parts.turned([[0.0, 3.7], [1.6, .2]], 24), Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(30, 20.1, -47)))
	far.finish()
	_hills()


## Bare hills all round.
func _hills() -> void:
	var n := FastNoiseLite.new()
	n.seed = 8
	n.frequency = .9
	n.fractal_octaves = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	const AROUND := 120
	const ROWS := 7
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * (i % AROUND) / AROUND
		var k := float(j) / ROWS
		var way := Vector3(cos(a), 0, sin(a))
		var ridge := 24.0 + 26.0 * n.get_noise_2d(way.x * 1.3 + 7, way.z * 1.3) + 9.0 * n.get_noise_2d(way.x * 5, way.z * 5)
		return way * (150 + k * 75) + Vector3.UP * (ridge * pow(k, 1.4) * (1.0 + .35 * n.get_noise_2d(way.x * 9 + k * 2, way.z * 9)) - 1.0)
	for i in AROUND:
		for j in ROWS:
			for p: Vector3 in [at.call(i, j), at.call(i, j + 1), at.call(i + 1, j + 1), at.call(i, j), at.call(i + 1, j + 1), at.call(i + 1, j)]:
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var look: StandardMaterial3D = Materials.get_material("rock", Color(1.15, .98, .80), 40.0).duplicate()
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = look
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Light and ways -----------------------------------------------------------

func _light() -> void:
	_daylight()
	# Late in the afternoon, with dust in the air.
	sun.rotation_degrees = Vector3(-31, 212, 0)
	sun.light_color = Color(1.0, .83, .62)
	sun.light_energy = 2.9
	var sky_mat: ProceduralSkyMaterial = environment.sky.sky_material
	sky_mat.sky_top_color = Color(.30, .42, .56)
	sky_mat.sky_horizon_color = Color(.86, .75, .60)
	sky_mat.ground_horizon_color = Color(.74, .62, .48)
	sky_mat.ground_bottom_color = Color(.40, .32, .24)
	sky_mat.sky_curve = .16
	sky_mat.sky_cover_modulate = Color(1, .92, .82, .45)
	environment.fog_light_color = Color(.80, .68, .52)
	environment.fog_density = .0034
	environment.adjustment_saturation = 1.0
	# Inside is darker than the open sky would make it.
	for s: float in [1.0, -1.0]:
		for r: Array in [[-24, -9, 5.0, 4.5], [24.5, -9, 5.5, 4.5], [-10, -16.5, 7.0, 3.0], [-22, -29, 5.0, 4.0]]:
			_probe(Vector3(r[0] * s, 1.65, r[1] * s), Vector3(r[2] * 2, 3.4, r[3] * 2), Color(.56, .50, .44), .6)
			var bulb := OmniLight3D.new()
			bulb.position = Vector3(r[0] * s, 2.7, r[1] * s)
			bulb.omni_range = 6.5
			bulb.light_energy = .8
			bulb.light_color = Color(1, .85, .64)
			add_child(bulb)
			_fitting(bulb.position + Vector3.UP * .5, Vector3(.3, .08, .3))


func _patrol() -> void:
	var inside_wall := func(x: float, z: float) -> bool:
		for s: float in [1.0, -1.0]:
			for r: Array in [[-24, -9, 5, 4.5], [24.5, -9, 5.5, 4.5], [-10, -16.5, 7, 3], [-22, -29, 5, 4], [22, -28.5, 6, 4.4], [0, 0, 6.5, 5]]:
				if absf(x - r[0] * s) < r[2] + .7 and absf(z - r[1] * s) < r[3] + .7:
					return true
		return false
	for x: float in [-41, -34, -29.5, -22, -16, -9, -3, 3, 9, 16, 22, 29.5, 34, 41]:
		for z: float in [-30, -23.5, -17, -11, -7, 0, 7, 11, 17, 23.5, 30]:
			if (absf(x) < 40 or z == 0.0) and not inside_wall.call(x, z):
				patrol_points.append(Vector3(x, 0, z))
	for s: float in [1.0, -1.0]:
		for p: Vector3 in [Vector3(-22, 0, -7), Vector3(22, 0, -11.5), Vector3(-11, 0, -16.2), Vector3(-24.5, 0, -28), Vector3(20, 0, -27),
				Vector3(-23, 3.5, -7), Vector3(-10, 3.5, -16)]:
			patrol_points.append(p * Vector3(s, 1, s))
	patrol_points.append(Vector3(0, .2, 0))  # in the cabin
