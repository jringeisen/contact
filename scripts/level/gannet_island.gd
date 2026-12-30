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
const TREE_NEAR := 70.0  ## metres to the middle of a square within which its trees have all their leaves
const TREES := 2600
const WADE := 14.0  ## metres off the coast where people are stopped, in water up to the hips

## Where N takes a player: [name, place, a place to look at]
const STOPS := [
	["Town", Vector2(-5, 40), Vector2(-5, -60)], ["Woods", Vector2(4, 128), Vector2(50, 170)], ["Harbor", Vector2(-5, 235), Vector2(20, 290)], ["Farm", Vector2(-205, 205), Vector2(-240, 235)],
	["Quarry", Vector2(-262, -20), Vector2(-310, -10)], ["Radar hill", Vector2(-112, -147), Vector2(60, 60)], ["Airfield", Vector2(35, -245), Vector2(20, -320)],
	["Fuel depot", Vector2(182, -128), Vector2(195, -90)], ["Lighthouse", Vector2(310, -44), Vector2(340, -50)], ["Holiday camp", Vector2(140, 122), Vector2(125, 80)]]

const ROOMS := "res://data/light/island_rooms.res"  ## the light in the houses
const WAYS := "res://models/island_ways.res"

var land: IslandGround
var cover: IslandCover  ## the ground of the part that has its new look
var air: IslandAir
var growth: Growth  ## and the plants there
var _woods: IslandWoods
var _finished: Array[IslandHouse] = []
var _walls: IslandWalls
var _rooms: RoomLight
var _shells := {}  ## square -> LevelBuilder for what is seen from any distance
var _details := {}  ## square -> LevelBuilder for small things
var _taken: Array[Rect2] = []  ## where buildings stand, so that no tree does
var houses := []  ## [where, width, depth, floors]
var windows := []  ## of the houses: [the floor below the middle of it, the way out]
var _plaster: Array[Material] = []


func _init() -> void:
	half = Vector2(IslandGround.HALF, IslandGround.HALF)
	lid = 90.0
	sky = 130.0
	circle = Vector3(120, 60, 90)
	haze = .002
	eye_reach = 1200.0
	measured = false
	worn = .9  # only what has its new look is told to Wear


## Before anything is drawn: a material has to know that there is light for the rooms. Where they are comes later.
func _surfaces() -> void:
	if ResourceLoader.exists(ROOMS):
		scanned.rooms = load(ROOMS).duplicate()
		_rooms = scanned.rooms


## The insides of the houses that have light of their own: [the middle of the ground floor, the size].
func rooms() -> Array:
	return _finished.map(func(h: IslandHouse) -> Array: return h.room())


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
	cover = IslandCover.new(land)
	growth = Growth.new(self, func(xf: Transform3D, trunk: Shape3D) -> void: _shell(Vector2(xf.origin.x, xf.origin.z)).shape("wood", xf, trunk))
	_woods = IslandWoods.new(self, cover, growth)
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
	_trees()
	if _rooms and not _rooms.use(rooms(), half.x):
		push_warning("The light in the island's houses is out of date: run tools/bake_light.py island")
	for h in _finished:
		if h.middle().distance_to(Vector2(-34, 62)) < 1.0:
			h.furnish()
	_walls.finish()
	_woods.build(houses)
	growth.finish()
	_paint_roads()
	growth.sow(land, look.get_shader_parameter("map"), cover)
	look.set_shader_parameter("cover", cover.texture)
	air = IslandAir.new(self, _woods)
	add_child(air)
	for all: Dictionary in [_shells, _details]:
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
	for i in 12:
		var at := Vector2(-11 + (i % 3) * 3, 60 + int(i / 3.0) * 3)
		var spot := Transform3D(Basis.IDENTITY, land.on(at) + Vector3.UP * .05)
		spawns[i % 2].append(spot)


## What is left of the broken line down the middle of the wider roads.
func _paint_roads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for r: Array in roads:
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
				var p := line[i] + way * on
				if fmod(gone + on, 6.0) < 2.5 and cover.area.grow(-IslandCover.SOFT).has_point(p):
					var side := way.orthogonal() * .055
					var end := p + way * by
					for q: Vector2 in [p - side, p + side, end + side, p - side, end + side, end - side]:
						st.add_vertex(land.on(q) + Vector3.UP * .012)
				on += .5
			gone += long
	var node := MeshInstance3D.new()
	node.name = "RoadPaint"
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 150.0
	node.add_to_group("overlay")
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/road_paint.gdshader")
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	node.material_override = m
	add_child(node)


