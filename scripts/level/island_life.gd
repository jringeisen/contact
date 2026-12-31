class_name IslandLife
extends RefCounted
## What the people of Gannet Island left standing: power lines, street lamps, signs, parked cars, boats, nets and crab
## pots, laundry, gravestones, flags. Everything here that looks solid is, and is laid out by its own seed, so that
## nothing else moves when something is added. What moves is handed to `IslandMotion`.

const POLE := 7.6
const SPAN := 31.0  ## metres between two power poles
const LAMPS := 23.0
const WOODEN := Color(.42, .37, .31)
const CAR_PAINT := [Color(.72, .74, .72), Color(.42, .55, .62), Color(.70, .50, .40), Color(.52, .60, .48)]

## [what it says, where, which way it is read from in degrees]. All names are made up.
const BOARDS := [
	["GANNET TOWN", Vector2(6.8, 74), 0.0], ["GANNET TOWN", Vector2(-80, 11.4), -90.0], ["GANNET TOWN", Vector2(92, 1.4), 90.0],
	["SKERRY HARBOR", Vector2(-22, 238), 180.0], ["CORRIE FARM", Vector2(-184, 192), 135.0], ["HOLM QUARRY", Vector2(-250, -31), 90.0],
	["STACK HILL  RADAR", Vector2(-82, -160), 135.0], ["GANNET ISLAND AIRFIELD", Vector2(44, -231), 0.0], ["FUEL DEPOT", Vector2(166, -129), 160.0],
	["GANNET HEAD LIGHT", Vector2(276, -38), -90.0], ["MARRAM HOLIDAY CAMP", Vector2(158.5, 145), 10.0]]
const WARNINGS := [
	["DANGER\nLOOSE ROCK", Vector2(-268, -44), 60.0], ["NO SMOKING\nNO OPEN FIRE", Vector2(172, -112), 180.0], ["KEEP CLEAR\nAIRCRAFT", Vector2(60, -254), 0.0],
	["NO ENTRY\nRADAR SITE", Vector2(-119.5, -138.4), 60.0], ["CAUTION\nCRANES AT WORK", Vector2(-6, 250), 180.0], ["DANGER\nCLIFF EDGE", Vector2(352, -44), -90.0]]
const SHOPS := ["SKERRY STORES", "THE PUFFIN INN", "MARRAM BAKERY", "TOLLO & DAUGHTERS\nCHANDLERS", "ISLAND POST"]

var level: GannetIsland
var land: IslandGround
var motion: IslandMotion
var laid := []  ## [name, where, size] of each thing put down, for tests
var rng := RandomNumberGenerator.new()
var _pole_wood: Material
var _white: Material
var _ink: StandardMaterial3D
var _cloth: ShaderMaterial
var _wire: ShaderMaterial


func _init(on: GannetIsland) -> void:
	level = on
	land = on.land
	rng.seed = 404
	motion = IslandMotion.new(on)
	_pole_wood = Materials.get_material("wood", WOODEN)
	_white = Materials.get_material("paint", Color(.84, .84, .80), 2.0)
	_ink = StandardMaterial3D.new()
	_ink.albedo_color = Color(.07, .08, .09)
	_ink.roughness = .8
	_cloth = ShaderMaterial.new()
	_cloth.shader = preload("res://scripts/view/cloth.gdshader")
	_wire = ShaderMaterial.new()
	_wire.shader = preload("res://scripts/view/wire.gdshader")


func build() -> void:
	_power()
	_lamps()
	_signs()
	_town()
	_churchyard()
	_harbor()
	_boats()
	_farm()
	_quarry()
	_radar()
	_airfield()
	_fuel()
	_lighthouse()
	_camp()
	_parked()
	for h: Array in level.houses:
		motion.shutters.append(h[0] * Vector3(h[1] * .32, 1.7, h[2] / 2))
	level.add_child(motion)


# --- Helpers ----------------------------------------------------------------

func _spot(p: Vector2, yaw := 0.0) -> Transform3D:
	return level._spot(p.x, p.y, deg_to_rad(yaw))


func _near(p: Vector2) -> LevelBuilder:
	return level._detail(p)


## Stands a thing there. With a `kind` of surface it is solid, and trees keep off it.
func _put(name: String, p: Vector2, yaw := 0.0, kind := "", up := 0.0, tilt := 0.0) -> Transform3D:
	var at := _spot(p, yaw).translated_local(Vector3.UP * up)
	if tilt:
		at *= Transform3D(Basis(Vector3.RIGHT, tilt), Vector3.ZERO)
	level.props.put(name, at)
	laid.append([name, at, Props.size(name)])
	if kind:
		var size := Props.size(name)
		_near(p).solid(kind, at.translated_local(Vector3.UP * size.y / 2), size * Vector3(.94, 1, .94))
		level._take(p, Vector2(size.x, size.z) * .5)
	return at


func _post(p: Vector2, r: float, high: float, mat: Material, kind := "wood") -> Vector3:
	var foot := land.on(p)
	var by := level._shell(p)
	by.cylinder(mat, Transform3D(Basis.IDENTITY, foot + Vector3.UP * (high / 2 - .3)), r, high + .6, false, 8)
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = high
	by.shape(kind, Transform3D(Basis.IDENTITY, foot + Vector3.UP * high / 2), s)
	level._take(p, Vector2.ZERO)
	return foot


## Whether a thing `r` metres across finds room there, off the roads and paths and away from all that stands.
func _clear(p: Vector2, r: float, road := 1.0) -> bool:
	return level._free(p, r + road) and level.cover.path(p) > minf(3.9, r + .8) and land.shore(p) > 8.0


func _words(text: String, size: float, mat: Material, to: Node3D, at: Transform3D) -> void:
	var m := TextMesh.new()
	m.text = text
	m.font_size = 32
	m.pixel_size = size / 32.0
	m.depth = 0.0
	m.curve_step = 4.0
	m.line_spacing = -6.0
	var node := MeshInstance3D.new()
	node.mesh = m
	node.material_override = mat
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 75.0
	node.name = "Words"
	to.add_child(node)


# --- Along the roads --------------------------------------------------------

