class_name Level
extends Node3D
## What every level has: its size, the spawns, light, invisible bounds, ways for bots, and
## the materials and props to build with. Each level extends this and is listed in Levels.
##
## A level sets its numbers in `_init` and overrides `_build`, `_backdrop`, `_light` and
## `_patrol`. It is centred on the origin, longer along x, with its ground at y 0.
## Team 0 spawns at the west end (-x), team 1 at the east.

const BLUE := Color(.16, .29, .42)
const RED := Color(.50, .14, .11)
const ORANGE := Color(.66, .32, .12)
const GREEN := Color(.20, .34, .26)
const GREY := Color(.50, .52, .53)
const SAND := Color(.62, .55, .42)

var id := ""  ## its key in Levels.ALL
var half := Vector2(48, 32)  ## metres from the middle to the edges, along x and z
var low := 0.0  ## its lowest floor, below 0 for one under the ground or deck, or flooded
var lid := 30.0  ## nobody gets higher than this
var walk_top := 6.0  ## bots find ways up to this height
var sky := 45.0  ## above everything: bombs fall from here, and jets pass just over it
var circle := Vector3(33, 21, 21)  ## the attack helicopter's round: half its length, its height, half its width
var haze := .002  ## how thick the lit air is on High. Thicker air hides people there whom everyone else can see
var lane := 12.0  ## where the outer lanes begin, in z; bots and respawns spread over all three

var light_top := ScannedArea.TOP  ## the baked light goes up to this height; more for a level that is not flat
var water := -INF  ## height of the water; whoever stands lower wades. See README, "Water"
var pools: Array[Rect2] = []  ## where the water is, in x and z, for the minimap
var dark := 1.0  ## at night, the share of their range at which bots see someone who has not just fired
var train: Train  ## runs through the level, if it has one
var baked_lamps := []  ## lamps that only tools/bake_light.py knows, each a row of its `lamps`
var baked_fill := .13  ## the light that the darkest corner is given there
var step_reach := 0.0  ## metres at which bots hear someone run; 0 leaves them to their eyes

var indoors := false  ## under a roof throughout, so that rewards come from inside; see Support
var doors: Array[BlastDoor] = []  ## those that open and shut during a round
var routes := 0  ## goes up whenever a way opens or closes, so that bots think again
var lamps := []  ## [place, colour times strength, reach] of those that are only in the baked light, and cost nothing

var sea := -INF  ## height of water at the edge, which is only seen and heard: it slows nobody
var eye_reach := 400.0  ## metres a player's eye reaches
var measured := true  ## whether bots can play here, for which `LevelSurvey` measures it
var shore: PackedVector2Array  ## the outline of the ground on the map, if it is not the whole rectangle
var roads := []  ## [half the width, points along it], drawn on the map
var worn := 1.0  ## how many cracks, leaks and stains there are

var spawns := [[], []]  ## Transform3D for each team, at its own end; at least six
var patrol_points: PackedVector3Array = []  ## where bots go when they know of nobody
var points: Array = []  ## [middle, radius] of A, B and C, to capture; A nearest to team 0
var ladders: Array[Ladder] = []
var carriers: Array[Carrier] = []  ## what moves by itself and takes people along
var loot_spots: PackedVector3Array = []  ## where guns and the like can lie, for Closing Ground
var car_spots: Array[Transform3D] = []
var lamp := Vector3.INF  ## of a lighthouse that can be lit, see Royale.Radio
var radio_spots := []  ## [what it is for, the name of the place, where it stands], see Royale.Radio
var breakables: Array[Breakable] = []  ## what a car can knock to pieces
var lookouts: PackedVector3Array = []  ## high places that a bot sometimes goes up to and watches from
var sun: DirectionalLight3D
var environment: Environment
var survey: LevelSurvey  ## null for the first second

