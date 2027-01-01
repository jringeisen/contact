class_name GannetIsland
extends Level
## Gannet Island: the large map for the mode still to come, so far only to walk round. Its size, roads,
## trees and plain buildings are here to find out how fast it can be drawn.
##
## `IslandGround` holds the shape of the land. What stands on it is gathered in squares of `CELL` metres,
## so that whatever is behind the player or far away costs little. What is inside a building, and other
## small things, are only drawn from `DETAIL` metres. Nothing solid ever goes away, near or far.

const CELL := 50.0
const DETAIL := 150.0
const WADE := 14.0  ## metres off the coast where people are stopped, in water up to the hips

## Where N takes a player: [name, place, a place to look at]
const STOPS := [
	["Town", Vector2(-5, 40), Vector2(-5, -60)], ["Woods", Vector2(4, 128), Vector2(50, 170)], ["Harbor", Vector2(-5, 235), Vector2(20, 290)], ["Farm", Vector2(-205, 205), Vector2(-240, 235)],
	["Quarry", Vector2(-262, -20), Vector2(-310, -10)], ["Radar hill", Vector2(-112, -147), Vector2(60, 60)], ["Airfield", Vector2(35, -245), Vector2(20, -320)],
	["Fuel depot", Vector2(182, -128), Vector2(195, -90)], ["Lighthouse", Vector2(310, -44), Vector2(340, -50)], ["Holiday camp", Vector2(140, 122), Vector2(125, 80)]]
## Out in the open round the named places with few rooms to find things in. Without these, a squad that lands there has to go to
## the town for a gun, as does everyone else. Each has firm, level ground, nothing above it, and a way there from the town.
const OUTDOORS := [
	Vector2(-20.5, 103), Vector2(10, 136), Vector2(9, 119), Vector2(-12, 125), Vector2(6, 166), Vector2(-33.5, 100), Vector2(13, 155), Vector2(-8.5, 86), Vector2(22.5, 101), Vector2(-8, 144.5), Vector2(48, 132.5), Vector2(30.5, 109.5), Vector2(31, 159), Vector2(-33, 126),  # Woods
	Vector2(-11, 257.5), Vector2(-44, 215), Vector2(23, 201), Vector2(-23, 203), Vector2(15, 207), Vector2(13, 245.5), Vector2(-31, 246.5), Vector2(-1.5, 241.5),  # Harbor
	Vector2(-265, -25.5), Vector2(-264.5, -68), Vector2(-219.5, -31), Vector2(-260.5, 1), Vector2(-230.5, -44.5), Vector2(-271.5, -44.5), Vector2(-243.5, -38.5), Vector2(-278, -22.5), Vector2(-276.5, -9), Vector2(-274.5, 1), Vector2(-267.5, 8),  # Quarry
	Vector2(-67, -161.5), Vector2(-132.5, -134), Vector2(-107, -154), Vector2(-128.5, -143), Vector2(-123.5, -106.5), Vector2(-115, -153.5), Vector2(-116.5, -142), Vector2(-147, -157.5), Vector2(-130, -169.5),  # Radar hill
	Vector2(7, -274),  # Airfield
	Vector2(204.5, -127.5), Vector2(177, -134.5), Vector2(172, -102), Vector2(208.5, -109.5), Vector2(197.5, -140),  # Fuel depot
	Vector2(309.5, -1), Vector2(315, -61), Vector2(338.5, -15.5), Vector2(306, -79.5), Vector2(308.5, -34.5), Vector2(304, -18.5), Vector2(314.5, -48.5), Vector2(274.5, -49), Vector2(294, -10.5),  # Lighthouse
]
## Radios, each on firm ground beside a building, with a way there. They are not solid, so nothing has to be worked out again for them.
const RADIOS := [["back", "Town", Vector2(-21, 28)], ["back", "Harbor", Vector2(-17, 253)], ["back", "Farm", Vector2(-227, 195)], ["back", "Radar hill", Vector2(-142, -151)],
	["back", "Airfield", Vector2(67, -253)], ["back", "Lighthouse", Vector2(333, -46)],
	["sweep", "Radar hill", Vector2(-116, -157)], ["supply", "Airfield", Vector2(-5, -253)], ["lamp", "Lighthouse", Vector2(333, -58)]]
## Fields with a stone wall round each part of 28 m: [middle, turn, parts across, parts down]
const FIELDS := [[Vector2(-170, 80), .2, 5, 3], [Vector2(-110, 130), -.1, 4, 3], [Vector2(85, 145), .3, 3, 2], [Vector2(70, -90), .1, 4, 3], [Vector2(-90, -70), -.3, 4, 2],
	[Vector2(180, 20), .15, 3, 3], [Vector2(-180, -100), .4, 3, 2], [Vector2(60, 95), 0.0, 3, 2], [Vector2(130, -160), .2, 3, 1], [Vector2(-280, 120), .1, 2, 3]]

const ROOMS := "res://data/light/island_rooms.res"  ## the light in the houses
const WAYS := "res://models/island_ways.res"
const _GROUND := preload("res://scripts/view/island_ground.gdshader")

var land: IslandGround
static var bare := false  ## for tools/plant_island.gd: nothing grows, and `cover` is empty

var cover: IslandCover
var air: IslandAir
var life: IslandLife
var growth: Growth  ## and the plants there
var _finished: Array[IslandHouse] = []
var _sheds: Array[IslandShed] = []
var _walls: IslandWalls
var _rooms: RoomLight
var _shells := {}  ## square -> LevelBuilder for what is seen from any distance
var _trims := {}  ## the same in larger squares, for what is laid on buildings
var _insides := {}  ## and for what is seen only from close by
var _details := {}  ## square -> LevelBuilder for small things
var _taken: Array[Rect2] = []  ## where buildings stand, so that no tree does
var houses := []  ## [where, width, depth, floors]
var windows := []  ## of the houses: [the floor below the middle of it, the way out]
var _in_sea: Array[Vector3] = []  ## rocks that the waves reach: [x, z, how large]
var _plaster: Array[Material] = []
var _ground: ShaderMaterial
var _hulls := {}
var _squares := []  ## [Rect2, RID] of each piece of the ways, for `walk_near`


func _init() -> void:
	half = Vector2(IslandGround.HALF, IslandGround.HALF)
	lid = 90.0
	sky = 130.0
	circle = Vector3(120, 60, 90)
	eye_reach = 1200.0
	sea = 0.0
	measured = false
	worn = .9  # only what has its new look is told to Wear


## Before anything is drawn: a material has to know that there is light for the rooms. Where they are comes later.
func _surfaces() -> void:
	if ResourceLoader.exists(ROOMS):
		scanned.rooms = load(ROOMS).duplicate()
		_rooms = scanned.rooms


## The insides of the houses that have light of their own: [the middle of the ground floor, the size].
func rooms() -> Array:
	return _finished.map(func(h: IslandHouse) -> Array: return h.room()) + _sheds.map(func(s: IslandShed) -> Array: return s.room())