## Poles beside the main roads, with wires from each to the next, and a transformer where a place gets its power.
func _power() -> void:
	for run: Array in [[0, -1.0, 4.0, 340.0], [0, -1.0, 700.0, 1180.0], [1, -1.0, 8.0, 178.0], [1, -1.0, 322.0, 486.0], [2, 1.0, 14.0, 128.0], [2, 1.0, 310.0, 410.0]]:
		var road: Array = level.roads[run[0]]
		var line: PackedVector2Array = road[1]
		var gone := 0.0
		var due: float = run[2]
		var last := []
		var n := 0
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			while due <= gone + long and due < run[3]:
				var way := (line[i + 1] - line[i]).normalized()
				var p: Vector2 = line[i].lerp(line[i + 1], (due - gone) / maxf(long, .01)) + way.orthogonal() * run[1] * (road[0] + 1.7)
				due += SPAN
				if land.road(p) < 1.0 or not level._free(p, 1.0):
					continue  # a turning, or a house: the wires go over it
				last = _pole(p, way, last, n % 5 == 3)
				n += 1
			gone += long


## Returns the ends of its insulators, for the wires.
func _pole(p: Vector2, way: Vector2, last: Array, transformer: bool) -> Array:
	var foot := _post(p, .13, POLE, _pole_wood)
	var by := level._shell(p)
	var at := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), foot)
	by.box(_pole_wood, at.translated_local(Vector3(0, POLE - .5, .16)), Vector3(1.9, .12, .10), false)
	by.bar(level.steel, at * Vector3(0, POLE - 1.1, .16), at * Vector3(.6, POLE - .55, .16), .04)
	by.bar(level.steel, at * Vector3(0, POLE - 1.1, .16), at * Vector3(-.6, POLE - .55, .16), .04)
	var ends := []
	for x: float in [-.85, 0.0, .85]:
		var top := Vector3(x, POLE - .28, .16)
		by.box(_white, at.translated_local(top), Vector3(.09, .22, .09), false)
		ends.append(at * (top + Vector3.UP * .12))
	if transformer:
		_near(p).cylinder(Materials.get_material("paint", Color(.42, .46, .46), 2.0), at.translated_local(Vector3(0, POLE - 1.9, -.36)), .27, .85, false, 12)
		motion.hums.append(at * Vector3(0, POLE - 1.9, -.36))
	if last and last[0].distance_to(ends[0]) < SPAN * 2.2:
		_wires(last, ends)
	return ends


