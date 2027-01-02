class_name FirstPersonView
extends Node3D
## The local player's camera, hands and gun. Reads a Soldier; never changes it.

const HIP := Vector3(.135, -.150, -.36)
const LOWERED := Vector3(.10, -.20, -.20)
const PISTOL_HIP := Vector3(.105, -.125, -.47)
const PISTOL_LOWERED := Vector3(.10, -.17, -.36)
const LAUNCHER_HIP := Vector3(.150, -.140, -.40)
const LAUNCHER_LOWERED := Vector3(.16, -.24, -.30)
const AIM_AT := -.165  ## how far ahead of the eye an aimed rifle sits
const PISTOL_AIM_AT := -.54
const BOLT_LIFT := 1.05  ## how far a bolt's handle turns, radians
const RIGHT_ELBOW := Vector3(.40, -.33, -.02)  ## from the eye. Out to the side, as the hand comes to a rifle's grip from there.
const RIGHT_ELBOW_AIMED := Vector3(.33, -.24, .22)  ## the gun is then so close that the elbow is behind the eye
const LAUNCHER_RIGHT_ELBOW := Vector3(.22, -.46, -.02)
const LEFT_ELBOW := Vector3(-.24, -.46, -.02)
const PISTOL_RIGHT_ELBOW := Vector3(.26, -.34, -.08)  ## a pistol is held out on longer arms, so the elbows come up
const PISTOL_LEFT_ELBOW := Vector3(-.24, -.34, -.08)

## The left hand's way through a throw, from the eye: seconds, where the grenade is, how it is
## turned, and where the elbow is.
const DRAW := [
	[.00, Vector3(-.24, -.46, -.26), Vector3(-.5, .1, .1), Vector3(-.28, -.75, .02)],
	[.15, Vector3(-.060, -.165, -.38), Vector3(-.10, .35, -.10), Vector3(-.26, -.46, -.08)],
	[.21, Vector3(-.052, -.160, -.38), Vector3(-.10, .38, -.12), Vector3(-.26, -.46, -.08)],
	[.28, Vector3(-.130, -.170, -.35), Vector3(.10, .20, .20), Vector3(-.33, -.44, -.04)],
	[.48, Vector3(-.200, -.050, -.32), Vector3(.40, .05, .25), Vector3(-.36, -.36, -.06)],
	[.75, Vector3(-.190, -.062, -.33), Vector3(.34, .05, .22), Vector3(-.35, -.37, -.07)],
]
const SWING := [
	[.065, Vector3(-.250, .000, -.22), Vector3(.70, .00, .30), Vector3(-.40, -.30, .04)],
	[.150, Vector3(-.130, .055, -.50), Vector3(-.40, .05, -.05), Vector3(-.27, -.20, -.22)],
	[.235, Vector3(-.030, -.110, -.56), Vector3(-1.05, .10, -.35), Vector3(-.20, -.32, -.24)],
	[.340, Vector3(.010, -.330, -.44), Vector3(-1.35, .10, -.50), Vector3(-.18, -.55, -.14)],
	[.460, Vector3(-.080, -.560, -.30), Vector3(-1.20, .10, -.40), Vector3(-.25, -.80, .00)],
]

var soldier: Soldier
var input: LocalInput
var camera := Camera3D.new()
var rifle: RifleModel  ## the gun in hand, rifle or pistol
var effects: Effects

var _gun := Node3D.new()
var _right_hand: HandModel
var _left_hand: HandModel
var _right_arm: Node3D
var _left_arm: Node3D
var _models := {}  ## WeaponStats -> model, both guns kept ready
var _throw_arm := Node3D.new()  ## a second left hand, for grenades
var _throw_hand: HandModel
var _throw_sleeve: Node3D
var _throw_pose := []  ## as last shown, so that the swing sets off from there
var _throw_from := []
var _throw_act := PlayerState.Act.NONE
var _set_down := 0.0  ## 1 with the bipod on the ground
var _heave := 0.0  ## the body's part in a throw: back, then forward
var _grenade := GrenadeModel.new()
var _climbers := []  ## two more hands, for ladders: [hand, sleeve]
var _gunners := []  ## and two on the grips of a helicopter's minigun, likewise
var _climb := 0.0  ## 1 while on a ladder
var _ladder: Ladder
var _rung_y := 0.0  ## feet, for the sound of each rung
var _tilt := 0.0  ## camera roll from walls and slides, radians
var _slid := 0.0
var _low := 0.0  ## gun out of the way while the left hand throws
var _bob := 0.0
var _bob_amount := 0.0
var _sprint := 0.0
var _sway := Vector2.ZERO
var _last_view := Vector2.ZERO
var _kick := 0.0
var _kick_v := 0.0
var _twist := 0.0
var _early := 0.0  ## time left for the tick to catch up with a shot already shown
var _dip := 0.0  ## the head's give on landing, a spring
var _dip_v := 0.0
var _lift := 0.0  ## the gun's own lag behind jumps and landings, a spring
var _lift_v := 0.0
var _rise := 0.0  ## 1 going up fast, -1 coming down fast
var _roll := 0.0  ## the camera's jolt with each shot, a spring
var _roll_v := 0.0
var _free := 0.0  ## 1 while busy hands take the sight off the bullet's line
var _doing := []  ## what the hands are at; when it changes, the old pose fades into the new one
var _fade := 0.0
var _last_pose := []  ## [position, rotation, left hand's hold, magazine] as last shown
var _fade_from := []
var _shake := 0.0
var _fallen: Ragdoll  ## the player's own body once dead; not seen, but the view rides in its head
var _fell_from := Basis.IDENTITY  ## how the head was turned at death
var _fell_eye := Vector3.ZERO  ## the eye, in the head's own space
var _blow := []
var _step_side := 1.0
var _time := 0.0
var _shown: WeaponStats
var _gloves := ""  ## bought ones that are on
var _side := "us"
var _tipped := 0.0  ## shotgun rolled over for loading
var _reload_left := 0.0
var _fresh := true  ## another gun has just come up, so there is no pose to fade from
var watched: Soldier  ## who the view goes with once the player is out of the round, in Closing Ground
var _jolt := 0.0  ## of a crash, 1 the hardest
var _jolted := 1.0  ## seconds since
var _jolt_way := Vector3.ZERO  ## which way it throws the view, as the camera sees it
var _out := 0.0  ## seconds since they died
var _chase := Vector3.INF  ## where the camera behind a car or someone else is
var _reload_at := 0.0  ## progress on the last frame, to time the sounds