var scanned: ScannedArea
var b: LevelBuilder
var props: Props
var _soot: PlaneMesh
var concrete: Material
var dark_concrete: Material
var asphalt: Material
var gravel: Material
var brick: Material
var wood: Material
var steel: Material
var rust: Material
var rock: Material
var roof: Material
var yellow: Material
var dark_paint: Material
var glass: ShaderMaterial  ## for windows that nobody can see through
var _region: NavigationRegion3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	concrete = Materials.get_material("concrete", Color(.95, .94, .92), 3.5)
	dark_concrete = Materials.get_material("concrete", Color(.62, .62, .63), 3.0)
	asphalt = Materials.get_material("asphalt", Color(1.35, 1.32, 1.28), 5.0)
	gravel = Materials.get_material("gravel", Color(1.0, .97, .92), 2.6)
	brick = Materials.get_material("brick", Color(.88, .86, .84), 1.7)
	wood = Materials.get_material("wood", Color(.95, .9, .85), 0.9)
	steel = Materials.get_material("metal", Color(.42, .43, .45), 1.2, 0.8)
	rust = Materials.get_material("paint", Color(.42, .30, .24), 2.0)
	rock = Materials.get_material("rock", Color(1.05, 1.0, .95), 9.0)
	roof = Materials.get_material("paint", Color(.38, .41, .42), 3.0)
	yellow = Materials.get_material("paint", Color(.85, .62, .10), 2.0)
	dark_paint = Materials.get_material("paint", Color(.16, .18, .19), 2.0)
	glass = ShaderMaterial.new()
	glass.shader = preload("res://scripts/view/glass.gdshader")
	glass.set_shader_parameter("wear_map", load("res://textures/scanned/wear.png"))
	glass.set_meta("average", Color(.09, .12, .14).srgb_to_linear())  # for tools/bake_light.gd
	glass.set_meta("made_of", "glass")

	Sfx.water = water  # not the sea: how loud a step in it is does not change
	Sfx.ground = Callable(self, "ground_kind") if has_method("ground_kind") else Callable()
	scanned = ScannedArea.make(id, half, low, light_top)
	scanned.light(glass)
	_surfaces()
	b = LevelBuilder.new(self)
	b.wear = Wear.new(self)
	props = Props.new(self, scanned)
	_build()
	b.wear.spread(worn)
	b.finish()
	_bounds()
	_backdrop()
	props.finish()
	_light()
	_navigation()
	_patrol()
	_carriers()
	hold(0)
	show_carriers(0)
	if measured:
		LevelSurvey.make(self)


# --- For each level to fill in ----------------------------------------------

## Everything solid, with `b`. Also fills `spawns`.
func _build() -> void:
	pass


## For changes to `scanned`, before anything is drawn.
func _surfaces() -> void:
	pass


## What is seen beyond the edges, out of reach.
func _backdrop() -> void:
	pass


func _light() -> void:
	_daylight()


## Fills `patrol_points`: open places spread over the level.
func _patrol() -> void:
	pass


## What the weather does to everyone, bots too, at a tick of the match. The tick must decide it
## all, so that it is the same on every computer. First, how far off people can be made out:
func sight(_tick: float) -> float:
	return BotBrain.VIEW_RANGE


## And how much of their usual reach sounds have, 0 to 1.
## Something went off there; size 1 is a grenade. For levels where that moves something.
func on_blast(_at: Vector3, _size: float) -> void:
	pass


## Whether someone there is pushing through leaves.
func brushes(_at: Vector3) -> bool:
	return false


## The top of whatever water there is.
func surface() -> float:
	return maxf(water, sea)


## What comes back after one's own shot: [sound, how much louder, how high]. `over` is how many metres it is to a roof, or INF.
func echo(_at: Vector3, over: float) -> Array:
	return ["echo_out" if over == INF else "echo_in", 0.0, 1.0]


func hush(_tick: float) -> float:
	return 1.0


## A round begins here.
func begin(_match: Match) -> void:
	pass


