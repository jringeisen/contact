class_name RoyaleView
extends Node3D
## Shows and sounds what only Closing Ground has: the helicopters in, parachutes, what lies about, the cars
## and the edge of the area. Only reads the match.

const NEAR := 34.0  ## metres within which things lying about are drawn
const FAR := 42.0  ## and beyond which they are put away again
const CLOTHS := [Color(.30, .33, .25), Color(.42, .37, .27), Color(.27, .30, .34)]
const OURS := Color(.22, .42, .62)
const GLINTS := {"gun": Color(1.0, .80, .42), "ammo": Color(.75, .90, .45), "armor": Color(.45, .72, 1.0), "frag": Color(1.0, .50, .32)}
const WALL_LOW := -25.0
const WALL_TALL := 190.0

var game: Match
var royale: Royale
var player: Soldier
var view: FirstPersonView
var effects: Effects

var _flyers := []
var _flown := false
var _canopies := {}  ## Soldier -> [node, seconds open]
var _dropped := []  ## canopies let go: [node, age, drift]
var _things := {}  ## loot id -> node
var _wait := 0.0
var _wall := MeshInstance3D.new()
var _wall_look := ShaderMaterial.new()
var _cars := []  ## [Car, node, sound of the engine, last place, how far the wheels have turned, steering, burnt, until the next puff]
var _models := {}  ## what is copied: transport, ammo, armor, frag, glint
var _rush: AudioStreamPlayer
var _glint_mats := {}


## Where someone's feet are on screen just now.
static func shown_feet(s: Soldier) -> Vector3:
	var at := s.get_global_transform_interpolated().origin
	var r := s.game.royale as Royale if s.game else null
	if r == null:
		return at
	match s.state.move:
		PlayerState.Move.RIDE:
			return r.rider_at(s, s.game.now() + Engine.get_physics_interpolation_fraction() - 1.0)
		PlayerState.Move.DRIVE, PlayerState.Move.SEAT:
			return (r.cars[s.state.car - 1] as Car).shown() * Car.SEATS[s.state.seat]
	return at


## How someone hangs under a parachute: tipped the way they glide.
static func hang(s: Soldier) -> Basis:
	var local := Basis(Vector3.UP, -s.state.yaw) * s.velocity
	return Basis(Vector3.BACK, clampf(-local.x * .02, -.3, .3)) * Basis(Vector3.RIGHT, clampf(local.z * .018, -.3, .3))


func setup(m: Match, p: Soldier, v: FirstPersonView, e: Effects) -> void:
	game = m
	royale = m.royale
	player = p
	view = v
	effects = e
	game.car_wrecked.connect(func(c: Car) -> void:
		Sfx.play_at("explosion", c.place().origin, 3, 90, .8))
	royale.loot_taken.connect(func(l: Royale.Loot, by: Soldier) -> void:
		if by and by != player:
			Sfx.play_at("switch" if l.kind == "gun" else "shell_in", l.at, -8, 14))
	royale.area_news.connect(func(what: String) -> void:
		if what == "closing":
			Sfx.play_ui("closing", -9))


func _ready() -> void:
	_models = {"ammo": FieldModels.thing("ammo"), "armor": FieldModels.thing("armor"), "frag": FieldModels.thing("frag"), "transport": FieldModels.transport()}
	for i in Royale.FLYERS:
		var n: Node3D = _models.transport.duplicate()
		add_child(n)
		_flyers.append(n)
		_sound(n, "rotor", -5.0 if royale.berth(player)[0] == i else -1.0, 45.0)
	for c in royale.cars:
		var n := FieldModels.car(c.id % 2 == 0)
		add_child(n)
		_cars.append([c, n, null, c.place().origin, 0.0, 0.0, false, 0.0])
	var ring := CylinderMesh.new()
	ring.top_radius = 1.0
	ring.bottom_radius = 1.0
	ring.height = 1.0
	ring.radial_segments = 160
	ring.rings = 1
	ring.cap_top = false
	ring.cap_bottom = false
	_wall.mesh = ring
	_wall_look.shader = preload("res://scripts/view/edge.gdshader")
	_wall.material_override = _wall_look
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_rush = AudioStreamPlayer.new()
	_rush.stream = _loop("air_rush")
	_rush.volume_db = -60
	add_child(_rush)


func _exit_tree() -> void:
	for n: Node3D in _models.values():
		n.queue_free()


func _loop(sound: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % sound).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s


