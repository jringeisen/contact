extends Level
## "Undertow": a street market under a highway, after the canal beside it burst its banks. 72 x 52
## metres, the same turned half round, so neither team has the better end.
##   Water: the middle and a corner on each side are 70 cm deep. The shortest way and the most
##     cover, but wading is slow and heard.
##   Dry: a terrace on each long side with a shop to go through, then a narrow boardwalk.
##   Roofs: stairs up to the fish hall at each end, a gangway to the shop's roof, and a footbridge
##     over the middle. Quick, and seen from all over.
## The highway keeps bombs and helicopters from whatever is under it.

const FLOOD := -.9  ## the drowned street; what is dry is at 0
const SURFACE := -.2
const ROOF := 3.4
const UNDER := 3.2  ## the underside of the roofs
const DECK := 11.0  ## and of the highway
const WET_LAYER := 1 << 9  ## what the water's own mirror leaves out
const TILT := .337  ## the highway's turn against the length of the level

var _plaster: Material
var _teal: Material
var _pale: Material
var _white: Material
var _tarp: Array
var _taken: Array[Rect2] = []  ## where something stands, so that bots are not sent into it


func _init() -> void:
	half = Vector2(36, 26)
	lid = 9.5
	low = FLOOD
	water = SURFACE
	walk_top = 5.0
	circle = Vector3(29, 23, 19)
	lane = 11.5
	points = [[Vector3(-15.5, 0, 16.4), 4.8], [Vector3(0, FLOOD, 0), 5.5], [Vector3(15.5, 0, -16.4), 4.8]]
	pools = [Rect2(-23.5, -11.5, 47, 23), Rect2(-23.5, 11.5, 18.5, 14.5), Rect2(5, -26, 18.5, 14.5)]


func _build() -> void:
	_rng.seed = 11  # the same on every computer
	_plaster = Materials.get_material("plaster", Color(.80, .80, .74), 3.4)
	_teal = Materials.get_material("paint", Color(.18, .36, .37), 2.0)
	_pale = Materials.get_material("concrete", Color(1.02, 1.0, .96), 3.2)
	_white = Materials.get_material("paint", Color(.74, .75, .72), 2.4)
	_tarp = [Materials.get_material("fabric", Color(.55, .16, .13), 1.6), Materials.get_material("fabric", Color(.16, .30, .46), 1.6),
			Materials.get_material("fabric", Color(.68, .52, .22), 1.6)]
	b.box(asphalt, _at(1, 0, FLOOD - .5, 0), Vector3(76, 1, 56))
	_highway()
	for s: float in [1.0, -1.0]:
		_dry_ground(s)
		_edges(s)
		_fish_hall(s)
		_shop(s)
		_landing(s)
		_street(s)
		_quay(s)
		_clutter(s)
	_footbridge()
	_barge()
	_surface()
	lookouts = [Vector3(0, ROOF, -5), Vector3(0, ROOF, 5), Vector3(-19.6, ROOF, -2), Vector3(19.6, ROOF, 2)]


## Somewhere on the map, or with `s` -1 the same place turned half round.
func _at(s: float, x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + (0.0 if s > 0 else PI)), Vector3(x * s, y, z * s))