## Fills `carriers`. Last, so that they are not taken for ground to walk on.
func _carriers() -> void:
	pass


## The height of the ground there, apart from what stands on it: not 0 everywhere in a level with terraces.
func floor_at(_at: Vector3) -> float:
	return 0.0


## How high something is above the ground.
func above_floor(at: Vector3) -> float:
	return at.y - floor_at(at)


## The camera behind the menu, `time` seconds after the menu first showed.
func menu_view(time: float) -> Transform3D:
	var a := sin(time * .05) * .5 + .9
	var from := Vector3(sin(a) * half.x * .833, 9 + sin(time * .07) * 2, cos(a) * half.y * .8125)
	return Transform3D(Basis.IDENTITY, from).looking_at(Vector3(0, 2.5, 0))


# --- What moves ---------------------------------------------------------------

## Puts everything that carries people where it is at a tick, for walking, shooting and looking.
func hold(tick: float) -> void:
	for c in carriers:
		c.hold(tick)


## And draws it there.
func show_carriers(tick: float) -> void:
	for c in carriers:
		c.view.position = c.at(tick)


# --- What changes during a round ----------------------------------------------

## Puts everything that moves by itself where it belongs at a tick of the round. It must depend on
## nothing else, so that it is the same for everyone who plays together.
func keep_time(_tick: float) -> void:
	pass


## Doors and the like act on someone, just before they move.
func mind(s: Soldier, delta: float) -> void:
	for d in doors:
		d.mind(s, delta)


## Whether being there kills, as at the bottom of a pit.
func deadly(_at: Vector3) -> bool:
	return false


## A line under the map, or "", and whether it is urgent.
func news() -> Array:
	return ["", false]


# --- Bounds and ways --------------------------------------------------------

func has_room(at: Vector3) -> bool:
	return AABB(Vector3(-half.x, low - 1, -half.y), Vector3(half.x * 2, lid - low + 10, half.y * 2)).grow(.5).has_point(at)


## The nearest place inside the edges.
func inside(at: Vector3) -> Vector3:
	return Vector3(clampf(at.x, -half.x, half.x), at.y, clampf(at.z, -half.y, half.y))


## Metres from the coast, or the edge; below 0 outside.
func inland(at: Vector3) -> float:
	return minf(half.x - absf(at.x), half.y - absf(at.z))


## The way back from the coast to the middle.
func homeward(at: Vector3) -> Vector3:
	return (Vector3(-at.x, 0, -at.z)).normalized()


## The names on the map: [name, where].
func names() -> Array:
	return []


func on_road(_at: Vector3) -> bool:
	return true


## The nearest place to a point where bots can walk.
func walk_near(at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)


## Whether the ways are ready, so that bots can walk from one end to the other. For some
## ticks the server still answers with those of the level before.
func walkable() -> bool:
	var map := get_world_3d().navigation_map
	var to: Vector3 = spawns[1][0].origin
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_closest_point_owner(map, to) != _region.get_rid():
		return false
	var path := Ways.path(map, spawns[0][0].origin, to)
	return path.size() > 0 and path[-1].distance_to(to) < 1.5


## Invisible walls directly above and behind the visible ones, plus a lid.
## They stop people but let bullets through.
func _bounds() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_BOUNDS
	body.collision_mask = 0
	body.name = "Bounds"
	add_child(body)
	var tall := lid - low + 14
	for side: float in [-1.0, 1.0]:
		_bound(body, Vector3(side * (half.x + 2), low + tall / 2 - 4, 0), Vector3(4, tall, half.y * 2 + 8))
		_bound(body, Vector3(0, low + tall / 2 - 4, side * (half.y + 2)), Vector3(half.x * 2 + 8, tall, 4))
	_bound(body, Vector3(0, lid + 2, 0), Vector3(half.x * 2 + 8, 4, half.y * 2 + 8))
	_bound(body, Vector3(0, low - 3, 0), Vector3(half.x * 2 + 8, 4, half.y * 2 + 8))