## Three lines that sag. The shader turns them to the eye and keeps them from flickering when they are far away.
func _wires(a: Array, c: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var from: Vector3 = a[k]
		var to: Vector3 = c[k]
		var sag := from.distance_to(to) * .028
		var way := (to - from).normalized()
		var n := 8
		for i in n:
			var pts := []
			for t: float in [float(i) / n, float(i + 1) / n]:
				var hang := 4.0 * t * (1.0 - t)
				pts.append([from.lerp(to, t) - Vector3.UP * hang * sag, hang])
			for q: Array in [[0, -1.0], [0, 1.0], [1, 1.0], [0, -1.0], [1, 1.0], [1, -1.0]]:
				st.set_normal(way)
				st.set_uv(Vector2(q[1], pts[q[0]][1]))
				st.add_vertex(pts[q[0]][0])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _wire
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 190.0
	node.extra_cull_margin = .5
	node.name = "Wires"
	level.add_child(node)


func _lamps() -> void:
	for road: Array in level.roads:
		var line: PackedVector2Array = road[1]
		var gone := 0.0
		var due := 9.0
		var side := -1.0 if road == level.roads[9] else 1.0  # on the inside of the street round the north of the town
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			while due <= gone + long:
				var way := (line[i + 1] - line[i]).normalized()
				var p: Vector2 = line[i].lerp(line[i + 1], (due - gone) / maxf(long, .01)) + way.orthogonal() * side * (road[0] + .55)
				due += LAMPS
				if road[0] > 4.0 or IslandGround.out_of(IslandGround.PLACES.Town, p) > 1.0 or land.road(p) < .4 or not _off_doors(p):
					continue
				var at := _spot(p, rad_to_deg(atan2(-way.y, way.x)))
				level.props.put("street_lamp", at)
				var s := CylinderShape3D.new()
				s.radius = .12
				s.height = 3.8
				level._shell(p).shape("metal", at.translated_local(Vector3.UP * 1.9), s)
			gone += long


## Whether a place is clear of every house and of the ways in and out of its doors.
func _off_doors(p: Vector2) -> bool:
	for h: Array in level.houses:
		var q: Vector3 = h[0].affine_inverse() * Vector3(p.x, h[0].origin.y, p.y)
		if absf(q.x) < h[1] / 2 + .8 and absf(q.z) < h[2] / 2 + .8 or absf(q.x) < 1.3 and absf(q.z) < h[2] / 2 + 5.0:
			return false
	return true


func _signs() -> void:
	var green := Materials.get_material("paint", Color(.12, .27, .22), 2.0)
	for s: Array in BOARDS:
		_board(s[0], s[1], s[2], green, _white, .26, 1.75)
	for s: Array in WARNINGS:
		_board(s[0], s[1], s[2], Materials.get_material("paint", Color(.80, .62, .12), 2.0), _ink, .15, 1.35)


## A sign on two posts, read from the side that `yaw` looks towards.
func _board(text: String, p: Vector2, yaw: float, back: Material, ink: Material, size: float, high: float) -> void:
	laid.append(["sign", _spot(p, yaw).translated_local(Vector3.UP * high), Vector3(2.4, .4, .1)])
	var lines := text.split("\n")
	var most := 0
	for l in lines:
		most = maxi(most, l.length())
	var wide := most * size * .68 + .3
	var tall := lines.size() * size * 1.25 + .2
	var at := _spot(p, yaw)
	for s: float in [-1.0, 1.0]:
		var q := at * Vector3(s * (wide / 2 - .15), 0, -.05)
		_post(Vector2(q.x, q.z), .045, high + tall / 2, level.steel, "metal")
	var by := _near(p)
	var face := at.translated_local(Vector3.UP * high)
	by.box(back, face, Vector3(wide, tall, .05))
	for y: float in [-1.0, 1.0]:
		by.box(ink, face.translated_local(Vector3(0, y * (tall / 2 - .035), .027)), Vector3(wide - .08, .025, .006), false)
	_words(text, size, ink, level, face.translated_local(Vector3(0, 0, .032)))


# --- The places -------------------------------------------------------------

func _town() -> void:
	var n := 0
	var shop := 0
	for k in level.houses.size():
		var h: Array = level.houses[k]
		var at: Transform3D = h[0]
		var here := Vector2(at.origin.x, at.origin.z)
		var town := IslandGround.out_of(IslandGround.PLACES.Town, here) < 1.1
		var style: String = level._finished[k]._style
		if style == "concrete":
			continue
		n += 1
		# Between the door and a window there is room for a bench or what was left at the door.
		var x: float = h[1] / 2 - h[1] * .18 - .6
		var strip := (x + .8) / 2 * (1.0 if n % 2 else -1.0)
		var out: float = h[2] / 2 + .42
		if n % 3 == 0 and h[1] > 8.0:
			_by_house(at, "bench", Vector3(strip, 0, out), 0.0, "wood")
		elif n % 3 == 1:
			_by_house(at, ["watering_can", "bucket", "boots", "basket"][n % 4], Vector3(strip, 0, out), rng.randf_range(-40, 40))
			_by_house(at, "pot", Vector3(strip + .5, 0, out - .1), rng.randf() * 360)
		else:
			_by_house(at, ["suitcase", "carton"][n % 2], Vector3(strip, 0, out + .5), rng.randf_range(-70, 70))  # left behind
		_letters(at * Vector3(-strip * 1.02, 0, h[2] / 2 + 2.3), rad_to_deg(at.basis.get_euler().y))
		if town:
			if n % 2:
				_by_house(at, "bin", Vector3(-h[1] / 2 - .5, 0, -h[2] / 2 + 1.25), 90.0, "metal")
			if n % 4 == 2:
				_by_house(at, "rubbish", Vector3(-h[1] / 2 - .6, 0, -h[2] / 2 + 2.6), rng.randf() * 360)
			if level._finished[k].use == "shop" and shop < SHOPS.size():
				_shop_sign(at, h, SHOPS[shop])
				shop += 1
	_laundry(Vector2(-27, -61), 6.0)
	_laundry(Vector2(26, 74), -8.0)
	_laundry(Vector2(76, 34), 80.0)
	for b: Array in [[Vector2(8.5, 9.6), 0.0], [Vector2(8.5, 27.5), 180.0], [Vector2(41, 10.5), 0.0]]:
		_put("bench", b[0], b[1], "wood")
	for i in 7:  # what the market sold last
		var p := Vector2(16 + (i % 3) * 7.5 + rng.randf_range(-1.4, 1.4), 17.1 + int(i / 3.0) * 7.0)
		if i < 6:
			_put(["fish_crate", "basket", "carton", "crate_small"][i % 4], p, rng.randf_range(-30, 30))
	_put("chalkboard", Vector2(13.2, 12.6), 20.0)
	_put("cart", Vector2(35.6, 25.0), 35.0, "wood")


func _by_house(at: Transform3D, name: String, on: Vector3, yaw: float, kind := "") -> void:
	var p := at * on
	_put(name, Vector2(p.x, p.z), yaw + rad_to_deg(at.basis.get_euler().y), kind)


## A letter box on a post, at the garden's edge.
func _letters(p: Vector3, yaw: float) -> void:
	var q := Vector2(p.x, p.z)
	if land.road(q) < .5:
		return
	var at := _spot(q, yaw)
	var by := _near(q)
	by.box(_pole_wood, at.translated_local(Vector3.UP * .5), Vector3(.07, 1.1, .07), false)
	var paint := Materials.get_material("paint", [Color(.55, .16, .12), Color(.16, .30, .40), Color(.80, .80, .76)][rng.randi() % 3], 2.0)
	by.box(paint, at.translated_local(Vector3(0, 1.16, 0)), Vector3(.22, .22, .42), false)
	by.box(level.dark_paint, at.translated_local(Vector3(0, 1.19, .212)), Vector3(.16, .025, .006), false)


## A sign that hangs from a bracket over the street, and swings.
func _shop_sign(at: Transform3D, h: Array, text: String) -> void:
	var on := at * Transform3D(Basis.IDENTITY, Vector3(1.35, 3.05, h[2] / 2 + .18))
	if h[3] < 2:
		on = on.translated_local(Vector3.UP * -.35)
	var by := _near(Vector2(on.origin.x, on.origin.z))
	by.bar(level.dark_paint, on.origin, on * Vector3(0, 0, 1.35), .05)
	by.bar(level.dark_paint, on * Vector3(0, .42, 0), on * Vector3(0, 0, .8), .03)
	var sign_ := Node3D.new()
	sign_.transform = on * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, -.05, .75))
	var made := LevelBuilder.new(sign_)
	made.reach = 110.0
	var lines := text.split("\n")
	var paint := Materials.get_material("paint", [Color(.14, .22, .32), Color(.34, .12, .10), Color(.16, .28, .20)][rng.randi() % 3], 2.0, 0.0, false)
	made.box(paint, Transform3D(Basis.IDENTITY, Vector3(0, -.45, 0)), Vector3(1.05, .62, .045), false)
	for x: float in [-.42, .42]:
		made.box(level.dark_paint, Transform3D(Basis.IDENTITY, Vector3(x, -.07, 0)), Vector3(.02, .16, .02), false)
	made.finish()
	var size := minf(.16, 1.45 / maxf(lines[0].length(), lines[-1].length()))
	for s: float in [0.0, PI]:
		_words(text, size, _white, sign_, Transform3D(Basis(Vector3.UP, s), Vector3(0, -.45, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, .026)))
	motion.swing(sign_, .20)