func _build() -> void:
	land = IslandGround.new()
	shore = land.coast
	for r: Array in IslandGround.ROADS:
		roads.append([r[0], IslandGround._curve(r[1], 8)])
	_plaster = [Materials.get_material("plaster", Color(.93, .90, .84), 3.0), Materials.get_material("plaster", Color(.80, .72, .58), 3.0), Materials.get_material("plaster", Color(.66, .72, .74), 3.0)]
	var ground := StaticBody3D.new()
	ground.collision_layer = Soldier.LAYER_WORLD
	ground.collision_mask = 0
	ground.set_meta("surface", "dirt")
	ground.name = "Ground"
	add_child(ground)
	var plants: IslandPlants = null if bare else load(IslandPlants.PATH)
	cover = IslandCover.new(land, PackedByteArray() if bare else plants.cover)
	growth = Growth.new(self, func(xf: Transform3D, trunk: Shape3D) -> void: _shell(Vector2(xf.origin.x, xf.origin.z)).shape("wood", xf, trunk))
	_walls = IslandWalls.new(self)
	var look := _ground_look()
	land.build(self, ground, look)
	_rng.seed = 11
	_town()
	_harbor()
	_farm()
	_quarry()
	_radar()
	_airfield()
	_fuel()
	_lighthouse()
	_camp()
	_field_walls()
	_boulders()
	_rocky_shore()
	life = IslandLife.new(self)
	life.build()
	if _rooms and not _rooms.use(rooms(), half.x):
		push_warning("The light in the island's houses is out of date: run tools/bake_light.py island")
	_walls.finish()
	IslandStreets.new(self).build()
	if not bare:
		growth.use(plants)
		for group: Array in plants.things:
			for i in range(0, group[1].size(), 12):
				_fallen(group[0], IslandPlants.read(group[1], i))
		growth.sow(land, look.get_shader_parameter("map"), cover)
		look.set_shader_parameter("cover", cover.texture)
		if plants.shade.size():
			var shade := Image.new()
			shade.load_png_from_buffer(plants.shade)
			look.set_shader_parameter("shade", ImageTexture.create_from_image(shade))
	air = IslandAir.new(self)
	add_child(air)
	for all: Dictionary in [_shells, _details, _trims, _insides]:
		for builder: LevelBuilder in all.values():
			builder.finish()
	for r: Array in roads:  # cars stand at the side of the wider roads
		var line: PackedVector2Array = r[1]
		for i in range(6, line.size() - 6, 14):
			if r[0] < 3.0 or r[0] > 5.0:
				continue
			var way := (line[i + 1] - line[i]).normalized()
			var p: Vector2 = line[i] + way.orthogonal() * (r[0] - 1.4)
			car_spots.append(Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), land.on(p)))
	for p: Vector2 in OUTDOORS:  # last, so that what lies in the houses stays as it was
		loot_spots.append(land.on(p) + Vector3.UP * .05)
	lamp = land.on(Vector2(338, -52)) + Vector3.UP * 23.3
	for r: Array in RADIOS:
		radio_spots.append([r[0], r[1], land.on(r[2])])
	for i in 12:
		var at := Vector2(-11 + (i % 3) * 3, 60 + int(i / 3.0) * 3)
		var spot := Transform3D(Basis.IDENTITY, land.on(at) + Vector3.UP * .05)
		spawns[i % 2].append(spot)


## What the bare ground there is: "" where it is just dirt, and for whatever lies on top of it.
func ground_kind(at: Vector3) -> String:
	return "" if at.y > land.height(Vector2(at.x, at.z)) + .25 else cover.kind_at(at)


## Houses ring short, sheds long and deep. Trees swallow a shot, walls in the town throw it back, open land lets it roll away.
func echo(at: Vector3, over: float) -> Array:
	if over < INF:
		return ["echo_in", 0.0, 1.0] if over < 3.2 else ["echo_in", 2.0, .72]
	var p := Vector2(at.x, at.z)
	var trees := cover.among_trees(p)
	if trees > .4:
		return ["echo_out", -5.0, 1.12]
	if IslandGround.out_of(IslandGround.PLACES.Town, p) < 1.0 or IslandGround.out_of(IslandGround.PLACES.Quarry, p) < 1.0:
		return ["echo_out", 2.0, 1.14]
	return ["echo_out", -1.0, .88]


func brushes(at: Vector3) -> bool:
	return growth.brushes(at)


## Plants bend and birds fall silent.
func on_blast(at: Vector3, size: float) -> void:
	growth.blow(at, 7.0 * size)
	air.scare(at)


## Low leaves out the bumps, the road damage and the second reading of each photograph.
func ground_for(quality: int) -> void:
	if quality > 0:
		_ground.shader = _GROUND
		return
	var plain := Shader.new()
	plain.code = _GROUND.code.replace("shader_type spatial;", "shader_type spatial;\n#define PLAIN")
	_ground.shader = plain


func _ground_look() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	_ground = m
	m.shader = _GROUND
	m.set_shader_parameter("map", land.picture())
	m.set_shader_parameter("grass", load("res://textures/island/grass_colour.jpg"))
	m.set_shader_parameter("grass_bumps", load("res://textures/island/grass_normal.jpg"))
	for name: String in ["sand", "rock", "gravel", "asphalt"]:
		m.set_shader_parameter(name, load(Materials.SCANS % [name, "colour"]))
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("across", half.x * 2)
	for name: String in ["needles", "mud", "shingle"]:
		m.set_shader_parameter(name, load(Materials.SCANS % [name, "colour"]))
		m.set_shader_parameter(name + "_bumps", load(Materials.SCANS % [name, "normal"]))
	m.set_shader_parameter("damage", load("res://textures/wear/wear.png"))
	m.set_shader_parameter("asphalt_bumps", load(Materials.SCANS % ["asphalt", "normal"]))
	m.set_meta("average", Color(.115, .115, .055))  # for tools/bake_light.py
	m.set_meta("made_of", "sand")
	return m


# --- Squares ----------------------------------------------------------------

static func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


func _in(all: Dictionary, at: Vector2, reach: float, cell := 1) -> LevelBuilder:
	var key := _square(at / cell)
	if not all.has(key):
		var made := LevelBuilder.new(self)
		made.reach = reach
		all[key] = made
	return all[key]


func _shell(at: Vector2) -> LevelBuilder:
	return _in(_shells, at, 0.0)


func _detail(at: Vector2) -> LevelBuilder:
	return _in(_details, at, DETAIL)


## What is laid on the buildings there, and what is in them. Neighbours share it: each piece of its own would be drawn on its own.
func trim(at: Vector2) -> LevelBuilder:
	return _in(_trims, at, 0.0, 2)


func rooms_of(at: Vector2) -> LevelBuilder:
	return _in(_insides, at, 100.0)


## Keeps trees and rocks off a building.
func _take(at: Vector2, size: Vector2) -> void:
	var r := size.length() / 2 + 2.5
	_taken.append(Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2))


## Whether nothing stands or runs there. `gap` is how far a road's edge must be.
func _free(at: Vector2, gap: float) -> bool:
	if land.road(at) < gap:
		return false
	for r in _taken:
		if r.has_point(at):
			return false
	return true


# --- Buildings --------------------------------------------------------------

## A place on the ground, turned; what is built in it has its own x and z.
func _spot(x: float, z: float, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), land.on(Vector2(x, z)))


## A straight wall in a building's own metres, from (ax, az) to (bx, bz).
func _side(to: LevelBuilder, mat: Material, at: Transform3D, a: Vector3, c: Vector3, high: float, openings := [], thick := .24) -> void:
	to.wall(mat, at * a, at * c, high, thick, openings)


func _part(to: LevelBuilder, mat: Material, at: Transform3D, middle: Vector3, size: Vector3, collide := true) -> void:
	to.box(mat, at * Transform3D(Basis.IDENTITY, middle), size, collide)