func _bound(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position = at
	body.add_child(c)


func _navigation() -> void:
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = Soldier.LAYER_WORLD
	nav.cell_size = .2
	nav.cell_height = .1
	nav.agent_radius = .4
	nav.agent_height = 1.8
	nav.agent_max_climb = .3
	nav.agent_max_slope = 44
	nav.filter_baking_aabb = AABB(Vector3(-half.x, low - .5, -half.y), Vector3(half.x * 2, walk_top - low + .5, half.y * 2))
	_region = NavigationRegion3D.new()
	add_child(_region)
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, self)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	if water > -INF:
		_wet_ways(nav)
	_region.navigation_mesh = nav


## Ways through water in a region of their own, which counts as further because wading is slow.
func _wet_ways(nav: NavigationMesh) -> void:
	var verts := nav.get_vertices()
	var dry := []
	var wet := []
	for i in nav.get_polygon_count():
		var p := nav.get_polygon(i)
		var y := 0.0
		for v in p:
			y += verts[v].y / p.size()
		(wet if y < water - .2 else dry).append(p)
	var flooded: NavigationMesh = nav.duplicate()
	for part: Array in [[nav, dry], [flooded, wet]]:
		part[0].clear_polygons()
		for p: PackedInt32Array in part[1]:
			part[0].add_polygon(p)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = flooded
	region.travel_cost = 1 / float(Tuning.movement().wade_scale)
	add_child(region)


# --- Light ------------------------------------------------------------------

## Sun, sky and haze. A level can change `sun` and `environment` afterwards.
func _daylight() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 148, 0)
	sun.light_color = Color(1.0, .90, .76)
	sun.light_energy = 2.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90
	sun.directional_shadow_split_1 = .08
	sun.directional_shadow_split_2 = .22
	sun.directional_shadow_split_3 = .5
	sun.light_angular_distance = .5
	sun.shadow_blur = 1.2
	add_child(sun)

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.15
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.35
	environment.fog_enabled = true
	environment.fog_light_color = Color(.70, .70, .68)
	environment.fog_density = .0022
	environment.fog_sky_affect = .15
	environment.glow_enabled = true
	environment.glow_intensity = .35
	environment.glow_bloom = .02
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = .92
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)


## The level's own colours, the same at every setting, laid over the finished picture. `lift` is how much lighter the
## shade and the middle tones get, as a share. Only what is bright already gives way for it: lifting the darkest alone would
## bring a soldier in the shade closer to what is behind them. `shade` and `bright` are the hues of the dark and the
## light parts; only their hue counts.
func _grade(lift: float, shade := Color.WHITE, bright := Color.WHITE) -> void:
	shade /= shade.get_luminance()
	bright /= bright.get_luminance()
	var curve := Gradient.new()
	var at := PackedFloat32Array()
	var to := PackedColorArray()
	for i in 33:
		var x := i / 32.0
		var hue := shade.lerp(bright, smoothstep(.1, .7, x)).lerp(Color.WHITE, smoothstep(.75, 1.0, x))  # white stays white
		var y := x * (1.0 + lift * (1.0 - smoothstep(.2, 1.0, x)))
		at.append(x)
		to.append(Color(minf(hue.r * y, 1), minf(hue.g * y, 1), minf(hue.b * y, 1)))
	curve.offsets = at
	curve.colors = to
	var table := GradientTexture1D.new()
	table.gradient = curve
	table.width = 1024
	environment.adjustment_color_correction = table


