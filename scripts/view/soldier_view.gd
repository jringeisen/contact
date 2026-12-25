class_name SoldierView
extends Node3D
## A soldier as others see them. Legs and arms are posed each frame by simple
## two-bone reach, so walking, crouching and aiming all come from the same state.

const FACE_DOWN := .17  ## height of the middle of a body lying on the ground
const FACE_UP := .18

var soldier: Soldier
var effects: Effects
var _grenade := GrenadeModel.new()  ## in the left hand until it is thrown
var rifle: RifleModel  ## the gun in hand, rifle or pistol

var _guns: Array[RifleModel] = []
var _shown: Array[WeaponStats] = []  ## what those are models of
var _body: SoldierBody
var _root := Node3D.new()
var _pelvis := Node3D.new()
var _torso := Node3D.new()
var _head := Node3D.new()
var _limbs := []  ## [upper, lower] nodes for: left leg, right leg, left arm, right arm
var _feet := []
var _gait := 0.0
var _lean := Vector2.ZERO
var _recoil := 0.0
var _slid := 0.0  ## 1 while sliding
var _fall := 0.0
var _fall_dir := 1.0
var _body_yaw := 0.0
var _enemy := false
var _was_alive := false
var _was_on_floor := true
var _was_move := PlayerState.Move.NORMAL
var _fell := 0.0  ## downward speed on the last frame
var _pushing := false


func setup(s: Soldier, p_effects: Effects, side: String, enemy := false) -> void:
	_enemy = enemy
	soldier = s
	effects = p_effects
	add_child(_root)
	_body = SoldierBody.new(side)
	_root.add_child(_grenade)
	_grenade.hide()
	_root.add_child(_body)
	_take_guns()
	_add_joints()
	s.fired.connect(func(_from: Vector3, hits: Array) -> void:
		_recoil = 1.0
		if s.weapon.shows_flash:
			effects.muzzle_flash(rifle.muzzle, false)
		for h: Dictionary in hits:
			effects.tracer(rifle.muzzle.global_position, h.point))


## Enemies are louder than friends, so that steps nearby mean something.
func _loudness() -> float:
	var t := Tuning.feedback()
	return t.enemy_step_db if _enemy else t.friend_step_db


## Landing, sliding and thrusting are heard too. Read from how they move, since those played
## on another computer send no more than that.
func _listen(st: PlayerState) -> void:
	if st.alive and _was_alive:
		if st.on_floor and not _was_on_floor and _fell > 2.5:
			Sfx.play_at("land", global_position, -7 + _loudness(), 24)
		if st.move == PlayerState.Move.SLIDE and _was_move != PlayerState.Move.SLIDE:
			Sfx.play_at("slide", global_position, -5 + _loudness(), 26)
		# Going up faster in the air can only be a push.
		if not st.on_floor and not _was_on_floor and st.velocity.y > .01 - _fell:
			if not _pushing:
				Sfx.play_at("thrust", global_position, -5 + _loudness(), 26)
			_pushing = true
		elif st.on_floor or st.velocity.y < -_fell - .01:
			_pushing = false
	_was_alive = st.alive
	_was_on_floor = st.on_floor
	_was_move = st.move
	_fell = -st.velocity.y


## Empty nodes that carry the pose over to the model's bones.
func _add_joints() -> void:
	_root.add_child(_pelvis)
	_pelvis.add_child(_torso)
	_torso.position.y = .08
	_torso.add_child(_head)
	_head.position = SoldierBody.NECK
	for i in 4:
		_limbs.append([Node3D.new(), Node3D.new()])
		_root.add_child(_limbs[i][0])
		_root.add_child(_limbs[i][1])
	for i in 2:
		_feet.append(Node3D.new())
		_root.add_child(_feet[i])


## Builds the guns carried, which can change at a spawn.
func _take_guns() -> void:
	for g in _guns:
		g.queue_free()
	_guns.clear()
	_shown = soldier.guns.duplicate()
	for g in soldier.guns:
		var model := RifleModel.new(false, g.id, g.build)
		_guns.append(model)
		_root.add_child(model)
	_take_gun()


func _take_gun() -> void:
	rifle = _guns[soldier.state.slot]
	for g in _guns:
		g.visible = g == rifle


func _reach(limb: Array, from: Vector3, to: Vector3, bend: Vector3, l1: float, l2: float) -> void:
	var d := to - from
	var dist := clampf(d.length(), .05, l1 + l2 - .002)
	var dir := d.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
	var h := sqrt(maxf(0, l1 * l1 - a * a))
	var out := (bend - dir * bend.dot(dir)).normalized()
	var joint := from + dir * a + out * h
	limb[0].transform = SoldierBody.along(from, joint, out)
	limb[1].transform = SoldierBody.along(joint, from + dir * dist, out)


