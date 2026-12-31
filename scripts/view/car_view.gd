class_name CarView
extends Node3D
## One jeep of Closing Ground as it is seen and heard: its wheels, its engine, and what crashes have done to it.
## What happens in a crash is worked out by Car; this shows it from the word that comes with `Match.impact`
## and from how damaged each side is, so that it looks alike on every computer.

## Part of the model -> [what it hangs from, side of the damage, bent from, off from, how it hangs once bent].
## The damage is Car.ruin, 0 to 1.
const PARTS := {
	"bumper": [Vector3(-.55, .52, -1.64), Impact.Zone.FRONT, .30, .70, Vector3(.05, .09, -.15)],
	"hood": [Vector3(0, 1.10, -.53), Impact.Zone.FRONT, .40, 1.0, Vector3(.24, .04, .02)],
	"screen": [Vector3(0, 1.10, -.53), Impact.Zone.FRONT, .40, 2.0, Vector3(.26, .04, .02)],
	"fender_l": [Vector3(-.62, .92, -.74), Impact.Zone.LEFT, .25, .80, Vector3(-.16, .10, .16)],
	"fender_r": [Vector3(.62, .92, -.74), Impact.Zone.RIGHT, .25, .80, Vector3(-.16, -.10, -.16)],
	"tools": [Vector3(-.80, .82, .30), Impact.Zone.LEFT, .15, .45, Vector3(.22, 0, 0)],
	"spare": [Vector3(.374, .62, 1.80), Impact.Zone.REAR, .30, .70, Vector3(.30, 0, .10)],
}
const MOST_DENTS := 8
const FRONT_AXLE := Vector3(0, .42, -1.114)
const SPRING := 12.0  ## how fast it rocks, radians a second
const DAMP := .42  ## share of what would stop it rocking at once

var car: Car
var game: Match
var player: Soldier
var view: FirstPersonView
var effects: Effects
var model: Node3D

var _skins: Array[ShaderMaterial] = []
var _glass: ShaderMaterial
var _hung := {}  ## part -> what it hangs from
var _dents := PackedVector4Array()
var _pushes := PackedVector4Array()
var _lamps := [true, true]
var _pane := true
var _engine: AudioStreamPlayer3D
var _bad: AudioStreamPlayer3D
var _scrape: AudioStreamPlayer3D
var _scraping := 0.0  ## seconds that it is still heard
var _scraped := [Vector3.ZERO, Vector3.UP, "hard"]  ## where on the car, the way out of the surface, what it is
var _stalled := 0.0
var _was_dead := false
var _burnt := false
var _last := Vector3.ZERO
var _rolled := 0.0
var _steer := 0.0
var _yaw := 0.0
var _puff := 0.0
var _spark := 0.0
var _time := 0.0
var _tip := Vector3.ZERO  ## forward or back, side to side, and up, as it rocks
var _tip_v := Vector3.ZERO
var _pusher := AnimatableBody3D.new()  ## shoves the dead aside; nothing else feels it