## What the bare ground there is: "" where it is just dirt, and for whatever lies on top of it.
func ground_kind(at: Vector3) -> String:
	return "" if at.y > land.height(Vector2(at.x, at.z)) + .25 else cover.kind_at(at)


func brushes(at: Vector3) -> bool:
	return growth.brushes(at)


## Plants bend and birds fall silent.
func on_blast(at: Vector3, size: float) -> void:
	growth.blow(at, 7.0 * size)
	air.scare(at)


func _ground_look() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/island_ground.gdshader")
	m.set_shader_parameter("map", land.picture())
	m.set_shader_parameter("grass", load("res://textures/island/grass_colour.jpg"))
	m.set_shader_parameter("grass_bumps", load("res://textures/island/grass_normal.jpg"))
	for name: String in ["sand", "rock", "gravel", "asphalt"]:
		m.set_shader_parameter(name, load(Materials.SCANS % [name, "colour"]))
	m.set_shader_parameter("wear", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("across", half.x * 2)
	for name: String in ["needles", "mud"]:
		m.set_shader_parameter(name, load(Materials.SCANS % [name, "colour"]))
		m.set_shader_parameter(name + "_bumps", load(Materials.SCANS % [name, "normal"]))
	m.set_shader_parameter("damage", load("res://textures/wear/wear.png"))
	m.set_shader_parameter("asphalt_bumps", load(Materials.SCANS % ["asphalt", "normal"]))
	m.set_shader_parameter("area", Vector4(cover.area.position.x, cover.area.position.y, cover.area.size.x, cover.area.size.y))
	m.set_meta("average", Color(.115, .115, .055))  # for tools/bake_light.py
	m.set_meta("made_of", "sand")
	return m


# --- Squares ----------------------------------------------------------------

static func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


func _in(all: Dictionary, at: Vector2, reach: float) -> LevelBuilder:
	var key := _square(at)
	if not all.has(key):
		var made := LevelBuilder.new(self)
		made.reach = reach
		all[key] = made
	return all[key]


func _shell(at: Vector2) -> LevelBuilder:
	return _in(_shells, at, 0.0)


func _detail(at: Vector2) -> LevelBuilder:
	return _in(_details, at, DETAIL)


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
func _house(x: float, z: float, yaw: float, w: float, d: float, floors: int, mat: Material) -> void:
	var at := _spot(x, z, yaw)
	var here := Vector2(x, z)
	var shell := _shell(here)
	var inside := _detail(here)
	var finished: IslandHouse = null  # where the island has its new look
	if IslandCover.AREA.has_point(here):
		finished = IslandHouse.new(self, at, w, d, floors, _finished.size())
		_finished.append(finished)
		mat = finished.wall
	var boards: Material = finished.boards if finished else wood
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
		for o: Array in front:  # sills
			if o[2] > 0 and not finished:
				for s: float in [-1.0, 1.0]:
					_part(inside, concrete, on, Vector3((o[0] + o[1]) / 2 - h, o[2] - .04, s * (k + .08)), Vector3(1.4, .08, .32), false)
		var low := on.translated_local(Vector3(h * .3 + .5, 0, -k + .75))
		var tall := on.translated_local(Vector3(h * .3 + .35, 0, k - .7))
		if finished:
			finished.floor_done(on, f, high, front)
			finished.stand(low, Vector3(.7, .76, 1.1), true, f)
			finished.stand(tall, Vector3(.5, 1.9, 1.0), false, f)
		else:
			_part(inside, wood, low, Vector3(0, .38, 0), Vector3(.7, .76, 1.1))
			_part(inside, wood, tall, Vector3(0, .95, 0), Vector3(.5, 1.9, 1.0))
	for f in floors:
		var y := .1 + f * (high + .2)
		_find(at, [Vector3(-w * .12, y, d * .24), Vector3(w * .02, y, -d * .26), Vector3(w * .36, y, d * .02)])
	var eaves := floors * (high + .2) + .05
	_gable(shell, mat if finished else roof, at, Vector3(0, eaves, 0), Vector3(w + .7, d * .36, d + .8))
	if finished:
		finished.roofed(eaves, Vector3(w + .7, d * .36, d + .8))


## A roof with two slopes; its ridge runs along x.
func _gable(to: LevelBuilder, mat: Material, at: Transform3D, foot: Vector3, size: Vector3) -> void:
	var m := PrismMesh.new()
	m.size = Vector3(size.z, size.y, size.x)
	var xf := at * Transform3D(Basis(Vector3.UP, PI / 2), foot + Vector3.UP * size.y / 2)
	to.mesh(mat, m, xf)
	to.shape("hard", xf, m.create_convex_shape())


## A large shed with a wide door at each end, open inside.
func _shed(x: float, z: float, yaw: float, w: float, d: float, high: float, mat: Material, door := 6.0) -> Transform3D:
	var at := _spot(x, z, yaw)
	var shell := _shell(Vector2(x, z))
	_take(Vector2(x, z), Vector2(w, d))
	var h := w / 2
	var k := d / 2
	_part(shell, concrete, at, Vector3(0, -.47, 0), Vector3(w + .4, 1.0, d + .4))
	for s: float in [-1.0, 1.0]:
		_side(shell, mat, at, Vector3(s * h, 0, -k), Vector3(s * h, 0, k), high, [[k - door / 2, k + door / 2, 0.0, minf(high - .8, 5.0)]])
		_side(shell, mat, at, Vector3(-h, 0, s * k), Vector3(h, 0, s * k), high, [[w * .25 - .6, w * .25 + .6, 0.0, 2.2], [w * .6, w * .9, high - 1.6, high - .7]])
	_gable(shell, roof, at, Vector3(0, high, 0), Vector3(w + .8, d * .22, d + .8))
	for s: float in [-1.0, 1.0]:
		_find(at, [Vector3(s * w * .36, .1, -d * .3), Vector3(s * w * .3, .1, d * .32)])
	var n := int(w / 6)
	for i in n:
		_part(_detail(Vector2(x, z)), steel, at, Vector3(-h + (i + .5) * w / n, high - .2, 0), Vector3(.25, .4, d), false)
	return at


## A shipping container, closed.
func _box_car(x: float, z: float, yaw: float, up: int, color: Color) -> void:
	var at := _spot(x, z, yaw)
	_take(Vector2(x, z), Vector2(6, 2.5))
	_part(_shell(Vector2(x, z)), Materials.get_material("paint", color, 2.0), at, Vector3(0, 1.3 + up * 2.6, 0), Vector3(6.06, 2.58, 2.44))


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
			_house(p.x, p.y, row[1], 9.5 if two else 8.5, 7.5, 2 if two else 1, _plaster[n % 3] if n % 4 else brick)
			n += 1
	# The church, with a tower that shows from most of the island.
	var at := _shed(-28, 22, 0, 16, 8.5, 6.5, _plaster[0], 2.4)
	var bells := at.translated_local(Vector3(-10.6, 0, 0))
	var by := _shell(Vector2(-28, 22))
	_part(by, _plaster[0], bells, Vector3(0, 6.75, 0), Vector3(4.6, 14.5, 4.6))
	for c: Vector2 in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		_part(by, _plaster[0], bells, Vector3(c.x, 15.5, c.y), Vector3(.6, 3, .6))
	_part(by, roof, bells, Vector3(0, 17.5, 0), Vector3(5.2, 1.0, 5.2))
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
	_shed(-30, 262, 0, 26, 15, 7, Materials.get_material("paint", GREY, 3.0))
	_shed(40, 252, .06, 26, 15, 7, Materials.get_material("paint", BLUE, 3.0))
	_shed(52, 278, .06, 20, 12, 6, brick, 4.0)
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
		var end := Vector3(1, 18.8, 2.2)
		_ladder(at, end, Vector3.RIGHT)
		_find(at, [Vector3(0, 18.85, 12)])
		_rails(at, [Vector3(.95, 18.8, -12.9), Vector3(.95, 18.8, 20.9), Vector3(-.95, 18.8, 20.9), Vector3(-.95, 18.8, -12.9)], [end - Vector3(.05, 0, 0)])
	_part(_shell(Vector2(10, 330)), concrete, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), Vector3(10, -.4, 322), Vector3(5, 3.2, 44))