## A line between two posts, with the washing still on it. It can be seen past, but where cloth hangs bots can't see through.
func _laundry(p: Vector2, yaw: float) -> void:
	var at := _spot(p, yaw)
	var ends := []
	for s: float in [-1.0, 1.0]:
		var q := at * Vector3(s * 3.4, 0, 0)
		var foot := _post(Vector2(q.x, q.z), .06, 2.15, _pole_wood)
		ends.append(foot + Vector3.UP * 2.1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := .7
	var way: Vector3 = (ends[1] - ends[0]).normalized()
	var long: float = ends[0].distance_to(ends[1])
	while x < long - .9:
		var wide := rng.randf_range(.45, .95)
		var tall := rng.randf_range(.55, .95)
		var tint: Color = [Color(.80, .79, .74), Color(.42, .52, .60), Color(.62, .34, .28), Color(.74, .68, .52), Color(.36, .42, .36)][rng.randi() % 5]
		var from: Vector3 = ends[0] + way * x - Vector3.UP * (.12 + .10 * sin(x / long * PI))
		_sheet(st, from, way * wide, tall, tint)
		level.growth.hide_behind(from + way * wide / 2 - Vector3.UP * tall / 2, Basis(way, Vector3.UP, way.cross(Vector3.UP)), Vector3(wide, tall, .12))
		x += wide + rng.randf_range(.12, .7)
	_hang(st, at.origin, 90.0)
	_line(ends[0], ends[1], .10)


func _line(from: Vector3, to: Vector3, sag: float) -> void:
	var by := _near(Vector2(from.x, from.z))
	var last := from
	for i in range(1, 7):
		var t := i / 6.0
		var on := from.lerp(to, t) - Vector3.UP * sag * 4 * t * (1 - t)
		by.bar(level.dark_paint, last, on, .012)
		last = on


## Cloth that hangs by its upper edge.
func _sheet(st: SurfaceTool, from: Vector3, along: Vector3, tall: float, tint: Color) -> void:
	var c := Materials.vertex(tint)
	c.a = 0.0
	for i in 3:
		for j in 3:
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u := (i + q.x) / 3.0
				var v := (j + q.y) / 3.0
				st.set_color(c)
				st.set_uv(Vector2(u, v * tall))
				st.set_uv2(Vector2.ZERO)
				st.set_normal(along.cross(Vector3.UP).normalized())
				st.add_vertex(from + along * u - Vector3.UP * v * tall)


## Cloth on a pole, which the shader lays out downwind. `round_` makes it a windsock.
func _flag(top: Vector3, long: float, tall: float, tints: Array, round_ := 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var ny := 10 if round_ else 3 * tints.size()
	for i in nx:
		for j in ny:
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u := (i + q.x) / nx
				var v := (j + q.y) / ny
				var c := Materials.vertex(tints[int(i / 2.0) % tints.size()] if round_ else tints[int(j * tints.size() / float(ny))])
				c.a = 1.0
				st.set_color(c)
				st.set_uv(Vector2(u * long, v))
				st.set_normal(Vector3.UP)
				var r := round_ * lerpf(1.0, .5, u)
				st.set_uv2(Vector2(cos(v * TAU), sin(v * TAU)) * r)
				st.add_vertex(top - Vector3.UP * (0.0 if round_ else v * tall))
	_hang(st, top, 420.0, long)


func _hang(st: SurfaceTool, at: Vector3, reach: float, margin := .5) -> void:
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _cloth
	node.visibility_range_end = reach
	node.extra_cull_margin = margin
	node.name = "Cloth"
	level.add_child(node)
	node.set_meta("at", at)


func _churchyard() -> void:
	var stone := Materials.get_material("concrete", Color(.44, .45, .42), 1.3)
	for i in 15:
		var p := Vector2(-35.5 + (i % 8) * 2.1, 29.6 + int(i / 8.0) * 2.6) + Vector2(rng.randf_range(-.2, .2), rng.randf_range(-.2, .2))
		if land.road(p) < 1.2 or not _off_doors(p):
			continue
		var at := _spot(p, rng.randf_range(-7, 7)) * Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-.12, .08)) * Basis(Vector3.BACK, rng.randf_range(-.07, .07)), Vector3.ZERO)
		var high := rng.randf_range(.65, 1.0)
		var by := _near(p)
		by.box(stone, at.translated_local(Vector3.UP * (high / 2 - .1)), Vector3(.62, high + .2, .14))
		if i % 3 == 0:
			by.cylinder(stone, at * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.UP * high), .31, .138, false, 14)
		elif i % 3 == 1:
			by.box(stone, at.translated_local(Vector3.UP * (high + .06)), Vector3(.40, .12, .14), false)


func _harbor() -> void:
	# On the pier: bollards with rope round them, and tyres down its sides against the boats.
	var by := level._shell(Vector2(10, 330))
	for i in 5:
		for s: float in [-1.0, 1.0]:
			var at := Vector3(10 + s * 2.15, 1.2, 306 + i * 8.6)
			by.cylinder(level.dark_paint, Transform3D(Basis.IDENTITY, at + Vector3.UP * .2), .13, .42, true, 10)
			by.cylinder(level.dark_paint, Transform3D(Basis.IDENTITY, at + Vector3.UP * .42), .19, .07, false, 10)
			for k in 2:
				level.props.put("tyre", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(10 + s * 2.6, .32, 309 + i * 8.0 + k * 2.4)))
	for q: Array in [["fish_crate", Vector3(8.4, 1.2, 311), 12.0], ["fish_crate", Vector3(8.4, 1.46, 311), 4.0], ["fish_crate", Vector3(8.8, 1.2, 311.5), 70.0], ["lifebuoy", Vector3(11.9, 1.2, 327.2), 90.0],
			["bucket", Vector3(8.2, 1.2, 331), 0.0], ["crate_small", Vector3(11.6, 1.2, 339), 20.0], ["life_jacket", Vector3(9.2, 1.2, 340.5), 50.0]]:
		level.props.put(q[0], Transform3D(Basis(Vector3.UP, deg_to_rad(q[2])), q[1]))
	_coil(Vector3(8.5, 1.2, 317.5), .42)
	_coil(Vector3(11.4, 1.2, 334), .36)
	# On land: crab pots in stacks, nets in heaps, buoys, and lines to dry.
	for q: Array in [[Vector2(-44, 274), 8.0, 3, 2], [Vector2(-40.6, 275.5), 14.0, 2, 3], [Vector2(65, 268), -10.0, 3, 2], [Vector2(31, 294), 5.0, 2, 2]]:
		_pots(q[0], q[1], q[2], q[3])
	for q: Array in [[Vector2(-36, 276), 1.5, Color(.09, .20, .17)], [Vector2(62.5, 290), 1.8, Color(.30, .17, .09)], [Vector2(36, 296), 1.3, Color(.10, .17, .24)]]:
		_net(q[0], q[1], q[2])
	_put("barrels", Vector2(-48, 262), 80.0)
	_near(Vector2(-48, 262)).solid("metal", _spot(Vector2(-48, 262), 80.0).translated_local(Vector3.UP * .45), Vector3(4.0, .9, 2.6))
	_put("hand_truck", Vector2(24.4, 262), 30.0)
	_put("bench", Vector2(-10, 299), 0.0, "wood")
	_put("generator", Vector2(-13.4, 293), 90.0, "metal")
	_mast(Vector2(0, 299), 8.5, [Color(.12, .24, .40), Color(.86, .84, .76), Color(.12, .24, .40)])