## An upright box from x0 to x1, y0 to y1 and z0 to z1.
func _slab(s: float, mat: Material, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, collide := true) -> void:
	b.box(mat, _at(s, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3(x1 - x0, y1 - y0, z1 - z0), collide)


func _put(mat: Material, xf: Transform3D, x: float, y: float, z: float, size: Vector3, collide := true, turn := Vector3.ZERO) -> void:
	b.box(mat, xf * Transform3D(Basis.from_euler(turn), Vector3(x, y + size.y / 2, z)), size, collide)


func _wall(s: float, mat: Material, from: Vector3, to: Vector3, high: float, thick: float, holes := []) -> void:
	b.wall(mat, from * Vector3(s, 1, s), to * Vector3(s, 1, s), high, thick, holes)


func _keep(x0: float, x1: float, z0: float, z1: float) -> void:
	_taken.append(Rect2(x0, z0, x1 - x0, z1 - z0))


# --- Ground and water ---------------------------------------------------------------

func _dry_ground(s: float) -> void:
	_slab(s, asphalt, -38, -23.5, FLOOD, 0, -28, 28)
	_slab(s, dark_concrete, -23.5, 5, FLOOD, 0, -28, -11.5)
	_slab(s, dark_concrete, -23.5, -18, FLOOD, 0, -7, 6)
	b.casts = false
	# Kerb stones along the water.
	for k: Array in [[-23.7, -23.3, -11.5, -7], [-23.7, -23.3, 6, 26], [-23.5, 5.2, -11.7, -11.3], [4.8, 5.2, -26, -11.5], [-18.25, -17.85, -7, 6]]:
		_slab(s, _pale, k[0], k[1], -.3, .02, k[2], k[3], false)
	b.casts = true
	# Ways down into the water.
	_slip(s, Vector3(-23.5, 0, -9.3), Vector3(-19.7, FLOOD, -9.3), 2.6)
	_slip(s, Vector3(-23.5, 0, 9.0), Vector3(-19.7, FLOOD, 9.0), 2.8)
	_slip(s, Vector3(-18.0, 0, 0), Vector3(-14.2, FLOOD, 0), 3.0)
	_slip(s, Vector3(-8.0, 0, -11.5), Vector3(-8.0, FLOOD, -7.7), 3.0)
	_slip(s, Vector3(5.0, 0, -13.1), Vector3(8.8, FLOOD, -13.1), 2.2)


func _slip(s: float, from: Vector3, to: Vector3, wide: float) -> void:
	b.ramp(concrete, from * Vector3(s, 1, s), to * Vector3(s, 1, s), wide, .3)


func _surface() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://scripts/view/water.gdshader")
	look.set_shader_parameter("waves", load("res://textures/water_normal.png"))
	look.set_shader_parameter("blotches", load("res://textures/scanned/wear.png"))
	scanned.light(look)
	for r in pools:
		var sheet := PlaneMesh.new()
		sheet.size = r.size
		sheet.material = look
		var node := MeshInstance3D.new()
		node.mesh = sheet
		node.position = Vector3(r.get_center().x, SURFACE, r.get_center().y)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.layers = WET_LAYER
		node.add_to_group("overlay")  # bullet marks go to what is solid
		add_child(node)


# --- The highway ------------------------------------------------------------------------

func _highway() -> void:
	var along := Transform3D(Basis(Vector3.UP, -TILT), Vector3.ZERO)
	_put(_pale, along, 0, DECK, 0, Vector3(170, .5, 12.4))
	for z: float in [-4.4, 0.0, 4.4]:
		_put(dark_concrete, along, 0, DECK - .9, z, Vector3(170, .9, .9), false)
	for z: float in [-6.1, 6.1]:
		_put(_pale, along, 0, DECK + .5, z, Vector3(170, .95, .3), false)
		_put(dark_concrete, along, 0, DECK - .12, z, Vector3(170, .5, .26), false)
	for t: float in [-45.0, -17.0, 17.0, 45.0]:
		_put(concrete, along, t, FLOOD, 0, Vector3(1.7, DECK - FLOOD - 1.9, 2.3))
		_put(concrete, along, t, DECK - 1.9, 0, Vector3(1.9, 1.0, 10.6))
		if absf(t) < 30:
			var at := along * Vector3(t, 0, 0)
			_keep(at.x - 1.3, at.x + 1.3, at.z - 1.5, at.z + 1.5)
			# The mark that an earlier, higher flood left.
			_put(dark_concrete, along, t, FLOOD, 0, Vector3(1.72, 1.9, 2.32), false)
	b.casts = false
	for t in range(-60, 61, 12):  # joints in the deck
		_put(dark_paint, along, t, DECK - .012, 0, Vector3(.12, .02, 12.2), false)
	b.casts = true


# --- Edges ----------------------------------------------------------------------------------

## The north side and the west end.
func _edges(s: float) -> void:
	var names := ["TEA", "24H", "NOODLES", "HERBS", "RADIO", "GOLD", "FISH", "SILK", "PAWN", "RICE", "KEYS", "BAR"]
	var hues := [Color(1, .25, .18), Color(.25, .8, 1), Color(1, .7, .2), Color(.4, 1, .5), Color(1, .35, .7)]
	var coats := [_plaster, brick, _pale, concrete]
	for i in 12:
		var x := -33.0 + i * 6.0
		var n := i + (0 if s > 0 else 5)
		var tall: float = [8.0, 9.4, 7.6, 8.8, 10.2][n % 5]
		var foot := 0.0 if x < 5 else FLOOD
		var xf := _at(s, x, 0, -half.y)
		_put(coats[n % 4], xf, 0, -1, -.5, Vector3(6.0, tall + 1, 1.0))
		_put(dark_concrete, xf, 0, tall, -.4, Vector3(6.05, .25, 1.3), false)
		b.casts = false
		_put(dark_paint, xf, 0, foot, .01, Vector3(4.4, 2.75 - foot * .5, .05), false)
		for r in 12:  # the shutter
			_put(roof if n % 3 else _teal, xf, 0, foot + .04 + r * .225, .05, Vector3(4.2, .19, .05), false)
		for k: float in [-1.5, 1.5]:
			_put(glass, xf, k, 4.9, .01, Vector3(1.4, 1.5, .05), false)
			_put(dark_concrete, xf, k, 4.78, .06, Vector3(1.7, .12, .22), false)
		b.casts = true
		if n % 3 != 1:
			_put(_tarp[n % 3], xf, 0, 2.95, .75, Vector3(4.6, .04, 1.5), false, Vector3(.22, 0, 0))
		if n % 2 == 0:
			_place("aircon", xf * Transform3D(Basis.IDENTITY, Vector3(2.3, 6.5, .22)), "", Vector3(1.0, .6, .36))
			_place("aircon", xf * Transform3D(Basis.IDENTITY, Vector3(-.1, 6.6, .22)), "", Vector3(1.0, .6, .36))
		_sign(xf * Transform3D(Basis.IDENTITY, Vector3(0, 3.75, .14)), names[n % 12], Vector2(3.4, .85), hues[n % 5], n % 4 != 3)
		if n % 3 == 0:  # one that sticks out over the street
			_sign(xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-2.7, 6.0, .85)), names[(n + 7) % 12], Vector2(1.5, .7), hues[(n + 2) % 5], true)
	# The flood wall, which held.
	_slab(s, concrete, -37, -36, -1, 5, -27, 27)
	_slab(s, dark_concrete, -37.1, -35.9, 5, 5.2, -27, 27, false)
	b.casts = false
	for z in range(-24, 25, 6):
		_slab(s, _pale, -36.02, -35.86, 0, 5, z - .2, z + .2, false)
		_slab(s, steel, -36.0, -35.92, 1.0, 1.12, z + .2, z + 5.8, false)
	b.casts = true


## A lit sign, facing +z of `xf`, and its back.
func _sign(xf: Transform3D, words: String, size: Vector2, hue: Color, on: bool) -> void:
	b.casts = false
	b.box(dark_paint, xf, Vector3(size.x, size.y, .12), false)
	b.casts = true
	var tubes := Materials.glow(hue, 2.2) if on else dark_concrete
	for side: float in [1.0, -1.0]:
		var face := xf * Transform3D(Basis(Vector3.UP, 0.0 if side > 0 else PI), Vector3.ZERO)
		var text := Label3D.new()
		text.text = words
		text.font_size = 96
		text.outline_size = 0
		text.pixel_size = minf(size.y * .8 / 110, size.x * .86 / (words.length() * 62))
		text.modulate = hue.lerp(Color.WHITE, .45) * (1.5 if on else .25)
		text.transform = face * Transform3D(Basis.IDENTITY, Vector3(0, 0, .068))
		text.double_sided = false
		add_child(text)
		for y: float in [-.5, .5]:
			_glow_bar(tubes, face * Transform3D(Basis.IDENTITY, Vector3(0, y * (size.y - .06), .065)), Vector3(size.x - .06, .025, .02))


var _bars := {}  ## material -> SurfaceTool, for everything that glows

