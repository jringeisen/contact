class_name AirView
extends Node3D
## Shows and sounds everything called in from above, and where an airstrike would land
## while the player is choosing. Only reads the match.

const JET_SPEED := 150.0
const JET_SEEN := 2.6  ## seconds either side of passing over
const BOMB_TIME := 1.15  ## seconds a bomb is seen falling
const SHELL_TIME := .5
const GOOD := Color(.55, .85, 1.0, .85)

var game: Match
var player: Soldier
var input: LocalInput
var effects: Effects

var _models := {}  ## one of each, built when the round starts and copied in it
var _craft := {}  ## Support -> node
var _bombs := {}  ## Support.Falling -> node
var _wrecks := []  ## [node, speed, age, until the next puff]
var _marker := Node3D.new()
var _paint := StandardMaterial3D.new()


func setup(p_match: Match, p_player: Soldier, p_input: LocalInput, p_effects: Effects) -> void:
	game = p_match
	player = p_player
	input = p_input
	effects = p_effects
	game.support_called.connect(_on_called)
	game.support_ended.connect(_on_ended)
	game.support_fired.connect(_on_fired)
	game.incoming.connect(_on_incoming)


func _init() -> void:
	_models = {"helicopter": AirModels.helicopter(), "jet": AirModels.jet(), "bomb": AirModels.bomb(), "shell": AirModels.bomb(true)}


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
			n = _models.helicopter.duplicate()
			_add_sound(n, "rotor", 2.0, 45.0, true)
		Support.Kind.AIRSTRIKE:
			n = _models.jet.duplicate()
			_add_sound(n, "jet", 6.0, 70.0, false)
		_:
			return
	add_child(n)
	_craft[sup] = n
	_place(sup, n)


func _add_sound(to: Node3D, sound: String, db: float, reach: float, loop: bool) -> void:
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
	p.autoplay = true
	to.add_child(p)


func _on_ended(sup: Support, by: Soldier) -> void:
	var n: Node3D = _craft.get(sup)
	_craft.erase(sup)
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


func _on_fired(_sup: Support, from: Vector3, to: Vector3, normal: Vector3, kind: String) -> void:
	effects.tracer(from, to)
	effects.impact(to, normal, kind, true, randf() < .4)
	Sfx.play_at("shot_heavy", from, -3, 70, 1.35)


func _on_incoming(f: Support.Falling) -> void:
	var left := (f.lands - game.now()) / 60.0
	if f.kind == Support.Kind.BARRAGE:
		Sfx.play_at("incoming", f.at + Vector3.UP * 2, 0, 45)
	elif f.at.distance_to(player.global_position) < 40.0:
		get_tree().create_timer(maxf(.01, left - 1.2), false).timeout.connect(func() -> void: Sfx.play_at("incoming", f.at + Vector3.UP * 2, -4, 45, 1.1))
	var n: Node3D = _models["shell" if f.kind == Support.Kind.BARRAGE else "bomb"].duplicate()
	n.hide()
	add_child(n)
	_bombs[f] = n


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
			n.get_node("rotor").rotation.y += delta * 31.0
			n.get_node("tail_rotor").rotation.x += delta * 60.0
	for f: Support.Falling in _bombs.keys():
		var n: Node3D = _bombs[f]
		var left := (f.lands - now) / 60.0
		if left <= 0.0:
			n.queue_free()
			_bombs.erase(f)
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