## A house one can walk through: a door at the front and back, windows, a room divider, and stairs if it
## has two floors. The windows are tall enough to climb out of. `w` runs along its own x, the front faces its own z.
func _house(x: float, z: float, yaw: float, w: float, d: float, floors: int, style: String, use: String) -> void:
	var at := _spot(x, z, yaw)
	var here := Vector2(x, z)
	var shell := _shell(here)
	var inside := _detail(here)
	var finished := IslandHouse.new(self, at, w, d, floors, _finished.size(), style)
	_finished.append(finished)
	var mat := finished.wall
	var boards := finished.boards
	_take(here, Vector2(w, d))
	houses.append([at, w, d, floors])
	var high := 2.8
	_part(shell, concrete, at, Vector3(0, -.45, 0), Vector3(w + .3, 1.0, d + .3))
	var base := at.translated_local(Vector3(0, .05, 0))
	for s: float in [-1.0, 1.0]:  # up to the doors, where the ground falls away
		shell.ramp(concrete, at * Vector3(0, -.95, s * (d / 2 + 2.8)), at * Vector3(0, .05, s * (d / 2 + .14)), 1.6, .5)
	for f in floors:
		var on := base.translated_local(Vector3(0, f * (high + .2), 0))
		var h := w / 2
		var k := d / 2
		var pane := [.9, 2.5]
		var front := [[w * .5 - .6, w * .5 + .6, 0.0, 2.2]] if f == 0 else [[w * .5 - .6, w * .5 + .6, pane[0], pane[1]]]
		for s: float in [.18, .82]:
			front.append([w * s - .6, w * s + .6, pane[0], pane[1]])
		_side(shell, mat, on, Vector3(-h, 0, k), Vector3(h, 0, k), high, front)
		_side(shell, mat, on, Vector3(-h, 0, -k), Vector3(h, 0, -k), high, front)
		for s: float in [-1.0, 1.0]:
			var middle: float = d - 1.4 if floors > 1 and s < 0 else d * .5  # clear of the stairs
			_side(shell, mat, on, Vector3(s * h, 0, -k), Vector3(s * h, 0, k), high, [[middle - .6, middle + .6, pane[0], pane[1]]])
			windows.append([on * Vector3(s * h, 0, middle - k), on.basis * Vector3(s, 0, 0)])
			for o: Array in front:
				if o[2] > 0:
					windows.append([on * Vector3((o[0] + o[1]) / 2 - h, 0, s * k), on.basis * Vector3(0, 0, s)])
		# The floor above, or the ceiling, with a gap over the stairs.
		var top := high + .1
		if f < floors - 1:
			_part(shell, boards, on, Vector3(.75, top, 0), Vector3(w - 1.5, .2, d))
			_part(shell, boards, on, Vector3(-h + .75, top, 4.4 / 2), Vector3(1.5, .2, d - 4.4))
			_part(shell, boards, on, Vector3(-h + .75, top, -k + .6), Vector3(1.5, .2, 1.2))
			inside.ramp(boards, on * Vector3(-h + .8, 0, -k + 5.0), on * Vector3(-h + .8, high + .2, -k + 1.2), 1.1, .15)
			_part(inside, boards, on, Vector3(-h + 1.55, top + .55, -k + 2.95), Vector3(.08, .9, 2.9))
		else:
			_part(shell, boards, on, Vector3(0, top, 0), Vector3(w, .2, d))
		_side(inside, mat, on, Vector3(h * .3, 0, -k + .1), Vector3(h * .3, 0, k - .1), high, [[d * .5 - .55, d * .5 + .55, 0.0, 2.1]], .14)
		finished.floor_done(on, f, high, front)
	for f in floors:
		var y := .1 + f * (high + .2)
		_find(at, [Vector3(-w * .12, y, d * .24), Vector3(w * .02, y, -d * .26), Vector3(w * .36, y, d * .02)])
	var eaves := floors * (high + .2) + .05
	_gable(shell, mat, at, Vector3(0, eaves, 0), Vector3(w + .7, d * .36, d + .8))
	finished.furnish(use)
	finished.roofed(eaves, Vector3(w + .7, d * .36, d + .8))


## A roof with two slopes; its ridge runs along x.
func _gable(to: LevelBuilder, mat: Material, at: Transform3D, foot: Vector3, size: Vector3) -> void:
	var m := PrismMesh.new()
	m.size = Vector3(size.z, size.y, size.x)
	var xf := at * Transform3D(Basis(Vector3.UP, PI / 2), foot + Vector3.UP * size.y / 2)
	to.mesh(mat, m, xf)
	to.shape("hard", xf, m.create_convex_shape())


## A large shed with a wide door at each end, open inside.
func _shed(x: float, z: float, yaw: float, w: float, d: float, high: float, mat: Material, kind: String, door := 6.0) -> Transform3D:
	var at := _spot(x, z, yaw)
	var shell := _shell(Vector2(x, z))
	var dressed := IslandShed.new(self, at, w, d, high, door, kind, _sheds.size())
	_sheds.append(dressed)
	_take(Vector2(x, z), Vector2(w, d))
	var h := w / 2
	var k := d / 2
	_part(shell, concrete, at, Vector3(0, -.47, 0), Vector3(w + .4, 1.0, d + .4))
	for s: float in [-1.0, 1.0]:
		_side(shell, mat, at, Vector3(s * h, 0, -k), Vector3(s * h, 0, k), high, [[k - door / 2, k + door / 2, 0.0, minf(high - .8, 5.0)]])
		_side(shell, mat, at, Vector3(-h, 0, s * k), Vector3(h, 0, s * k), high, [[w * .25 - .6, w * .25 + .6, 0.0, 2.2], [w * .6, w * .9, high - 1.6, high - .7]])
	_gable(shell, mat, at, Vector3(0, high, 0), Vector3(w + .8, d * .22, d + .8))
	for s: float in [-1.0, 1.0]:
		_find(at, [Vector3(s * w * .36, .1, -d * .3), Vector3(s * w * .3, .1, d * .32)])
	var n := int(w / 6)
	for i in n:
		_part(_detail(Vector2(x, z)), steel, at, Vector3(-h + (i + .5) * w / n, high - .2, 0), Vector3(.25, .4, d), false)
		for s: float in [-1.0, 1.0]:  # and the posts they rest on
			_part(_detail(Vector2(x, z)), steel, at, Vector3(-h + (i + .5) * w / n, high / 2, s * (k - .16)), Vector3(.20, high, .10), false)
	dressed.dress(d * .22)
	return at


## A thing from Props stretched to fill a box standing on `at`, turned first, and as solid as that box.
func fit(kind: String, at: Transform3D, size: Vector3, yaw := 0.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var by := size / (turn * Props.size(kind)).abs()
	props.put(kind, at * Transform3D(Basis.from_scale(by) * turn, Vector3.ZERO))
	_detail(Vector2(at.origin.x, at.origin.z)).solid("wood", at * Transform3D(Basis.IDENTITY, Vector3.UP * size.y / 2), size)


## A shipping container, closed.
func _box_car(x: float, z: float, yaw: float, up: int, color: Color) -> void:
	var at := _spot(x, z, yaw)
	_take(Vector2(x, z), Vector2(6, 2.5))
	var here := Vector2(x, z)
	var skin := Materials.get_material("container", color)
	_part(_shell(here), skin, at, Vector3(0, 1.3 + up * 2.6, 0), Vector3(6.06, 2.58, 2.44))
	var trim := _detail(here)  # a frame round it, and the doors with their bars at one end
	trim.casts = false
	var y := 1.3 + up * 2.6
	var edge := Materials.get_material("paint", color.darkened(.25), 2.0)
	for a: float in [-1.0, 1.0]:
		for c: float in [-1.0, 1.0]:
			_part(trim, edge, at, Vector3(a * 2.97, y, c * 1.17), Vector3(.18, 2.62, .16), false)
			_part(trim, edge, at, Vector3(0, y + a * 1.24, c * 1.19), Vector3(6.08, .14, .12), false)
			_part(trim, edge, at, Vector3(a * 3.0, y + c * 1.24, 0), Vector3(.12, .14, 2.4), false)
	for z_: float in [-.85, -.35, .35, .85]:
		_part(trim, steel, at, Vector3(3.07, y, z_), Vector3(.035, 2.3, .035), false)
		_part(trim, steel, at, Vector3(3.09, y - .25, z_ + .12), Vector3(.03, .04, .3), false)
	_part(trim, edge, at, Vector3(3.045, y, 0), Vector3(.02, 2.3, .03), false)
	trim.casts = true


func _crates(x: float, z: float, n: int) -> void:
	for i in n:
		var p := Vector2(x, z) + Vector2(_rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.2, 2.2))
		var s := _rng.randf_range(.8, 1.3)
		var at := _spot(p.x, p.y, _rng.randf() * PI)
		var one := Breakable.new(self, at * Vector3(0, s / 2, 0), Vector3.ONE * s, DETAIL)
		_part(one.b, wood, at, Vector3(0, s / 2 - .05, 0), Vector3(s, s, s))
		one.finish()


## A ladder up to the edge of a floor. `edge` is where it meets that floor and `out` the way off it, both in
## the building's own metres. Its foot is on the ground, or `from` metres up in the building.
func _ladder(at: Transform3D, edge: Vector3, out: Vector3, from := -1.0) -> void:
	var away := (at.basis * out).normalized()
	var top := at * edge
	var foot := top + away * Ladder.GAP
	foot.y = (at * Vector3(0, from, 0)).y if from >= 0 else land.height(Vector2(foot.x, foot.z))
	ladders.append(Ladder.new(foot, top.y, away))
	var here := Vector2(at.origin.x, at.origin.z)
	var turn := Basis(away.cross(Vector3.UP), Vector3.UP, -away)
	for s: float in [-.26, .26]:
		var rail := Transform3D(turn, Vector3(top.x, (foot.y + top.y + 1.0) / 2 - .1, top.z)).translated_local(Vector3(s, 0, 0))
		_shell(here).box(steel, rail, Vector3(.06, top.y + 1.2 - foot.y, .06), false)
	var rungs := _detail(here)
	rungs.casts = false
	for i in range(1, ceili((top.y - .05 - foot.y) / Ladder.RUNG)):
		rungs.box(steel, Transform3D(turn, Vector3(top.x, foot.y + i * Ladder.RUNG, top.z)), Vector3(.52, .035, .035), false)
	rungs.casts = true