func _glow_bar(mat: Material, xf: Transform3D, size: Vector3) -> void:
	if not _bars.has(mat):
		_bars[mat] = SurfaceTool.new()
		_bars[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	box.size = size
	_bars[mat].append_from(box, 0, xf)


# --- Buildings ----------------------------------------------------------------------------------

## Open to the water, walled towards the spawn. Its roof is where the way over the roofs begins.
func _fish_hall(s: float) -> void:
	_wall(s, brick, Vector3(-24.85, 0, -7), Vector3(-24.85, 0, 6), UNDER, .3, [[8.6, 10.4, 0, 2.3]])
	_wall(s, brick, Vector3(-25, 0, -6.85), Vector3(-18, 0, -6.85), UNDER, .3, [[1.3, 3.1, 0, 2.3], [4.4, 6.4, 1.0, 2.2]])
	_wall(s, brick, Vector3(-25, 0, 5.85), Vector3(-18, 0, 5.85), UNDER, .3, [[.35, 1.75, 0, 2.3], [3.6, 5.8, 1.0, 2.2]])
	_slab(s, _pale, -25.2, -17.8, UNDER, ROOF, -7.2, 6.2)
	for z: float in [-6.7, -2.0, 2.0, 5.7]:
		_slab(s, steel, -18.35, -18.1, 0, UNDER, z - .12, z + .12)
	# Counters along the water, tiled.
	for k: Array in [[-6.4, -2.3], [2.3, 5.4]]:
		_slab(s, _white, -19.3, -18.4, 0, 1.0, k[0], k[1])
		_slab(s, steel, -19.4, -18.3, 1.0, 1.05, k[0] - .05, k[1] + .05, false)
	_slab(s, _white, -22.4, -21.3, 0, 1.0, -3.6, -.6)
	_slab(s, steel, -22.5, -21.2, 1.0, 1.05, -3.7, -.5, false)
	for g: Array in [["basket", -18.85, -5.6], ["pan", -18.9, -4.6], ["basket", -18.8, -3.4], ["bucket", -18.85, 3.1], ["pan", -18.8, 4.2], ["basket", -21.85, -2.9], ["pot", -21.8, -1.2]]:
		_furnish(g[0], s, g[1], 1.05, g[2], g[2] * 50, "")
	_stack("crate_small", _at(s, -23.9, 0, -2.6), Vector3(1.2, 1.4, 1.8))
	_stack("crate_small", _at(s, -21.6, 0, 4.9), Vector3(1.6, 1.0, 1.0))
	_keep(-22.6, -21.1, -3.8, -.4)
	# Stairs up the outside.
	_stairs(s, Vector3(-26.1, 0, .4), Vector3(-26.1, ROOF, -5.4), 1.7)
	_slab(s, concrete, -27.0, -25.1, UNDER, ROOF, -7.2, -5.4)
	_slab(s, steel, -26.95, -26.75, 0, UNDER, -7.1, -6.9)
	_railing(_p(s, -26.95, ROOF, -7.15), _p(s, -26.95, ROOF, -5.4))
	_railing(_p(s, -26.95, ROOF, -7.15), _p(s, -25.1, ROOF, -7.15))
	_railing(_p(s, -25.15, ROOF, -5.2), _p(s, -25.15, ROOF, 6.1))
	_keep(-27.2, -25, -7.2, .6)
	# On the roof: the board with the hall's name hides a little, a cooler a little more.
	_slab(s, dark_paint, -18.15, -17.95, ROOF, ROOF + 1.15, 1.6, 5.8)
	_sign(_at(s, -17.85, ROOF + .55, 3.7, PI / 2), "FISH MARKET", Vector2(4.0, 1.0), Color(.3, .8, 1), true)
	_cooler(s, -22.6, ROOF, 2.6, Vector3(1.6, 1.0, 1.0))
	_cooler(s, -23.4, ROOF, -3.4, Vector3(1.3, .9, .9))
	_slab(s, _pale, -25.1, -21.6, ROOF, ROOF + .55, -7.2, -7.0)
	_slab(s, _pale, -25.1, -18.0, ROOF, ROOF + .55, 6.0, 6.2)
	# The gangway to the shop's roof.
	var from := _p(s, -20.1, ROOF + .01, -6.6)
	var to := _p(s, -11.4, ROOF + .01, -14.6)
	b.ramp(wood, from, to, 1.7, .14)
	var way := (to - from).normalized()
	var side := way.cross(Vector3.UP) * .85
	_railing(from + way * 1.2 + side, to - way * 1.2 + side)
	_railing(from + way * 1.2 - side, to - way * 1.2 - side)
	for k: float in [.36, .68]:
		for e: float in [-.8, .8]:
			var top := from.lerp(to, k) + side.normalized() * e
			var foot := 0.0 if absf(top.z) > 11.5 else FLOOD
			b.block(steel, top.x, foot, top.z, Vector3(.1, ROOF - .1 - foot, .1))


func _p(s: float, x: float, y: float, z: float) -> Vector3:
	return Vector3(x * s, y, z * s)


## Steps from the lower end to the upper one, running along z.
func _stairs(s: float, from: Vector3, to: Vector3, wide: float) -> void:
	b.ramp(concrete, from * Vector3(s, 1, s), to * Vector3(s, 1, s), wide, .12, false)
	var n := roundi((to.y - from.y) / .2)
	for i in n:
		var k := (i + .5) / n
		_put(concrete, _at(s, from.x, lerpf(from.y, to.y, k) - .16, lerpf(from.z, to.z, k)), 0, 0, 0, Vector3(wide, .2, absf(to.z - from.z) / n + .02), false)
	for e: float in [-.5, .5]:
		b.bar(steel, _p(s, from.x + e * wide, from.y - .16, from.z), _p(s, to.x + e * wide, to.y - .16, to.z), .2)
		b.bar(yellow, _p(s, from.x + e * wide, from.y + 1.0, from.z), _p(s, to.x + e * wide, to.y + 1.0, to.z), .05)
		for i in 5:
			var at := from.lerp(to, i / 4.0)
			b.block(yellow, (at.x + e * wide) * s, at.y - .1, at.z * s, Vector3(.05, 1.1, .05), 0, false)


## The noodle bar on the north side, the pharmacy on the south.
func _shop(s: float) -> void:
	var mat: Material = _plaster if s > 0 else _pale
	_wall(s, mat, Vector3(-12, 0, -12.65), Vector3(3, 0, -12.65), UNDER, .3, [[1.4, 4.4, 1.0, 2.3], [6.4, 8.2, 0, 2.3], [10.6, 13.6, 1.0, 2.3]])
	_wall(s, mat, Vector3(-12, 0, -21.35), Vector3(3, 0, -21.35), UNDER, .3, [[2.6, 4.8, 1.0, 2.3], [10.4, 12.0, 0, 2.3]])
	_wall(s, mat, Vector3(-11.85, 0, -21.5), Vector3(-11.85, 0, -12.5), UNDER, .3, [[3.4, 5.2, 0, 2.3]])
	_wall(s, mat, Vector3(2.85, 0, -21.5), Vector3(2.85, 0, -12.5), UNDER, .3, [[1.4, 3.4, 1.0, 2.3], [5.9, 7.7, 0, 2.3]])
	_slab(s, _pale, -12.2, 3.2, UNDER, ROOF, -21.7, -12.3)
	b.casts = false
	_slab(s, wood if s > 0 else _white, -11.7, 2.7, 0, .018, -21.2, -12.8, false)
	b.casts = true
	# A wall inside, so that nobody looks through from door to door.
	_slab(s, mat, -4.1, -3.9, 0, UNDER, -21.2, -17.6)
	if s > 0:  # a counter with stools, and tables
		_slab(s, wood, -10.4, -5.4, 0, 1.05, -19.6, -18.9)
		for x: float in [-9.6, -8.2, -6.8]:
			_furnish("stool", s, x, 0, -18.2, x * 40, "wood")
		for t: Array in [[-9.2, -14.6], [-1.4, -15.0], [-.6, -19.4]]:
			_furnish("table", s, t[0], 0, t[1], 0, "wood")
			_furnish("pot", s, t[0] + .3, Props.size("table").y, t[1], 0, "")
			_furnish("chair", s, t[0] - 1.1, 0, t[1] + .1, 95, "wood")
		for x: float in [-10.2, -9.2, -6.2]:
			_furnish("pan", s, x, 1.05, -19.25, x * 70, "")
	else:  # shelves of medicine
		_slab(s, _white, -10.4, -5.4, 0, 1.05, -19.6, -18.9)
		for x: float in [-9.4, -7.6]:
			_shelf(s, x, -14.9, 90)
		for x: float in [-1.8, .2]:
			_shelf(s, x, -18.9, 90)
		_shelf(s, -1.6, -14.4, 0)
		_furnish("carton", s, -6.2, 1.05, -19.25, 20, "")
	_keep(-10.6, -5.2, -20, -18)
	for r: Array in [["cupboard", -11.35, -20.2, 90], ["cupboard", -11.35, -13.9, 90], ["cabinet", 2.4, -19.0, -90], ["rubbish", 2.2, -13.3, 0]]:
		_furnish(r[0], s, r[1], 0, r[2], r[3], "wood")
	# The roof has a parapet only towards the alley and the west.
	_slab(s, mat, -12.2, .6, ROOF, ROOF + .75, -21.7, -21.5)
	_slab(s, mat, 2.4, 3.2, ROOF, ROOF + .75, -21.7, -21.5)
	_slab(s, mat, -12.2, -12.0, ROOF, ROOF + .75, -21.5, -16.8)
	_slab(s, mat, -10.0, -5.4, ROOF, ROOF + .55, -12.5, -12.3)
	_cooler(s, -7.6, ROOF, -17.2, Vector3(2.2, 1.0, 1.0))
	_cooler(s, -.6, ROOF, -18.6, Vector3(1.4, .95, 1.0))
	b.cylinder(_teal, _at(s, -10.6, ROOF + .75, -19.9), .65, 1.5, true, 16)
	_sign(_at(s, -7.7, ROOF + .55, -12.2), "NOODLE BAR" if s > 0 else "PHARMACY", Vector2(4.4, 1.0), Color(1, .45, .15) if s > 0 else Color(.3, 1, .5), true)
	_ladder(s, Vector3(1.5, 0, -21.7 - Ladder.GAP - .05), ROOF)
	# Awnings over the windows.
	for x: float in [-9.1, .1]:
		_put(_tarp[0 if s > 0 else 1], _at(s, x, 2.45, -11.95), 0, 0, 0, Vector3(3.3, .04, 1.2), false, Vector3(.25, 0, 0))


func _shelf(s: float, x: float, z: float, yaw: float) -> void:
	_furnish("metal_rack", s, x, 0, z, yaw, "metal", Vector3(1.8, 1.8, .6))
	for y: float in [.34, .82, 1.3]:
		props.fill("carton", _at(s, x, y, z, deg_to_rad(yaw)), Vector3(1.6, .34, .48))


## A ladder on the north side of something.
func _ladder(s: float, foot: Vector3, top: float) -> void:
	var out := Vector3(0, 0, -s)
	foot *= Vector3(s, 1, s)
	ladders.append(Ladder.new(foot, top, out))
	var rungs := foot - out * Ladder.GAP
	for e: float in [-.26, .26]:
		b.block(steel, rungs.x + e, 0, rungs.z, Vector3(.06, top + 1.0, .06), 0, false)
	b.casts = false
	var y := Ladder.RUNG
	while y < top - .05:
		b.bar(steel, rungs + Vector3(-.26, y, 0), rungs + Vector3(.26, y, 0), .035)
		y += Ladder.RUNG
	b.casts = true


## Over the middle, from roof to roof.
func _footbridge() -> void:
	b.box(steel, _at(1, 0, ROOF - .08, 0), Vector3(2.2, .16, 24.8))
	for e: float in [-1.1, 1.1]:
		_railing(Vector3(e, ROOF, -12.2), Vector3(e, ROOF, 12.2))
		b.block(_teal, e, ROOF - .45, 0, Vector3(.12, .4, 24.6), 0, false)
		for z: float in [-9.0, 9.0]:
			b.block(steel, e, FLOOD, z, Vector3(.24, ROOF - FLOOD - .16, .24))
	for z: float in [-9.0, 9.0]:
		b.block(steel, 0, 1.9, z, Vector3(2.2, .2, .16), 0, false)
	# Boards on the rails here and there: they hide the legs.
	for s: float in [1.0, -1.0]:
		for z: float in [-7.4, 1.8]:
			_slab(s, _teal, -1.14, -1.08, ROOF, ROOF + .9, z - 1.5, z + 1.5)
		_sign(_at(s, -1.2, ROOF - .95, 0, -PI / 2), "MARKET", Vector2(4.2, .8), Color(1, .3, .2), true)


## A work boat the water left across the middle, under the bridge.
func _barge() -> void:
	var xf := Transform3D(Basis(Vector3.UP, .42), Vector3(0, FLOOD, 0))
	_put(rust, xf, 0, 0, 0, Vector3(2.3, 1.35, 5.6))
	for e: float in [1.0, -1.0]:
		_put(rust, xf, 0, .25, e * 2.95, Vector3(1.6, 1.1, .5))
		_put(dark_paint, xf, e * 1.15, 1.25, 0, Vector3(.1, .22, 5.7), false)
		_put(glass, xf, e * .76, 1.95, 0, Vector3(.04, .5, 1.3), false)
	_put(_white, xf, 0, 1.35, 0, Vector3(1.5, 1.25, 2.0))
	_put(roof, xf, 0, 2.6, 0, Vector3(1.75, .08, 2.3), false)
	_stack("crate_small", xf * Transform3D(Basis.IDENTITY, Vector3(.3, 1.35, 2.0)), Vector3(1.0, .6, .8))
	_stack("crate_small", xf * Transform3D(Basis.IDENTITY, Vector3(-.3, 1.35, -2.0)), Vector3(1.0, .6, .8))
	_keep(-2.6, 2.6, -3.4, 3.4)


# --- In the water ---------------------------------------------------------------------------------

## The loading stage at A (or C), and the boardwalk behind it along the shop fronts.
func _landing(s: float) -> void:
	_timber(s, -18.5, -12.5, 13.8, 19.0)
	_timber(s, -23.5, -5.0, 23.3, 25.1)
	_timber(s, -16.3, -14.7, 19.0, 23.3)
	_slip(s, Vector3(-18.5, 0, 15.0), Vector3(-22.2, FLOOD, 15.0), 2.0)
	_crate_on(s, -17.3, 0, 17.6, Vector3(1.3, 1.25, 1.3))
	_crate_on(s, -13.6, 0, 15.0, Vector3(1.3, 1.25, 1.3))
	_crate_on(s, -13.4, 0, 16.2, Vector3(.9, .8, .9))
	_furnish("cement", s, -15.2, 0, 14.4, 0, "dirt", Vector3(1.6, .9, .7))
	_keep(-18.2, -16.4, 16.7, 18.5)
	for x: float in [-18.3, -12.7]:
		_slab(s, _timbers(), x - .1, x + .1, FLOOD, 1.1, 18.7, 18.9)


func _timbers() -> Material:
	return Materials.get_material("wood", Color(.52, .42, .32), 1.4)


## A floor of planks at street height. It is thick, so that one can climb on to it out of the water.
func _timber(s: float, x0: float, x1: float, z0: float, z1: float) -> void:
	_slab(s, wood, x0, x1, -.5, 0, z0, z1)
	b.casts = false
	var long := x1 - x0 > z1 - z0
	var n := int((x1 - x0 if long else z1 - z0) / .3)
	for i in n:  # gaps between the planks
		var k := (i + .5) * .3
		if long:
			_slab(s, dark_paint, x0 + k, x0 + k + .018, -.01, .003, z0, z1, false)
		else:
			_slab(s, dark_paint, x0, x1, -.01, .003, z0 + k, z0 + k + .018, false)
	b.casts = true


func _street(s: float) -> void:
	# Closed stalls: tall enough to hide behind when wading.
	_stall(s, -11.5, -6.8, 1.8, 5.4, 0)
	_stall(s, -8.5, 16.6, 3.0, 3.8, 1)
	_crate_on(s, -6.0, FLOOD, -6.2, Vector3(2.0, 2.2, 3.0))
	_crate_on(s, -21.3, FLOOD, 19.6, Vector3(2.0, 2.2, 3.2))
	_keep(-7.2, -4.8, -7.9, -4.5)
	_keep(-22.6, -20, 17.8, 21.4)
	_shelter(s)
	_wreck("van", _at(s, -12.0, FLOOD, 9.6, .25))
	_keep(-13.6, -10.4, 7, 12.2)
	# Waist high: goods that floated together, drowned tables, a rowing boat.
	_crate_on(s, -8.9, FLOOD, 2.4, Vector3(2.8, 1.25, 1.3))
	_crate_on(s, -14.4, FLOOD, 3.4, Vector3(1.3, 1.25, 2.4))
	_keep(-10.5, -7.3, 1.6, 3.2)
	_keep(-15.2, -13.6, 2, 4.8)
	_boat(s, -5.0, -1.2, .5)
	_boat(s, -20.6, 12.4, 1.3)
	for d: Array in [[-3.4, 7.2, .3], [-17.0, -9.4, 1.4]]:
		var xf := _at(s, d[0], FLOOD, d[1], d[2])
		for y: float in [0.0, .8]:
			_place("barrier", xf.translated_local(Vector3.UP * y), "hard" if y == 0.0 else "", Vector3(3.0, .9, .6))
		b.solid("hard", xf.translated_local(Vector3.UP * 1.2), Vector3(3.0, .9, .4))
		_keep(d[0] - 1.6, d[0] + 1.6, d[1] - 1.6, d[1] + 1.6)
	# Street lamps, and strings of lanterns between them.
	var tops := []
	for l: Array in [[-19.0, -11.0], [-9.6, 9.0], [-6.2, -10.4]]:
		var foot := FLOOD
		b.cylinder(dark_paint, _at(s, l[0], (foot + 4.6) / 2, l[1]), .07, 4.6 - foot, true, 10)
		tops.append(_p(s, l[0], 4.5, l[1]))
	_lanterns(tops[0], tops[2])
	_lanterns(tops[1], _p(s, -1.1, ROOF + 1.0, 11.0))
	_lanterns(tops[1], _p(s, -18.0, ROOF + .9, 5.9))


func _crate_on(s: float, x: float, y: float, z: float, size: Vector3) -> void:
	_stack("crate" if size.y > 1.1 else "crate_small", _at(s, x, y, z), size)


func _stall(s: float, x: float, z: float, wide: float, deep: float, k: int) -> void:
	var xf := _at(s, x, FLOOD, z)
	var mat: Material = [_teal, Materials.get_material("paint", BLUE, 2.0)][k]
	_put(mat, xf, 0, 0, 0, Vector3(wide, 2.5, deep))
	_put(dark_paint, xf, 0, 2.5, 0, Vector3(wide + .1, .1, deep + .1))
	b.casts = false
	for e: float in [-1.0, 1.0]:
		_put(dark_paint, xf, e * wide / 2, 1.2, 0, Vector3(.04, 1.1, deep - .6), false)
		for i in 5:
			_put(_white, xf, e * (wide / 2 + .02), 1.24 + i * .21, 0, Vector3(.03, .17, deep - .7), false)
	b.casts = true
	for e: float in [-1.0, 1.0]:
		_put(_tarp[(k + 1) % 3], xf, e * (wide / 2 + .5), 2.42, 0, Vector3(1.1, .04, deep), false, Vector3(0, 0, -e * .25))
	_sign(xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.15, deep / 2 + .08)), ["TOYS", "PHONES"][k], Vector2(wide * .8, .5), [Color(1, .8, .2), Color(.3, .7, 1)][k], true)
	_keep(x - wide / 2 - .2, x + wide / 2 + .2, z - deep / 2 - .2, z + deep / 2 + .2)