func setup(s: Soldier, p_input: LocalInput, p_effects: Effects, side: String) -> void:
	soldier = s
	_side = side
	input = p_input
	effects = p_effects
	s.fired.connect(_on_fired)
	s.landed.connect(func(speed: float) -> void:
		_dip_v += minf(3.0, speed * .4) * Tuning.feedback().landing_dip
		_lift_v -= minf(1.3, speed * .17) * Tuning.feedback().poses
		Sfx.play_ui("land", -10))
	s.damaged.connect(func(amount: float, _from: Vector3) -> void:
		_shake = minf(1.0, _shake + amount / 45.0)
		Sfx.play_ui("hurt", -5))
	s.reload_started.connect(func(_empty: bool) -> void: _reload_at = 0.0)
	s.action_started.connect(func(act: PlayerState.Act) -> void:
		if act == PlayerState.Act.SWITCH:
			Sfx.play_ui("switch", -8)
		elif act == PlayerState.Act.COOK:
			Sfx.play_ui("pin", -6)
		elif act == PlayerState.Act.MELEE:
			Sfx.play_ui("swing", -6)
		elif act in [PlayerState.Act.MINE, PlayerState.Act.TEND]:
			Sfx.play_ui("switch", -8)
		elif act == PlayerState.Act.PLATE:
			Sfx.play_ui("mag_out", -8)
			await get_tree().create_timer(Soldier.PLATE_TIME * .6).timeout
			if soldier.state.action == PlayerState.Act.PLATE:
				Sfx.play_ui("action_heavy", -6))
	s.moved.connect(func(how: String) -> void:
		var cue: Array = {"thrust": ["thrust", -9], "slide": ["slide", -8], "wall": ["step_metal", -10], "ladder": ["step_metal", -12], "leap": ["swing", -8], "chute": ["swing", -14]}.get(how, ["jump", -12])
		Sfx.play_ui(cue[0], cue[1])
		_lift_v -= {"thrust": .7, "jump": .4, "mantle": .8}.get(how, 0.0) * Tuning.feedback().poses)
	s.struck.connect(func(_at: Vector3, _n: Vector3, kind: String) -> void:
		if kind != "none":
			_shake = minf(1.0, _shake + .45))
	s.dry_fired.connect(func() -> void: Sfx.play_ui("dry", -8))


func _ready() -> void:
	add_child(camera)
	camera.near = .02
	camera.far = soldier.game.level.eye_reach
	camera.add_child(_gun)
	_hands()
	Materials.light(camera)
	_show_weapon()


## Shows the gun in hand. Both are built at the spawn, so switching never stutters.
func _show_weapon() -> void:
	_shown = soldier.weapon
	_fresh = true
	_fade = 0.0
	for old: WeaponStats in _models.keys():
		if old not in soldier.guns:
			_models[old].queue_free()
			_models.erase(old)
	for g in soldier.guns:
		if not _models.has(g):
			_models[g] = RifleModel.new(true, "glock" if g.unarmed() else g.id, g.build)  # empty hands: one that is never seen
			_gun.add_child(_models[g])
			_set_layer(_models[g])
			Materials.light(_models[g])
		_models[g].visible = g == _shown
	rifle = _models[_shown]
	_right_hand.take(rifle.right_hold)


## Shows both guns and a grenade at once, to have them ready, or only what is in hand again.
func rehearse(on: bool) -> void:
	for g: WeaponStats in _models:
		_models[g].visible = on or g == _shown
	if on:
		_throw_arm.show()
		_grenade.show()