## A rail round the edge of a floor, through `corners` in the building's own metres. It is open for .45 m
## either side of each of `gaps`, where ladders come up.
func _rails(at: Transform3D, corners: Array, gaps := []) -> void:
	var here := Vector2(at.origin.x, at.origin.z)
	for i in corners.size():
		var a: Vector3 = corners[i]
		var c: Vector3 = corners[(i + 1) % corners.size()]
		var way := (c - a).normalized()
		var length := a.distance_to(c)
		var from := 0.0
		var pieces := []
		for g: Vector3 in gaps:
			var on := (g - a).dot(way)
			if on > 0 and on < length and (a + way * on).distance_to(g) < .3:
				pieces.append([from, on - .45])
				from = on + .45
		pieces.append([from, length])
		for p: Array in pieces:
			if p[1] - p[0] < .1:
				continue
			var middle: Vector3 = a + way * (p[0] + p[1]) / 2
			var turn := Basis(way, Vector3.UP, way.cross(Vector3.UP))
			for y: float in [.5, 1.0]:
				_shell(here).box(steel, at * Transform3D(turn, middle + Vector3.UP * y), Vector3(p[1] - p[0], .06, .06))
			for x: float in [p[0], p[1]]:
				_detail(here).box(steel, at * Transform3D(turn, a + way * x + Vector3.UP * .5), Vector3(.06, 1.0, .06), false)


## The corners of a rail round a floor: a square one `r` metres from the middle, or a round one of `n` parts.
func _round(r: float, y: float, n := 4) -> Array:
	var all := []
	for i in n:
		var a := TAU * (i + .5) / n
		all.append(Vector3(cos(a), 0, sin(a)) * r / cos(PI / n) + Vector3.UP * y)
	return all


## A round tower one can climb: a ladder up its side, to a flat top with a rail. `side` is the way the ladder faces.
func _lookout(x: float, z: float, r: float, high: float, mat: Material, side: Vector3, sides := 20) -> void:
	_tower(x, z, r, high, mat, sides)
	var at := _spot(x, z, 0)
	_ladder(at, side * r + Vector3.UP * high, side)
	_find(at, [Vector3(0, high + .05, 0)])
	_rails(at, _round(r - .12, high, 24 if r > 4 else 12), [side * (r - .12) + Vector3.UP * high])


func _tower(x: float, z: float, r: float, high: float, mat: Material, sides := 20) -> void:
	_take(Vector2(x, z), Vector2(r, r) * 2)
	_shell(Vector2(x, z)).cylinder(mat, Transform3D(Basis.IDENTITY, land.on(Vector2(x, z)) + Vector3.UP * (high / 2 - .4)), r, high + .8, true, sides)


## Bands round a tower, where its plates or rings meet.
func _bands(x: float, z: float, r: float, heights: Array, mat: Material, high := .10, out := .035, sides := 28) -> void:
	var by := _shell(Vector2(x, z))
	by.casts = false
	for y: float in heights:
		by.cylinder(mat, Transform3D(Basis.IDENTITY, land.on(Vector2(x, z)) + Vector3.UP * y), r + out, high, false, sides)
	by.casts = true


## Crossed bars between two posts, `high` metres a field.
func _lattice(to: LevelBuilder, mat: Material, at: Transform3D, a: Vector3, c: Vector3, from: float, top: float, high: float, thick := .12) -> void:
	var n := maxi(1, roundi((top - from) / high))
	for i in n:
		var y := lerpf(from, top, float(i) / n)
		var up := lerpf(from, top, float(i + 1) / n)
		to.bar(mat, at * (a + Vector3.UP * y), at * (c + Vector3.UP * up), thick)
		to.bar(mat, at * (c + Vector3.UP * y), at * (a + Vector3.UP * up), thick)
		to.bar(mat, at * (a + Vector3.UP * up), at * (c + Vector3.UP * up), thick)


func _town() -> void:
	# Three rows of houses that face the streets, with a gap for the market.
	var n := 0
	for row: Array in [[-50.0, PI], [-18.0, 0.0], [20.0, 0.0], [30.5, PI], [62.0, 0.0]]:
		for x: float in [-70.0, -34.0, -20.0, 20.0, 34.0, 66.0]:
			if row[0] == 20.0 and absf(x) < 40 or (row[0] == 30.5 and (x < 0 or x > 60)) or (row[0] == 62.0 and absf(x) == 20.0):
				continue
			var p := Vector2(x, row[0])
			if not _free(p, 5.2):
				continue
			var two := n % 3 != 1
			_house(p.x, p.y, row[1], 9.5 if two else 8.5, 7.5, 2 if two else 1, "harl" if n % 4 else "brick", ["kitchen", "parlour", "shop", "kitchen", "workshop", "parlour", "kitchen", "shop"][n % 8])
			n += 1
	var stone := Materials.get_material("stones", Color.WHITE)
	# The church, with a tower that shows from most of the island.
	var at := _shed(-28, 22, 0, 16, 8.5, 6.5, stone, "church", 2.4)
	var bells := at.translated_local(Vector3(-10.6, 0, 0))
	var by := _shell(Vector2(-28, 22))
	_part(by, stone, bells, Vector3(0, 6.75, 0), Vector3(4.6, 14.5, 4.6))
	for c: Vector2 in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		_part(by, stone, bells, Vector3(c.x, 15.5, c.y), Vector3(.6, 3, .6))
	_part(by, stone, bells, Vector3(0, 17.5, 0), Vector3(5.2, 1.0, 5.2))
	var spire := CylinderMesh.new()
	spire.top_radius = .06
	spire.bottom_radius = 3.4
	spire.height = 5.6
	spire.radial_segments = 4
	spire.rings = 1
	by.mesh(Materials.get_material("slate", Color.WHITE), spire, bells * Transform3D(Basis(Vector3.UP, PI / 4), Vector3(0, 20.8, 0)))
	_part(by, dark_paint, bells, Vector3(0, 24.3, 0), Vector3(.07, 1.7, .07), false)
	_part(by, yellow, bells, Vector3(0, 24.6, 0), Vector3(.5, .22, .03), false)
	for y: float in [4.6, 9.4, 13.7]:  # courses that stand out
		_part(by, concrete, bells, Vector3(0, y, 0), Vector3(4.75, .22, 4.75), false)
	_ladder(bells, Vector3(-2.3, 14, 0), Vector3.LEFT)
	_find(bells, [Vector3(.8, 14.05, .9), Vector3(.9, 14.05, -.9)])
	_rails(bells, _round(2.2, 14), [Vector3(-2.2, 14, 0)])
	for i in 6:  # market stalls
		var p := Vector2(16 + (i % 3) * 7.5, 15 + int(i / 3.0) * 7.0)
		var stall := _spot(p.x, p.y, 0)
		_take(p, Vector2(4, 3))
		var one := Breakable.new(self, stall * Vector3(0, .8, 0), Vector3(3.2, 1.6, 1.3))
		_part(one.b, wood, stall, Vector3(0, .5, 0), Vector3(3.2, 1.0, 1.1))
		_part(one.b, [Materials.get_material("fabric", RED), Materials.get_material("fabric", GREEN)][i % 2], stall, Vector3(0, 2.4, 0), Vector3(3.8, .08, 2.6))
		for c: Vector2 in [Vector2(-1.8, -1.2), Vector2(1.8, -1.2), Vector2(-1.8, 1.2), Vector2(1.8, 1.2)]:
			_part(one.b, wood, stall, Vector3(c.x, 1.2, c.y), Vector3(.09, 2.4, .09), false)
		one.finish()
	for p: Vector2 in [Vector2(-62, -20), Vector2(60, 20), Vector2(10, -48), Vector2(-14, 60)]:
		_crates(p.x, p.y, 4)