## Whether a place is some way from all that has been built so far.
func _apart(p: Vector2, _gap: float) -> bool:
	return _free(p, 1.5)


func _farm() -> void:
	_shed(-236, 236, .3, 22, 12, 5.5, Materials.get_material("wood", Color(.62, .30, .24), .9), 4.5)
	_shed(-210, 246, .3, 16, 9, 4.5, wood, 4.0)
	_house(-226, 200, .3, 10, 7.5, 2, brick)
	_lookout(-250, 214, 2.6, 11, steel, Vector3.RIGHT)
	_lookout(-257, 220, 2.6, 11, steel, Vector3.BACK)
	_crates(-218, 224, 6)
	for i in 14:  # hay
		var p := Vector2(-190 + (i % 5) * 12, 246 + int(i / 5.0) * 13)
		if land.shore(p) > 12 and _free(p, 3):
			_take(p, Vector2.ONE)
			_shell(p).cylinder(Materials.get_material("fabric", Color(.72, .60, .32)), Transform3D(Basis(Vector3.UP, i * .7) * Basis(Vector3.RIGHT, PI / 2), land.on(p) + Vector3.UP * .7), .75, 1.3, true, 14)


func _quarry() -> void:
	_shed(-300, 12, 1.2, 14, 9, 6, Materials.get_material("paint", SAND, 3.0), 4.0)
	var at := _spot(-306, -20, .4)
	var here := Vector2(-306, -20)
	_take(here, Vector2(12, 8))
	_part(_shell(here), rust, at, Vector3(0, 4.5, 0), Vector3(5, 3.5, 4))
	for c: Vector2 in [Vector2(-2, -1.6), Vector2(2, -1.6), Vector2(-2, 1.6), Vector2(2, 1.6)]:
		_part(_shell(here), steel, at, Vector3(c.x, 1.3, c.y), Vector3(.4, 3, .4))
	_shell(here).ramp(rust, at * Vector3(14, .1, 0), at * Vector3(2, 6, 0), 1.2, .4)
	for i in 9:
		var p := Vector2(-292, -14) + Vector2.from_angle(i * 2.4) * _rng.randf_range(12, 30)
		if _free(p, 2.0):
			_boulder(p, _rng.randf_range(1.2, 2.6))