func setup(c: Car, field: RoyaleView) -> void:
	car = c
	game = field.game
	player = field.player
	view = field.view
	effects = field.effects
	_last = c.place().origin
	_build()
	_pusher.collision_layer = Ragdoll.PUSHER
	_pusher.collision_mask = 0
	_pusher.sync_to_physics = false
	_pusher.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pusher.top_level = true
	# From the bumper to the cowl as high as the hood, and lower behind it. Whoever lies flat is passed over.
	for box: Array in [[Vector3(1.60, .62, 1.30), Vector3(0, .76, -1.12)], [Vector3(1.60, .50, 2.3), Vector3(0, .72, .70)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[0]
		shape.position = box[1]
		_pusher.add_child(shape)
	add_child(_pusher)
	_pusher.global_transform = c.place()


func _build() -> void:
	if model:
		model.queue_free()
	model = FieldModels.car()
	add_child(model)
	model.add_to_group("pushes")
	model.set_meta("pushes", 2.0)
	_skins.clear()
	_hung.clear()
	_dents.clear()
	_pushes.clear()
	_lamps = [true, true]
	_pane = true
	_burnt = false
	_was_dead = false
	car.lean = Transform3D.IDENTITY
	_tip = Vector3.ZERO
	_tip_v = Vector3.ZERO
	var own := {}  # a jeep's paint is its own once it is dented
	var body: Node3D = model.get_node("body")
	for part: MeshInstance3D in body.get_children():
		for i in part.mesh.get_surface_count():
			var mat := part.get_surface_override_material(i)
			if not mat is ShaderMaterial:
				continue
			if not own.has(mat):
				own[mat] = mat.duplicate()
				if part.name == "glass":
					_glass = own[mat]
				else:
					_skins.append(own[mat])
			part.set_surface_override_material(i, own[mat])
	for name_: String in PARTS:
		var hook := Node3D.new()
		hook.position = PARTS[name_][0]
		body.add_child(hook)
		var part: Node3D = body.get_node(name_)
		part.reparent(hook, false)
		part.position = -hook.position
		if name_ == "screen":
			var glass: Node3D = body.get_node("glass")
			glass.reparent(hook, false)
			glass.position = -hook.position
		_hung[name_] = hook


func _physics_process(_delta: float) -> void:
	var here := car.place()
	_pusher.global_transform = here
	var speed := car.speed()
	if speed < 1.0 or car.gone:
		return
	var into := here.affine_inverse()
	for r in Ragdoll.lying:
		if r.put_away or r.bumped > 0.0 or r.acting:
			continue
		var p: Vector3 = into * (r.bodies.pelvis as RigidBody3D).global_position
		if absf(p.x) < .95 and absf(p.z) < 1.6 and p.y < .55:
			_drive_over(r, p, speed)


## A wheel goes over someone on the ground: felt, but it holds nothing up.
func _drive_over(r: Ragdoll, p: Vector3, speed: float) -> void:
	r.bumped = .7
	var hard := clampf(speed / 14.0, .25, 1.0)
	_tip_v += Vector3(.30 * signf(p.z), .45 * signf(p.x), .55) * hard
	var way := car.place().basis * Vector3.FORWARD * speed
	for part: String in ["pelvis", "torso"]:
		(r.bodies[part] as RigidBody3D).linear_velocity += way * .16 + Vector3.UP * .4 * hard
	Sfx.play_at("impact_body", car.place() * p, lerpf(-8, 0, hard), 30, .75)
	if player.state.car == car.id + 1:
		view.crash(.10 * hard, Vector3.UP)


# --- A crash ----------------------------------------------------------------

func crash(h: Impact) -> void:
	var t := Tuning.crash()
	var s := h.strength()
	var db := lerpf(t.quietest_db, t.loudest_db, pow(s, .55))
	var here := car.shown()
	var ours := player.state.car == car.id + 1
	if h.tier == Impact.Tier.SCRAPE or (h.along > 6.0 and h.victim < 0 and h.broke < 0):
		_scraping = .34
		_scraped = [h.local, here.basis.inverse() * h.normal, h.surface]
	if h.tier == Impact.Tier.SCRAPE:
		_dent(h, .012, .40)
		if ours:
			view.crash(.05, h.normal)
		return
	if h.victim >= 0:
		Sfx.play_at("crash_body", h.at, db + 3.0, 60, lerpf(1.12, .9, s))
		if h.tier >= Impact.Tier.MEDIUM:
			effects.impact(h.at, h.normal, "body", false, false)
			if h.normal.y > .9:  # under the wheels
				_rock(h, .3)
			else:
				_dent(h, lerpf(.015, .05, s), .34)
				_rock(h, s * .22)
		_shake_near(h, s * (.30 if h.tier >= Impact.Tier.MEDIUM else .10), ours)
		if h.victim == player.state.id:
			view.crash(.35 + .5 * s, h.velocity)
		return
	if h.broke >= 0:
		var thing := game.level.breakables[h.broke]
		Sfx.play_at("crash_crate", thing.middle, db + 5.0, 60)
		effects.shatter(thing, h.velocity)
		_dent(h, .03, .4)
		_rock(h, s * .3)
		_shake_near(h, s * .4, ours)
		return
	var kind: String = {"wood": "crash_wood", "metal": "crash_metal", "car": "crash_metal"}.get(h.surface, "crash_concrete")
	if h.tier == Impact.Tier.LIGHT:
		Sfx.play_at("crash_light", h.at, db + 4.0, 45, .95)
		Sfx.play_at("impact_" + ("wood" if h.surface == "wood" else "metal" if h.surface in ["metal", "car"] else "dirt" if h.surface in ["dirt", "snow"] else "hard"), h.at, db + 2.0, 40, .7)
	else:
		Sfx.play_at(kind, h.at, db, 90, lerpf(1.10, .92, s))
	if h.tier >= Impact.Tier.MEDIUM:
		_stalled = lerpf(t.stall_medium, t.stall_heavy, s)
	effects.crash(h.at, h.normal, h.surface, s, h.velocity)
	_dent(h, lerpf(.035, .30, pow(s, .8)), lerpf(.40, .95, s))
	_rock(h, s)
	_shake_near(h, lerpf(.18, 1.0, s), ours)


func _shake_near(h: Impact, strength: float, ours: bool) -> void:
	if ours:
		view.crash(strength, -h.normal)
	else:
		var far := view.camera.global_position.distance_to(h.at)
		if far < 12.0:
			view.crash(strength * .35 * (1.0 - far / 12.0), Vector3.UP)


## Pushes the body in where it was struck. The next blow there goes deeper.
func _dent(h: Impact, deep: float, wide: float) -> void:
	if car.gone:
		return
	var into := (car.place().basis.inverse() * h.normal).normalized()
	var at := h.local.clamp(Vector3(-.80, .52, -1.62), Vector3(.80, 1.12, 1.88))
	var best := -1
	var near := .32 if _dents.size() < MOST_DENTS else INF
	for i in _dents.size():
		var far := Vector3(_dents[i].x, _dents[i].y, _dents[i].z).distance_to(at)
		if far < near:
			near = far
			best = i
	if best < 0:
		_dents.append(Vector4(at.x, at.y, at.z, wide))
		_pushes.append(Vector4(into.x, into.y, into.z, 0) * deep)
	else:
		var push := (Vector3(_pushes[best].x, _pushes[best].y, _pushes[best].z) + into * deep).limit_length(.36)
		_dents[best].w = minf(1.0, maxf(_dents[best].w, wide) + .04)
		_pushes[best] = Vector4(push.x, push.y, push.z, 0)
	var all := [_dents.duplicate(), _pushes.duplicate()]
	for list: PackedVector4Array in all:
		list.resize(MOST_DENTS)
	for m in _skins:
		m.set_shader_parameter("count", _dents.size())
		m.set_shader_parameter("dents", all[0])
		m.set_shader_parameter("pushes", all[1])


## Sets it rocking: the nose dips and the back comes up when it runs into something ahead.
func _rock(h: Impact, s: float) -> void:
	var dip: float = Tuning.crash().nose_dip * pow(s, .75) * SPRING * 1.75
	var way := car.place().basis.inverse() * h.normal  # out of what it hit, as the car sees it
	_tip_v.x -= dip * way.z
	_tip_v.y += dip * .7 * way.x
	_tip_v.z -= dip * .10


func _settle_down(delta: float) -> void:
	for i in 2:  # in halves, so that a slow screen does not set it swinging
		_tip_v += (-_tip * SPRING * SPRING - _tip_v * 2.0 * DAMP * SPRING) * delta / 2
		_tip += _tip_v * delta / 2
	_tip = _tip.clamp(Vector3(-.3, -.2, -.12), Vector3(.3, .2, .12))
	if _tip.length() < .0004 and _tip_v.length() < .004:
		_tip = Vector3.ZERO
		_tip_v = Vector3.ZERO
		car.lean = Transform3D.IDENTITY
		return
	# Over the wheels that stay on the ground, so that the others lift.
	var axle := FRONT_AXLE if _tip.x < 0.0 else -FRONT_AXLE + Vector3.UP * .84
	var side := Vector3(.66 * signf(-_tip.y), .0, 0) * .5
	var turn := Basis.from_euler(Vector3(_tip.x, 0, _tip.y))
	car.lean = Transform3D(turn, axle + side + Vector3.UP * _tip.z - turn * (axle + side))


# --- What is left of it -----------------------------------------------------

func _wear(delta: float) -> void:
	var speed := car.speed()
	var body: Node3D = model.get_node("body")
	for name_: String in _hung.keys():
		var row: Array = PARTS[name_]
		var bad := car.ruin(row[1])
		if name_.begins_with("fender"):
			bad = maxf(bad, car.ruin(Impact.Zone.FRONT) * .55)
		var hook: Node3D = _hung[name_]
		if bad >= row[3]:
			_tear_off(name_, hook)
			continue
		if bad >= row[2]:
			var more: float = lerpf(.55, 1.0, clampf(inverse_lerp(row[2], minf(row[3], 1.0), bad), 0, 1))
			var flap := sin(_time * 23.0 + hook.position.x * 5.0) * minf(speed, 20.0) * .0016
			hook.rotation = hook.rotation.lerp(row[4] * more + Vector3(flap, 0, flap * .6), 1 - exp(-delta * 18))
	var front := car.ruin(Impact.Zone.FRONT)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if _lamps[i] and (front > .45 or front > .10 and _struck_on(side)):
			_lamps[i] = false
			var lamp: Node3D = body.get_node("lamp_l" if i == 0 else "lamp_r")
			lamp.hide()
			effects.glass(car.shown() * Vector3(.41 * side, 1.05, -1.55), car.shown().basis * Vector3.FORWARD, 10)
			Sfx.play_at("glass", lamp.global_position, -8, 30, 1.25)
	if _pane and _glass:
		_glass.set_shader_parameter("cracks", clampf(front * 1.7, 0, 1) if front > .08 else 0.0)
		if front > .62:
			_pane = false
			_hung.screen.get_node("glass").hide()
			effects.glass(car.shown() * Vector3(0, 1.25, -1.15), Vector3.UP, 34)
			Sfx.play_at("glass", car.shown() * Vector3(0, 1.25, -1.15), 0, 45)
			if _hung.has("hood"):
				_glass.set_shader_parameter("cracks", 1.0)


## Whether the front was struck on that side.
func _struck_on(side: float) -> bool:
	for d in _dents:
		if d.z < -1.0 and d.x * side > -.25:
			return true
	return false


func _tear_off(name_: String, hook: Node3D) -> void:
	_hung.erase(name_)
	var part: MeshInstance3D = hook.get_node(name_)
	var box := part.get_aabb()
	var out := car.shown().basis * (box.get_center() * Vector3(1, 0, 1)).normalized()
	var d := car.driver()
	var speed := d.velocity if d else Vector3.ZERO
	effects.toss(part, box, speed * .7 + out * randf_range(1.0, 2.5) + Vector3.UP * randf_range(1.5, 3.0), 5.0)
	Sfx.play_at("impact_metal", car.shown() * box.get_center(), -2, 35, .6)


func _burn() -> void:
	_burnt = true
	for n in [_engine, _bad, _scrape]:
		if n:
			n.queue_free()
	_engine = null
	_bad = null
	_scrape = null
	if _hung.has("screen"):
		_hung.screen.get_node("glass").hide()
	FieldModels.burn(model)
	var fire := Blaze.new()
	model.add_child(fire)
	fire.flames([[Vector3(.1, .6, -1.1), 1.0], [Vector3(-.3, .5, .5), .8]])
	fire.smoke(Vector3(0, .9, -.4), 16.0, Vector3(3.0, 0, 1.0), 20)
	fire.crackle(Vector3.UP, -6, 26)


## Whole again, where it began.
func mend() -> void:
	for n in [_engine, _bad, _scrape]:
		if n:
			n.queue_free()
	_engine = null
	_bad = null
	_scrape = null
	_build()


func _process(delta: float) -> void:
	_time += delta
	_settle_down(delta)
	var here := car.shown()
	model.global_transform = here
	if car.gone:
		if not _burnt:
			_burn()
		return
	_wear(delta)
	_hear(delta)
	_roll(here, delta)
	_smoke(here, delta)


func _hear(delta: float) -> void:
	var d := car.driver()
	var speed := car.speed()
	var share := car.share()
	_stalled = maxf(0.0, _stalled - delta)
	if car.dead() and (not _was_dead or d and not _engine):
		Sfx.play_at("engine_dead", car.shown().origin, 0 if d else -6, 30)
	if d and _engine == null:
		var ours := player.state.car == car.id + 1
		_engine = RoyaleView.sound(self, "engine", -3.0 if ours else 0.0, 40.0)
		_bad = RoyaleView.sound(self, "engine_bad", -60.0, 40.0)
		_scrape = RoyaleView.sound(self, "crash_scrape", -60.0, 40.0)
		if not car.dead():
			Sfx.play_at("action_heavy", car.shown().origin, -8, 20, .7)
	elif d == null and _engine:
		for n in [_engine, _bad, _scrape]:
			n.queue_free()
		_engine = null
		_bad = null
		_scrape = null
	_was_dead = car.dead()
	if _engine == null:
		return
	for n in [_engine, _bad, _scrape]:
		n.global_position = car.shown().origin
	var t := Tuning.crash()
	var loud := -3.0 if player.state.car == car.id + 1 else 0.0
	var out := car.dead() or _stalled > 0.0
	var bad := 0.0 if share > t.weak_below else lerpf(.45, 1.0, clampf(inverse_lerp(t.weak_below, t.failing_below, share), 0, 1))
	var pitch := .32 if out else .8 + fmod(speed, 9.0) * .07 + speed * .028
	var ease := 1 - exp(-delta * 7)
	for n in [_engine, _bad]:
		n.pitch_scale = lerpf(n.pitch_scale, pitch, ease)
	_engine.volume_db = lerpf(_engine.volume_db, loud - 7.0 * bad - (45.0 if car.dead() else 12.0 if out else 0.0), ease)
	_bad.volume_db = lerpf(_bad.volume_db, (loud - 1.0 if bad > 0.0 else -60.0) - (45.0 if car.dead() else 8.0 if out else 0.0), ease)
	_scraping -= delta
	var rubs := _scraping > 0.0 and speed > 1.5
	_scrape.volume_db = lerpf(_scrape.volume_db, lerpf(-14.0, 1.0, clampf(speed / 18.0, 0, 1)) if rubs else -60.0, 1 - exp(-delta * (22.0 if rubs else 9.0)))
	_scrape.pitch_scale = lerpf(.85, 1.2, clampf(speed / 20.0, 0, 1))
	_spark -= delta
	if rubs and _spark <= 0.0:
		_spark = .045
		var place := car.shown()
		effects.scrape(place * (_scraped[0] as Vector3), place.basis * (_scraped[1] as Vector3), _scraped[2], car.driver().velocity)


func _roll(here: Transform3D, delta: float) -> void:
	var went: float = (here.origin - _last).dot(-here.basis.z) if here.origin.distance_to(_last) < 4.0 else 0.0
	_last = here.origin
	_rolled = fmod(_rolled - went / FieldModels.WHEEL, TAU)
	# Which way the front wheels point, from how the car turns.
	var yaw := here.basis.get_euler().y
	var turned: float = angle_difference(_yaw, yaw)
	_yaw = yaw
	var steer: float = clampf(atan(turned * Car.BASE / went), -.6, .6) if absf(went) > .01 and absf(turned) < .3 else _steer
	_steer = lerpf(_steer, steer if car.driver() else 0.0, 1 - exp(-delta * 9))
	for i in 4:
		var w: Node3D = model.get_node("wheel%d" % i)
		w.rotation.y = _steer if i < 2 else 0.0
		w.get_node("turn").rotation.x = _rolled
	model.get_node("steer").basis = Basis(FieldModels.STEER_AXIS, _steer * 2.5)


func _smoke(here: Transform3D, delta: float) -> void:
	_puff -= delta
	if _puff > 0.0:
		return
	_puff = .16
	var t := Tuning.crash()
	var share := car.share()
	if share < t.failing_below:
		effects.engine_smoke(here * Vector3(randf_range(-.25, .25), 1.1, -1.3), true)
	elif share < t.weak_below and randf() < .7:
		effects.engine_smoke(here * Vector3(randf_range(-.25, .25), 1.1, -1.3), false)
	if car.driver() and car.speed() > 7.0 and not game.level.on_road(here.origin) and absf(game.level.floor_at(here.origin) - here.origin.y) < .5:
		effects.dust(here * Vector3(-.6 if randf() < .5 else .6, .1, 1.7))