## Told of every kill, to fall the way the blow sends them.
func on_killed(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> void:
	if victim == soldier:
		_blow = Ragdoll.blow(victim, killer, headshot, how)


func _fall(eye: Vector3) -> void:
	var st := soldier.state
	_fallen = Ragdoll.new()
	_fallen.own = true
	add_child(_fallen)
	_fallen.start(Ragdoll.standing(soldier.get_global_transform_interpolated().origin, st.yaw, st.crouch_amount, soldier.lie() if soldier.lying() else Vector3.ZERO), soldier.velocity)
	var head := _fallen.at("head")
	_fell_from = head.basis
	_fell_eye = head.affine_inverse() * eye
	if _blow:
		_fallen.hit.callv(_blow)
	_blow = []


## A blast this many metres away shakes the view.
func blast(distance: float) -> void:
	_shake = minf(1.0, _shake + clampf(1.3 - distance / 16.0, 0, 1))


## A crash, 0 to 1, that the car or the person was thrown by that way.
func crash(strength: float, way: Vector3) -> void:
	if strength < _jolt * (1.0 - _jolted / Tuning.crash().shake_time):
		return
	_jolt = strength
	_jolted = 0.0
	_jolt_way = camera.global_basis.inverse() * way.normalized()


## Shifts and rolls the camera for a moment after a crash. It never turns the line of fire.
func _show_jolt(delta: float) -> void:
	var t := Tuning.crash()
	_jolted += delta
	if _jolted >= t.shake_time:
		return
	var left := pow(1.0 - _jolted / t.shake_time, 2) * _jolt
	var swing := cos(_jolted * 34.0)
	camera.position += (_jolt_way * swing + Vector3(sin(_time * 83), cos(_time * 71), 0) * .35) * t.shake * left
	camera.rotation.z += deg_to_rad(t.shake_tilt) * left * swing * (1.0 if _jolt_way.x > 0.0 else -1.0)


func _set_layer(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_layer(c)


func _hands() -> void:
	_right_hand = HandModel.new(false, _side, true)
	_left_hand = HandModel.new(true, _side, true)
	_right_arm = _arm()
	_left_arm = _arm()
	for n: Node3D in [_right_hand, _left_hand, _right_arm, _left_arm]:
		_gun.add_child(n)

	camera.add_child(_throw_arm)
	_throw_arm.hide()
	var hand := HandModel.new(true, _side, true)
	_throw_hand = hand
	_throw_arm.add_child(hand)
	_throw_sleeve = _arm()
	_throw_arm.add_child(_throw_sleeve)
	for i in 2:
		var other := HandModel.new(i == 0, _side, true)
		var sleeve := _arm()
		camera.add_child(other)
		camera.add_child(sleeve)
		_set_layer(other)
		_set_layer(sleeve)
		other.hide()
		sleeve.hide()
		_climbers.append([other, sleeve])
	for i in 2:
		var grip := HandModel.new(i == 0, _side, true)
		var sleeve := _arm()
		camera.add_child(grip)
		camera.add_child(sleeve)
		_set_layer(grip)
		_set_layer(sleeve)
		grip.hide()
		sleeve.hide()
		_gunners.append([grip, sleeve])
	_grenade.first_person = true
	_throw_arm.add_child(_grenade)
	_set_layer(_throw_arm)
	_set_layer(_gun)


## Changes every hand there is, and the cuffs.
func _wear_gloves() -> void:
	_gloves = soldier.kit.get("gear", {}).get("gloves", "")
	for hand: HandModel in [_right_hand, _left_hand, _throw_hand, _climbers[0][0], _climbers[1][0], _gunners[0][0], _gunners[1][0]]:
		hand.wear(_gloves)
	for arm: Node3D in [_right_arm, _left_arm, _throw_sleeve, _climbers[0][1], _climbers[1][1], _gunners[0][1], _gunners[1][1]]:
		(arm.get_child(0) as MeshInstance3D).material_override = HandModel.glove(_side, true, _gloves)
	Materials.light(camera)


## A sleeve and the glove's cuff, from the wrist back along +z.
func _arm() -> Node3D:
	var arm := Node3D.new()
	var sleeve := RifleModel.near(Materials.get_material("fabric", Color.WHITE, Sides.ALL[_side].sleeve_m, 0, false))
	sleeve.albedo_texture = load("res://textures/sleeve_%s.png" % _side)
	Parts.add(arm, Parts.turned([[-.0300, .0020], [-.0290, .0100], [-.0240, .0190], [-.0150, .0265], [-.0060, .0300], [.004, .0315], [.030, .0325], [.036, .0310]], 24), HandModel.glove(_side, true), Vector3.ZERO)
	Parts.add(arm, Parts.turned([[.026, .0320], [.029, .0365], [.050, .0380], [.054, .0370], [.110, .0410], [.420, .0540]], 24), sleeve, Vector3.ZERO)
	return arm


## Lays a forearm between the wrist and the elbow, given in the space both are in. The wrist only bends so far.
func _reach(arm: Node3D, hand: HandModel, elbow: Vector3) -> void:
	var wrist := hand.transform * HandModel.WRIST
	var straight := hand.basis.z.normalized()
	var along := (elbow - wrist).normalized()
	var bend := straight.angle_to(along)
	if bend > 1.2:
		along = straight.slerp(along, 1.2 / bend)
	arm.transform = Transform3D(Basis.looking_at(-along, hand.basis.y.normalized()), wrist)


func _on_fired(_from: Vector3, hits: Array) -> void:
	if _early > 0.0:
		_early = 0.0
	else:
		_show_shot()
	for h: Dictionary in hits:
		effects.tracer(rifle.muzzle.global_position, h.point)


## Everything about a shot that does not depend on what it hits. On a fast screen this
## can come a frame or two before the tick that fires, so that a click never waits.
func _show_shot() -> void:
	var up := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + Vector3.UP * 9, Soldier.LAYER_WORLD)
	var roof := get_world_3d().direct_space_state.intersect_ray(up)
	Sfx.own_shot(_shown, soldier.game.level.echo(camera.global_position, roof.position.y - camera.global_position.y if roof else INF))
	var strength := sqrt(_shown.recoil_up / .42)
	_kick_v += 1.35 * strength * Tuning.gunplay().view_kick
	_twist = randf_range(-1, 1)
	_roll_v += deg_to_rad(Tuning.feedback().camera_roll_deg) * 38.0 * strength * (1.0 if _twist > 0 else -1.0)
	_shake = minf(1.0, _shake + .05 * strength)
	if _shown.shows_flash and not _through_scope():
		effects.shot(rifle.muzzle, _shown, true, soldier.shown_aim())
	if rifle.launcher:
		var way := -rifle.global_basis.z.normalized()
		effects.launch(rifle.muzzle.global_position, rifle.to_global(Vector3(0, 0, RifleModel.PLACES[rifle.id].heel[1])), way)
	elif rifle.pumped or rifle.bolted:
		_work_action(_shown)
	else:
		effects.eject_shell(rifle.eject.global_transform)


## Working the pump or bolt is heard, and only then does the empty case come out.
func _work_action(fired_with: WeaponStats) -> void:
	await get_tree().create_timer(.29 if rifle.bolted else .16, false).timeout
	if soldier.state.alive and _shown == fired_with:
		Sfx.play_ui("bolt" if rifle.bolted else "pump", -5)
	await get_tree().create_timer(.14 if rifle.bolted else .06, false).timeout
	if soldier.state.alive and _shown == fired_with:
		effects.eject_shell(rifle.eject.global_transform)


func _through_scope() -> bool:
	return soldier.looks_through_scope()


func _process(delta: float) -> void:
	if soldier == null:
		return
	if soldier.kit.get("gear", {}).get("gloves", "") != _gloves:
		_wear_gloves()
	if soldier.weapon != _shown:
		_show_weapon()
	_time += delta
	_early = maxf(0.0, _early - delta)
	var sup := soldier.ride()
	for g: Array in _gunners:
		g[0].visible = sup != null
		g[1].visible = sup != null
	if sup:
		_fly(sup, delta)
		return
	if soldier.game.royale and _go_along(delta):
		return
	if input.click_waiting() and _early == 0.0 and soldier.ready_to_shoot():
		_early = .05
		_show_shot()
	var st := soldier.state
	var aim := _smooth(soldier.shown_aim())
	var feet := RoyaleView.shown_feet(soldier)
	var speed := Vector2(soldier.velocity.x, soldier.velocity.z).length() if st.on_floor and st.move != PlayerState.Move.SLIDE and not st.in_car() or st.move == PlayerState.Move.WALL else 0.0

	# Footsteps drive both the bob and the sound, so they stay in time.
	var before := sin(_bob)
	_bob += delta * (3.6 + speed * 1.05) * (1.0 if speed > .5 else 0.0)
	_bob_amount = lerpf(_bob_amount, clampf(speed / 5.0, 0, 1.4), 1 - exp(-delta * 9))
	if speed > 1.0 and signf(sin(_bob)) != signf(before):
		Sfx.play_ui(Sfx.step_on("metal" if st.move == PlayerState.Move.WALL else Sfx.underfoot(feet, get_world_3d())), -23 + speed * 1.3 - st.crouch_amount * 6 - st.prone_amount * 4 - (8 if soldier.has_specialty("quiet") else 0))
		if soldier.game.level.brushes(feet):
			Sfx.play_ui("bush", -25 + speed * 1.3 - st.crouch_amount * 6 - st.prone_amount * 4 - (8 if soldier.has_specialty("quiet") else 0))

	# Lean away from a wall being run along, and slightly into a slide.
	var lean := 0.0
	if st.alive and st.move == PlayerState.Move.WALL:
		lean = deg_to_rad(Tuning.movement().wall_tilt_deg) * -signf(st.wall_normal.dot(Basis(Vector3.UP, input.yaw).x))
	elif st.alive and st.move == PlayerState.Move.SLIDE:
		lean = -.035
	_tilt = lerpf(_tilt, lean, 1 - exp(-delta * 12))
	_slid = lerpf(_slid, 1.0 if st.move == PlayerState.Move.SLIDE else 0.0, 1 - exp(-delta * 12))
	_rise = lerpf(_rise, 0.0 if st.on_floor or not st.alive else clampf(soldier.velocity.y / 6.0, -1, 1), 1 - exp(-delta * 12))
	var steps := maxi(1, ceili(delta / .008))
	for i in steps:
		var h := delta / steps
		_dip_v += (-_dip * 180 - _dip_v * 21) * h
		_dip += _dip_v * h
		_lift_v += (-_lift * 150 - _lift_v * 15) * h
		_lift += _lift_v * h
		_roll_v += (-_roll * 300 - _roll_v * 24) * h
		_roll += _roll_v * h
	_shake = move_toward(_shake, 0, delta * 3.2)
	var bob_y: float = absf(sin(_bob)) * .028 * _bob_amount * Tuning.feedback().bob
	global_position = feet + Vector3.UP * (soldier.shown_eye_height() + (bob_y - _dip) * (1 - aim))
	var view := Vector2(input.yaw, input.pitch)
	global_rotation = Vector3(view.y, view.x, 0)
	# Shaking and shots only roll and shift the camera. If they turned it, shots would miss the crosshair.
	camera.position = Vector3(sin(_time * 39 + 1), sin(_time * 47), 0) * .008 * _shake * (1 - aim)
	camera.position += Vector3(-.012 * absf(_heave), -.010 * maxf(0, -_heave), .022 * _heave) * Tuning.feedback().poses
	camera.rotation = Vector3(0, 0, sin(_bob) * .0035 * _bob_amount + _tilt + sin(_time * 31) * .008 * _shake + _roll)
	_show_jolt(delta)

	if not st.alive:
		if _fallen == null:
			_fall(global_position)
		_ride_down()
	elif _fallen:
		_fallen.free()
		_fallen = null
		_blow = []

	var zoom := lerpf(1.0, _shown.aim_zoom(), aim) * lerpf(1.0, .94, maxf(_sprint, _slid * (1 - aim))) * (1 - _kick * .25)
	camera.fov = rad_to_deg(2 * atan(tan(deg_to_rad(Settings.fov) / 2) * 9.0 / 16.0 / zoom))
	_pose_gun(delta, view, speed, aim)


## In a helicopter's door, behind the minigun. AirView draws both of those.
func _fly(sup: Support, delta: float) -> void:
	var now: float = soldier.game.now() + Engine.get_physics_interpolation_fraction() - 1.0
	var firing := soldier.state.spin >= 1.0
	_gun.hide()
	_throw_arm.hide()
	for c: Array in _climbers:
		c[0].hide()
		c[1].hide()
	_shake = move_toward(_shake, .75 if firing else 0.0, delta * 6)
	var gun := sup.gun_pose(now, input.yaw, input.pitch)
	global_transform = Transform3D(gun.basis, sup.gunner_eye(now, input.yaw, input.pitch))
	# As on the ground, shaking shifts and rolls the camera but never turns it off the line of fire.
	camera.position = Vector3(sin(_time * 7.3) * .0025 + sin(_time * 61) * .0035 * _shake, sin(_time * 9.1) * .003 + sin(_time * 73) * .004 * _shake, sin(_time * 97) * .005 * _shake)
	camera.rotation = Vector3(0, 0, sin(_time * 1.3) * .006 + sin(_time * 53) * .003 * _shake)
	var zoom := lerpf(1.0, Soldier.GUNNER_ZOOM, _smooth(soldier.shown_aim()))
	camera.fov = rad_to_deg(2 * atan(tan(deg_to_rad(Settings.fov) / 2) * 9.0 / 16.0 / zoom))
	var from_eye := camera.global_transform.affine_inverse()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hand: HandModel = _gunners[i][0]
		if sup.small():  # nobody sits in a drone
			hand.hide()
			_gunners[i][1].hide()
			continue
		var at := gun * Vector3(AirModels.GRIP.x * side, AirModels.GRIP.y, AirModels.GRIP.z)
		var upright := Transform3D(gun.basis * Basis(Vector3.BACK, side * 1.35), at)
		hand.transform = (from_eye * upright * HandModel.on_rung(Vector3.ZERO, i == 0)).scaled_local(Vector3.ONE * HandModel.SIZE)
		hand.bend(HandModel.FIST)
		_reach(_gunners[i][1], hand, Vector3(.34 * side, -.62, -.06))
	# So that nothing swings when the soldier is back on the ground.
	_last_view = Vector2(input.yaw, input.pitch)
	_fresh = true


## In Closing Ground the view is not always from someone on foot: true if it has been placed here.
func _go_along(delta: float) -> bool:
	var st := soldier.state
	_out = 0.0 if st.alive else _out + delta
	if st.alive:
		watched = null
	elif _out > 3.0:
		_pick_watched()
		if watched:
			_watch(delta)
			return true
	if not st.alive or not (st.flying() or st.move == PlayerState.Move.DRIVE):
		_chase = Vector3.INF
		return false
	_gun.hide()
	_throw_arm.hide()
	for c: Array in _climbers:
		c[0].hide()
		c[1].hide()
	_last_view = Vector2(input.yaw, input.pitch)
	_fresh = true
	_shake = move_toward(_shake, 0, delta * 3.2)
	camera.rotation = Vector3.ZERO
	camera.position = Vector3.ZERO
	var wide := 1.0
	if st.move == PlayerState.Move.DRIVE:
		var c: Car = soldier.game.royale.cars[st.car - 1]
		var at := c.shown().origin
		wide = 1.0 + clampf(c.speed() / 23.0, 0, 1) * .12
		_follow_from(at + Vector3.UP * 1.9, 7.6, .85, delta)
		camera.position = Vector3(sin(_time * 39 + 1), sin(_time * 47), 0) * (.02 * _shake + .0012 * c.speed() / 23.0)
		_show_jolt(delta)
	else:
		var fast := clampf(soldier.velocity.length() / 60.0, 0, 1)
		var shiver := .012 * fast * fast if st.move == PlayerState.Move.FALL else .004 if st.move == PlayerState.Move.RIDE else .002
		global_position = RoyaleView.shown_feet(soldier) + Vector3.UP * (Soldier.STAND_HEIGHT - Soldier.EYE_BELOW_TOP)
		global_rotation = Vector3(input.pitch, input.yaw, 0)
		camera.position = Vector3(sin(_time * 41 + 1), sin(_time * 53), 0) * shiver
		var tip := RoyaleView.hang(soldier).get_euler().z if st.move == PlayerState.Move.CHUTE else sin(_time * .7) * .012
		_tilt = lerpf(_tilt, tip, 1 - exp(-delta * 5))
		camera.rotation = Vector3(0, 0, _tilt)
		wide = 1.0 + .16 * fast
		if st.move == PlayerState.Move.CHUTE:
			_hold_lines()
	camera.fov = rad_to_deg(2 * atan(tan(deg_to_rad(Settings.fov) / 2) * 9.0 / 16.0 * wide))
	return true


## Both hands on the parachute's lines, seen when looking up.
func _hold_lines() -> void:
	var frame := Transform3D(Basis(Vector3.UP, input.yaw) * RoyaleView.hang(soldier), RoyaleView.shown_feet(soldier))
	var from_eye := camera.global_transform.affine_inverse() * frame
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hand: HandModel = _gunners[i][0]
		hand.show()
		_gunners[i][1].show()
		hand.transform = (from_eye * HandModel.on_rung(Vector3(.21 * side, FieldModels.RISERS + .27, -.06), i == 0)).scaled_local(Vector3.ONE * HandModel.SIZE)
		hand.bend(HandModel.FIST)
		_reach(_gunners[i][1], hand, from_eye * Vector3(.42 * side, FieldModels.RISERS - .02, .10))


## Puts the camera behind something, the way the player looks, and never through a wall.
func _follow_from(middle: Vector3, away: float, up: float, delta: float) -> void:
	var turn := Basis.from_euler(Vector3(clampf(input.pitch - .12, -1.3, .5), input.yaw, 0))
	var pivot := middle + Vector3.UP * up * .5
	var want := pivot + turn * Vector3(0, up * .5, away)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, want + turn.z * .3, Soldier.LAYER_WORLD))
	var reach := pivot.distance_to(want)
	if hit:
		reach = clampf(pivot.distance_to(hit.position) - .35, .4, reach)
	if _chase == Vector3.INF:
		_chase = Vector3(reach, 0, 0)
	_chase.x = reach if reach < _chase.x else lerpf(_chase.x, reach, 1 - exp(-delta * 4))
	global_position = pivot + (want - pivot).normalized() * _chase.x
	global_basis = turn