func _radar() -> void:
	_house(-137, -156, .4, 9, 7, 1, dark_concrete)
	_tower(-128, -158, 2.2, 10, concrete)
	var tower := _spot(-128, -158, 0)
	_shell(Vector2(-128, -158)).cylinder(steel, tower.translated_local(Vector3.UP * 10.6), 1.4, 1.4)
	_part(_shell(Vector2(-128, -158)), concrete, tower, Vector3(0, 9.8, 0), Vector3(11, .4, 11))
	_ladder(tower, Vector3(1.5, 10, 5.5), Vector3.BACK)
	_find(tower, [Vector3(-4.2, 10.05, 4.2), Vector3(4.2, 10.05, -4.2)])
	_rails(tower, _round(5.4, 10), [Vector3(1.5, 10, 5.4)])
	var ball := SphereMesh.new()
	ball.radius = 4.6
	ball.height = 9.2
	ball.radial_segments = 20
	ball.rings = 10
	var up := Transform3D(Basis.IDENTITY, land.on(Vector2(-128, -158)) + Vector3.UP * 15)
	_shell(Vector2(-128, -158)).mesh(_plaster[0], ball, up)
	var round := SphereShape3D.new()
	round.radius = 4.6
	_shell(Vector2(-128, -158)).shape("hard", up, round)
	_box_car(-116, -160, .3, 0, GREEN)
	_crates(-130, -143, 5)


func _airfield() -> void:
	_shed(-22, -262, 0, 30, 22, 9, Materials.get_material("paint", Color(.48, .52, .48), 3.0), 14.0)
	_shed(84, -262, 0, 30, 22, 9, Materials.get_material("paint", Color(.48, .52, .48), 3.0), 14.0)
	_house(12, -258, 0, 8, 7, 2, _plaster[2])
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
	for z: float in [-104.0, -88.6]:
		for y: float in [1.4, 1.9]:
			_part(_shell(Vector2(193, z)), rust, _spot(193, z, 0), Vector3(0, y, 0), Vector3(48, .3, .3))
		for i in 7:
			_part(_detail(Vector2(193, z)), steel, _spot(193, z, 0), Vector3(-22 + i * 7.3, .9, 0), Vector3(.2, 2, .8))
	_house(160, -104, 0, 7, 6, 1, brick)
	_box_car(214, -112, .4, 0, ORANGE)


