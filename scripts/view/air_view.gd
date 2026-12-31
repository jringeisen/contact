class_name AirView
extends Node3D
## Shows and sounds everything called in from above, and where an airstrike would land
## while the player is choosing. Only reads the match.

const JET_SPEED := 150.0
const JET_SEEN := 2.6  ## seconds either side of passing over
const BOMB_TIME := 1.15  ## seconds a bomb is seen falling
const SHELL_TIME := .5
const SHELL_INSIDE := .12  ## the same for one that has come through a ceiling
const GOOD := Color(.55, .85, 1.0, .85)

var game: Match
var player: Soldier
var input: LocalInput
var effects: Effects

var _models := {}  ## one of each, built when the round starts and copied in it
var _craft := {}  ## Support -> node
var _bombs := {}  ## Support.Falling -> node
var _wrecks := []  ## [node, speed, age, until the next puff]
var _guns := {}  ## crewed Support -> [seconds since its last shot, shots shown, barrel speed, sound of firing, of turning]
var _marker := Node3D.new()
var _paint := StandardMaterial3D.new()


func setup(p_match: Match, p_player: Soldier, p_input: LocalInput, p_effects: Effects) -> void:
	game = p_match
	player = p_player
	input = p_input
	effects = p_effects
	if game.level.indoors:
		for key: String in ["helicopter", "gunship"]:
			_models[key].queue_free()
			_models[key] = AirModels.gun_drone(key == "gunship")
		_models.attack_drone = AirModels.drone()
	game.support_called.connect(_on_called)
	game.support_ended.connect(_on_ended)
	game.support_fired.connect(_on_fired)
	game.incoming.connect(_on_incoming)


func _init() -> void:
	_models = {"helicopter": AirModels.helicopter(), "gunship": AirModels.helicopter(true), "jet": AirModels.jet(), "bomb": AirModels.bomb(), "shell": AirModels.bomb(true)}


func _exit_tree() -> void:
	for n: Node3D in _models.values():
		n.queue_free()


func _ready() -> void:
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.albedo_color = GOOD
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.no_depth_test = true
	add_child(_marker)
	_marker.hide()


## Built when aiming begins, as the number of bombs can be changed.
func _draw_marker() -> void:
	for c in _marker.get_children():
		c.queue_free()
	var t := Tuning.streaks()
	var n := int(t.airstrike_bombs)
	for i in n:
		var ring := TorusMesh.new()
		ring.inner_radius = 1.25
		ring.outer_radius = 1.45
		ring.rings = 28
		ring.ring_segments = 4
		var mi := Parts.add(_marker, ring, _paint, Vector3((i - (n - 1) / 2.0) * float(t.airstrike_spacing), .08, 0), Vector3.ZERO, false)
		mi.scale.y = .2
	var bar := BoxMesh.new()
	bar.size = Vector3(maxf(.1, (n - 1) * float(t.airstrike_spacing)), .02, .12)
	Parts.add(_marker, bar, _paint, Vector3(0, .08, 0), Vector3.ZERO, false)


## One of everything in view, so that nothing is prepared in a fight.
func rehearse(at: Vector3) -> void:
	var here := Node3D.new()
	add_child(here)
	here.global_position = at
	here.scale = Vector3.ONE * .1
	for n: Node3D in _models.values():
		here.add_child(n.duplicate())
	_draw_marker()
	_marker.global_position = at
	_marker.show()
	set_process(false)


func rehearsed() -> void:
	for c in get_children():
		if c != _marker and c not in _craft.values() and c not in _bombs.values():
			c.queue_free()
	_marker.hide()
	set_process(true)


## The tick on screen right now.
func _now() -> float:
	return game.now() + Engine.get_physics_interpolation_fraction() - 1.0


func _on_called(sup: Support) -> void:
	var n: Node3D
	match sup.kind:
		Support.Kind.HELICOPTER:
			n = _models["gunship" if sup.crewed else "helicopter"].duplicate()
			var own := sup.crewed and sup.owner == player
			_add_sound(n, "drone" if sup.small() else "rotor", -9.0 if own else 2.0, 25.0 if sup.small() else 45.0, true)
			if sup.crewed:
				var gun: Node3D = n.get_node("minigun")
				_guns[sup] = [9.0, 0, 0.0, _add_sound(gun, "minigun", 0.0 if own else 5.0, 80.0, true, false), _add_sound(gun, "minigun_spin", -11.0 if own else -6.0, 25.0, true, false)]
		Support.Kind.AIRSTRIKE:
			if sup.small():
				return  # the drones themselves are what falls
			n = _models.jet.duplicate()
			_add_sound(n, "jet", 6.0, 70.0, false)
		_:
			return
	add_child(n)
	if sup.kind == Support.Kind.HELICOPTER:
		n.add_to_group("washes")
	_craft[sup] = n
	_place(sup, n)