func _process(delta: float) -> void:
	if soldier == null:
		return
	if _shown != soldier.guns:
		_take_guns()
	var st := soldier.state
	global_position = soldier.get_global_transform_interpolated().origin
	var vel := soldier.velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var speed := flat.length()
	if st.alive and _fall > 0.0:
		_fall = 0.0
		_body_yaw = st.yaw
	_body_yaw = lerp_angle(_body_yaw, st.yaw, 1 - exp(-delta * 16))
	if not st.alive:
		if _fall == 0.0:
			_fall_dir = 1.0 if randf() < .6 else -1.0
		_fall = minf(1.0, _fall + delta * 1.9)
	_root.basis = Basis(Vector3.UP, _body_yaw)
	var drop := _fall * _fall
	if drop > 0.0:  # topple about the feet and settle on the ground
		_root.basis = _root.basis * Basis(Vector3.RIGHT, _fall_dir * drop * (PI / 2 - .06)) * Basis(Vector3.UP, drop * .4)
		_root.position = Vector3(0, (FACE_DOWN if _fall_dir < 0 else FACE_UP) * drop, 0)
	else:
		_root.position = Vector3.ZERO

	var local := Basis(Vector3.UP, -_body_yaw) * flat if st.alive else Vector3.ZERO
	_lean = _lean.lerp(Vector2(local.x, local.z), 1 - exp(-delta * 9))
	_recoil = lerpf(_recoil, 0, 1 - exp(-delta * 22))
	_slid = lerpf(_slid, 1.0 if st.alive and st.move == PlayerState.Move.SLIDE else 0.0, 1 - exp(-delta * 14))
	var pace := (clampf(speed / 5.0, 0, 1.4) if st.alive else 0.0) * (1 - _slid)
	var stride := .144 + .115 * pace
	var before := sin(_gait)
	_gait += delta * (speed / stride * .52 if speed > .3 else 0.0)
	if st.alive and (st.on_floor and st.move != PlayerState.Move.SLIDE or st.move == PlayerState.Move.WALL) and speed > 2.6 and signf(before) != signf(sin(_gait)):
		var on := "metal" if st.move == PlayerState.Move.WALL else Sfx.underfoot(global_position, get_world_3d())
		Sfx.play_at(Sfx.step_on(on), global_position, (-4 if st.sprinting else -9) + _loudness(), 26)
	_listen(st)

	var hip := lerpf(SoldierBody.HIP_Y, .50, st.crouch_amount) - .085 * pace + absf(sin(_gait)) * .035 * pace
	hip = lerpf(lerpf(hip, .34, _slid), .90, drop)
	_pelvis.position = Vector3(0, hip, 0)
	_pelvis.rotation = Vector3(_lean.y * .018, sin(_gait) * .10 * pace, -_lean.x * .015)
	var pitch := st.pitch if st.alive else 0.0
	_torso.rotation = Vector3(-.10 - st.crouch_amount * .28 + _lean.y * .022 - (.22 if st.sprinting else 0.0) + pitch * .35 + _recoil * .03 + _slid * .50, -.25 - sin(_gait) * .10 * pace, 0)
	_head.rotation = Vector3(pitch * .6 + .10 + st.crouch_amount * .28 + drop * .3, .25, 0)

	var heading := Vector3(_lean.x, 0, _lean.y)
	heading = heading.normalized() if heading.length() > .3 else Vector3.ZERO
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var phase := _gait + (0.0 if i == 0 else PI)
		var rest := Vector3(side * (.12 + .03 * st.crouch_amount), 0, (side * .10) - .02 + (side * .14 * st.crouch_amount))
		var foot := rest + heading * sin(phase) * stride * 1.25 * pace
		foot.y = maxf(0, cos(phase)) * (.13 + .10 * pace) * minf(1, pace * 2)
		if not st.on_floor and st.alive and st.move != PlayerState.Move.WALL:
			foot += Vector3(0, .16 + .06 * side, .08)
		foot = foot.lerp(Vector3(side * .13, .10 if i else .02, -.62 if i else -.30), _slid)  # one leg out in front
		_feet[i].position = foot
		_feet[i].rotation = Vector3(-minf(.7, foot.y * 2.2), -side * .12, 0)
		_reach(_limbs[i], _pelvis.position + _pelvis.basis * (SoldierBody.HIP * Vector3(side, 1, 1)), foot + SoldierBody.ANKLE, Vector3(side * .12, 0, -1), SoldierBody.THIGH, SoldierBody.SHIN)
		# A long stride lifts the boot rather than leaving it behind.
		var ankle: Vector3 = _limbs[i][1].transform * Vector3(0, -SoldierBody.SHIN, 0)
		_feet[i].position = ankle - _feet[i].basis * SoldierBody.ANKLE

	# Gun sits against the right shoulder and follows the view; hands follow the gun.
	if rifle != _guns[st.slot]:
		_take_gun()
	var chest := _pelvis.transform * _torso.transform
	var shoulder: Vector3 = chest * SoldierBody.STOCK
	var gun_rot := Basis.from_euler(Vector3(pitch, 0, 0))
	if st.sprinting:
		gun_rot = Basis.from_euler(Vector3(-.45, .9, .2))
	elif st.reloading():
		gun_rot = Basis.from_euler(Vector3(pitch * .4 + .35, .25, -.35))
	elif not st.alive:
		gun_rot = Basis.from_euler(Vector3(-.5, .7, .6))
	rifle.basis = rifle.basis.orthonormalized().slerp(gun_rot.orthonormalized(), 1 - exp(-delta * 14))
	if st.slot == 1:  # a pistol is held out in front in both hands
		shoulder = chest * (Vector3(.03, .40, -.12) if st.sprinting or not st.alive else Vector3(.03, .47, -.12))
	rifle.position = shoulder + rifle.basis * Vector3(0, 0, -.34 + _recoil * .025)
	if st.action == PlayerState.Act.MELEE:
		var t := st.action_time()
		var blow := smoothstep(.05, .18, t) * (1 - smoothstep(.26, .68, t))
		rifle.position += chest.basis * Vector3(-.12, .04, -.20) * blow
		rifle.basis = rifle.basis * Basis(Vector3.UP, .9 * blow)
	var left: Vector3 = chest * (SoldierBody.SHOULDER * Vector3(-1, 1, 1))
	var right: Vector3 = chest * SoldierBody.SHOULDER
	_hold(left, right, chest)