func _sound(to: Node3D, sound: String, db: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _loop(sound)
	p.volume_db = db
	p.unit_size = reach / 5
	p.max_distance = reach * 5
	p.autoplay = true
	to.add_child(p)
	return p


func _process(delta: float) -> void:
	if game == null:
		return
	var now := game.now() + Engine.get_physics_interpolation_fraction() - 1.0
	_fly(now, delta)
	_open_canopies(delta)
	_wait -= delta
	if _wait <= 0.0:
		_wait = .1
		_lay_out()
	_build_one()
	_draw_wall(now)
	for row: Array in _cars:
		_show_car(row, delta)
	var fast := player.velocity.length() if player.state.alive and player.state.move in [PlayerState.Move.FALL, PlayerState.Move.CHUTE, PlayerState.Move.RIDE] else 0.0
	if fast > 1.0 and not _rush.playing:
		_rush.play()
	_rush.volume_db = lerpf(_rush.volume_db, lerpf(-26.0, -4.0, clampf(fast / 55.0, 0, 1)) if fast > 1.0 else -60.0, 1 - exp(-delta * 5))
	_rush.pitch_scale = lerpf(.8, 1.25, clampf(fast / 60.0, 0, 1))
	if _rush.playing and _rush.volume_db < -55.0:
		_rush.stop()


func _fly(now: float, delta: float) -> void:
	if _flown:
		return
	if now / Royale.TICKS > royale.off_land + 14.0:
		_flown = true
		for n: Node3D in _flyers:
			n.queue_free()
		_flyers.clear()
		return
	for i in _flyers.size():
		var n: Node3D = _flyers[i]
		n.global_transform = royale.flyer(i, now)
		n.get_node("rotor").rotation.y += delta * 31.0
		n.get_node("tail_rotor").rotation.x += delta * 60.0


func _open_canopies(delta: float) -> void:
	for s in game.soldiers:
		var open := s.state.alive and s.state.move == PlayerState.Move.CHUTE
		if open and not _canopies.has(s):
			var ours := s.state.team == player.state.team
			var n := FieldModels.canopy(OURS if ours else CLOTHS[s.state.team % CLOTHS.size()], CLOTHS[(s.state.team + 1) % CLOTHS.size()] if not ours else Color(.75, .77, .78))
			add_child(n)
			_canopies[s] = [n, 0.0]
			if s == player:
				Sfx.play_ui("canopy", -4)
			else:
				Sfx.play_at("canopy", s.global_position, 0, 40)
		elif not open and _canopies.has(s):
			_dropped.append([_canopies[s][0], 0.0, Basis(Vector3.UP, s.state.yaw) * Vector3(randf_range(-1, 1), 0, 2.5)])
			_canopies.erase(s)
		if open:
			var row: Array = _canopies[s]
			row[1] += delta
			var k := 1 - pow(1 - clampf(row[1] / .9, 0, 1), 3)
			var yaw := view.input.yaw if s == player else s.state.yaw
			row[0].global_transform = Transform3D(Basis(Vector3.UP, yaw) * hang(s), shown_feet(s))
			row[0].scale = Vector3(lerpf(.12, 1.0, k), lerpf(.75, 1.0, minf(1, k * 1.5)), lerpf(.25, 1.0, k))
	for row: Array in _dropped:  # empties and falls over
		row[1] += delta
		var n: Node3D = row[0]
		var k: float = clampf(row[1] / 1.6, 0, 1)
		n.global_position += row[2] * delta
		n.rotation.x = lerpf(0.0, 1.45, k * k)
		n.scale = Vector3(1 - k * .25, lerpf(1.0, .45, k), lerpf(1.0, .35, k))
		if row[1] > 1.6:
			n.queue_free()
	_dropped = _dropped.filter(func(row: Array) -> bool: return row[1] <= 1.6)


# --- What lies about --------------------------------------------------------

var _missing: Array[Royale.Loot] = []  ## to be built, nearest first


func _lay_out() -> void:
	var here := view.camera.global_position
	for id: int in _things.keys():
		var l: Royale.Loot = royale.loot.get(id)
		if l == null or l.at.distance_to(here) > FAR:
			_things[id].queue_free()
			_things.erase(id)
	_missing = royale.near(here, NEAR).filter(func(l: Royale.Loot) -> bool: return not _things.has(l.id))
	_missing.sort_custom(func(a: Royale.Loot, b: Royale.Loot) -> bool: return a.at.distance_squared_to(here) < b.at.distance_squared_to(here))


## No more than one thing a picture, so that arriving somewhere never stutters.
func _build_one() -> void:
	while _missing:
		var l: Royale.Loot = _missing.pop_front()
		if royale.loot.get(l.id) == l and not _things.has(l.id):
			_things[l.id] = _build(l)
			return


func _build(l: Royale.Loot) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = l.at
	n.rotation.y = hash(l.id) % 628 / 100.0
	if l.kind == "gun":
		var g := RifleModel.new(false, l.gun, l.build)
		n.add_child(g)
		# On its side, with the middle of it over the place.
		g.transform = Transform3D(Basis(Vector3.BACK, PI / 2 - .06), Vector3(0, .032, .12 if g.pistol else .10 - g.muzzle.position.z * .25))
	else:
		n.add_child(_models[l.kind].duplicate())
	Materials.light(n)
	for mi: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glint := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (.62 if l.kind == "gun" else .46)
	glint.mesh = q
	glint.material_override = _glint(l.kind)
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.position.y = .14
	n.add_child(glint)
	return n


## A faint light round a thing, so that it is seen in the grass or in a dark room.
func _glint(kind: String) -> StandardMaterial3D:
	if not _glint_mats.has(kind):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = effects._spot([0, .25, .6, 1], [Color(1, 1, 1, .55), Color(1, 1, 1, .22), Color(1, 1, 1, .06), Color(1, 1, 1, 0)])
		m.albedo_color = Color(GLINTS[kind], .55)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = NEAR
		m.distance_fade_max_distance = NEAR * .6
		_glint_mats[kind] = m
	return _glint_mats[kind]


# --- The area ---------------------------------------------------------------

func _draw_wall(now: float) -> void:
	var a := royale.area(now)
	_wall.visible = a[1] > .3
	var wide: float = maxf(.3, a[1])
	_wall.global_transform = Transform3D(Basis.from_scale(Vector3(wide, WALL_TALL, wide)), Vector3(a[0].x, WALL_LOW + WALL_TALL / 2, a[0].z))
	_wall_look.set_shader_parameter("radius", wide)


# --- Cars -------------------------------------------------------------------

func _show_car(row: Array, delta: float) -> void:
	var c: Car = row[0]
	var n: Node3D = row[1]
	var here := c.shown()
	n.global_transform = here
	if c.gone:
		if not row[6]:
			row[6] = true
			FieldModels.burn(n)
			if row[2]:
				row[2].queue_free()
				row[2] = null
			var fire := Blaze.new()
			n.add_child(fire)
			fire.flames([[Vector3(.1, .6, -1.1), 1.0], [Vector3(-.3, .5, .5), .8]])
			fire.smoke(Vector3(0, .9, -.4), 16.0, Vector3(3.0, 0, 1.0), 20)
			fire.crackle(Vector3.UP, -6, 26)
		return
	var d := c.driver()
	if d and row[2] == null:
		row[2] = _sound(n, "engine", -3.0 if player.state.car == c.id + 1 else 0.0, 40.0)
		Sfx.play_at("action_heavy", here.origin, -8, 20, .7)
	elif d == null and row[2]:
		row[2].queue_free()
		row[2] = null
	var went: float = (here.origin - row[3]).dot(-here.basis.z) if here.origin.distance_to(row[3]) < 4.0 else 0.0
	row[3] = here.origin
	row[4] = fmod(row[4] - went / FieldModels.WHEEL, TAU)
	var speed := c.speed()
	if row[2]:
		row[2].pitch_scale = lerpf(row[2].pitch_scale, .8 + fmod(speed, 9.0) * .07 + speed * .028, 1 - exp(-delta * 7))
	# Which way the front wheels point, from how the car turns.
	var turned: float = angle_difference(n.get_meta("yaw", 0.0), here.basis.get_euler().y)
	n.set_meta("yaw", here.basis.get_euler().y)
	var steer: float = clampf(atan(turned * Car.BASE / went), -.6, .6) if absf(went) > .01 and absf(turned) < .3 else row[5]
	row[5] = lerpf(row[5], steer if d else 0.0, 1 - exp(-delta * 9))
	for i in 4:
		var w: Node3D = n.get_node("wheel%d" % i)
		w.rotation.y = row[5] if i < 2 else 0.0
		w.get_node("turn").rotation.x = row[4]
	n.get_node("steer").basis = Basis(Vector3.RIGHT, -.95 + PI / 2) * Basis(Vector3.UP, row[5] * 2.5)
	row[7] -= delta
	if row[7] <= 0.0:
		row[7] = .16
		var weak: bool = c.health < float(Tuning.royale().car_health) * .4
		if weak:
			effects.smoke(here * Vector3(0, 1.1, -1.4))
		if d and speed > 7.0 and not game.level.on_road(here.origin) and absf(game.level.ground(here.origin) - here.origin.y) < .5:
			effects.dust(here * Vector3(-.6 if randf() < .5 else .6, .1, 1.7))