func _add_sound(to: Node3D, sound: String, db: float, reach: float, loop: bool, now := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStreamWAV = load("res://audio/%s.wav" % sound)
	if loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.volume_db = db
	p.unit_size = reach / 5
	p.max_distance = reach * 5
	p.autoplay = now
	to.add_child(p)
	return p


func _on_ended(sup: Support, by: Soldier) -> void:
	var n: Node3D = _craft.get(sup)
	_craft.erase(sup)
	if _guns.has(sup):
		_guns[sup][3].stop()
		_guns[sup][4].stop()
		_guns.erase(sup)
	if n == null:
		return
	if by == null:
		n.queue_free()
		return
	# Shot down: it spins into the ground, for show only.
	effects.explode(n.global_position, 1.0, false)
	Sfx.play_at("explosion", n.global_position, 2, 90, 1.1)
	_wrecks.append([n, sup.place(game.now()) - sup.place(game.now() - 1), 0.0, 0.0])
	_wrecks[-1][1] *= 60.0


func _on_fired(sup: Support, from: Vector3, to: Vector3, normal: Vector3, kind: String) -> void:
	if _guns.has(sup):
		_show_minigun(sup, to, normal, kind)
		return
	effects.tracer(from, to)
	effects.impact(to, normal, kind, true, randf() < .4)
	Sfx.play_at("shot_50", from, -3, 70, 1.35)


## At this rate not every round needs a streak, a flash and a sound of its own.
func _show_minigun(sup: Support, to: Vector3, normal: Vector3, kind: String) -> void:
	var g: Array = _guns[sup]
	var muzzle: Node3D = _craft[sup].get_node("minigun/muzzle")
	g[0] = 0.0
	g[1] += 1
	if g[1] % 2 == 0:
		effects.muzzle_flash(muzzle, false, .55 if sup.owner == player else 1.0, .35)
	if g[1] % 3 == 0:
		effects.tracer(muzzle.global_position, to)
	if g[1] % 2 == 0 or kind in ["body", "air"]:
		effects.impact(to, normal, kind, true, g[1] % 4 == 0)


## Points the minigun where its gunner aims, and turns its barrels.
func _work_minigun(sup: Support, n: Node3D, now: float, delta: float) -> void:
	var g: Array = _guns[sup]
	g[0] += delta
	var firing: bool = g[0] < .09
	var aboard := sup.owner.ride() == sup
	var turning := firing or (aboard and sup.owner == player and player.state.spin > 0.0)
	g[2] = move_toward(g[2], 1.0 if turning else 0.0, delta / (.3 if turning else .9))
	var gun: Node3D = n.get_node("minigun")
	if n.has_node("mast"):
		n.get_node("mast").visible = not (aboard and sup.owner == player)
	if aboard:
		var own := sup.owner == player
		var aim := Vector2(input.yaw, input.pitch) if own else sup.hold_aim(sup.owner.state.yaw, sup.owner.state.pitch, now)
		gun.global_transform = sup.gun_pose(now, aim.x, aim.y)
	gun.get_node("barrels").rotation.z += delta * 47.0 * g[2]
	if g[3].playing and not firing:
		Sfx.play_at("echo_out", gun.global_position, -4, 70)
	if g[3].playing != firing:
		g[3].playing = firing
	if g[4].playing != (g[2] > .02):
		g[4].playing = g[2] > .02
	g[4].pitch_scale = lerpf(.45, 1.0, g[2])


func _on_incoming(f: Support.Falling) -> void:
	var left := (f.lands - game.now()) / 60.0
	if game.level.indoors:
		_come_inside(f, left)
		return
	if f.kind == Support.Kind.BARRAGE:
		Sfx.play_at("incoming", f.at + Vector3.UP * 2, 0, 45)
	elif f.at.distance_to(player.global_position) < 40.0:
		get_tree().create_timer(maxf(.01, left - 1.2), false).timeout.connect(func() -> void: Sfx.play_at("incoming", f.at + Vector3.UP * 2, -4, 45, 1.1))
	var n: Node3D = _models["shell" if f.kind == Support.Kind.BARRAGE else "bomb"].duplicate()
	n.hide()
	add_child(n)
	_bombs[f] = n


## Under a roof: attack drones that whoever called them lets go, or shells that break through the ceiling.
func _come_inside(f: Support.Falling, left: float) -> void:
	var up := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(f.at + Vector3.UP, f.at + Vector3.UP * 25.0, Soldier.LAYER_WORLD))
	var roof: float = up.position.y - f.at.y if up else 4.0
	var n: Node3D
	if f.kind == Support.Kind.BARRAGE:
		Sfx.play_at("incoming", f.at + Vector3.UP * 2, 0, 45)
		n = _models.shell.duplicate()
		n.set_meta("roof", roof)
		get_tree().create_timer(maxf(.01, left - SHELL_INSIDE), false).timeout.connect(func() -> void:
			effects.impact(f.at + Vector3.UP * roof, Vector3.DOWN, "hard", false)
			Sfx.play_at("impact_hard", f.at + Vector3.UP * roof, 4, 40, .6))
	else:
		n = _models.attack_drone.duplicate()
		n.set_meta("from", f.by.global_position + Vector3.UP * 2.1)
		n.set_meta("takes", left)
		_add_sound(n, "drone", -4, 18, true)
	n.hide()
	add_child(n)
	_bombs[f] = n