func _shelter(s: float) -> void:
	_slab(s, steel, -16.1, -15.98, FLOOD, 1.5, 7.6, 11.6)
	_slab(s, dark_paint, -17.5, -15.9, 1.5, 1.62, 7.4, 11.8)
	_slab(s, glass, -17.3, -16.1, FLOOD + .3, 1.3, 7.6, 7.66)
	_slab(s, wood, -16.6, -16.15, FLOOD + .45, FLOOD + .52, 8.2, 11.0, false)
	for z: float in [7.65, 11.55]:
		_slab(s, steel, -17.4, -17.3, FLOOD, 1.5, z - .05, z + .05)
	_sign(_at(s, -15.9, .55, 9.6, PI / 2), "TRAM 9", Vector2(2.2, .6), Color(.9, .9, .8), true)
	_keep(-17.6, -15.8, 7.4, 11.8)


## Afloat, but aground enough not to move.
func _boat(s: float, x: float, z: float, yaw: float) -> void:
	var xf := _at(s, x, 0, z, yaw)
	var hull := _timbers()
	for e: float in [-1.0, 1.0]:
		_put(hull, xf, e * .62, SURFACE - .25, 0, Vector3(.07, .72, 2.6), false, Vector3(0, 0, -e * .2))
		_put(hull, xf, e * .34, SURFACE - .22, 1.62, Vector3(.07, .74, .95), false, Vector3(0, -e * .72, 0))
	_put(hull, xf, 0, SURFACE - .25, -1.3, Vector3(1.2, .7, .07), false)
	_put(hull, xf, 0, SURFACE + .02, 0, Vector3(1.1, .05, 2.7), false)
	for k: float in [-.7, .5]:
		_put(wood, xf, 0, SURFACE + .28, k, Vector3(1.24, .05, .26), false)
	b.solid("wood", xf * Transform3D(Basis.IDENTITY, Vector3(0, (FLOOD + .3) / 2, .2)), Vector3(1.4, .3 - FLOOD, 3.1))
	_keep(x - 1.5, x + 1.5, z - 1.5, z + 1.5)