func _harbor() -> void:
	_shed(-30, 262, 0, 26, 15, 7, Materials.get_material("sheet", Color(.56, .60, .60)), "boat")
	_shed(40, 252, .06, 26, 15, 7, Materials.get_material("sheet", Color(.26, .38, .50)), "boat")
	_shed(52, 278, .06, 20, 12, 6, brick, "net", 4.0)
	var colors := [BLUE, RED, ORANGE, GREEN, GREY, SAND]
	for i in 26:
		var p := Vector2(-6 + (i % 5) * 7.2, 262 + int(i / 5.0) % 4 * 6.5)
		if p.x > 24 and p.y < 285 or not _apart(p, 3.0):
			continue
		_box_car(p.x, p.y, 0 if i % 4 else .12, 0, colors[i % 6])
		if i % 3 == 0:
			_box_car(p.x, p.y, 0 if i % 4 else .12, 1, colors[(i + 2) % 6])
	for x: float in [-20.0, 22.0]:  # cranes at the water
		var at := _spot(x, 292, 0)
		var here := Vector2(x, 292)
		_take(here, Vector2(9, 9))
		for c: Vector2 in [Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]:
			_part(_shell(here), yellow, at, Vector3(c.x, 8.5, c.y), Vector3(.6, 19, .6))
		_part(_shell(here), yellow, at, Vector3(0, 18, 4), Vector3(2, 1.6, 34))
		_part(_shell(here), steel, at, Vector3(0, 15.6, -1), Vector3(3, 2.6, 3))
		var by := _shell(here)
		for c: Array in [[Vector3(-3, 0, -3), Vector3(3, 0, -3)], [Vector3(-3, 0, 3), Vector3(3, 0, 3)]]:
			_lattice(by, yellow, at, c[0], c[1], 5.0, 17.0, 6.0)
		for s: float in [-3.0, 3.0]:  # open below, for whoever drives through
			_lattice(by, yellow, at, Vector3(s, 0, -3), Vector3(s, 0, 3), 5.0, 17.0, 6.0)
			_part(by, dark_paint, at, Vector3(s, .35, 0), Vector3(.9, .6, 7.4), false)
		# The machine house has windows; ropes run from it over the arm to a hook.
		for s: float in [-1.0, 1.0]:
			_part(by, glass, at, Vector3(s * 1.51, 15.8, -.6), Vector3(.03, 1.1, 1.6), false)
		_part(by, glass, at, Vector3(0, 15.8, .51), Vector3(2.3, 1.2, .03), false)
		_part(by, dark_concrete, at, Vector3(0, 16.9, -11.4), Vector3(2.6, 2.6, 2.4), false)
		by.bar(steel, at * Vector3(-.3, 19.0, 0), at * Vector3(-.3, 19.0, 19.6), .06)
		for s: float in [-.18, .18]:
			by.bar(steel, at * Vector3(s, 17.2, 17.5), at * Vector3(s, 9.4, 17.5), .07)
		_part(by, yellow, at, Vector3(0, 9.1, 17.5), Vector3(.5, .7, .35), false)
		by.bar(steel, at * Vector3(0, 8.8, 17.5), at * Vector3(0, 8.3, 17.5), .12)
		by.bar(steel, at * Vector3(0, 8.3, 17.5), at * Vector3(.3, 8.2, 17.5), .10)
		var end := Vector3(1, 18.8, 2.2)
		_ladder(at, end, Vector3.RIGHT)
		_find(at, [Vector3(0, 18.85, 12)])
		_rails(at, [Vector3(.95, 18.8, -12.9), Vector3(.95, 18.8, 20.9), Vector3(-.95, 18.8, 20.9), Vector3(-.95, 18.8, -12.9)], [end - Vector3(.05, 0, 0)])
	_part(_shell(Vector2(10, 330)), concrete, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), Vector3(10, -.4, 322), Vector3(5, 3.2, 44))


## Whether a place is some way from all that has been built so far.
func _apart(p: Vector2, _gap: float) -> bool:
	return _free(p, 1.5)


func _farm() -> void:
	_shed(-236, 236, .3, 22, 12, 5.5, Materials.get_material("siding", Color(.46, .24, .19)), "barn", 4.5)
	_shed(-210, 246, .3, 16, 9, 4.5, Materials.get_material("siding", Color(.46, .42, .36)), "farm", 4.0)
	_house(-226, 200, .3, 10, 7.5, 2, "brick", "kitchen")
	var tin := Materials.get_material("sheet", Color(.58, .60, .60))
	_lookout(-250, 214, 2.6, 11, tin, Vector3.RIGHT)
	_lookout(-257, 220, 2.6, 11, tin, Vector3.BACK)
	for p: Vector2 in [Vector2(-250, 214), Vector2(-257, 220)]:
		_bands(p.x, p.y, 2.6, range(1, 11).map(func(i: int) -> float: return i * 1.08), steel, .07)
	_crates(-218, 224, 6)
	for i in 14:  # hay
		var p := Vector2(-190 + (i % 5) * 12, 246 + int(i / 5.0) * 13)
		if land.shore(p) > 12 and _free(p, 3):
			_take(p, Vector2.ONE)
			_shell(p).cylinder(Materials.get_material("fabric", Color(.72, .60, .32)), Transform3D(Basis(Vector3.UP, i * .7) * Basis(Vector3.RIGHT, PI / 2), land.on(p) + Vector3.UP * .7), .75, 1.3, true, 14)


func _quarry() -> void:
	_shed(-300, 12, 1.2, 14, 9, 6, Materials.get_material("sheet", Color(.62, .54, .38)), "quarry", 4.0)
	var at := _spot(-306, -20, .4)
	var here := Vector2(-306, -20)
	_take(here, Vector2(12, 8))
	_part(_shell(here), rust, at, Vector3(0, 4.5, 0), Vector3(5, 3.5, 4))
	for c: Vector2 in [Vector2(-2, -1.6), Vector2(2, -1.6), Vector2(-2, 1.6), Vector2(2, 1.6)]:
		_part(_shell(here), steel, at, Vector3(c.x, 1.3, c.y), Vector3(.4, 3, .4))
	_shell(here).ramp(rust, at * Vector3(14, .1, 0), at * Vector3(2, 6, 0), 1.2, .4)
	# A stone crusher: a hopper on top, a belt with rollers up to it, braced legs, a wheel, and what it last crushed.
	var by := _shell(here)
	for s: float in [-1.0, 1.0]:
		_part(by, rust, at * Transform3D(Basis(Vector3.BACK, s * .42), Vector3(s * 2.75, 7.0, 0)), Vector3.ZERO, Vector3(.12, 1.7, 4.6), false)
		_part(by, rust, at * Transform3D(Basis(Vector3.RIGHT, s * .42), Vector3(0, 7.0, s * 2.25)), Vector3.ZERO, Vector3(5.6, 1.7, .12), false)
		by.bar(steel, at * Vector3(14, .25, s * .68), at * Vector3(2, 6.15, s * .68), .16)
		for i in 9:
			_part(_detail(here), steel, at, Vector3(13.2 - i * 1.3, .32 + i * .64, s * .72), Vector3(.10, .30, .10), false)
		_lattice(by, steel, at, Vector3(-2, 0, s * 1.6), Vector3(2, 0, s * 1.6), .1, 2.8, 2.7, .10)
		by.bar(steel, at * Vector3(8, 0, s * .6), at * Vector3(8, 3.0, s * .6), .16)
	by.hollow = true
	by.cylinder(dark_paint, at * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-.4, 4.4, 2.25)), 1.3, .22, false, 20)
	by.cylinder(steel, at * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-.4, 4.4, 2.4)), .22, .4, false, 10)
	var heap := CylinderMesh.new()
	heap.top_radius = .15
	heap.bottom_radius = 2.6
	heap.height = 1.9
	heap.radial_segments = 14
	heap.rings = 1
	by.mesh(Materials.get_material("gravel", Color(.9, .88, .84), 2.0), heap, at * Transform3D(Basis.IDENTITY, Vector3(-4.6, .8, 0)))
	by.hollow = false
	by.shape("dirt", at * Transform3D(Basis.IDENTITY, Vector3(-4.6, .8, 0)), heap.create_convex_shape())
	_take(Vector2((at * Vector3(-4.6, 0, 0)).x, (at * Vector3(-4.6, 0, 0)).z), Vector2(3, 3))
	for i in 9:
		var p := Vector2(-292, -14) + Vector2.from_angle(i * 2.4) * _rng.randf_range(12, 30)
		if _free(p, 2.0):
			_boulder(p, _rng.randf_range(1.2, 2.6))