## Hangs a photographed sky (textures/skies/<level>.jpg) with its sun over the level's own. Call it once
## `sun` is turned. `picture_sun` is how high the sun stands in the picture, in degrees; `energy` is how
## bright it is drawn. It also gives the light from the sky, so bake that again after a change.
func _photo_sky(picture_sun: float, energy: float, haze_top := .2, tint := Color.WHITE, ground := Color(.28, .26, .23)) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/view/sky.gdshader")
	m.set_shader_parameter("picture", load("res://textures/skies/%s.jpg" % id))
	var to := sun.basis.z
	m.set_shader_parameter("to_sun", Vector2(to.x, to.z).normalized())
	var high := asin(to.y) / (PI / 2)
	m.set_shader_parameter("rise", clampf((picture_sun / 90 - high * high) / (high - high * high), .6, 1.6))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("haze", environment.fog_light_color)
	m.set_shader_parameter("haze_top", haze_top)
	m.set_shader_parameter("ground", ground)
	environment.sky.sky_material = m


# --- Props ------------------------------------------------------------------

func _railing(p: Vector3, q: Vector3) -> void:
	for y: float in [.5, 1.0]:
		b.bar(yellow, p + Vector3.UP * y, q + Vector3.UP * y, .05)
	var n := ceili(p.distance_to(q) / 1.8)
	for i in n + 1:
		var at := p.lerp(q, float(i) / n)
		b.block(yellow, at.x, at.y, at.z, Vector3(.05, 1.0, .05), 0, false)
	# People cannot step off, bullets pass between the bars: thin top and mid rail only.
	var along := (q - p).normalized()
	var xf := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (p + q) / 2 + Vector3.UP * 1.0)
	b.solid("metal", xf, Vector3(p.distance_to(q), .07, .07))
	b.solid("metal", xf.translated(Vector3.DOWN * .5), Vector3(p.distance_to(q), .07, .07))


func _container(x: float, y: float, z: float, yaw: float, color: Color, open := false) -> void:
	const L := 6.06
	const W := 2.44
	const H := 2.59
	var mat := Materials.get_material("paint", color, 2.4)
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))
	var put := func(at: Vector3, size: Vector3, m := mat, solid := false) -> void:
		b.box(m, base * Transform3D(Basis.IDENTITY, at), size, solid)
	b.casts = true
	if open:
		put.call(Vector3(0, .025, 0), Vector3(L, .05, W), wood, true)
		put.call(Vector3(0, H - .05, 0), Vector3(L, .1, W), mat, true)
		for s: float in [-1.0, 1.0]:
			put.call(Vector3(0, H / 2, s * (W / 2 - .06)), Vector3(L, H, .06), mat, true)
			for e: float in [-1.0, 1.0]:  # doors folded back against the sides
				put.call(Vector3(e * (L / 2 + .55), H / 2, s * (W / 2 + .03)), Vector3(1.1, H - .3, .06), mat, true)
	else:
		put.call(Vector3(0, H / 2, 0), Vector3(L - .1, H - .1, W - .1))
		b.solid("metal", base * Transform3D(Basis.IDENTITY, Vector3(0, H / 2, 0)), Vector3(L, H, W))
	# Corrugation, frame and door bars, too flat for a shadow of their own.
	b.casts = false
	for s: float in [-1.0, 1.0]:
		for i in 20:
			put.call(Vector3(-L / 2 + .3 + i * .287, H / 2, s * (W / 2 - .035)), Vector3(.15, H - .3, .05))
		for h: float in [.08, H - .08]:
			put.call(Vector3(0, h, s * (W / 2 - .06)), Vector3(L, .16, .12))
		for e: float in [-1.0, 1.0]:
			put.call(Vector3(e * (L / 2 - .08), H / 2, s * (W / 2 - .08)), Vector3(.16, H, .16))
	for e: float in [-1.0, 1.0]:
		put.call(Vector3(e * (L / 2 - .06), H - .08, 0), Vector3(.12, .16, W))
		if not open:
			put.call(Vector3(e * (L / 2 - .06), .08, 0), Vector3(.12, .16, W))
			for k: float in [-.85, -.35, .35, .85]:
				put.call(Vector3(e * (L / 2 + .02), H / 2, k), Vector3(.04, H - .2, .04), steel)
			put.call(Vector3(e * (L / 2 + .035), 1.1, 0), Vector3(.03, .05, 1.5), steel)
	b.casts = true