func _lanterns(from: Vector3, to: Vector3) -> void:
	var glow := Materials.glow(Color(1, .52, .2), 2.4)
	var n := maxi(3, int(from.distance_to(to) / 1.4))
	var before := from
	b.casts = false
	for i in n:
		var t := (i + 1.0) / n
		var next := from.lerp(to, t) + Vector3.DOWN * sin(t * PI) * .7
		b.bar(dark_paint, before, next, .02)
		if i < n - 1:
			_glow_bar(glow, Transform3D(Basis(Vector3.UP, i), next + Vector3.DOWN * .17), Vector3(.17, .22, .17))
		before = next
	b.casts = true


# --- The dry end -------------------------------------------------------------------------------------

func _quay(s: float) -> void:
	# These hide the spawn from the water and from the roofs.
	_container(-27.0 * s, 0, -20.4 * s, PI / 2, [BLUE, RED][int(s < 0)])
	_container(-28.6 * s, 0, 20.4 * s, PI / 2, [GREEN, ORANGE][int(s < 0)])
	_keep(-28.4, -25.6, -23.6, -17.2)
	_keep(-30, -27.2, 17.2, 23.6)
	_truck(s, -28.2, -11.4)
	var xf := _at(s, -27.3, 0, 11.6)  # the ticket office
	_put(_plaster, xf, 0, 0, 0, Vector3(2.6, 3.2, 5.0))
	_put(dark_concrete, xf, 0, 3.2, 0, Vector3(2.9, .16, 5.3))
	for e: float in [-1.0, 1.0]:
		_put(glass, xf, e * 1.3, 1.1, -.8, Vector3(.05, 1.1, 2.2), false)
		_put(_teal, xf, e * 1.31, 0, 1.6, Vector3(.05, 2.1, .95), false)
	_sign(xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1.4, 2.7, 0)), "TICKETS", Vector2(3.0, .6), Color(1, .75, .3), true)
	_keep(-28.8, -25.8, 9, 14.2)
	# On the terrace.
	var stall := _at(s, -20.6, 0, -14.4)
	_put(_teal, stall, 0, 0, 0, Vector3(2.6, 2.4, 2.4))
	_put(_tarp[2], stall, 0, 2.42, 0, Vector3(3.6, .05, 3.4), false)
	_sign(stall * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1.4, 1.8, 0)), "FRUIT", Vector2(1.8, .55), Color(.5, 1, .4), true)
	_keep(-22, -19.2, -15.7, -13.1)
	_crate_on(s, -16.4, 0, -21.6, Vector3(1.2, 1.3, 2.6))
	_crate_on(s, -15.2, 0, -22.4, Vector3(1.0, .9, 1.0))
	_keep(-17.2, -14.6, -23, -20.2)
	_barrier(-15.2 * s, -13.2 * s, .15)
	_barrier(4.1 * s, -19.4 * s, PI / 2)
	# Vending machines and a skip break up the alley behind the shop.
	for i in 3:
		var v := _at(s, -9.2 + i * 1.02, 0, -25.5)
		_put(Materials.get_material("paint", [RED, BLUE, _white.albedo_color][i], 2.0), v, 0, 0, 0, Vector3(.98, 1.95, .85))
		_glow_bar(Materials.glow([Color(1, .6, .5), Color(.5, .75, 1), Color(.9, .95, .9)][i], 1.4), v * Transform3D(Basis.IDENTITY, Vector3(-.1, 1.15, .43)), Vector3(.66, 1.1, .02))
	_put(Materials.get_material("paint", GREEN, 2.0), _at(s, -2.6, 0, -24.9), 0, 0, 0, Vector3(1.3, 1.5, 2.0))
	_put(dark_paint, _at(s, -2.6, 0, -24.9), 0, 1.5, 0, Vector3(1.36, .08, 2.06), false)
	_crate_on(s, -32.6, 0, 7.0, Vector3(1.3, 1.3, 1.3))
	_barrier(-29.8 * s, 1.6 * s, PI / 2)
	_barrier(-29.8 * s, -3.4 * s, PI / 2)
	for z: float in [-22.0, -15.6, -7.6, -1.0, 4.2, 10.0, 15.4, 23.0]:
		for x: float in [34.2, 32.2]:
			spawns[0 if s > 0 else 1].append(Transform3D(Basis(Vector3.UP, -PI / 2 * s), Vector3(-x * s, .05, z * s)))