func _coil(at: Vector3, r: float) -> void:
	var m := TorusMesh.new()
	m.inner_radius = r - .05
	m.outer_radius = r + .03
	m.rings = 16
	m.ring_segments = 6
	for i in 3:
		_near(Vector2(at.x, at.z)).mesh(Materials.get_material("fabric", Color(.62, .54, .38), .6), m, Transform3D(Basis.from_scale(Vector3.ONE * (1.0 - i * .1)), at + Vector3(.02 * i, .04 + i * .07, .015 * i)))


## Crab pots: frames of wood with netting drawn over them.
func _pots(p: Vector2, yaw: float, wide: int, high: int) -> void:
	var at := _spot(p, yaw)
	var by := _near(p)
	var net := Materials.get_material("fabric", Color(.17, .26, .25), .5)
	for i in wide:
		for j in high:
			var on := at * Transform3D(Basis(Vector3.UP, rng.randf_range(-.06, .06)), Vector3((i - (wide - 1) / 2.0) * .98, .04 + j * .52, rng.randf_range(-.05, .05)))
			by.box(_pole_wood, on.translated_local(Vector3.UP * .03), Vector3(.92, .05, .60), false)
			for x: float in [-.42, 0.0, .42]:  # hoops
				for k in 6:
					var a := PI * k / 6
					var c := PI * (k + 1) / 6
					by.bar(_pole_wood, on * Vector3(x, .05 + sin(a) * .42, cos(a) * .27), on * Vector3(x, .05 + sin(c) * .42, cos(c) * .27), .028)
			for k in 7:  # the netting: strings along it
				var a := PI * (k + .5) / 7
				by.bar(net, on * Vector3(-.43, .05 + sin(a) * .425, cos(a) * .272), on * Vector3(.43, .05 + sin(a) * .425, cos(a) * .272), .014)
			for k in 5:
				var x := -.34 + k * .17
				by.bar(net, on * Vector3(x, .08, .27), on * Vector3(x, .45, .10), .012)
				by.bar(net, on * Vector3(x, .08, -.27), on * Vector3(x, .45, -.10), .012)
	var size := Vector3(wide * .98, high * .52, .62)
	by.solid("wood", at.translated_local(Vector3.UP * size.y / 2), size)
	level._take(p, Vector2(size.x, size.z) * .5)