## Someone of their own squad to watch, else whoever is left. A click goes to the next one.
func _pick_watched() -> void:
	var living := func(s: Soldier) -> bool: return s != soldier and s.state.alive
	var all: Array = soldier.game.soldiers.filter(func(s: Soldier) -> bool: return living.call(s) and s.state.team == soldier.state.team)
	if all.is_empty():
		all = soldier.game.soldiers.filter(living)
	if all.is_empty():
		return
	if watched == null or watched not in all:
		watched = all[0]
		_chase = Vector3.INF
		input.reset_view(watched.state.yaw)
	elif input.take_click():
		watched = all[(all.find(watched) + 1) % all.size()]
		_chase = Vector3.INF
		input.reset_view(watched.state.yaw)


func _watch(delta: float) -> void:
	if _fallen:
		_fallen.free()
		_fallen = null
	_gun.hide()
	_throw_arm.hide()
	for c: Array in _climbers + _gunners:
		c[0].hide()
		c[1].hide()
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	var car := watched.state.in_car()
	var falling := watched.state.flying()
	_follow_from(RoyaleView.shown_feet(watched) + Vector3.UP * (2.0 - Car.SEATS[watched.state.seat].y if car else 1.0 if falling else watched.eye_height() - .15), 7.4 if car else 6.0 if falling else 2.6, .7, delta)
	camera.fov = rad_to_deg(2 * atan(tan(deg_to_rad(Settings.fov) / 2) * 9.0 / 16.0))