# Photographed objects: README. What they replaced had the same solid parts.

## A box full of `name`, as solid and as large as the box.
func _stack(name: String, at: Transform3D, size: Vector3) -> void:
	props.fill(name, at, size)
	var middle := at.translated_local(Vector3.UP * size.y / 2)
	b.solid("wood", middle, size)
	b.shade(wood, middle, size * .94)


func _crate(x: float, y: float, z: float, s: float, yaw: float) -> void:
	_stack("crate_small" if s < 1.05 else "crate", Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z)), Vector3.ONE * s)


func _barrier(x: float, z: float, yaw: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))
	var name := "barrier_striped" if (roundi(absf(x)) + roundi(absf(z))) % 3 == 0 else "barrier"
	var by := Vector3(1.49, 1.0, .62) / Props.size(name)
	for end: float in [-1.0, 1.0]:
		props.put(name, base * Transform3D(Basis(Vector3.UP, PI if end < 0 else 0.0) * Basis.from_scale(by), Vector3(end * .75, 0, 0)), false)
	for part: Array in [[.12, .24, .62], [.32, .2, .42], [.7, .6, .24]]:
		var at := base * Transform3D(Basis.IDENTITY, Vector3(0, part[0], 0))
		b.solid("hard", at, Vector3(3.0, part[1], part[2]))
		b.shade(concrete, at, Vector3(2.9, part[1], part[2] * .9))


func _drum(x: float, z: float, mat: Material) -> void:
	var name: String = "drum_red" if mat == yellow else ["drum_blue", "drum"][roundi(absf(x) * 10) % 2]
	var xf := Transform3D(Basis(Vector3.UP, x + z), Vector3(x, 0, z))
	props.put(name, xf.scaled_local(Vector3(.59, .89, .59) / Props.size(name)))
	var s := CylinderShape3D.new()
	s.radius = .29
	s.height = .88
	b.shape("metal", Transform3D(Basis.IDENTITY, Vector3(x, .44, z)), s)


## One thing, or a pile of `count`, with a box round it that is solid. `yaw` in degrees; at 0 its front is towards +z.
func _thing(name: String, x: float, y: float, z: float, yaw: float, kind: String, count := 1, casts := true) -> void:
	var size := Props.size(name)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	for i in count:
		var askew := Basis(Vector3.UP, sin(i * 2.4 + x) * .12 if i else 0.0)
		props.put(name, Transform3D(turn * askew, Vector3(x, y + i * size.y * .97, z)), casts)
	var tall := size.y * (1 + (count - 1) * .97)
	b.solid(kind, Transform3D(turn, Vector3(x, y + tall / 2, z)), Vector3(size.x * .94, tall, size.z * .94))


## One thing standing on `xf`, stretched to `size` (its own width, height and depth) if that is given,
## with a solid box of that size. An empty `kind` leaves it without one.
func _place(name: String, xf: Transform3D, kind: String, size := Vector3.ZERO) -> void:
	var by := Vector3.ONE if size == Vector3.ZERO else size / Props.size(name)
	props.put(name, xf.scaled_local(by))
	if kind:
		var full := Props.size(name) * by
		b.solid(kind, xf.translated_local(Vector3.UP * full.y / 2), full)