func _lighthouse() -> void:
	_tower(338, -52, 3.4, 21, _plaster[0], 24)
	_tower(338, -52, 2.2, 25, glass, 12)
	_part(_shell(Vector2(338, -52)), dark_paint, _spot(338, -52, 0), Vector3(0, 25.3, 0), Vector3(5.4, .7, 5.4))
	_part(_shell(Vector2(338, -52)), Materials.get_material("paint", RED, 2.0), _spot(338, -52, 0), Vector3(0, 21, 0), Vector3(8, .5, 8))
	_ladder(_spot(338, -52, 0), Vector3(-4, 21.25, 0), Vector3.LEFT)
	_find(_spot(338, -52, 0), [Vector3(0, 21.3, 3.0), Vector3(0, 21.3, -3.0)])
	_rails(_spot(338, -52, 0), _round(3.9, 21.25), [Vector3(-3.9, 21.25, 0)])
	_house(326, -34, .5, 8, 6.5, 1, _plaster[0])


func _camp() -> void:
	for i in 10:
		var a := TAU * i / 10 + .3
		var p := Vector2(132, 98) + Vector2(cos(a) * 34, sin(a) * 30)
		if _free(p, 5.5):
			_house(p.x, p.y, -a + PI / 2, 6.5, 6, 1, wood)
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
	for f: Array in [[Vector2(-170, 80), .2, 5, 3], [Vector2(-110, 130), -.1, 4, 3], [Vector2(85, 145), .3, 3, 2], [Vector2(70, -90), .1, 4, 3], [Vector2(-90, -70), -.3, 4, 2],
			[Vector2(180, 20), .15, 3, 3], [Vector2(-180, -100), .4, 3, 2], [Vector2(60, 95), 0, 3, 2], [Vector2(130, -160), .2, 3, 1], [Vector2(-280, 120), .1, 2, 3]]:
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
	if _rng.randf() < .16 or IslandGround.from_places(middle) < 1.25 or land.shore(middle) < 25 or not _free(middle, 3.5):
		return
	var a := land.on(from)
	var c := land.on(to)
	var way := (c - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var on := Transform3D(Basis(way, side.cross(way), side), (a + c) / 2 + Vector3.UP * .4)
	if IslandCover.AREA.has_point(middle):
		_walls.stones(on)
		_shell(middle).solid("hard", on, Vector3(4.05, 1.3, .5))
	else:
		_shell(middle).box(rock, on, Vector3(4.05, 1.3, .5))


func _boulders() -> void:
	var n := 0
	while n < 190:
		n += 1
		var p := Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
		if land.shore(p) > 6 and IslandGround.from_places(p) > 1.05 and _free(p, 2.5):
			_boulder(p, _rng.randf_range(.8, 2.4))


## A ball pushed out of shape.
func _boulder(at: Vector2, r: float) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 9
	ball.rings = 5
	var shape_ := Vector3(_rng.randf_range(.8, 1.3), _rng.randf_range(.6, .95), _rng.randf_range(.8, 1.2)) * r
	var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-.3, .3)) * Basis.from_scale(shape_), land.on(at) + Vector3.UP * r * .25)
	_take(at, Vector2.ONE * r)
	if IslandCover.AREA.has_point(at):
		_walls.rock(at, r, xf)
		return
	_shell(at).mesh(rock, ball, xf)
	var points := PackedVector3Array()
	for p: Vector3 in ball.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		points.append(xf.basis * p)
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	_shell(at).shape("dirt", Transform3D(Basis.IDENTITY, xf.origin), hull)


