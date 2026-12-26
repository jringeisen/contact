class_name SoldierView
extends Node3D
## A soldier as others see them. Legs and arms are posed each frame by simple
## two-bone reach, so walking, crouching and aiming all come from the same state.

## The left hand's way through a throw, in the chest's own space: seconds, where the grenade is,
## how it is turned, where the elbow points, and how the back bends and turns.
const DRAW := [
	[.10, Vector3(-.08, .20, -.26), Vector3(-.2, .3, -.1), Vector3(-.6, -1, .1), Vector3(-.04, .02, 0)],
	[.20, Vector3(-.05, .27, -.29), Vector3(-.1, .3, -.1), Vector3(-.7, -1, .1), Vector3(-.06, .04, 0)],
	[.28, Vector3(-.15, .27, -.26), Vector3(.0, .2, .1), Vector3(-.9, -.9, .2), Vector3(-.03, .14, 0)],
	[.50, Vector3(-.41, .56, .08), Vector3(.6, .1, .3), Vector3(-1, -.5, .4), Vector3(.05, .42, .03)],
	[.80, Vector3(-.40, .55, .07), Vector3(.55, .1, .3), Vector3(-1, -.5, .4), Vector3(.04, .40, .03)],
]
const SWING := [
	[.07, Vector3(-.37, .64, .17), Vector3(.9, .0, .3), Vector3(-1, -.1, .4), Vector3(.10, .52, .05)],
	[.15, Vector3(-.24, .76, -.33), Vector3(-.3, .0, .0), Vector3(-1, -.1, .1), Vector3(-.16, -.12, -.03)],
	[.25, Vector3(-.08, .46, -.49), Vector3(-1.1, .0, -.2), Vector3(-.9, -.6, .1), Vector3(-.36, -.50, -.05)],
	[.36, Vector3(.00, .20, -.38), Vector3(-1.4, .1, -.3), Vector3(-.8, -.8, .1), Vector3(-.28, -.42, -.03)],
	[.50, Vector3(-.04, .20, -.34), Vector3(-1.0, .1, -.2), Vector3(-.7, -1, .1), Vector3(-.05, -.08, 0)],
]

const OVER_SHOULDER := Vector3(.165, .50, -.02)  ## where a launcher's tube rests, on the chest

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
var _climb := 0.0  ## 1 while on a ladder
var _rung_y := 0.0  ## height at the last step heard on it
var _ladder: Ladder
var _fallen: Ragdoll  ## what moves the body once dead
var _fallen_gun: RigidBody3D
var _blow := []  ## what killed them, see Ragdoll.blow
var _toss := 0.0  ## 1 while the left hand is off the gun for a throw
var _toss_pose := [Vector3.ZERO, Vector3.ZERO, Vector3.DOWN, Vector3.ZERO]  ## as in DRAW
var _toss_from := []  ## the pose the swing set off from
var _toss_act := PlayerState.Act.NONE
var _body_yaw := 0.0
var _enemy := false
var _spent := false  ## the launcher is empty. What others have left is not sent, so it is worked out from what they do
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
		if s.weapon.rocket and rifle.launcher:
			_spent = true
			effects.launch(rifle.muzzle.global_position, rifle.to_global(Vector3(0, 0, RifleModel.PLACES[rifle.id].heel[1])), -rifle.global_basis.z.normalized())
		for h: Dictionary in hits:
			effects.tracer(rifle.muzzle.global_position, h.point))