## A burned-out "van" or "jeep", its front towards -z of `xf`. When solid, bullets and looks pass
## through the empty windows, but people do not. Those out of reach need not be, and cast no shadow.
func _wreck(kind: String, xf: Transform3D, solid := true) -> void:
	props.put("wreck_" + kind, xf, solid)
	if not solid:
		return
	add_child(_scorch(xf))
	var part := func(y: float, z: float, size: Vector3) -> void:
		b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(0, y, z)), size)
	if kind == "van":
		part.call(.55, 0, Vector3(1.8, 1.06, 4.3))  # up to the windows
		part.call(1.76, .1, Vector3(1.6, .2, 3.9))  # roof
		for z: float in [-.95, .25, 1.45, 2.0]:  # posts
			for x: float in [-.8, .8]:
				b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.38, z)), Vector3(.12, .7, .14))
	else:
		part.call(.53, 0, Vector3(1.7, .98, 3.9))
		part.call(1.62, .75, Vector3(1.5, .18, 2.3))
		for z: float in [-.35, .5, 1.8]:
			for x: float in [-.72, .72]:
				b.solid("metal", xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.27, z)), Vector3(.12, .6, .14))


## Soot on the ground around a wreck, darkest under it, where the baked light is too coarse for its shadow.
func _scorch(xf: Transform3D) -> MeshInstance3D:
	if _soot == null:
		var noise := FastNoiseLite.new()
		noise.frequency = .06
		var img := Image.create_empty(64, 96, true, Image.FORMAT_RGBA8)
		for x in 64:
			for y in 96:
				var out := (Vector2(absf(x - 31.5) / 32, absf(y - 47.5) / 48) - Vector2(.42, .62)).max(Vector2.ZERO) / Vector2(.58, .38)
				img.set_pixel(x, y, Color(.012, .010, .009, .88 * smoothstep(.95, .0, out.length() + noise.get_noise_2d(x, y) * .5 * out.length())))
		img.generate_mipmaps()
		_soot = PlaneMesh.new()
		_soot.size = Vector2(3.6, 6.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = ImageTexture.create_from_image(img)
		_soot.material = m
	var node := MeshInstance3D.new()
	node.mesh = _soot
	node.transform = xf.translated_local(Vector3.UP * .045)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Tyres lying on each other.
func _tyres(x: float, z: float, count: int) -> void:
	for i in count:
		var lying := Basis(Vector3.UP, i * 1.3 + z) * Basis(Vector3.RIGHT, PI / 2)
		# Its foot is at the rim: once it lies down, half its width is below the middle.
		props.put("tyre", Transform3D(lying, Vector3(x, .083 + i * .16, z) - lying * Vector3(0, .3, 0)))
	var s := CylinderShape3D.new()
	s.radius = .29
	s.height = .16 * count
	b.shape("dirt", Transform3D(Basis.IDENTITY, Vector3(x, s.height / 2, z)), s)


func _pallets(x: float, z: float) -> void:
	var yaw := _rng.randf_range(-.2, .2)
	for i in 7:
		var base := Transform3D(Basis(Vector3.UP, yaw + _rng.randf_range(-.05, .05)), Vector3(x, i * .145, z))
		for k in 3:
			b.box(wood, base * Transform3D(Basis.IDENTITY, Vector3(0, .05, -.5 + k * .5)), Vector3(1.2, .09, .1), false)
		for k in 6:
			b.box(wood, base * Transform3D(Basis.IDENTITY, Vector3(-.52 + k * .208, .12, 0)), Vector3(.13, .025, 1.1), false)
	b.solid("wood", Transform3D(Basis(Vector3.UP, yaw), Vector3(x, .51, z)), Vector3(1.2, 1.02, 1.1))


func _fitting(at: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = Materials.glow(Color(1, .93, .82), 3.0)
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _probe(at: Vector3, size: Vector3, ambient: Color, energy: float) -> void:
	var p := ReflectionProbe.new()
	p.position = at
	p.size = size
	p.interior = true
	p.box_projection = true
	p.blend_distance = .6
	# The baked light is better than one colour for the whole room, which would hide it.
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED if scanned.known() else ReflectionProbe.AMBIENT_COLOR
	p.ambient_color = ambient
	p.ambient_color_energy = energy
	p.max_distance = 60
	add_child(p)