func _trees() -> void:
	var woods := FastNoiseLite.new()
	woods.seed = 21
	woods.frequency = 1.0 / 70
	var squares := {}
	var tries := 0
	var count := 0
	while count < TREES and tries < TREES * 12:
		tries += 1
		var p := Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
		if woods.get_noise_2dv(p) * 1.6 + .30 < _rng.randf() or land.shore(p) < 16 or land.normal(p).y < .82 or IslandGround.from_places(p) < 1.02 or not _free(p, 3.0):
			continue
		var key := _square(p)
		var s := _rng.randf_range(.75, 1.35)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(.9, 1.15), s)), land.on(p) - Vector3.UP * .15)
		count += 1
		if IslandWoods.has(p):
			_woods.keep(xf)
			continue
		if not squares.has(key):
			squares[key] = []
		squares[key].append(xf)
		var trunk := CylinderShape3D.new()
		trunk.radius = .2 * s
		trunk.height = 4.0
		_shell(p).shape("wood", Transform3D(Basis.IDENTITY, land.on(p) + Vector3.UP * 1.9), trunk)
	var near := _tree(70, 1.5, 6)
	var far := _tree(12, 3.1, 3)
	for key: Vector2i in squares:
		for kind: Array in [[near, 0.0, TREE_NEAR, true], [far, TREE_NEAR, 0.0, false]]:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = kind[0]
			many.instance_count = squares[key].size()
			for i in squares[key].size():
				many.set_instance_transform(i, squares[key][i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			node.visibility_range_begin = kind[1]
			node.visibility_range_end = kind[2]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.set_meta("prop", "tree")
			node.name = "Trees"
			add_child(node)


## A tree about 7 m tall: a trunk, and `cards` flat sprays of leaves spread over a round crown.
func _tree(cards: int, wide: float, sides: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(.24, .19, .15)
	bark.roughness = 1.0
	var stem := CylinderMesh.new()
	stem.top_radius = .07
	stem.bottom_radius = .24
	stem.height = 5.2
	stem.radial_segments = sides
	stem.rings = 1
	stem.cap_top = false
	stem.cap_bottom = false
	var st := SurfaceTool.new()
	st.append_from(stem, 0, Transform3D(Basis.IDENTITY, Vector3.UP * 2.6))
	st.set_material(bark)
	var mesh := st.commit()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle := Vector3(0, 4.7, 0)
	for i in cards:
		# Evenly over a ball, some of them further in.
		var y := 1.0 - 2.0 * (i + .5) / cards
		var a := i * 2.39996
		var out := Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y))
		var at := middle + out * Vector3(1.75, 2.0, 1.75) * rng.randf_range(.55, 1.0)
		var turn := Basis.looking_at(out + Vector3(rng.randf_range(-.6, .6), rng.randf_range(-.6, .6), rng.randf_range(-.6, .6)), Vector3(.13, 1, .07).normalized())
		turn = turn * Basis(Vector3.BACK, rng.randf() * TAU)
		var shade := remap(y, -1, 1, .5, 1.1) * lerpf(.7, 1.0, (at - middle).length() / 2.0)
		for c: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var p := at + turn * Vector3((c[0] - .5) * wide, (c[1] - .5) * wide, 0)
			st.set_normal(((p - middle) + Vector3.UP * .6).normalized())
			st.set_color(Color(shade, shade, shade))
			st.set_uv(Vector2(c[0], c[1]))
			st.add_vertex(p)
	st.index()
	var leaves := ShaderMaterial.new()
	leaves.shader = preload("res://scripts/view/leaves.gdshader")
	leaves.set_shader_parameter("spray", load("res://textures/island/leaves.png"))
	leaves.set_shader_parameter("sway", 1.0 if sides > 3 else 0.0)
	st.set_material(leaves)
	return st.commit(mesh)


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
	_photo_sky(48, 1.0, .12)
	(environment.sky.sky_material as ShaderMaterial).set_shader_parameter("sea", 1.0)


func menu_view(time: float) -> Transform3D:
	var a := time * .02 + 2.4
	var from := Vector3(sin(a) * 210, 62, cos(a) * 210)
	return Transform3D(Basis.IDENTITY, from).looking_at(Vector3(0, 12, 0))


## The place to go to after one of `STOPS`: [name, where, which way to look].
func stop(i: int) -> Array:
	var s: Array = STOPS[i % STOPS.size()]
	var to: Vector2 = s[2] - s[1]
	return [s[0], land.on(s[1]) + Vector3.UP * .1, atan2(-to.x, -to.y)]