## Told of every kill. The word can come just before the body is seen to die, or just after.
func on_killed(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> void:
	if victim != soldier:
		return
	_blow = Ragdoll.blow(victim, killer, headshot, how)
	if _fallen and _fallen.time < .4:
		_fallen.hit.callv(_blow)
		_blow = []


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
	if st.alive and not _was_alive:
		_spent = false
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
	var both := SoldierBody.reach(from, to, bend, l1, l2)
	limb[0].transform = both[0]
	limb[1].transform = both[1]


## The body goes limp where it is, and the gun drops.
func _fall() -> void:
	var from := {"pelvis": _pelvis.global_transform, "torso": _torso.global_transform, "head": _head.global_transform}
	for i in 2:
		var side: String = "_l" if i == 0 else "_r"
		from["thigh" + side] = _limbs[i][0].global_transform
		from["shin" + side] = _limbs[i][1].global_transform
		from["foot" + side] = _feet[i].global_transform
		from["upper_arm" + side] = _limbs[2 + i][0].global_transform
		from["forearm" + side] = _limbs[2 + i][1].global_transform
	_fallen = Ragdoll.new()
	add_child(_fallen)
	_fallen.start(from, soldier.velocity)
	if _blow:
		_fallen.hit.callv(_blow)
	_blow = []
	_grenade.hide()
	rifle.magazine.position = rifle.mag_rest
	var front := rifle.muzzle.position.z
	var back: float = .07 if rifle.pistol else RifleModel.PLACES[rifle.id].heel[1]
	_fallen_gun = _fallen.drop(rifle, Vector3(.045, .13, back - front), Vector3(0, -.03, (front + back) / 2))


## Shows the body where the fall has taken it.
func _lie(delta: float) -> void:
	var middle := _fallen.at("pelvis").origin
	_root.global_position = middle + Vector3.DOWN  # the body is only drawn near its own middle
	var into := _root.global_transform.affine_inverse()
	for part: String in _fallen.bodies:
		_body.place(part, into * _fallen.at(part))
	rifle.transform = into * _fallen_gun.get_global_transform_interpolated()
	# Hands let go and hang in line with the arm.
	var loose := 1 - exp(-delta * 9)
	for i in 2:
		var hand := _body.hands[i]
		var arm := into * _fallen.at("forearm_l" if i == 0 else "forearm_r")
		var hang := Basis.looking_at(-arm.basis.y, -arm.basis.z).get_rotation_quaternion()
		hand.basis = Basis(hand.basis.get_rotation_quaternion().slerp(hang, loose)).scaled(Vector3.ONE * HandModel.SIZE)
		hand.bend(HandModel.between(hand.hold, HandModel.RELAXED, loose))
		_body.put_hand(i, arm * Vector3(0, -SoldierBody.FOREARM, 0))


func _rise() -> void:
	_fallen.free()
	_fallen = null
	_fallen_gun = null
	_blow = []
	_toss = 0.0
	_body_yaw = soldier.state.yaw


func _process(delta: float) -> void:
	if soldier == null:
		return
	var st := soldier.state
	if not st.alive:
		if _fallen == null:
			_fall()
			_listen(st)
		_lie(delta)
		return
	if _fallen:
		_rise()
	if _shown != soldier.guns:
		_take_guns()
	global_position = soldier.get_global_transform_interpolated().origin
	var vel := soldier.velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var speed := flat.length()
	var climbing := st.move == PlayerState.Move.LADDER
	if climbing and _climb < .01:
		_ladder = Ladder.nearest(soldier.game.level.ladders, global_position)
	_climb = move_toward(_climb, 1.0 if climbing and _ladder else 0.0, delta / .18)
	_body_yaw = lerp_angle(_body_yaw, atan2(_ladder.out.x, _ladder.out.z) if climbing and _ladder else st.yaw, 1 - exp(-delta * 16))
	_root.basis = Basis(Vector3.UP, _body_yaw)
	_root.position = Vector3.ZERO
	_swing_arm(delta)
	var back: Vector3 = _toss_pose[3] * _smooth(_toss)  # how the throw bends and turns it

	var local := Basis(Vector3.UP, -_body_yaw) * flat
	_lean = _lean.lerp(Vector2(local.x, local.z), 1 - exp(-delta * 9))
	_recoil = lerpf(_recoil, 0, 1 - exp(-delta * 22))
	_slid = lerpf(_slid, 1.0 if st.move == PlayerState.Move.SLIDE else 0.0, 1 - exp(-delta * 14))
	var pace := clampf(speed / 5.0, 0, 1.4) * (1 - _slid)
	var stride := .144 + .115 * pace
	var before := sin(_gait)
	_gait += delta * (speed / stride * .52 if speed > .3 else 0.0)
	if (st.on_floor and st.move != PlayerState.Move.SLIDE or st.move == PlayerState.Move.WALL) and speed > 2.6 and signf(before) != signf(sin(_gait)):
		var on := "metal" if st.move == PlayerState.Move.WALL else Sfx.underfoot(global_position, get_world_3d())
		Sfx.play_at(Sfx.step_on(on), global_position, (-4 if st.sprinting else -9) + _loudness(), 26)
	if absf(global_position.y - _rung_y) > Ladder.RUNG * 2:
		if climbing:
			Sfx.play_at(Sfx.step_on("metal"), global_position, -7 + _loudness(), 26)
		_rung_y = global_position.y
	_listen(st)

	var hip := lerpf(SoldierBody.HIP_Y, .50, st.crouch_amount) - .085 * pace + absf(sin(_gait)) * .035 * pace
	hip = lerpf(hip, .90, _climb)
	hip = lerpf(hip, .34, _slid) - absf(back.y) * .06
	_pelvis.position = Vector3(0, hip, back.x * .25 * (1 - _slid))
	_pelvis.rotation = Vector3(_lean.y * .018, sin(_gait) * .10 * pace + back.y * .4, -_lean.x * .015)
	var pitch := st.pitch
	var upright := 1 - _climb
	_torso.rotation = Vector3(-.10 - st.crouch_amount * .28 + _lean.y * .022 - (.22 if st.sprinting else 0.0) + pitch * .35 + _recoil * .03 + _slid * .50 + back.x, -.25 - sin(_gait) * .10 * pace + back.y * .6, back.z) * upright
	_head.rotation = Vector3(pitch * .6 + .10 + st.crouch_amount * .28 - back.x * .6, .25 - back.y * .85, -back.z)

	var heading := Vector3(_lean.x, 0, _lean.y)
	heading = heading.normalized() if heading.length() > .3 else Vector3.ZERO
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var phase := _gait + (0.0 if i == 0 else PI)
		var rest := Vector3(side * (.12 + .03 * st.crouch_amount), 0, (side * .10) - .02 + (side * .14 * st.crouch_amount))
		# Standing still, a throw steps into it with the far foot.
		rest.z += -side * back.y * .22 * (1 - minf(1, pace * 2))
		var foot := rest + heading * sin(phase) * stride * 1.25 * pace
		foot.y = maxf(0, cos(phase)) * (.13 + .10 * pace) * minf(1, pace * 2)
		if not st.on_floor and st.move != PlayerState.Move.WALL:
			foot += Vector3(0, .16 + .06 * side, .08)
		foot = foot.lerp(Vector3(side * .13, .10 if i else .02, -.62 if i else -.30), _slid)  # one leg out in front
		_feet[i].position = foot
		_feet[i].rotation = Vector3(-minf(.7, foot.y * 2.2), -side * .12, 0)
		if _climb > 0.0:
			var rung := Vector3(side * .13, _ladder.grip(2 + i, global_position.y) - global_position.y + .02, -Ladder.GAP + .16 + .10 * _ladder.reaching(2 + i, global_position.y))
			foot = foot.lerp(rung, _climb)
			_feet[i].position = foot
			_feet[i].rotation *= upright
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
	elif _toss > 0.0:  # held low in one hand
		gun_rot = gun_rot.slerp(Basis.from_euler(Vector3(-.55, .35, .25)), _smooth(_toss))
	rifle.basis = rifle.basis.orthonormalized().slerp(gun_rot.orthonormalized(), 1 - exp(-delta * 14))
	if rifle.pistol:  # held out in front in both hands
		shoulder = chest * (Vector3(.03, .40, -.12) if st.sprinting else Vector3(.03, .47, -.12))
	rifle.position = shoulder + rifle.basis * Vector3(0, 0, -.34 + _recoil * .025)
	if rifle.launcher:  # over the shoulder, beside the head
		rifle.position = chest * OVER_SHOULDER + rifle.basis * Vector3(0, 0, -.27 + _recoil * .02)
	rifle.position += chest.basis * Vector3(.03, -.13, .02) * _smooth(_toss)
	if _climb > 0.0:  # slung across the back
		rifle.position = rifle.position.lerp(chest * Vector3(.02, .22, .27), _smooth(_climb))
		# Muzzle down past the left hip, its side flat against the pack.
		var slung := chest.basis.orthonormalized() * Basis.looking_at(Vector3(-.45, -.89, 0), Vector3.LEFT)
		rifle.basis = rifle.basis.orthonormalized().slerp(slung, _smooth(_climb))
	if st.action == PlayerState.Act.MELEE:
		var t := st.action_time()
		var blow := smoothstep(.05, .18, t) * (1 - smoothstep(.26, .68, t))
		rifle.position += chest.basis * Vector3(-.12, .04, -.20) * blow
		rifle.basis = rifle.basis * Basis(Vector3.UP, .9 * blow)
	var left: Vector3 = chest * (SoldierBody.SHOULDER * Vector3(-1, 1, 1))
	var right: Vector3 = chest * SoldierBody.SHOULDER
	_hold(left, right, chest)


## Works out where the throwing arm is: up with the grenade, pin out, drawn back, and over.
func _swing_arm(delta: float) -> void:
	var st := soldier.state
	var t := st.action_time()
	var away := st.action == PlayerState.Act.COOK or (st.action == PlayerState.Act.THROW and t < st.action_total - .14)
	_toss = move_toward(_toss, 1.0 if away else 0.0, delta / .14)
	if st.action != _toss_act:
		_toss_act = st.action
		_toss_from = _toss_pose.duplicate()
	if st.action == PlayerState.Act.COOK:
		_toss_pose = KeyPoses.at(DRAW, t)
	elif st.action == PlayerState.Act.THROW:
		_toss_pose = KeyPoses.at([[0.0] + _toss_from] + SWING, t)


func _smooth(x: float) -> float:
	return x * x * (3 - 2 * x)


## Arms and hands of the body. The hands take the gun as the player's own do.
func _hold(left: Vector3, right: Vector3, chest: Transform3D) -> void:
	var st := soldier.state
	rifle.magazine.position = rifle.mag_rest
	var hold := rifle.left_hold
	if rifle.launcher:
		rifle.magazine.visible = not _spent
	if st.reloading() and rifle.launcher:
		var t := (st.reload_total - st.reload_left) / st.reload_total
		_spent = t < .25
		var out := Vector3(-.10, -.40, .20) * (1 - smoothstep(.22, .46, t)) + Vector3(0, 0, -.28) * (1 - smoothstep(.50, .68, t))
		rifle.magazine.position += out
		hold = HandModel.between(hold, HandModel.moved(rifle.mag_hold, out, true), smoothstep(.04, .20, t) * (1 - smoothstep(.76, .92, t)))
	elif st.reloading():  # down for a fresh magazine or shell and back up with it
		var t := (st.reload_total - st.reload_left) / st.reload_total
		var away := Vector3(-.08, -.26, .06) * smoothstep(.22, .45, t) * (1 - smoothstep(.50, .75, t))
		rifle.magazine.position += away
		var taken := HandModel.moved(HandModel.on("any", "shell"), rifle.mag_rest + away, true) if rifle.by_shell else HandModel.moved(rifle.mag_hold, away, true)
		hold = HandModel.between(hold, taken, smoothstep(0, .18, t) * (1 - smoothstep(.82, 1, t)))
	var hands := _body.hands
	hands[1].take(rifle.right_hold)
	hands[1].transform = rifle.transform * hands[1].transform
	hands[0].take(hold)
	hands[0].transform = rifle.transform * hands[0].transform
	var elbow := Vector3(-.6, -1, .1)
	if _toss > 0.0:
		var on_gun := hands[0].transform
		var grip := HandModel.on("any", "grenade")
		var at := chest * Transform3D(Basis.from_euler(_toss_pose[1]), _toss_pose[0])
		var released := 0.0 if soldier.holds_grenade() else smoothstep(0, .06, st.action_time() - GrenadeModel.release_at()) if st.action == PlayerState.Act.THROW else 1.0
		hands[0].take(HandModel.opened(grip, released))
		var share := _smooth(_toss)
		hands[0].transform = on_gun.interpolate_with(at * hands[0].transform, share)
		elbow = elbow.lerp(_toss_pose[2], share)
		_grenade.transform = hands[0].transform.orthonormalized() * HandModel.place(grip, true).affine_inverse()
	elif _climb > 0.0:
		for i in 2:
			var y := _ladder.grip(i, global_position.y) - global_position.y
			var away := _ladder.reaching(i, global_position.y)
			var rung := HandModel.on_rung(Vector3(-.17 if i == 0 else .17, y, -Ladder.GAP + .07 * away), i == 0)
			hands[i].transform = hands[i].transform.interpolate_with(rung.scaled_local(Vector3.ONE * HandModel.SIZE), _smooth(_climb))
			hands[i].bend(HandModel.opened(HandModel.FIST, away * .8))
	else:
		# The player's hand is further out along the gun than this shorter arm can reach.
		var reach := SoldierBody.UPPER_ARM + SoldierBody.FOREARM - .035
		for i in 8:
			var short := left.distance_to(hands[0].transform * HandModel.WRIST) - reach
			if short <= 0.0 or rifle.pistol:
				break
			hands[0].position += rifle.basis.z * (short + .004)
	_grenade.visible = soldier.holds_grenade() and _toss > .3
	_grenade.show_pin(st.action == PlayerState.Act.COOK and st.action_time() < GrenadeModel.PIN_OUT)
	_reach(_limbs[2], left, hands[0].transform * HandModel.WRIST, elbow, SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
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