## A delivery truck, long along z.
func _truck(s: float, x: float, z: float) -> void:
	var xf := _at(s, x, 0, z)
	_put(_white, xf, 0, .75, .7, Vector3(2.2, 2.2, 4.0), false)
	_put(Materials.get_material("paint", [BLUE, RED][int(s > 0)], 2.4), xf, 0, .5, -2.1, Vector3(2.0, 1.6, 1.4), false)
	_put(glass, xf, 0, 1.3, -2.81, Vector3(1.8, .65, .04), false)
	for e: float in [-1.0, 1.0]:
		_put(glass, xf, e * 1.0, 1.3, -2.1, Vector3(.04, .6, .8), false)
		_put(_tarp[1 if s < 0 else 0], xf, e * 1.11, 1.5, .7, Vector3(.02, .5, 3.9), false)
		for k: float in [-2.0, 1.7]:
			b.cylinder(dark_paint, xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(e * .92, .42, k)), .42, .3, false, 16)
	_put(dark_paint, xf, 0, .42, 0, Vector3(1.5, .35, 5.2), false)
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, .7)), Vector3(2.2, 2.9, 4.0))
	b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.05, -2.1)), Vector3(2.0, 2.1, 1.5))
	_keep(x - 1.4, x + 1.4, z - 3.1, z + 3)