## The eye goes where the head goes, but turns only part of the way with it, so that the view
## tips and settles without spinning.
func _ride_down() -> void:
	var head := _fallen.at("head")
	global_position = head * _fell_eye
	var turned := (head.basis * _fell_from.inverse()).get_rotation_quaternion()
	var look := (Basis(Quaternion.IDENTITY.slerp(turned, .5)) * global_basis).get_euler()
	# Never left staring at the floor or straight up.
	look.x = lerpf(look.x, clampf(look.x, -.12, .45), smoothstep(.1, .7, _fallen.time))
	global_basis = Basis.from_euler(look)


func _pose_gun(delta: float, view: Vector2, speed: float, aim: float) -> void:
	var st := soldier.state
	_gun.visible = st.alive and not st.wounded and not _through_scope() and not soldier.weapon.unarmed()
	var turn := Vector2(wrapf(view.x - _last_view.x, -PI, PI), view.y - _last_view.y) / maxf(delta, .001)
	_last_view = view
	_sway = _sway.lerp(turn.limit_length(6.0) * .011, 1 - exp(-delta * 11))
	_sprint = lerpf(_sprint, 1.0 if st.sprinting and speed > 3 else 0.0, 1 - exp(-delta * 11))

	# Recoil is a stiff spring, so rapid fire stacks and settles smoothly.
	var steps := maxi(1, ceili(delta / .008))
	for i in steps:
		var h := delta / steps
		_kick_v += (-_kick * 420 - _kick_v * 30) * h
		_kick += _kick_v * h
	_twist = lerpf(_twist, 0, 1 - exp(-delta * 14))

	_pose_climb(delta)
	var prone := _smooth(st.prone_amount)
	var set_down := _smooth(st.mount)
	if set_down == 1.0 and _set_down < 1.0:
		Sfx.play_ui("switch", -14)
	_set_down = set_down
	var loose := (1.0 - aim * .88) * (1.0 - set_down * .85)
	var pistol := rifle.pistol
	var pos := (PISTOL_HIP if pistol else LAUNCHER_HIP if rifle.launcher else HIP).lerp(Vector3(-rifle.sight_x, -rifle.sight_y, PISTOL_AIM_AT if pistol else AIM_AT - rifle.ahead), aim)
	pos += Vector3(0, -.018, .015) * st.crouch_amount * (1 - aim)
	pos += Vector3(-.035, .045, 0) * prone * (1 - aim)  # clear of the ground
	pos += Vector3(-.030, -.030, -.10) * set_down * (1 - aim)  # where its legs can be seen
	var rot := Vector3(-rifle.sight_tilt * aim, .035 * (1 - aim), 0)
	var t := Tuning.feedback()
	pos += Vector3(sin(_bob) * .011, -absf(cos(_bob)) * .010, 0) * _bob_amount * loose * t.bob
	pos += Vector3(sin(_time * .9) * .0016, sin(_time * 1.7) * .0022, 0) * loose
	pos += Vector3(_sway.x * .28, -_sway.y * .28, 0) * loose * t.sway
	rot += Vector3(_sway.y * .9, _sway.x * .9, _sway.x * 1.2) * (1 - aim) * t.sway
	pos = pos.lerp((PISTOL_LOWERED if pistol else LAUNCHER_LOWERED if rifle.launcher else LOWERED) + Vector3(sin(_bob) * .03, absf(sin(_bob)) * .018, 0), _sprint)
	rot = rot.lerp(Vector3(-.45, .25, .10 + sin(_bob) * .05) if pistol else Vector3(.35, .45, .10 + sin(_bob) * .05) if rifle.launcher else Vector3(-.28, .85, .12 + sin(_bob) * .05), _sprint)
	# In the air the gun trails behind, in a slide it is held canted, along a wall it leans out.
	var still: float = (1 - aim) * t.poses
	pos += Vector3(0, _lift - _rise * .026, 0) * still + Vector3(-.030, .012, .020) * _slid * still
	rot += Vector3(_lift * 1.2 - _rise * .07, 0, absf(_rise) * .05 + _tilt * .8) * still + Vector3(.04, .10, .36) * _slid * still
	pos.z += _kick * lerpf(1.0, .75, aim)
	pos.y += _kick * .05
	rot.x += _kick * .75 * (1 - aim)
	rot.z += _twist * _kick * lerpf(.8, .25, aim)

	# Putting one gun away and drawing the other; clearing the way for a throw; a blow with the gun.
	var act := st.action
	var since_start := minf(st.action_total, st.action_time() + _ahead())
	if act == PlayerState.Act.SWITCH:
		var k := since_start / st.action_total
		var away := smoothstep(0, Soldier.SWITCH_AT, k) * (1 - smoothstep(Soldier.SWITCH_AT, 1, k))
		pos += Vector3(.02, -.30, .06) * away
		rot += Vector3(-.75, .1, .25) * away
	if act in [PlayerState.Act.PLATE, PlayerState.Act.MINE, PlayerState.Act.TEND]:  # the gun drops to one side while the left hand works at the vest or on the ground
		var k := since_start / st.action_total
		var down := smoothstep(0, .22, k) * (1 - smoothstep(.80, 1, k))
		pos += Vector3(.05, -.20 - .02 * smoothstep(.35, .5, k) * (1 - smoothstep(.5, .65, k)), .05) * down
		rot += Vector3(-.45, .35, .30) * down
	var throwing := act in [PlayerState.Act.COOK, PlayerState.Act.THROW]
	_low = lerpf(_low, 1.0 if throwing else 0.0, 1 - exp(-delta * (13 if throwing else 9)))
	pos += Vector3(.07, -.10, .03) * _low
	rot += Vector3(-.10, .10, -.35) * _low
	# The gun hand comes in to hook the ring, and pulls away with it.
	var pin := smoothstep(.02, .15, since_start) * (1 - smoothstep(.20, .34, since_start)) if act == PlayerState.Act.COOK else 0.0
	pos += Vector3(-.045, .035, .01) * pin
	rot += Vector3(.10, .12, .10) * pin
	pos += Vector3(.02, -.03, .03) * _heave
	if act == PlayerState.Act.MELEE:
		var draw_back := smoothstep(0, .08, since_start) * (1 - smoothstep(.08, .16, since_start))
		var blow := smoothstep(.07, .18, since_start) * (1 - smoothstep(.26, .68, since_start))
		pos += Vector3(.03, 0, .07) * draw_back + Vector3(-.13, .05, -.17 if pistol else -.10) * blow
		rot += Vector3(.05, -.15, 0) * draw_back + (Vector3(.35, .35, .9) if pistol else Vector3(.10, 1.25, .35)) * blow
	_pose_throw(act, since_start, delta)
	pos += Vector3(.06, -.42, .10) * _smooth(_climb)
	rot += Vector3(-.7, .2, .2) * _smooth(_climb)

	# The action: driven back by each shot, or worked by the left hand on a pump.
	rifle.magazine.position = rifle.mag_rest
	rifle.magazine.visible = not rifle.by_shell and not (rifle.launcher and st.ammo == 0)
	var hold := HandModel.between(rifle.left_hold, rifle.rest_hold, set_down)
	var pulled_back := 0.0
	var lifted := 0.0  # a bolt's handle, turned up to unlock it
	var grasp := 0.0  # the right hand on that handle
	if rifle.pumped:
		var since := 60.0 / _shown.rounds_per_minute - st.fire_cooldown
		if st.fire_cooldown > 0.0:
			pulled_back = smoothstep(.16, .30, since) * (1 - smoothstep(.36, .52, since))
			rot += Vector3(.05, 0, -.05) * pulled_back
			pos.z += .012 * pulled_back
	elif rifle.bolted:
		if st.fire_cooldown > 0.0:
			var moved := _pose_bolt(60.0 / _shown.rounds_per_minute - st.fire_cooldown + _ahead())
			pulled_back = moved.x
			lifted = moved.y
			grasp = moved.z
			rot += Vector3(.03, .04, -.10) * grasp * (1 - aim)
	elif st.ammo == 0 and rifle.locks_open:
		pulled_back = 1.0
	elif rifle.cycles:
		pulled_back = clampf(_kick * 39, 0, 1)
	_tipped = lerpf(_tipped, 1.0 if rifle.by_shell and st.reloading() else 0.0, 1 - exp(-delta * 12))
	pos += Vector3(-.050, .050, .020) * _tipped
	rot += Vector3(.30, .25, -1.45) * _tipped
	if st.reloading():
		var moved: Array = _pose_shells(st) if rifle.by_shell else _pose_rocket(st) if rifle.launcher else _pose_reload(st, pulled_back)
		pos += moved[0]
		rot += moved[1]
		pulled_back = moved[2]
		hold = moved[3]
		if rifle.bolted:
			lifted = moved[4]
			grasp = moved[5]
	elif rifle.pumped:
		hold = HandModel.moved(hold, Vector3(0, 0, rifle.bolt_travel * pulled_back))
	rifle.bolt.position.z = rifle.bolt_travel * pulled_back
	if rifle.bolted:
		rifle.bolt.rotation.z = BOLT_LIFT * lifted
		var knob := Vector3(.046, -.036, 0)
		var gone := knob.rotated(Vector3.BACK, rifle.bolt.rotation.z) - knob + Vector3(0, 0, rifle.bolt.position.z)
		_right_hand.take(HandModel.between(rifle.right_hold, HandModel.moved(rifle.work_hold, gone), grasp))
	# Reloads and blows can stop at any point; the hands then travel back rather than jump.
	var doing := [act in [PlayerState.Act.SWITCH, PlayerState.Act.MELEE, PlayerState.Act.PLATE, PlayerState.Act.MINE, PlayerState.Act.TEND], st.reloading()]
	var again := st.reloading() and st.reload_left > _reload_left + .05
	_reload_left = st.reload_left
	if _last_pose and (doing != _doing or again) and not _fresh:
		_fade = 1.0
		_fade_from = [_last_pose[0] - pos, _last_pose[1] - rot, _last_pose[2], _last_pose[3]]
	_doing = doing
	_fresh = false
	if _fade > 0.0:
		_fade = maxf(0.0, _fade - delta / .14)
		hold = HandModel.between(hold, _fade_from[2], _smooth(_fade))
		rifle.magazine.position = rifle.magazine.position.lerp(_fade_from[3], _smooth(_fade))
	_left_hand.take(hold)
	_left_hand.visible = _low < .15
	_left_arm.visible = _left_hand.visible
	# However the gun moves, its sight stays on the line the bullet takes.
	var busy := act != PlayerState.Act.NONE or st.reloading()
	_free = move_toward(_free, 1.0 if busy else 0.0, delta / .1)
	var sight := pos + Basis.from_euler(rot) * Vector3(rifle.sight_x, rifle.sight_y, 0)
	pos -= Vector3(sight.x, sight.y, 0) * aim * (1 - _sprint) * (1 - _free)
	if _fade > 0.0:
		pos += _fade_from[0] * _smooth(_fade) * (1 - aim)
		rot += _fade_from[1] * _smooth(_fade) * (1 - aim)
	_last_pose = [pos, rot, hold, rifle.magazine.position]
	_gun.position = pos
	_gun.rotation = rot
	var back := _gun.transform.affine_inverse()
	var out := Vector3(.12, .10, 0) * prone  # the elbows rest on the ground
	var elbow := PISTOL_RIGHT_ELBOW if pistol else LAUNCHER_RIGHT_ELBOW if rifle.launcher else RIGHT_ELBOW.lerp(RIGHT_ELBOW_AIMED, aim)
	_reach(_right_arm, _right_hand, back * (elbow + out))
	_reach(_left_arm, _left_hand, back * ((PISTOL_LEFT_ELBOW if pistol else LEFT_ELBOW) + out * Vector3(-1, 1, 1)))
	if rifle.bipod:
		rifle.bipod.pose(delta, st.alive and st.prone_amount > .5, st.mount if st.alive else 0.0, view.x)
	rifle.aim_dot(camera.global_position)