func _radar() -> void:
	_house(-137, -156, .4, 9, 7, 1, "concrete", "office")
	_tower(-128, -158, 2.2, 10, concrete)
	var tower := _spot(-128, -158, 0)
	_shell(Vector2(-128, -158)).cylinder(steel, tower.translated_local(Vector3.UP * 10.6), 1.4, 1.4)
	_part(_shell(Vector2(-128, -158)), concrete, tower, Vector3(0, 9.8, 0), Vector3(11, .4, 11))
	_ladder(tower, Vector3(1.5, 10, 5.5), Vector3.BACK)
	_find(tower, [Vector3(-4.2, 10.05, 4.2), Vector3(4.2, 10.05, -4.2)])
	_rails(tower, _round(5.4, 10), [Vector3(1.5, 10, 5.4)])
	var up := Transform3D(Basis.IDENTITY, land.on(Vector2(-128, -158)) + Vector3.UP * 15)
	_radome(up, 4.6)
	for c: Vector2 in [Vector2(-5.1, -5.1), Vector2(5.1, -5.1)]:  # aerials at the corners, with wires to hold them
		var by := _shell(Vector2(-128, -158))
		by.bar(steel, tower * Vector3(c.x, 10, c.y), tower * Vector3(c.x, 16.5, c.y), .09)
		for y: float in [13.6, 14.6, 15.6]:
			by.bar(steel, tower * Vector3(c.x - .8, y, c.y), tower * Vector3(c.x + .8, y, c.y), .045)
	for i in 8:  # brackets under the deck
		var way := Vector3(cos(i * TAU / 8), 0, sin(i * TAU / 8))
		_shell(Vector2(-128, -158)).bar(concrete, tower * (way * 2.1 + Vector3.UP * 7.4), tower * (way * 4.9 + Vector3.UP * 9.6), .3)
	var round := SphereShape3D.new()
	round.radius = 4.6
	_shell(Vector2(-128, -158)).shape("hard", up, round)
	_box_car(-116, -160, .3, 0, GREEN)
	_crates(-130, -143, 5)


## The cover of a radar dish: a ball of flat panels, bolted together along their edges.
func _radome(at: Transform3D, r: float) -> void:
	var g := (1.0 + sqrt(5.0)) / 2
	var p: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		p.append(v.normalized())
	var faces := []
	for f: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		faces.append([p[f[0]], p[f[1]], p[f[2]]])
	for i in 2:
		var finer := []
		for f: Array in faces:
			var a: Vector3 = (f[0] + f[1]).normalized()
			var b_: Vector3 = (f[1] + f[2]).normalized()
			var c: Vector3 = (f[2] + f[0]).normalized()
			finer.append_array([[f[0], a, c], [a, f[1], b_], [c, b_, f[2]], [a, b_, c]])
		faces = finer
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var by := _shell(Vector2(at.origin.x, at.origin.z))
	var seam := Materials.get_material("paint", Color(.52, .54, .54), 2.0)
	by.casts = false
	for f: Array in faces:
		st.set_normal((f[0] + f[1] + f[2]).normalized())
		for v: Vector3 in [f[0], f[2], f[1]] if (f[1] - f[0]).cross(f[2] - f[0]).dot(f[0]) > 0 else f:
			st.add_vertex(v * r)
		for i in 3:
			var a: Vector3 = f[i]
			var c: Vector3 = f[(i + 1) % 3]
			if a.x + a.y * 3.1 + a.z * 7.7 < c.x + c.y * 3.1 + c.z * 7.7:  # each edge belongs to two panels
				by.bar(seam, at * (a * r), at * (c * r), .07)
	by.casts = true
	by.mesh(Materials.get_material("paint", Color(.90, .90, .86), 3.0), st.commit(), at)


func _airfield() -> void:
	_shed(-22, -262, 0, 30, 22, 9, Materials.get_material("sheet", Color(.44, .50, .44)), "hangar", 14.0)
	_shed(84, -262, 0, 30, 22, 9, Materials.get_material("sheet", Color(.44, .50, .44)), "hangar", 14.0)
	_house(12, -258, 0, 8, 7, 2, "harl", "office")
	_tower(56, -262, 3.0, 13, concrete, 8)
	var top := _spot(56, -262, 0)
	var by := _shell(Vector2(56, -262))
	# A balcony, on it a room with open windows and a door, and its roof.
	_part(by, concrete, top, Vector3(0, 12.8, 0), Vector3(9, .4, 9))
	for s: float in [-1.0, 1.0]:
		for turn: float in [0.0, PI / 2]:
			var on := top * Transform3D(Basis(Vector3.UP, turn), Vector3.UP * 13)
			var holes := [[.4, 2.6, .95, 2.3], [3.0, 5.2, .95, 2.3]]
			if s > 0 and turn == 0.0:
				holes = [[.4, 1.9, .95, 2.3], [2.2, 3.4, 0.0, 2.3], [3.7, 5.2, .95, 2.3]]
			_side(by, concrete, on, Vector3(-2.8, 0, s * 2.7), Vector3(2.8, 0, s * 2.7), 2.7, holes, .2)
	_part(by, concrete, top, Vector3(0, 15.85, 0), Vector3(6.4, .3, 6.4))
	for turn: float in [0.0, PI / 2, PI, -PI / 2]:  # frames round its windows, without the glass
		var on := top * Transform3D(Basis(Vector3.UP, turn), Vector3.UP * 13)
		for x: float in [-2.4, -.2, .2, 2.4]:
			_part(_detail(Vector2(56, -262)), dark_paint, on, Vector3(x, 1.62, 2.82) if turn != 0.0 else Vector3(x * 1.02, 2.45, 2.82), Vector3(.08, 1.4, .06) if turn != 0.0 else Vector3(.08, .3, .06), false)
		_part(by, dark_paint, on, Vector3(0, 2.55, 2.83), Vector3(5.7, .35, .05), false)
	by.bar(steel, top * Vector3(-2.7, 16, -2.7), top * Vector3(-2.7, 21.5, -2.7), .08)  # an aerial, and a mast for the windsock
	for y: float in [18.0, 19.2, 20.4]:
		by.bar(steel, top * Vector3(-3.3, y, -2.7), top * Vector3(-2.1, y, -2.7), .04)
	_ladder(top, Vector3(-2, 13, 4.5), Vector3.BACK)
	_find(top, [Vector3(1.4, 13.05, -1), Vector3(-1.4, 13.05, -.6), Vector3(0, 16.05, .5)])
	_rails(top, _round(4.4, 13), [Vector3(-2, 13, 4.4)])
	_ladder(top, Vector3(3.2, 16, 0), Vector3.RIGHT, 13.0)
	_rails(top, _round(3.1, 16), [Vector3(3.1, 16, 0)])
	for i in 7:
		_box_car(-60 + i * 30, -311 + (i % 2) * 3, i * .5, 0, [GREEN, GREY, SAND][i % 3])


func _fuel() -> void:
	for i in 6:
		_lookout(178 + (i % 3) * 15, -96 + int(i / 3.0) * 15, 5.4, 7.5, Materials.get_material("paint", Color(.80, .80, .76), 3.0), Vector3.FORWARD if i < 3 else Vector3.BACK, 28)
	for i in 6:
		var p := Vector2(178 + (i % 3) * 15, -96 + int(i / 3.0) * 15)
		_bands(p.x, p.y, 5.4, [1.9, 3.75, 5.6], Materials.get_material("paint", Color(.62, .62, .58), 3.0), .05, .02)
		_bands(p.x, p.y, 5.4, [7.35], dark_paint, .22, .06)
		_bands(p.x, p.y, 5.4, [6.55], Materials.get_material("paint", [RED, BLUE, RED, GREEN, RED, BLUE][i], 3.0), .5, .012)
		_bands(p.x, p.y, 5.4, [.12], concrete, .5, .25)
	for z: float in [-104.0, -88.6]:
		for y: float in [1.4, 1.9]:
			_part(_shell(Vector2(193, z)), rust, _spot(193, z, 0), Vector3(0, y, 0), Vector3(48, .3, .3))
		for i in 7:
			_part(_detail(Vector2(193, z)), steel, _spot(193, z, 0), Vector3(-22 + i * 7.3, .9, 0), Vector3(.2, 2, .8))
	_house(160, -104, 0, 7, 6, 1, "brick", "office")
	_box_car(214, -112, .4, 0, ORANGE)