# --- Props ----------------------------------------------------------------------------------------------

## A photographed object. `yaw` in degrees; at 0 its front is towards +z.
func _furnish(name: String, s: float, x: float, y: float, z: float, yaw: float, kind: String, size := Vector3.ZERO) -> void:
	_place(name, _at(s, x, y, z, deg_to_rad(yaw)), kind, size)


## Two outdoor units of an air conditioner, back to back.
func _cooler(s: float, x: float, y: float, z: float, size: Vector3) -> void:
	for back: float in [0.0, 1.0]:
		_place("aircon", _at(s, x, y, z + size.z * (.25 - .5 * back), PI * back), "", Vector3(size.x, size.y, size.z / 2))
	b.solid("metal", _at(s, x, y + size.y / 2, z), size)


## Things standing about, against walls and in nooks: doors, windows and the ways through stay clear.
func _clutter(s: float) -> void:
	for c: Array in [
			["bin", -12.7, 0, -20.6, -90, "metal"], ["rubbish", -12.7, 0, -19.6, 20, "dirt"], ["jar", -12.6, 0, -13.4, 0, "hard"],
			["bucket", 3.6, 0, -20.6, 30, "wood"], ["hand_truck", -24.4, 0, 14.4, 90, "metal"], ["bench", -35.4, 0, -4.6, 90, "wood"],
			["bench", -35.4, 0, 12.8, 90, "wood"], ["generator", -35.2, 0, -19.0, 90, "metal"], ["jerrycan", -35.3, 0, -18.0, 10, "metal"],
			["bin", -35.4, 0, 1.6, 90, "metal"], ["cabinet", -35.6, 0, 18.8, 90, "metal"], ["crate_green", -35.3, 0, -10.4, 90, "wood"],
			["rubbish", -35.4, 0, 20.0, 0, "dirt"], ["rubbish", -35.2, 0, 20.8, 70, "dirt"], ["basket", -19.0, 0, -16.2, 0, "wood"],
			["basket", -19.7, 0, -16.1, 40, "wood"], ["carton", -22.5, 0, -16.1, 10, "wood"], ["gas", -5.9, 0, -22.0, 180, "metal"],
			["gas", -5.4, 0, -22.0, 160, "metal"], ["bin", -11.0, 0, -25.5, 0, "metal"], ["carton", -24.4, 0, -24.8, 0, "wood"],
			["pot", -22.9, 0, 6.9, 0, "hard"], ["fuse_box", -35.85, 1.2, 6.0, 90, ""]]:
		_furnish(c[0], s, c[1], c[2], c[3], c[4], c[5])
	_tyres(-35.3 * s, -13.6 * s, 4)
	# Rubbish afloat.
	b.casts = false
	for i in 26:
		var r := pools[i % 2]
		var x := _rng.randf_range(r.position.x + 1, r.end.x - 1)
		var z := _rng.randf_range(r.position.y + 1, r.end.y - 1)
		if x < -17 and absf(z) < 8 or x < -12 and z > 13 and z < 19.5 or z > 22.8:
			continue
		var turn := Vector3(_rng.randf_range(-.12, .12), _rng.randf() * TAU, _rng.randf_range(-.12, .12))
		var size: Vector3 = [Vector3(.9, .03, .14), Vector3(.45, .05, .35), Vector3(.12, .1, .24), Vector3(1.3, .04, .18)][i % 4]
		_put([wood, _white, _teal, wood][i % 4], _at(s, x, SURFACE - .02, z), 0, 0, 0, size, false, turn)
	b.casts = true