## Reload: tip the gun in, pull the magazine, bring up a new one, chamber if empty.
## Returns how far the gun moves and turns, where the action is, and the left hand's hold.
func _pose_reload(st: PlayerState, pulled_back: float) -> Array:
	# Motion is laid out for the M4's timing and stretched to fit the others.
	var empty := absf(st.reload_total - _shown.reload_empty_time) < .001
	var total := 2.7 if empty else 2.1
	var t := minf(1.0, (st.reload_total - st.reload_left + _ahead()) / st.reload_total) * total
	var chamber := [1.77, "bolt"] if rifle.bolted else ([2.08, "close"] if rifle.locks_open else [1.92, "rack"])
	for cue: Array in [[.32, "mag_out"], [1.26, "mag_in"], chamber]:
		if _reload_at < cue[0] and t >= cue[0]:
			Sfx.play_ui(Sfx.handling(cue[1], _shown), -6)
	_reload_at = t
	var tip := smoothstep(0, .28, t) * (1 - smoothstep(total - .38, total - .05, t))
	var turn := Vector3(.30, .22, -.42) * tip
	var away := Vector3(-.10, -.34, .10)
	var pulled := smoothstep(.32, .62, t) * (1 - smoothstep(.95, 1.28, t))
	var out := Vector3(0, -.05, .01) * minf(1, pulled * 3) + away * pulled
	rifle.magazine.position += out
	rifle.magazine.visible = not (t > .64 and t < .92)
	var reach := smoothstep(.05, .30, t) * (1 - smoothstep(1.36, 1.62, t))
	var hold := HandModel.between(rifle.left_hold, HandModel.moved(rifle.mag_hold, out, true), reach)
	if rifle.bolted:
		var b := _pose_bolt(t - 1.50) if empty else Vector3.ZERO
		return [Vector3(-.035, .030, .035) * tip, turn, b.x, hold, b.y, b.z]
	if empty:  # work the action by hand
		var rack := smoothstep(1.7, 1.92, t) * (1 - smoothstep(2.14, 2.4, t))
		var draw := 1.0 if rifle.locks_open else smoothstep(1.92, 2.06, t)
		pulled_back = draw * (1 - smoothstep(2.08, 2.14, t))
		var pull := Vector3(0, 0, 0.0 if rifle.locks_open and not rifle.pistol else rifle.bolt_travel * draw)
		hold = HandModel.between(hold, HandModel.moved(rifle.rack_hold, pull), rack)
		turn += Vector3(.08, 0, .25) * rack
	return [Vector3(-.035, .030, .035) * tip, turn, pulled_back, hold]