func _show_inside(f: Support.Falling, n: Node3D, left: float) -> void:
	if f.kind == Support.Kind.BARRAGE:
		n.visible = left < SHELL_INSIDE
		n.global_position = f.at + Vector3.UP * n.get_meta("roof") * left / SHELL_INSIDE
		n.look_at(f.at + Vector3(.01, -1, 0), Vector3.RIGHT)
		return
	# Off over the caller's head, then down on the target.
	var from: Vector3 = n.get_meta("from")
	var t := clampf(1 - left / float(n.get_meta("takes")), 0, 1)
	n.visible = true
	var at := func(k: float) -> Vector3:
		var p := from.lerp(f.at, smoothstep(0, 1, k))
		p.y = lerpf(from.y + .5 * sin(PI * minf(1, k * 1.4)), f.at.y, pow(k, 5))
		return p
	n.global_position = at.call(t)
	var way: Vector3 = at.call(minf(1, t + .03)) - at.call(maxf(0, t - .03))
	if Vector2(way.x, way.z).length() > .01:
		n.look_at(n.global_position + way, Vector3.UP)
	for r: Node3D in n.get_node("rotors").get_children():
		r.rotation.y = fmod(left * 90.0, TAU)


func _jet_height() -> float:
	return game.level.sky + 1.0


func _place(sup: Support, n: Node3D) -> void:
	var now := _now()
	if sup.kind == Support.Kind.HELICOPTER:
		n.global_transform = sup.pose(now)
		return
	var t := Tuning.streaks()
	var over: float = sup.age(now) - float(t.airstrike_delay) + BOMB_TIME * .8  # it lets go before they land
	n.visible = absf(over) < JET_SEEN
	n.global_transform = Transform3D(Basis.looking_at(sup.along) * Basis(Vector3.BACK, .12), sup.at + sup.along * over * JET_SPEED + Vector3.UP * _jet_height())


func _process(delta: float) -> void:
	var now := _now()
	for sup: Support in _craft:
		var n: Node3D = _craft[sup]
		_place(sup, n)
		if sup.kind == Support.Kind.HELICOPTER:
			if sup.small():
				for r: Node3D in n.get_node("rotors").get_children():
					r.rotation.y += delta * 60.0
			else:
				n.get_node("rotor").rotation.y += delta * 31.0
				n.get_node("tail_rotor").rotation.x += delta * 60.0
			if _guns.has(sup):
				_work_minigun(sup, n, now, delta)
	for f: Support.Falling in _bombs.keys():
		var n: Node3D = _bombs[f]
		var left := (f.lands - now) / 60.0
		if left <= 0.0:
			n.queue_free()
			_bombs.erase(f)
			continue
		if game.level.indoors:
			_show_inside(f, n, left)
			continue
		var shell: bool = f.kind == Support.Kind.BARRAGE
		var share := left / (SHELL_TIME if shell else BOMB_TIME)
		n.visible = share <= 1.0
		var slant := Vector3(12, 60, 7) if shell else Vector3(0, _jet_height(), 0)
		# A bomb gathers speed; a shell arrives at full speed.
		var high := share if shell else 1 - (1 - share) * (1 - share)
		n.global_position = f.at + slant * high
		n.look_at(f.at + Vector3(.01, -1, 0) - slant * .1, Vector3.RIGHT)
	_fall(delta)
	_show_marker()


func _fall(delta: float) -> void:
	for w: Array in _wrecks.duplicate():
		var n: Node3D = w[0]
		w[1].y -= 9.0 * delta
		w[2] += delta
		w[3] -= delta
		n.global_position += w[1] * delta
		n.rotate_y(delta * minf(7.0, w[2] * 5))
		n.rotate_object_local(Vector3.RIGHT, -delta * .35)
		if w[3] <= 0.0:
			w[3] = .07
			effects.smoke(n.global_position)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP, n.global_position + Vector3.DOWN * 1.2, Soldier.LAYER_WORLD))
		if hit or w[2] > 5.0:
			effects.explode(n.global_position, 1.5)
			Sfx.play_at("explosion", n.global_position, 5, 110, .85)
			n.queue_free()
			_wrecks.erase(w)


func _show_marker() -> void:
	var spot := Vector3.INF
	if input.choosing_strike and player.state.alive:
		var look := Basis.from_euler(Vector3(input.pitch, input.yaw, 0)) * Vector3.FORWARD
		spot = game.strike_spot(player.get_global_transform_interpolated().origin + Vector3.UP * player.shown_eye_height(), look)
		if spot != Vector3.INF:
			if not _marker.visible:
				_draw_marker()
			_marker.global_transform = Transform3D(Basis(Vector3.UP, input.yaw), spot)
	_marker.visible = spot != Vector3.INF
	input.strike_ok = _marker.visible