# --- Out of reach -----------------------------------------------------------------------------------------

func _backdrop() -> void:
	for mat: Material in _bars:  # all that glows
		var node := MeshInstance3D.new()
		node.mesh = _bars[mat].commit()
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	_bars.clear()
	var far := LevelBuilder.new(self)
	far.box(dark_concrete, Transform3D(Basis.IDENTITY, Vector3(0, -1.6, 0)), Vector3(420, 1, 420), false)
	var coats := [_plaster, _pale, concrete, brick]
	for i in 64:
		var a := TAU * (i + _rng.randf() * .6) / 64
		var ring := 1 + i % 3
		var at := Vector3(cos(a) * (46 + 22 * ring), 0, sin(a) * (36 + 22 * ring))
		var across := at.rotated(Vector3.UP, TILT)
		if absf(across.z) < 14:  # the highway's own way
			continue
		var size := Vector3(_rng.randf_range(10, 16), _rng.randf_range(11, 17) + ring * 7, _rng.randf_range(10, 16))
		far.block(coats[i % 4], at.x, -1, at.z, size, 0, false)
		for row in int(size.y / 3.4) - 1:
			var y := 2.6 + row * 3.4
			for side: float in [-1.0, 1.0]:
				far.block(glass, at.x, y, at.z + side * size.z / 2, Vector3(size.x * .82, 1.3, .1), 0, false)
				far.block(glass, at.x + side * size.x / 2, y, at.z, Vector3(.1, 1.3, size.z * .82), 0, false)
	far.finish()


# --- Light and ways ------------------------------------------------------------------------------------------

func _light() -> void:
	_daylight()
	# After the storm: a high grey sky, a weak sun, and the signs still on.
	sun.rotation_degrees = Vector3(-46, 156, 0)
	sun.light_color = Color(1.0, .95, .87)
	sun.light_energy = 1.5
	environment.fog_light_color = Color(.60, .64, .66)
	environment.fog_density = .0045
	environment.adjustment_saturation = 1.06
	_grade(.22, Color(.93, 1.02, 1.01), Color(.99, 1.01, .97))  # green and grey, as after rain
	_photo_sky(32, 1.15, .22, Color(.95, .98, 1.0), Color(.24, .25, .25))
	for s: float in [1.0, -1.0]:
		for l: Array in [[-8.0, 2.7, -17.0, Color(1, .82, .58) if s > 0 else Color(.82, .95, 1), 7.5], [-.6, 2.7, -17.0, Color(1, .82, .58) if s > 0 else Color(.82, .95, 1), 6.5],
				[-21.4, 2.8, -.5, Color(.85, .95, 1), 8.0]]:
			var bulb := OmniLight3D.new()
			bulb.position = _p(s, l[0], l[1], l[2])
			bulb.omni_range = l[4]
			bulb.light_energy = 1.1
			bulb.light_color = l[3]
			add_child(bulb)
			_fitting(bulb.position + Vector3.UP * .45, Vector3(1.2, .06, .14))
		_probe(_p(s, -4.5, 1.65, -17), Vector3(15, 3.3, 9), Color(.6, .56, .5), .6)
	# What the water shines back.
	for r in pools:
		var p := ReflectionProbe.new()
		# Taken from just above the water, and without it: what lies low is mirrored, not more water.
		var from := Vector3(r.get_center().x + .1, .3, r.get_center().y + (5.5 if r.get_center().y == 0 else 0.0))
		p.position = Vector3(r.get_center().x, 5, r.get_center().y)
		p.size = Vector3(r.size.x + 3, 13, r.size.y + 3)
		p.origin_offset = from - p.position
		p.cull_mask = 0xfffff & ~WET_LAYER
		p.box_projection = true
		p.blend_distance = 1.0
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.max_distance = 90
		add_child(p)


func _patrol() -> void:
	var free := func(x: float, z: float) -> bool:
		for r in _taken:
			if r.grow(.7).has_point(Vector2(x, z)) or r.grow(.7).has_point(Vector2(-x, -z)):
				return false
		return true
	for x: float in [-31, -24.4, -20, -16.5, -13, -9.5, -4, -1.6, 1.6, 4, 9.5, 13, 16.5, 20, 24.4, 31]:
		for z: float in [-24, -20.5, -16.5, -10.2, -6, -2.2, 2.2, 6, 10.2, 16.5, 20.5, 24]:
			var q := Vector2(x, z) if z <= 0 else Vector2(-x, -z)  # as if north
			var wet := absf(x) < 23.5 and absf(z) < 11.5 or q.x > 5 and q.x < 23.5
			var indoors := q.x > -13 and q.x < 4 and q.y < -12 and q.y > -22
			var hall := absf(x) > 17.5 and absf(x) < 27.5 and absf(z) < 7.5
			var stage := q.x > 11.5 and q.x < 19.5 and q.y < -13 and q.y > -23.5 or q.x > 5 and q.y < -23
			if indoors or hall or stage or not free.call(x, z):
				continue
			patrol_points.append(Vector3(x, FLOOD if wet else 0.0, z))
	for s: float in [1.0, -1.0]:
		for p: Vector3 in [Vector3(-20.4, 0, 1), Vector3(-8, 0, -16.5), Vector3(-1.5, 0, -16.6), Vector3(-15.4, 0, 16.6), Vector3(-10, 0, 24.2), Vector3(-19.5, 0, 24.2),
				Vector3(-20.4, ROOF, -1), Vector3(-4, ROOF, -15.6), Vector3(0, ROOF, -4)]:
			patrol_points.append(p * Vector3(s, 1, s))


## The camera behind the menu glides along the water.
func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .35 + 2.5
	var from := Vector3(cos(a) * 19, 4.6 + sin(time * .07) * .8, sin(a) * 9.6)
	return Transform3D(Basis.IDENTITY, from).looking_at(Vector3(2, 1.2, -2))