## Working a bolt, by the time since the shot: how far back it is, how far its handle is up,
## and how much of the right hand is on it.
func _pose_bolt(since: float) -> Vector3:
	return Vector3(smoothstep(.38, .52, since) * (1 - smoothstep(.58, .74, since)),
			smoothstep(.27, .38, since) * (1 - smoothstep(.74, .84, since)),
			smoothstep(.13, .27, since) * (1 - smoothstep(.84, 1.0, since)))


## Loading a shotgun: roll it over and thumb one shell after another into the tube.
func _pose_shells(st: PlayerState) -> Array:
	var t := minf(1.0, (st.reload_total - st.reload_left + _ahead()) / st.reload_total)
	if _reload_at < .62 and t >= .62:
		Sfx.play_ui("shell_in", -7)
	_reload_at = t
	var up := smoothstep(.10, .62, t)
	var back := smoothstep(.66, .95, t)
	var held := Vector3(-.03, -.20, .03) * (1 - up) + Vector3(-.02, -.09, .03) * back
	rifle.magazine.visible = t > .08 and t < .68
	rifle.magazine.position += held + Vector3(0, .012, -.025) * smoothstep(.5, .66, t)
	return [Vector3.ZERO, Vector3.ZERO, 0.0, HandModel.moved(HandModel.on("any", "shell"), rifle.magazine.position, true)]