## A heap of fishing net with floats in it. Low enough to walk over.
func _net(p: Vector2, r: float, tint: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = int(p.x * 10)
	noise.frequency = 1.3
	var top := func(i: int, j: int) -> Vector3:
		var a := TAU * i / 30
		var d := float(j) / 5
		var q := Vector2.from_angle(a) * r * d * (1.0 + .25 * noise.get_noise_1d(i % 30 * 5.0))
		return Vector3(q.x, (1.0 - d * d) * .36 + noise.get_noise_2d(q.x * 3.0, q.y * 3.0) * .34 * (1.0 - d * .7) - .03 * d, q.y)
	for i in 30:
		for j in 5:
			var quad := [top.call(i, j), top.call(i + 1, j), top.call(i + 1, j + 1), top.call(i, j + 1)]
			for k: int in [0, 2, 1, 0, 3, 2]:  # clockwise from above
				st.add_vertex(quad[k])
	st.index()
	st.generate_normals()
	st.deindex()
	var at := _spot(p, 0)
	var by := _near(p)
	by.mesh(Materials.get_material("fabric", tint, .45), st.commit(), at)
	var ball := SphereMesh.new()
	ball.radius = .10
	ball.height = .20
	ball.radial_segments = 10
	ball.rings = 5
	for i in 9:
		var q: Vector3 = top.call(rng.randi() % 30, rng.randi_range(1, 4))
		by.mesh(Materials.get_material("paint", [Color(.78, .32, .10), Color(.82, .78, .66)][i % 2], 2.0), ball, at.translated_local(q + Vector3.UP * .04))


## A flagpole. Its rope knocks against it in the wind (see IslandAir).
func _mast(p: Vector2, high: float, tints: Array, long := 1.9, tall := 1.15) -> void:
	var foot := _post(p, .055, high, _white, "metal")
	_flag(foot + Vector3.UP * (high - .12) , long, tall, tints)
	motion.masts.append(foot + Vector3.UP * high * .7)


# --- Boats --------------------------------------------------------------------

func _boats() -> void:
	motion.float_(_boat(7.6, 2.6, Color(.15, .30, .42), true), Vector3(5.7, 0, 334), 4.0, 2.6)
	motion.float_(_boat(6.4, 2.3, Color(.55, .18, .13), true), Vector3(14.2, 0, 338), 183.0, 2.3)
	motion.float_(_boat(3.6, 1.5, Color(.80, .78, .70), false), Vector3(13.7, 0, 329.5), 8.0, 1.5)
	for b: Array in [[Vector3(5.7, 0, 334), 4.0, Vector3(2.3, 1.3, 6.8)], [Vector3(14.2, 0, 338), 183.0, Vector3(2.0, 1.2, 5.7)], [Vector3(13.7, 0, 329.5), 8.0, Vector3(1.3, .8, 3.2)]]:
		_near(Vector2(b[0].x, b[0].z)).solid("wood", Transform3D(Basis(Vector3.UP, deg_to_rad(b[1])), b[0] + Vector3.UP * (.1 if b[2].x > 1.5 else .0)), b[2])
	for r: Array in [[Vector3(7.85, 1.45, 331.8), Vector3(6.4, .72, 331.2)], [Vector3(7.85, 1.45, 340.4), Vector3(6.4, .72, 337.0)], [Vector3(12.15, 1.45, 340.4), Vector3(13.3, .7, 339.8)], [Vector3(12.15, 1.45, 331.8), Vector3(13.2, .4, 330.6)]]:
		_line(r[0], r[1], .12)
	for b: Array in [[Vector2(-28, 300), 24.0], [Vector2(-242, 296), 130.0], [Vector2(262, 118), -60.0], [Vector2(-34, 297.5), 40.0]]:  # drawn up on a beach, keel up
		var node := _boat(3.6, 1.5, [Color(.20, .36, .34), Color(.74, .72, .64), Color(.44, .20, .14), Color(.24, .34, .46)][rng.randi() % 4], false)
		node.transform = _spot(b[0], b[1]) * Transform3D(Basis(Vector3.BACK, PI), Vector3.UP * .50)
		level.add_child(node)
		_near(b[0]).solid("wood", _spot(b[0], b[1]).translated_local(Vector3.UP * .36), Vector3(1.25, .72, 3.1))
		level._take(b[0], Vector2(1.5, 3))
	for b: Array in [[Vector3(-14, -.35, 352), .8], [Vector3(34, -.35, 356), .8], [Vector3(372, -.35, -20), .8]]:
		var node := Node3D.new()
		level.props.on(node, "buoy")
		motion.float_(node, b[0], 0.0, 1.1, 2.4)
		motion.bells.append(b[0])


## A boat of `long` by `wide` metres, its bow towards -z and the water at 0: clinker sides, a floor, and either a
## wheelhouse or thwarts and oars.
func _boat(long: float, wide: float, tint: Color, cabin: bool) -> Node3D:
	var node := Node3D.new()
	node.name = "Boat"
	var by := LevelBuilder.new(node)
	by.reach = 320.0
	var paint := Materials.get_material("paint", tint, 1.6, 0.0, false)
	var inside := Materials.get_material("wood", Color(.52, .44, .34), 2.0, 0.0, false)
	var white := Materials.get_material("peeling", Color(.84, .82, .75), 1.6, 0.0, false)
	var deep := .55 if cabin else .30
	var rise := .75 if cabin else .42
	const N := 12
	const M := 5
	var at := func(i: int, j: int, inner: float) -> Vector3:
		var t := float(i) / N  # 0 at the bow
		var half := wide / 2 * (1.0 - pow(1.0 - minf(t * 1.55, 1.0), 2.1)) * lerpf(1.0, .84, maxf(0.0, t - .65) / .35)
		var sheer := rise * (1.0 + .55 * pow(1.0 - t, 2.4) + .08 * t)
		var v := float(j) / M  # 0 at the rail
		var x := maxf(0.0, half * sqrt(1.0 - v * v * .98) - inner)
		var keel := -deep * (1.0 - pow(1.0 - minf(t * 2.2, 1.0), 2.0) * .8)
		return Vector3(x, lerpf(sheer, keel, v * v * .55 + v * .45) + inner * v, (t - .5) * long + inner * (1.0 - t))
	for part in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in N:
			for j in M:
				for s: float in [-1.0, 1.0]:
					var quad := [at.call(i, j, part * .06), at.call(i + 1, j, part * .06), at.call(i + 1, j + 1, part * .06), at.call(i, j + 1, part * .06)]
					for k: int in ([0, 2, 1, 0, 3, 2] if (s > 0) == (part == 0) else [0, 1, 2, 0, 2, 3]):
						st.add_vertex(quad[k] * Vector3(s, 1, 1))
		st.index()
		st.generate_normals()
		st.deindex()
		by.mesh(paint if part == 0 else inside, st.commit(), Transform3D.IDENTITY)
	for i in N:  # the rail along the top
		for s: float in [-1.0, 1.0]:
			var a: Vector3 = at.call(i, 0, .03) * Vector3(s, 1, 1)
			var c: Vector3 = at.call(i + 1, 0, .03) * Vector3(s, 1, 1)
			if a.distance_to(c) > .02:
				by.bar(white, a, c, .10)
	var stern: Vector3 = at.call(N, 0, 0.0)
	for s: float in [0.0, .06]:
		by.box(paint if s == 0.0 else inside, Transform3D(Basis.IDENTITY, Vector3(0, (stern.y - deep * .6) / 2, long / 2 - s)), Vector3(stern.x * 1.9, stern.y + deep * .6, .06), false)
	by.box(inside, Transform3D(Basis.IDENTITY, Vector3(0, .12 if cabin else -.05, long * .10)), Vector3(wide * (.60 if cabin else .46), .05, long * (.62 if cabin else .55)), false)
	if cabin:
		var w := wide * .56
		var z := -long * .06
		by.box(white, Transform3D(Basis.IDENTITY, Vector3(0, .75, z)), Vector3(w, 1.25, long * .24), false)
		by.box(level.dark_paint, Transform3D(Basis.IDENTITY, Vector3(0, 1.62, z)), Vector3(w - .06, .52, long * .24 - .06), false)
		for x: float in [-1.0, 0.0, 1.0]:
			for e: float in [-1.0, 1.0]:
				by.box(white, Transform3D(Basis.IDENTITY, Vector3(x * (w / 2 - .04), 1.62, z + e * (long * .12 - .04))), Vector3(.08, .54, .08), false)
		by.box(paint, Transform3D(Basis.IDENTITY, Vector3(0, 1.94, z - .08)), Vector3(w + .22, .08, long * .24 + .35), false)
		by.bar(white, Vector3(0, 1.95, z + .3), Vector3(0, 3.9, z + .3), .07)
		by.bar(white, Vector3(0, 3.0, z + .3), Vector3(0, 2.5, long * .42), .05)
		by.bar(level.dark_paint, Vector3(0, 3.85, z + .3), Vector3(0, rise * 1.5, -long * .48), .012)
		by.bar(level.dark_paint, Vector3(0, 3.85, z + .3), Vector3(0, rise * 1.05, long * .48), .012)
		by.cylinder(level.steel, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, .55, long * .22)), .17, .7, false, 12)  # a winch
		for q: Array in [["fish_crate", Vector3(-.45, .15, long * .36)], ["fish_crate", Vector3(-.05, .15, long * .37)], ["lifebuoy", Vector3(w / 2 + .06, .75, z)]]:
			level.props.on(node, q[0], Transform3D(Basis(Vector3.UP, PI / 2 if q[0] == "lifebuoy" else .1), q[1]))
	else:
		for z: float in [-.16, .10, .34]:
			by.box(inside, Transform3D(Basis.IDENTITY, Vector3(0, .20, long * z)), Vector3(wide * (.68 if z > -.1 else .56), .05, .24), false)
		for s: float in [-1.0, 1.0]:
			by.bar(white, Vector3(s * .22, .27, -long * .28), Vector3(s * .34, .27, long * .36), .045)
	by.finish()
	return node