func _lighthouse() -> void:
	_tower(338, -52, 3.4, 21, Materials.get_material("harl", Color(1.0, .99, .95)), 24)
	var red := Materials.get_material("paint", Color(.62, .16, .12), 3.0)
	_bands(338, -52, 3.4, [7.0, 15.0], red, 3.4, .015, 24)
	_bands(338, -52, 3.4, [.35], concrete, 1.0, .22, 24)
	var foot := _spot(338, -52, 0)
	var by := _shell(Vector2(338, -52))
	# A door that is shut, narrow windows that wind up the tower, brackets under the gallery, and a dome.
	_part(by, concrete, foot, Vector3(0, 1.75, 3.42), Vector3(1.9, 2.9, .22), false)
	_part(by, Materials.get_material("peeling", Color(.20, .34, .30)), foot, Vector3(0, 1.62, 3.50), Vector3(1.25, 2.3, .14), false)
	for i in 5:
		var on := foot * Transform3D(Basis(Vector3.UP, i * 1.9), Vector3(0, 4.6 + i * 3.3, 0))
		_part(by, concrete, on, Vector3(0, 0, 3.40), Vector3(.95, 1.5, .16), false)
		_part(by, dark_paint, on, Vector3(0, 0, 3.44), Vector3(.60, 1.15, .14), false)
	for i in 12:
		var way := Vector3(cos(i * TAU / 12), 0, sin(i * TAU / 12))
		by.bar(red, foot * (way * 3.3 + Vector3.UP * 19.6), foot * (way * 3.85 + Vector3.UP * 20.8), .16)
		by.bar(dark_paint, foot * (way * 2.22 + Vector3.UP * 21.2), foot * (way * 2.22 + Vector3.UP * 25.0), .07)
	_bands(338, -52, 2.2, [22.2, 23.7], dark_paint, .07, .03, 12)
	var dome := SphereMesh.new()
	dome.radius = 2.5
	dome.height = 2.2
	dome.is_hemisphere = true
	dome.radial_segments = 20
	dome.rings = 6
	by.mesh(red, dome, foot * Transform3D(Basis.IDENTITY, Vector3(0, 25.6, 0)))
	by.bar(steel, foot * Vector3(0, 27.6, 0), foot * Vector3(0, 29.4, 0), .06)
	var pane := StandardMaterial3D.new()  # clear, so that the lamp shows
	pane.albedo_color = Color(.70, .80, .82, .22)
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.roughness = .06
	by.cylinder(pane, foot * Transform3D(Basis.IDENTITY, Vector3(0, 23.1, 0)), 2.2, 3.9, true, 12)
	_part(_shell(Vector2(338, -52)), dark_paint, _spot(338, -52, 0), Vector3(0, 25.3, 0), Vector3(5.4, .7, 5.4))
	_part(_shell(Vector2(338, -52)), Materials.get_material("paint", RED, 2.0), _spot(338, -52, 0), Vector3(0, 21, 0), Vector3(8, .5, 8))
	_ladder(_spot(338, -52, 0), Vector3(-4, 21.25, 0), Vector3.LEFT)
	_find(_spot(338, -52, 0), [Vector3(0, 21.3, 3.0), Vector3(0, 21.3, -3.0)])
	_rails(_spot(338, -52, 0), _round(3.9, 21.25), [Vector3(-3.9, 21.25, 0)])
	_house(326, -34, .5, 8, 6.5, 1, "harl", "parlour")


func _camp() -> void:
	for i in 10:
		var a := TAU * i / 10 + .3
		var p := Vector2(132, 98) + Vector2(cos(a) * 34, sin(a) * 30)
		if _free(p, 5.5):
			_house(p.x, p.y, -a + PI / 2, 6.5, 6, 1, "cabin", "cabin")
	var at := _spot(132, 98, 0)
	var here := Vector2(132, 98)
	_take(here, Vector2(16, 9))
	for s: float in [-1.0, 1.0]:  # the pool stands above the ground
		_part(_shell(here), concrete, at, Vector3(s * 6.5, .4, 0), Vector3(.4, 1.2, 7.4))
		_part(_shell(here), concrete, at, Vector3(0, .4, s * 3.5), Vector3(13, 1.2, .4))
	_part(_shell(here), Materials.get_material("paint", Color(.20, .48, .55), 3.0), at, Vector3(0, .2, 0), Vector3(12.8, .5, 6.8))


# --- Between the places -----------------------------------------------------

## Low stone walls round fields: something to run to on open ground.
func _field_walls() -> void:
	for f: Array in FIELDS:
		var right := Vector2.from_angle(f[1])
		var down := right.orthogonal() * -1
		for i in f[2] + 1:
			for k in f[3] * 7:
				_field_wall(f[0] + right * (i - f[2] / 2.0) * 28 + down * (k - f[3] * 3.5) * 4, down)
		for j in f[3] + 1:
			for k in f[2] * 7:
				_field_wall(f[0] + right * (k - f[2] * 3.5) * 4 + down * (j - f[3] / 2.0) * 28, right)