## Loading a rocket: the left hand brings one up to the front of the tube and slides it in.
func _pose_rocket(st: PlayerState) -> Array:
	var t := minf(1.0, (st.reload_total - st.reload_left + _ahead()) / st.reload_total)
	if _reload_at < .54 and t >= .54:
		Sfx.play_ui("rocket_in", -5)
	_reload_at = t
	var tip := smoothstep(0, .14, t) * (1 - smoothstep(.80, .98, t))
	var up := smoothstep(.22, .46, t)
	var out := Vector3(-.10, -.45, .15) * (1 - up) + Vector3(0, 0, -.31) * (1 - smoothstep(.50, .68, t))
	rifle.magazine.position += out
	rifle.magazine.visible = t > .20
	var reach := smoothstep(.04, .20, t) * (1 - smoothstep(.76, .92, t))
	var hold := HandModel.between(rifle.left_hold, HandModel.moved(rifle.mag_hold, out, true), reach)
	return [Vector3(-.02, -.02, .24) * tip, Vector3(.16, .42, -.10) * tip, 0.0, hold]


## The left arm brings up a grenade, gives the pin a tug, draws back beside the head and
## swings over. The grenade leaves the fingers on the way, and the arm carries on down.
func _pose_throw(act: PlayerState.Act, t: float, delta: float) -> void:
	var cooking := act == PlayerState.Act.COOK
	_throw_arm.visible = soldier.state.alive and act in [PlayerState.Act.COOK, PlayerState.Act.THROW]
	var lean := 0.0
	if _throw_arm.visible:
		if act != _throw_act:
			_throw_from = _throw_pose.duplicate() if _throw_pose else KeyPoses.at(DRAW, .5)
		var breath := Vector3(0, sin(_time * 1.9) * .003, 0)
		if cooking:
			_throw_pose = KeyPoses.at(DRAW, t)
			_throw_pose[0] += breath * smoothstep(.4, .8, t)
			lean = .5 * smoothstep(.28, .5, t)
		else:
			_throw_pose = KeyPoses.at([[0.0] + _throw_from] + SWING, t)
			lean = 1.0 if t < .06 else -1.0 if t < .24 else 0.0
		var out := GrenadeModel.release_at()
		var held := cooking or t < out
		_grenade.visible = held
		_grenade.kind = soldier.held_kind()
		_grenade.show_pin(cooking and t < GrenadeModel.PIN_OUT)
		var at := Transform3D(Basis.from_euler(_throw_pose[1]), _throw_pose[0])
		_grenade.transform = at
		_throw_hand.take(HandModel.opened(HandModel.on("any", "grenade"), 0.0 if held else smoothstep(0, .05, t - out)))
		_throw_hand.transform = at * _throw_hand.transform
		_reach(_throw_sleeve, _throw_hand, _throw_pose[2])
	_throw_act = act
	_heave = lerpf(_heave, lean, 1 - exp(-delta * 16))


## Hand over hand on the rungs, where they really are, so they stay put as the view goes past.
func _pose_climb(delta: float) -> void:
	var on := soldier.state.alive and soldier.state.move == PlayerState.Move.LADDER
	if on and _climb < .01:
		_ladder = Ladder.nearest(soldier.game.level.ladders, soldier.global_position)
	_climb = move_toward(_climb, 1.0 if on else 0.0, delta / .2)
	for c: Array in _climbers:
		c[0].visible = _climb > .02
		c[1].visible = _climb > .02
	if _climb <= .02:
		return
	var feet := soldier.get_global_transform_interpolated().origin
	if absf(feet.y - _rung_y) > Ladder.RUNG * 2:
		if on:
			Sfx.play_ui(Sfx.step_on("metal"), -17)
		_rung_y = feet.y
	var frame := Transform3D(Basis.looking_at(-_ladder.out), Vector3(_ladder.at.x, 0, _ladder.at.z))
	for i in 2:
		var hand: HandModel = _climbers[i][0]
		var away := _ladder.reaching(i, feet.y)
		var out := (1 - _smooth(_climb)) * .5
		var grip := HandModel.on_rung(Vector3(-.17 if i == 0 else .17, _ladder.grip(i, feet.y) - out, -Ladder.GAP + .06 * away), i == 0)
		hand.transform = (camera.global_transform.affine_inverse() * frame * grip).scaled_local(Vector3.ONE * HandModel.SIZE)
		hand.bend(HandModel.opened(HandModel.FIST, away * .8))
		var elbow := frame * Vector3(-.34 if i == 0 else .34, feet.y + 1.12, .05)
		_reach(_climbers[i][1], hand, camera.global_transform.affine_inverse() * elbow)


## Time since the last tick, so that hands move on every picture of a fast screen.
func _ahead() -> float:
	return Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second


func _smooth(x: float) -> float:
	return x * x * (3 - 2 * x)