# --- Inland and on the coast --------------------------------------------------

func _farm() -> void:
	_laundry(Vector2(-240, 200), 20.0)
	_put("cart", Vector2(-222.5, 214), 60.0, "wood")
	_put("picnic", Vector2(-214, 207), 15.0, "wood")
	for q: Array in [["bucket", Vector2(-227, 211), 0.0], ["watering_can", Vector2(-226.2, 211.4), 80.0], ["spade", Vector2(-245, 226.5), 0.0], ["jerrycan", Vector2(-219, 238), 40.0], ["tyre", Vector2(-218, 251), 0.0]]:
		_put(q[0], q[1], q[2])
	# A trough by the silos, with rain in it.
	var at := _spot(Vector2(-243, 208), 30.0)
	var by := _near(Vector2(-243, 208))
	for s: float in [-1.0, 1.0]:
		by.box(level.concrete, at.translated_local(Vector3(0, .28, s * .34)), Vector3(2.4, .62, .10), false)
		by.box(level.concrete, at.translated_local(Vector3(s * 1.15, .28, 0)), Vector3(.10, .62, .6), false)
	by.solid("hard", at.translated_local(Vector3(0, .28, 0)), Vector3(2.4, .62, .78))
	_water(at.translated_local(Vector3(0, .46, 0)), Vector2(2.2, .6), Color(.10, .13, .09))
	_mast(Vector2(-214, 198), 6.5, [Color(.20, .36, .24), Color(.82, .74, .42)], 1.4, .9)


func _quarry() -> void:
	for q: Array in [["barrier_striped", Vector2(-271, -22), 80.0, "metal"], ["barrier_striped", Vector2(-271.4, -7), 100.0, "metal"], ["cement", Vector2(-296, 3), 10.0, ""], ["cement", Vector2(-296.1, 3.1), 14.0, ""],
			["compressor", Vector2(-292, 6), 40.0, "metal"], ["cart", Vector2(-310, -4), 20.0, "wood"], ["spade", Vector2(-294, 1.6), 0.0, ""], ["drum", Vector2(-290, 17), 0.0, "metal"], ["drum_red", Vector2(-289.4, 17.5), 0.0, "metal"],
			["wheel_rim", Vector2(-291, 19), 20.0, ""], ["generator", Vector2(-312, -26), 10.0, "metal"]]:
		_put(q[0], q[1], q[2], q[3])
	for q: Vector2 in [Vector2(-318, -34), Vector2(-280, -40), Vector2(-322, 4)]:  # what was dug and never fetched
		var heap := CylinderMesh.new()
		heap.top_radius = .2
		heap.bottom_radius = rng.randf_range(2.6, 3.6)
		heap.height = heap.bottom_radius * .62
		heap.radial_segments = 13
		heap.rings = 1
		var at := _spot(q, rng.randf() * 90).translated_local(Vector3.UP * (heap.height / 2 - .2))
		level._shell(q).mesh(Materials.get_material("gravel", Color(.78, .77, .74), 2.0), heap, at)
		level._shell(q).shape("dirt", at, heap.create_convex_shape())
		level._take(q, Vector2(4, 4))


func _radar() -> void:
	for q: Array in [["generator", Vector2(-120, -152), 20.0, "metal"], ["crate_military", Vector2(-121.6, -142.4), 65.0, "wood"], ["crate_green", Vector2(-123, -141.6), 10.0, "wood"], ["drum", Vector2(-119, -154), 0.0, "metal"],
			["jerrycan", Vector2(-119.3, -151.2), 30.0, ""], ["barrier", Vector2(-111, -141.6), 40.0, "hard"], ["barrier", Vector2(-108.6, -151.2), 66.0, "hard"]]:
		_put(q[0], q[1], q[2], q[3])
	_mast(Vector2(-133, -148), 9.0, [Color(.13, .22, .36), Color(.84, .82, .76)])
	var last := _spot(Vector2(-120, -152)).origin + Vector3.UP * .05
	for i in range(1, 7):  # its cable, across the yard
		var p := Vector2(-120, -152).lerp(Vector2(-126.2, -156.4), i / 6.0) + Vector2(sin(i * 1.8), cos(i * 2.3)) * .22
		var on := land.on(p) + Vector3.UP * .03
		_near(p).bar(level.dark_paint, last, on, .04)
		last = on


func _airfield() -> void:
	var foot := _post(Vector2(104, -276), .06, 7.0, _white, "metal")
	_flag(foot + Vector3.UP * 6.8, 2.6, 0.0, [Color(.78, .30, .10), Color(.86, .84, .78)], .36)
	for i in 9:  # lamps beside the runway
		for s: float in [-1.0, 1.0]:
			var p := Vector2(-46 + i * 20.5, -292 + s * 9.3)
			if absf(p.x - 35) < 6 and s > 0:
				continue
			var at := _spot(p)
			_near(p).cylinder(level.dark_paint, at.translated_local(Vector3.UP * .10), .07, .22, false, 8)
			_near(p).cylinder(_white, at.translated_local(Vector3.UP * .25), .09, .10, false, 8)
	for q: Array in [["drum_blue", Vector2(-3.5, -270), 0.0, "metal"], ["drum_blue", Vector2(-3, -270.7), 0.0, "metal"], ["drum", Vector2(-3.8, -271), 0.0, "metal"], ["crate_military", Vector2(66, -266), 5.0, "wood"], ["crate_military", Vector2(66.4, -267), 14.0, "wood"],
			["crate_green", Vector2(65, -268.4), 50.0, "wood"], ["generator", Vector2(2, -276), 90.0, "metal"], ["hand_truck", Vector2(64.4, -270), 200.0, ""], ["suitcase", Vector2(17, -253), 30.0, ""], ["suitcase", Vector2(18, -252), 110.0, ""],
			["bench", Vector2(12, -250.4), 0.0, "wood"], ["fuse_box", Vector2(50, -268), 0.0, ""]]:
		_put(q[0], q[1], q[2], q[3])
	_mast(Vector2(20, -252), 8.0, [Color(.13, .22, .36), Color(.84, .82, .76)])