## Arms and hands of the body. The hands take the gun as the player's own do.
func _hold(left: Vector3, right: Vector3, chest: Transform3D) -> void:
	var st := soldier.state
	rifle.magazine.position = rifle.mag_rest
	var hold := rifle.left_hold
	if st.reloading():  # down for a fresh magazine or shell and back up with it
		var t := (st.reload_total - st.reload_left) / st.reload_total
		var away := Vector3(-.08, -.26, .06) * smoothstep(.22, .45, t) * (1 - smoothstep(.50, .75, t))
		rifle.magazine.position += away
		var taken := HandModel.moved(HandModel.on("any", "shell"), rifle.mag_rest + away, true) if rifle.pumped else HandModel.moved(rifle.mag_hold, away, true)
		hold = HandModel.between(hold, taken, smoothstep(0, .18, t) * (1 - smoothstep(.82, 1, t)))
	var hands := _body.hands
	hands[1].take(rifle.right_hold)
	hands[1].transform = rifle.transform * hands[1].transform
	_grenade.visible = st.action == PlayerState.Act.COOK and st.alive
	if st.action in [PlayerState.Act.COOK, PlayerState.Act.THROW]:
		hands[0].take(HandModel.on("any", "grenade"))
		var out := 0.0 if st.action == PlayerState.Act.COOK else smoothstep(0, .16, st.action_time())
		var at := Transform3D(Basis.IDENTITY, Vector3(-.30, .62, .02).lerp(Vector3(-.10, .50, -.50), out))
		hands[0].transform = chest * at * hands[0].transform
		_grenade.transform = chest * at
	else:
		hands[0].take(hold)
		hands[0].transform = rifle.transform * hands[0].transform
		# The player's hand is further out along the gun than this shorter arm can reach.
		var reach := SoldierBody.UPPER_ARM + SoldierBody.FOREARM - .035
		for i in 8:
			var short := left.distance_to(hands[0].transform * HandModel.WRIST) - reach
			if short <= 0.0 or st.slot == 1:
				break
			hands[0].position += rifle.basis.z * (short + .004)
	_reach(_limbs[2], left, hands[0].transform * HandModel.WRIST, Vector3(-.6, -1, .1), SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
	_reach(_limbs[3], right, hands[1].transform * HandModel.WRIST, Vector3(.8, -1, .3), SoldierBody.UPPER_ARM, SoldierBody.FOREARM)

	_body.place("pelvis", _pelvis.transform)
	_body.place("torso", _pelvis.transform * _torso.transform)
	_body.place("head", _pelvis.transform * _torso.transform * _head.transform)
	for i in 2:
		var side: String = "_l" if i == 0 else "_r"
		_body.place("thigh" + side, _limbs[i][0].transform)
		_body.place("shin" + side, _limbs[i][1].transform)
		_body.place("foot" + side, _feet[i].transform)
		var arm: Array = _limbs[2 + i]
		_body.place("upper_arm" + side, arm[0].transform)
		_body.place("forearm" + side, arm[1].transform)
		_body.put_hand(i, arm[1].transform * Vector3(0, -SoldierBody.FOREARM, 0))