func _field_wall(from: Vector2, along: Vector2) -> void:
	var to := from + along * 4.0
	var middle := (from + to) / 2
	var gap := _rng.randf() < .16
	if gap or IslandGround.from_places(middle) < 1.25 or land.shore(middle) < 25 or cover.path(middle) < 3.4 or not _free(middle, 3.5):
		if gap and IslandGround.from_places(middle) > 1.25 and land.shore(middle) > 25 and _free(middle, 5.0) and cover.path(middle) > 3.95:
			_take(middle, Vector2.ONE * 2.0)
			_walls.gate(from, to)
		return
	var a := land.on(from)
	var c := land.on(to)
	var way := (c - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var on := Transform3D(Basis(way, side.cross(way), side), (a + c) / 2 + Vector3.UP * .4)
	var fallen := _walls.falls()
	_walls.stones(on, fallen)
	if fallen:  # what is left of it, and the heap beside it
		_shell(middle).solid("hard", on.translated_local(Vector3(0, -.38, 0)), Vector3(4.05, .54, .5))
	else:
		_shell(middle).solid("hard", on, Vector3(4.05, 1.3, .5))


func _boulders() -> void:
	var n := 0
	while n < 190:
		n += 1
		var p := Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
		if land.shore(p) > 6 and IslandGround.from_places(p) > 1.05 and _free(p, 2.5):
			_boulder(p, _rng.randf_range(.8, 2.4))


## Rocks where the sea has laid them bare, in groups between the beaches.
func _rocky_shore() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	for i in 64:
		var a := rng.randi() % land.coast.size()
		var middle := land.coast[a].lerp(land.coast[(a + 1) % land.coast.size()], rng.randf())
		if IslandGround.out_of(IslandGround.PLACES.Harbor, middle) < 1.15:
			continue
		for k in rng.randi_range(3, 7):
			var p := middle + Vector2(rng.randfn(0, 5.0), rng.randfn(0, 5.0))
			var r := rng.randf_range(.5, 1.3) if k else rng.randf_range(1.6, 3.0)
			var s := land.shore(p)
			if s > -9 and s < 9 and cover.path(p) > minf(3.9, r + 1.5) and _free(p, 3.0):
				_take(p, Vector2.ONE * r)
				_walls.rock(p, r, rng.randf() * TAU)
				if s < 3:
					_in_sea.append(Vector3(p.x, p.y, r))
	# And where the quarry was cut into the hill: a broken face all round it, except at its road.
	var place: Array = IslandGround.PLACES.Quarry
	for i in 74:
		var a := i * TAU / 74 + rng.randf_range(-.03, .03)
		var p: Vector2 = place[0] + Vector2(cos(a), sin(a)) * place[1] * rng.randf_range(1.04, 1.22)
		var r := rng.randf_range(1.5, 3.4)
		if land.shore(p) > 12 and land.normal(p).y < .93 and cover.path(p) > minf(3.9, r + 1.2) and _free(p, r + 3.5):
			_take(p, Vector2.ONE * r * .6)
			_walls.rock(p, r, rng.randf() * TAU)


## Where the sea foams round something: a picture of the island, 1 at the edge of a rock or the pier and 0 some metres off.
func _foam() -> ImageTexture:
	var n := 800
	var image := Image.create_empty(n, n, false, Image.FORMAT_R8)
	var dab := func(p: Vector2, off: Callable, reach: float) -> void:
		var at := p + half
		for y in range(maxi(0, int(at.y - reach)), mini(n, int(at.y + reach) + 1)):
			for x in range(maxi(0, int(at.x - reach)), mini(n, int(at.x + reach) + 1)):
				var near: float = 1.0 - clampf(off.call(Vector2(x + .5, y + .5) - half) / 3.2, 0, 1)
				if near > image.get_pixel(x, y).r:
					image.set_pixel(x, y, Color(near, 0, 0))
	for s: Vector3 in _in_sea:
		dab.call(Vector2(s.x, s.y), func(q: Vector2) -> float: return q.distance_to(Vector2(s.x, s.y)) - s.z * .8, s.z + 4.0)
	dab.call(Vector2(10, 322), func(q: Vector2) -> float: return ((q - Vector2(10, 322)).abs() - Vector2(2.5, 22)).max(Vector2.ZERO).length(), 27.0)
	return ImageTexture.create_from_image(image)


func _boulder(at: Vector2, r: float) -> void:
	var by := [_rng.randf_range(.8, 1.3), _rng.randf_range(.6, .95), _rng.randf_range(.8, 1.2), _rng.randf() * TAU, _rng.randf_range(-.3, .3)]
	if cover.path(at) > minf(3.9, r + 1.2):
		_take(at, Vector2.ONE * r)
		_walls.rock(at, r, by[3])


## A dead trunk, a stump or a stick. Sticks are too small to stop a foot.
func _fallen(kind: String, xf: Transform3D) -> void:
	props.put(kind, xf)
	if kind.begins_with("stick"):
		return
	_shell(Vector2(xf.origin.x, xf.origin.z)).shape("wood", xf, hull(kind))


## The solid shape of one of `Props`. It takes a moment to work out, so each is only made once.
func hull(kind: String) -> Shape3D:
	if not _hulls.has(kind):
		_hulls[kind] = Props.shape(kind).create_convex_shape(true, true)
	return _hulls[kind]


# --- Round it ---------------------------------------------------------------

func _backdrop() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = .02
	var bumps := NoiseTexture2D.new()
	bumps.noise = noise
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 5.0
	bumps.width = 256
	bumps.height = 256
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/island_sea.gdshader")
	m.set_shader_parameter("ripples", bumps)
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = .045
	cells.domain_warp_enabled = true
	cells.domain_warp_amplitude = 14.0
	var lace := NoiseTexture2D.new()
	lace.noise = cells
	lace.seamless = true
	lace.invert = true
	lace.generate_mipmaps = true
	lace.width = 256
	lace.height = 256
	m.set_shader_parameter("lace", lace)
	m.set_shader_parameter("heights", ImageTexture.create_from_image(Image.create_from_data(IslandGround.N, IslandGround.N, false, Image.FORMAT_RF, land.heights.to_byte_array())))
	m.set_shader_parameter("washed", _foam())
	m.set_shader_parameter("sand", load(Materials.SCANS % ["sand", "colour"]))
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	var water := PlaneMesh.new()
	water.size = Vector2(5000, 5000)
	water.material = m
	var sea := MeshInstance3D.new()
	sea.mesh = water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.add_to_group("overlay")
	add_child(sea)


## Invisible walls stand in the water along the coast.
func _bounds() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_BOUNDS
	body.collision_mask = 0
	body.name = "Bounds"
	add_child(body)
	var line: PackedVector2Array = Geometry2D.offset_polygon(land.coast, WADE, Geometry2D.JOIN_ROUND)[0]
	var tall := lid + 10
	for i in line.size():
		var a := line[i]
		var c := line[(i + 1) % line.size()]
		if a.distance_to(c) < .05:
			continue
		var out := (c - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon((a + c) / 2 + out, line):
			out = -out
		var wall := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(a.distance_to(c) + 2.0, tall, 2.0)
		wall.shape = s
		var middle := (a + c) / 2 + out
		wall.transform = Transform3D(Basis(Vector3.UP, -(c - a).angle()), Vector3(middle.x, tall / 2 - 4, middle.y))
		body.add_child(wall)
	_bound(body, Vector3(0, lid + 2, 0), Vector3(half.x * 2 + 8, 4, half.y * 2 + 8))


func floor_at(at: Vector3) -> float:
	return land.height(Vector2(at.x, at.z))


func inland(at: Vector3) -> float:
	return land.shore(Vector2(at.x, at.z)) if absf(at.x) < half.x and absf(at.z) < half.y else -half.x


func homeward(at: Vector3) -> Vector3:
	var p := Vector2(at.x, at.z)
	var up := Vector2(land.shore(p + Vector2(8, 0)) - land.shore(p - Vector2(8, 0)), land.shore(p + Vector2(0, 8)) - land.shore(p - Vector2(0, 8)))
	return Vector3(up.x, 0, up.y).normalized() if up.length() > .5 and p.length() < half.x else super(at)


func names() -> Array:
	return STOPS.map(func(s: Array) -> Array: return [s[0], land.on(s[1])])


func on_road(at: Vector3) -> bool:
	return land.road(Vector2(at.x, at.z)) < 1.0


## Where something can lie in a building, in its own metres.
func _find(at: Transform3D, places: Array) -> void:
	for p: Vector3 in places:
		loot_spots.append(at * p)


func has_room(at: Vector3) -> bool:
	return absf(at.x) < half.x + 1 and absf(at.z) < half.y + 1 and at.y > -4.0 and at.y < lid + 10


## Worked out beforehand, by tools/bake_ways.tscn.
func _navigation() -> void:
	if not ResourceLoader.exists(WAYS):
		return
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, .1)  # finer than elsewhere, for the doors
	for r in (load(WAYS) as Ways).regions():
		add_child(r)
		var corners := r.navigation_mesh.get_vertices()
		if corners.is_empty():
			continue
		var box := Rect2(corners[0].x, corners[0].z, 0, 0)
		for p in corners:
			box = box.expand(Vector2(p.x, p.z))
		_squares.append([box, r.get_rid()])


## Asking the whole map takes 1.6 ms here, as it looks at every piece of ground there is. So this asks only those squares
## that can have something nearer than what is found already.
func walk_near(at: Vector3) -> Vector3:
	var p := Vector2(at.x, at.z)
	var order := []
	for row: Array in _squares:
		var box: Rect2 = row[0]
		order.append([p.distance_to(p.clamp(box.position, box.end)), row[1]])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := Vector3.ZERO  # what the map answers as well when there is nothing
	var least := INF
	for row: Array in order:
		if row[0] >= least:
			break
		var near := NavigationServer3D.region_get_closest_point(row[1], at)
		if near.distance_to(at) < least:
			least = near.distance_to(at)
			best = near
	return best


func _exit_tree() -> void:
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, ProjectSettings.get_setting("navigation/3d/default_cell_size"))


func _patrol() -> void:
	patrol_points = PackedVector3Array(loot_spots)


func walkable() -> bool:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).size() < 50:
		return false
	var to := land.on(STOPS[2][1])
	var path := Ways.path(map, land.on(STOPS[0][1]), to)
	return path.size() > 0 and path[-1].distance_to(to) < 6.0


func _light() -> void:
	_daylight()
	sun.rotation_degrees = Vector3(-43, 150, 0)
	sun.light_color = Color(1.0, .95, .86)
	sun.directional_shadow_max_distance = 110
	environment.fog_density = .0007
	environment.fog_light_color = Color(.68, .75, .82)
	environment.fog_sky_affect = .05
	environment.adjustment_saturation = .98
	_grade(.12, Color(.97, 1.0, 1.02), Color(1.02, 1.0, .96))  # a mild summer day
	_photo_sky(48, 1.0, .12)
	(environment.sky.sky_material as ShaderMaterial).set_shader_parameter("sea", 1.0)
	for m: Array in [] if Materials.simple() else [[Vector2(-292, -14), Vector3(70, 5, 80)], [Vector2(20, 285), Vector3(120, 4, 50)], [Vector2(-30, 150), Vector3(90, 5, 70)], [Vector2(-150, 60), Vector3(110, 5, 70)]]:
		var mist := FogVolume.new()  # a little in low ground; it only shows on High
		mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		mist.size = m[1]
		var what := FogMaterial.new()
		what.density = .012
		what.edge_fade = .6
		mist.material = what
		mist.position = land.on(m[0]) + Vector3.UP * .8
		add_child(mist)


func menu_view(time: float) -> Transform3D:
	var a := time * .02 + 2.4
	var from := Vector3(sin(a) * 210, 62, cos(a) * 210)
	return Transform3D(Basis.IDENTITY, from).looking_at(Vector3(0, 12, 0))


## The place to go to after one of `STOPS`: [name, where, which way to look].
func stop(i: int) -> Array:
	var s: Array = STOPS[i % STOPS.size()]
	var to: Vector2 = s[2] - s[1]
	return [s[0], land.on(s[1]) + Vector3.UP * .1, atan2(-to.x, -to.y)]