func _fuel() -> void:
	for q: Array in [["barrier_striped", Vector2(168, -109), 170.0, "metal"], ["drum_red", Vector2(165, -98), 0.0, "metal"], ["drum_red", Vector2(165.7, -98.2), 0.0, "metal"], ["drum_red", Vector2(165.3, -97.4), 0.0, "metal"], ["drum", Vector2(209, -106), 0.0, "metal"],
			["hand_truck", Vector2(166.6, -99.4), 120.0, ""], ["jerrycan", Vector2(164.4, -100), 0.0, ""], ["compressor", Vector2(204, -118), 10.0, "metal"]]:
		_put(q[0], q[1], q[2], q[3])
	for x: float in [185.5, 200.5]:  # valves on the pipes
		for z: float in [-104.0, -88.6]:
			var on := _spot(Vector2(x, z)).translated_local(Vector3(0, 1.9, .28))
			var wheel := TorusMesh.new()
			wheel.inner_radius = .15
			wheel.outer_radius = .19
			wheel.rings = 14
			wheel.ring_segments = 5
			_near(Vector2(x, z)).mesh(Materials.get_material("paint", Color(.62, .14, .10), 2.0), wheel, on * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.BACK * .08))
			_near(Vector2(x, z)).bar(level.steel, on * Vector3(0, 0, -.2), on * Vector3(0, 0, .1), .05)
			_near(Vector2(x, z)).bar(level.steel, on * Vector3(-.16, 0, .08), on * Vector3(.16, 0, .08), .025)


func _lighthouse() -> void:
	motion.lamp(_spot(Vector2(338, -52)).origin + Vector3.UP * 23.1)
	for q: Array in [["bench", Vector2(346, -46), -60.0, "wood"], ["bench", Vector2(330, -62), 170.0, "wood"], ["bucket", Vector2(333.6, -47.6), 0.0, ""], ["log_split", Vector2(321, -40), 20.0, ""], ["axe", Vector2(321.8, -39.3), 0.0, ""]]:
		_put(q[0], q[1], q[2], q[3])
	_mast(Vector2(331, -44), 9.0, [Color(.60, .16, .12), Color(.86, .84, .78), Color(.60, .16, .12)])


func _camp() -> void:
	# The pool, with what rain and years left in it.
	_water(_spot(Vector2(132, 98)).translated_local(Vector3.UP * .80), Vector2(12.6, 6.6), Color(.10, .22, .20))
	for q: Array in [[Vector2(121, 90), 20.0], [Vector2(143, 89.6), -30.0], [Vector2(121.4, 106.4), 100.0], [Vector2(145, 105), 10.0]]:
		_put("picnic", q[0], q[1], "wood")
	_put("lifebuoy", Vector2(138.86, 100.6), 90.0, "", 0.0, -.14)
	_put("bin", Vector2(151, 113), 20.0, "metal")
	_put("rubbish", Vector2(149.4, 113.4), 0.0)
	_laundry(Vector2(118, 82), 40.0)
	_mast(Vector2(141, 110), 8.0, [Color(.82, .66, .20), Color(.16, .40, .46)])
	# Swings, which still move when the wind blows.
	var at := _spot(Vector2(126, 114), 12.0)
	var red := Materials.get_material("paint", Color(.60, .20, .14), 2.0)
	var by := _near(Vector2(126, 114))
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			by.bar(red, at * Vector3(s * 2.0, 2.4, 0), at * Vector3(s * 2.25, -.1, z * .95), .07)
	by.bar(red, at * Vector3(-2.05, 2.4, 0), at * Vector3(2.05, 2.4, 0), .08)
	for x: float in [-.85, .85]:
		var node := Node3D.new()
		node.transform = at.translated_local(Vector3(x, 2.36, 0))
		var made := LevelBuilder.new(node)
		made.reach = 90.0
		for s: float in [-.22, .22]:
			made.bar(level.steel, Vector3(s, 0, 0), Vector3(s, -1.85, 0), .018)
		made.box(Materials.get_material("wood", WOODEN, 2.0, 0.0, false), Transform3D(Basis.IDENTITY, Vector3(0, -1.86, 0)), Vector3(.50, .04, .20), false)
		made.finish()
		motion.swing(node, .26, true)
	level._take(Vector2(126, 114), Vector2(4, 2))


func _water(at: Transform3D, size: Vector2, tint: Color) -> void:
	var node := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = size
	node.mesh = m
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	node.name = "Water"
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/view/pool.gdshader")
	mat.set_shader_parameter("ripples", load("res://textures/water_normal.png"))
	mat.set_shader_parameter("tint", tint)
	node.material_override = mat
	level.add_child(node)


## Cars that nobody came back for, off the road and out of the way.
func _parked() -> void:
	for q: Array in [["car", Vector2(-107, 15.5), 96.0], ["car", Vector2(39.6, 39.2), 88.0], ["car", Vector2(-62, 53), 12.0], ["car", Vector2(-42, 243.5), 74.0], ["car", Vector2(166, 121), 150.0], ["car", Vector2(24, -248), 5.0], ["car", Vector2(-207, 224), 105.0],
			["car", Vector2(166.5, -122), 60.0]]:
		if level._free(q[1], 1.1):
			_put(q[0], q[1], q[2], "metal")
		else:
			push_warning("No room to park at %s" % q[1])
