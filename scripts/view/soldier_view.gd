class_name SoldierView
extends Node3D
## A soldier as others see them. How the body goes comes from recordings of real people: of
## the whole of it (Motions) where there is one and they may be used, and otherwise of the
## hips, chest and feet (Moves), with the rest worked out here. Legs and arms then reach by
## simple two-bone reach, so that boots stay on the ground and an aimed gun points exactly
## where the rules say.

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

## The left hand on a reload, as shares of the time until the rounds are in: when it has the
## magazine, when that is out, and when the hand reaches the belt and leaves it with a new one.
const RELOAD := [.20, .30, .56, .64]
const POUCH := Vector3(-.245, .02, -.02)  ## in the chest's own space
const LOW_READY := Vector3(.0, -.045, .015)  ## where the gun is held when not aiming, from the shoulder
const HUNG := .045  ## metres further ahead a gun with a stock hangs in the recorded hand, or it would crowd the arm that holds its fore-end
const THROWING := Vector3(-.197, .076, -.203)  ## how the left hand is turned on the gun it seems to hold in the recorded throw, the same whatever gun is carried
const FLAT := -1.30  ## how far the chest leans forward when lying down; the rest is the back's bend
const OVER_SHOULDER := Vector3(.165, .50, -.02)  ## where a launcher's tube rests, on the chest; both its grips are in front of that
const BROW := Vector3(0, .175, -.08)  ## what is held in the middle of Soldier.head(), from the neck: high in the helmet, as below it the body can be hit too
const ASTRAY := .01  ## metres the head may be from where the rules have it, high up where nothing else can be hit
const ROOM := .14  ## and low down, within the capsule of the body

var soldier: Soldier
var effects: Effects
var _grenade := GrenadeModel.new()  ## in the left hand until it is thrown
var rifle: RifleModel  ## the gun in hand, rifle or pistol

var _guns: Array[RifleModel] = []
var _shown: Array[WeaponStats] = []  ## what those are models of
var _worn := {}  ## the gear that is on
var _body: SoldierBody
var _root := Node3D.new()
var _pelvis := Node3D.new()
var _torso := Node3D.new()
var _head := Node3D.new()
var _limbs := []  ## [upper, lower] nodes for: left leg, right leg, left arm, right arm
var _feet := []
var _moves := Moves.new()
var _motions := Motions.new()
var _acted := 0.0  ## how much of the hips and legs is as in Motions
var _acted_chest := 0.0  ## of the chest and head
var _acted_arms := 0.0  ## and of the arms and the gun
var _handled := 1.0  ## 1 while Motions has the arms' part in what they do
var _gun_turn := Basis.IDENTITY  ## the gun's, before Motions comes into it
var _pace := Vector2.ZERO  ## speed over the ground as the legs show it: right, and back
var _tilt := Vector2.ZERO  ## leaning into a start, a stop or a turn
var _going := 0.0  ## 1 while the legs stride, 0 while the feet stand
var _air := 0.0  ## 1 while off the ground
var _plants := []  ## where each foot stands, in the world: [place, yaw, seconds into a step or -1, from, from yaw]
var _aim := 0.0  ## 1 with the gun at the cheek
var _rush := 0.0  ## 1 in a sprint
var _tuck := 0.0  ## 1 while the gun is tipped in for a reload
var _age := randf() * 60  ## so that no two stand alike
var _since_shot := 9.0
var _recoil := 0.0
var _hand_at := Vector3.ZERO  ## the left hand from the chest, and how far it still is behind that
var _hand_behind := Vector3.ZERO
var _slid := 0.0  ## 1 while sliding
var _climb := 0.0  ## 1 while on a ladder
var _prone := 0.0  ## 1 while lying down
var _look := 0.0  ## how far the view is turned from the way the body lies
var _rise_back := 0.0  ## the ground at the boots, above that under the head
var _crawl := 0.0  ## counts up with the way crawled
var _crawling := 0.0
var _crawl_speed := 0.0  ## m/s, less than 0 backwards
var _rung_y := 0.0  ## height at the last step heard on it
var _ladder: Ladder
var _fallen: Ragdoll  ## what moves the body once dead
var _fallen_gun: RigidBody3D
var _blow := []  ## what killed them, see Ragdoll.blow
var _toss := 0.0  ## 1 while the left hand is off the gun for a throw
var _toss_pose := [Vector3.ZERO, Vector3.ZERO, Vector3.DOWN, Vector3.ZERO]  ## as in DRAW
var _toss_from := []  ## the pose the swing set off from
var _toss_at := 0.0  ## seconds into the recorded throw
var _toss_drawn := 0.0  ## and where in it the swing set off
var _toss_act := PlayerState.Act.NONE
var _brow := Vector3.INF  ## where the rules have the head, for someone facing -z at the origin; it follows a moment late
var _leant := Basis.IDENTITY  ## how _hold_head has turned the chest, and the elbows with it
var _body_yaw := 0.0
var _enemy := false
var _spent := false  ## the launcher is empty. What others have left is not sent, so it is worked out from what they do
var _was_alive := false
var _was_on_floor := true
var _was_move := PlayerState.Move.NORMAL
var _fell := 0.0  ## downward speed on the last frame
var _pushing := false
var own := false  ## the player's own body, only seen while they drive
var _flight := PlayerState.Move.NORMAL  ## RIDE, FALL or CHUTE on the way down from a helicopter
var _seated := false
var _swing := 0.0  ## seconds in the air, for the arms and legs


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
	_dress()
	_add_joints()
	if own:
		return
	s.flinched.connect(_motions.flinch)
	s.fired.connect(func(_from: Vector3, hits: Array) -> void:
		_recoil = 1.0
		# Fired fast, one push runs into the next.
		if _since_shot > .12:
			_since_shot = 0.0
		if s.weapon.shows_flash:
			effects.shot(rifle.muzzle, s.weapon, false)
		if s.weapon.rocket and rifle.launcher:
			_spent = true
			effects.launch(rifle.muzzle.global_position, rifle.to_global(Vector3(0, 0, RifleModel.PLACES[rifle.id].heel[1])), -rifle.global_basis.z.normalized())
		for h: Dictionary in hits:
			effects.tracer(rifle.muzzle.global_position, h.point))


func _ready() -> void:
	Materials.light(self)


## Told of every kill. The word can come just before the body is seen to die, or just after.
func on_killed(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> void:
	if victim != soldier or own:
		return
	_blow = Ragdoll.blow(victim, killer, headshot, how)
	if _fallen and _fallen.time < .4:
		_fallen.hit.callv(_blow)
		_blow = []


## Enemies are louder than friends, so that steps nearby mean something.
func _loudness() -> float:
	var t := Tuning.feedback()
	var drowned: float = soldier.game.level.hush(soldier.game.now())  # by thunder, say
	return (t.enemy_step_db if _enemy else t.friend_step_db) - 22.0 * (1.0 - drowned)


## Landing, sliding and thrusting are heard too. Read from how they move, since those played
## on another computer send no more than that.
func _listen(st: PlayerState) -> void:
	if st.alive and _was_alive and not st.flying() and not st.in_car():
		if st.on_floor and not _was_on_floor and _fell > 2.5:
			Sfx.play_at("land", global_position, -7 + _loudness(), 24)
			_motions.land(_fell)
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
		var model := RifleModel.new(false, "glock" if g.unarmed() else g.id, g.build)  # empty hands hold one that is not seen
		_guns.append(model)
		_root.add_child(model)
		if is_node_ready():
			Materials.light(model)
	_take_gun()


## Puts on the gear in the kit, which can change at a spawn as well.
func _dress() -> void:
	if soldier.kit.get("gear", {}) == _worn:
		return
	_worn = soldier.kit.gear.duplicate()
	_body.wear(_worn)
	if is_node_ready():
		Materials.light(_body)


func _take_gun() -> void:
	rifle = _guns[soldier.state.slot]
	for g in _guns:
		g.visible = g == rifle and not hands_free()


## Whether there is nothing in the hands, or something else than a gun.
func hands_free() -> bool:
	return soldier.weapon.unarmed() or soldier.state.wounded or soldier.state.flying() or soldier.state.move == PlayerState.Move.DRIVE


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
	var st := soldier.state
	if _climb < .01 and _slid < .1 and (_prone < .01 or _prone > .99) and st.on_floor:
		_fallen.stood(_root.global_transform, st.crouch_amount > .5, _prone > .5)
	if _blow:
		_fallen.hit.callv(_blow)
	_blow = []
	_grenade.hide()
	rifle.magazine.transform = Transform3D(Basis.IDENTITY, rifle.mag_rest)
	rifle.magazine.visible = not rifle.by_shell and not (rifle.launcher and _spent)
	var front := rifle.muzzle.position.z
	var back: float = RifleModel.PLACES[rifle.id].get("heel", [0, .07])[1]  # pistols and the Scorpion have no stock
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
	_going = 0.0
	_pace = Vector2.ZERO
	_plants = []
	_hand_at = Vector3.ZERO
	_hand_behind = Vector3.ZERO
	_body_yaw = soldier.state.yaw
	_brow = Vector3.INF
	_motions.leave()


func _process(delta: float) -> void:
	if soldier == null:
		return
	var st := soldier.state
	if own and st.move != PlayerState.Move.DRIVE:
		_root.visible = false
		return
	if not st.alive:
		if _fallen == null:
			_root.visible = true
			_fall()
			_listen(st)
		if _fallen.put_away:
			_root.visible = false
		else:
			_lie(delta)
		return
	if _fallen:
		_rise()
	_root.visible = st.move != PlayerState.Move.ABOARD
	if not _root.visible:  # in a helicopter; out of sight behind its door
		global_position = soldier.get_global_transform_interpolated().origin
		_body_yaw = st.yaw
		_plants = []
		_motions.leave()
		_was_alive = true
		return
	if _shown != soldier.guns:
		_take_guns()
	_dress()
	global_position = RoyaleView.shown_feet(soldier)
	_flight = st.move if st.flying() else PlayerState.Move.NORMAL
	_seated = st.move == PlayerState.Move.DRIVE
	_swing += delta
	var vel := soldier.velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var speed := flat.length()
	var climbing := st.move == PlayerState.Move.LADDER
	if climbing and _climb < .01:
		_ladder = Ladder.nearest(soldier.game.level.ladders, global_position)
	_climb = move_toward(_climb, 1.0 if climbing and _ladder else 0.0, delta / .18)
	_prone = _smooth(st.prone_amount)
	_rise_back = lerpf(_rise_back, st.lie_rise, 1 - exp(-delta * 10))
	var facing := lerp_angle(st.yaw, st.lie_yaw, _prone)
	_body_yaw = lerp_angle(_body_yaw, atan2(_ladder.out.x, _ladder.out.z) if climbing and _ladder else facing, 1 - exp(-delta * 16))
	_look = angle_difference(_body_yaw, st.yaw) * _prone
	_root.basis = Basis(Vector3.UP, _body_yaw)
	_root.position = Vector3.ZERO
	if _seated:
		var car := (soldier.game.royale.cars[st.car - 1] as Car).shown().basis
		_body_yaw = car.get_euler().y
		_root.basis = car
		_look = angle_difference(_body_yaw, st.yaw)
	elif _flight == PlayerState.Move.FALL:  # face down, turned about the middle of the body
		_root.basis = Basis(Vector3.UP, _body_yaw) * Basis(Vector3.RIGHT, -1.30 + sin(_swing * 1.7) * .06) * Basis(Vector3.BACK, sin(_swing * 1.1) * .10)
		_root.position = Vector3.UP - _root.basis * Vector3.UP
	elif _flight == PlayerState.Move.CHUTE:
		_root.basis = Basis(Vector3.UP, _body_yaw) * RoyaleView.hang(soldier)
	_swing_arm(delta)
	var back: Vector3 = _toss_pose[3] * _smooth(_toss)  # how the throw bends and turns it

	_age += delta
	_since_shot += delta
	_recoil = lerpf(_recoil, 0, 1 - exp(-delta * 22))
	_slid = lerpf(_slid, 1.0 if st.move == PlayerState.Move.SLIDE else 0.0, 1 - exp(-delta * 14))
	_air = move_toward(_air, 0.0 if st.on_floor or st.move == PlayerState.Move.WALL or st.flying() else 1.0, delta / .12)
	_aim = lerpf(_aim, st.aim_amount if not st.sprinting else 0.0, 1 - exp(-delta * 18))
	_rush = move_toward(_rush, 1.0 if st.sprinting else 0.0, delta / .15)
	_tuck = move_toward(_tuck, 1.0 if st.reloading() and st.reload_left > .25 else 0.0, delta / .22)
	var local := Basis(Vector3.UP, -_body_yaw) * flat
	if st.in_car() or st.flying():  # carried, not walking
		local = Vector3.ZERO
		speed = 0.0
		_plants = []
	_crawling = lerpf(_crawling, clampf(speed / .5, 0, 1) * _prone, 1 - exp(-delta * 8))
	_crawl_speed = speed * signf(-local.z if absf(local.z) > .1 else 1.0)
	_crawl += _crawl_speed * delta * 1.1
	_share_out(delta)
	var before := _motions.phase if _acted > .5 else _moves.phase
	_stride(delta, Vector2(local.x, local.z))
	if _acted > 0.0:
		_motions.step(delta, self, _pace, _recorded_reload(), _recorded_toss(), _smooth(_toss))
	else:
		_motions.leave()
	if (st.on_floor and st.move != PlayerState.Move.SLIDE or st.move == PlayerState.Move.WALL) and speed > (2.6 if soldier.wading() < .25 else 1.0) and (_motions.stepped(before) if _acted > .5 else _moves.landed(before)):
		var on := "metal" if st.move == PlayerState.Move.WALL else Sfx.underfoot(global_position, get_world_3d())
		if on == "water":  # as Match._step_water has it: only at a run does it carry
			var loud := speed > Match.WADE_QUIET and st.crouch_amount < .5
			Sfx.play_at(Sfx.step_on(on), global_position, (-2.0 if loud else -16.0) + _loudness(), 40 if loud else 14)
		else:
			Sfx.play_at(Sfx.step_on(on), global_position, (-4 if st.sprinting else -9) + _loudness(), 26)
		if soldier.game.level.brushes(global_position):
			Sfx.play_at("bush", global_position, (-4 if st.sprinting else -9) + _loudness(), 26)
	if absf(global_position.y - _rung_y) > Ladder.RUNG * 2:
		if climbing:
			Sfx.play_at(Sfx.step_on("metal"), global_position, -7 + _loudness(), 26)
		_rung_y = global_position.y
	_listen(st)

	_stand_body(back)
	_hold_head(delta)
	_stand_feet(delta, back)

	# Gun sits against the right shoulder and follows the view; hands follow the gun.
	if rifle != _guns[st.slot] or rifle.visible == hands_free():
		_take_gun()
	var chest := _pelvis.transform * _torso.transform
	var frame := _upright(chest)
	var shoulder: Vector3 = chest * SoldierBody.STOCK
	var pitch := st.pitch
	var ready := 1 - _smooth(_toss)
	var gun_rot := Basis.from_euler(Vector3(pitch, 0, 0))
	if st.sprinting:
		# Across the chest, swinging with it.
		gun_rot = Basis.from_euler(Vector3(-.45 + _moves.chest_turn.x * .6, .9 + _moves.chest_turn.y * _going, .2 + _moves.chest_turn.z))
	elif st.reloading():
		gun_rot = Basis.from_euler(Vector3(pitch * .4 + .35, .25, -.35))
	elif _toss > 0.0:  # held low in one hand
		gun_rot = gun_rot.slerp(Basis.from_euler(Vector3(-.55 + .5 * _prone, .35, .25)), _smooth(_toss))
	if _prone > 0.0 or _seated:
		gun_rot = Basis(Vector3.UP, _look) * gun_rot
	_gun_turn = _gun_turn.slerp(gun_rot.orthonormalized(), 1 - exp(-delta * (14 + 16 * _prone))).orthonormalized()
	rifle.basis = _gun_turn
	if rifle.pistol:  # held out in front in both hands
		shoulder = chest * (Vector3(.03, .40, -.12) if st.sprinting else Vector3(.03, .47, -.12))
	rifle.position = shoulder + rifle.basis * Vector3(0, 0, -.34 + _recoil * .025)
	if rifle.launcher:  # over the shoulder, beside the head
		rifle.position = chest * (OVER_SHOULDER + Vector3(0, -.02, -.13) * _smooth(_rush)) + rifle.basis * Vector3(0, 0, -.44 + _recoil * .02)
	if _prone > 0.0:  # along the line of sight, as the player's own is
		var aside := Vector3(.03, -.05, -.02) * (1 - _aim) + (Vector3(.02, .05, .05) * _smooth(_tuck))
		var sights := Vector3(-rifle.sight_x, -rifle.sight_y, FirstPersonView.PISTOL_AIM_AT + .08 if rifle.pistol else .02 if rifle.launcher else FirstPersonView.AIM_AT - rifle.ahead)
		rifle.position = rifle.position.lerp(Vector3(0, Soldier.PRONE_EYE, 0) + rifle.basis * (sights + aside + Vector3(0, 0, _recoil * .025)), _prone)
	rifle.position += frame.basis * Vector3(.03, -.13 * (1 - _prone * .8), .02) * _smooth(_toss)
	if st.slot == 0:
		rifle.position += LOW_READY * (1 - _aim) * ready * (1 - _smooth(_tuck)) * (1 - _prone)
	if _acted_arms > 0.0:
		_hand_gun(chest)
	if _climb > 0.0:  # slung across the back
		rifle.position = rifle.position.lerp(chest * Vector3(.02, .22, .27), _smooth(_climb))
		# Muzzle down past the left hip, its side flat against the pack.
		var slung := chest.basis.orthonormalized() * Basis.looking_at(Vector3(-.45, -.89, 0), Vector3.LEFT)
		rifle.basis = rifle.basis.orthonormalized().slerp(slung, _smooth(_climb))
	if st.action == PlayerState.Act.MELEE:
		var t := st.action_time()
		var blow := smoothstep(.05, .18, t) * (1 - smoothstep(.26, .68, t))
		rifle.position += frame.basis * Vector3(-.12, .04, -.20) * blow
		rifle.basis = rifle.basis * Basis(Vector3.UP, .9 * blow)
	var left: Vector3 = chest * (SoldierBody.SHOULDER * Vector3(-1, 1, 1))
	var right: Vector3 = chest * SoldierBody.SHOULDER
	if rifle.bipod:
		rifle.bipod.pose(delta, st.prone_amount > .5, st.mount, st.yaw)
	_hold(delta, left, right, chest)


## How far Motions has the say. Climbing is not in it, and launchers are not for the arms: those stay as
## they are worked out here. So does the gun of someone lying down, which is along the line of sight or on
## its bipod, unless they load it or throw something.
func _share_out(delta: float) -> void:
	_acted = 1 - _climb if Motions.on() and not _seated and not soldier.state.flying() else 0.0
	_acted = 0.0 if _acted < .01 else 1.0 if _acted > .99 else _acted
	_handled = move_toward(_handled, 0.0 if rifle.launcher else 1.0, delta / .18)
	_acted_chest = _acted * maxf(_smooth(_handled), _prone)
	_acted_arms = 0.0 if hands_free() else _acted * _smooth(_handled) * (1 - _prone * (1 - maxf(_smooth(_toss), _smooth(_tuck))))


## How far along the recorded reload they are, or -1. The rules say when the magazine is in.
func _recorded_reload() -> float:
	var st := soldier.state
	if not st.reloading() or rifle.launcher:
		return -1.0
	var t := st.reload_total - st.reload_left
	if rifle.by_shell:  # the gun is held as it was while the hand was at the belt, and _fetch takes the shells
		return .35 + .008 * sin(t / st.reload_total * TAU)
	var loaded := soldier.weapon.loaded_at(st.reload_total, _from_empty())
	return remap(t, 0, loaded, 0, Motions.RELOAD_IN) if t < loaded else remap(t, loaded, st.reload_total, Motions.RELOAD_IN, Motions.RELOAD_END)


## How many seconds into the recorded throw they are. The rules say when the grenade is let go.
func _recorded_toss() -> float:
	var st := soldier.state
	var t := st.action_time()
	if st.action == PlayerState.Act.COOK:
		_toss_at = Motions.drawn(t)
		_toss_drawn = _toss_at
	elif st.action == PlayerState.Act.THROW:
		var away := GrenadeModel.release_at()
		_toss_at = remap(t, 0, away, _toss_drawn, Motions.TOSS_AWAY) if t < away else remap(t, away, st.action_total, Motions.TOSS_AWAY, Motions.TOSS_END)
	return _toss_at


func _from_empty() -> bool:
	return absf(soldier.state.reload_total - soldier.weapon.reload_empty_time) < .02 and not rifle.by_shell


## Puts the gun in the right hand where that was recorded. Aimed or just fired it points where the
## soldier looks, with the eye behind the sights.
func _hand_gun(chest: Transform3D) -> void:
	var st := soldier.state
	var steady := maxf(_smooth(_aim), 1 - smoothstep(.35, .6, _since_shot)) * (1 - _smooth(_tuck)) * (1 - _smooth(_toss))
	var ahead := Basis(Vector3.UP, angle_difference(_body_yaw, st.yaw)) * Basis(Vector3.RIGHT, st.pitch)
	var turn := _motions.gun.slerp(ahead, steady)
	var grip := HandModel.place(rifle.right_hold, false).scaled_local(Vector3.ONE * HandModel.SIZE) * HandModel.WRIST
	if not rifle.pistol and rifle.id != "scorpion":  # those two are held in both hands at one place
		grip.z += HUNG
	var at: Vector3 = chest * SoldierBody.SHOULDER + _motions.wrists[1] - turn * grip + turn * Vector3(0, 0, _recoil * .03)
	if _aim > .01:
		var eye := chest * _head.transform * Vector3(0, .125, -.10)
		var aside := eye - (at + turn * Vector3(rifle.sight_x, rifle.sight_y, 0))
		at += (aside - turn.z * aside.dot(turn.z)) * _smooth(_aim) * .85 * (1 - _smooth(_tuck)) * (1 - _smooth(_toss))
	rifle.basis = rifle.basis.orthonormalized().slerp(turn, _acted_arms)
	rifle.position = rifle.position.lerp(at, _acted_arms)


## The chest, or for someone lying down the same shoulders over a chest held upright. What the
## arms do in a throw or a blow is laid out for that.
func _upright(chest: Transform3D) -> Transform3D:
	if _prone == 0.0:
		return chest
	var neck := SoldierBody.SHOULDER * Vector3(0, 1, 1)
	var turned := chest.basis.orthonormalized().slerp(Basis(Vector3.UP, _look), _prone)
	return Transform3D(turned, chest * neck - turned * neck)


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


## Takes the legs a step on. They follow the ground speed a moment late, as weight does, and
## the body leans into the difference.
func _stride(delta: float, local: Vector2) -> void:
	var st := soldier.state
	_pace = _pace.lerp(local, 1 - exp(-delta * 16))
	_tilt = _tilt.lerp((local - _pace).limit_length(3) * .05 * (1 - _air), 1 - exp(-delta * 10))
	var speed := _pace.length()
	var strides := speed > .45 and st.move != PlayerState.Move.SLIDE and st.move != PlayerState.Move.LADDER and _prone < .3
	_going = move_toward(_going, 1.0 if strides else 0.0, delta / .13)
	if strides and (_acted < 1.0 or _acted_chest < 1.0):
		_moves.step(delta * (1 - .7 * _air), speed, atan2(-_pace.x, -_pace.y), st.crouch_amount)


## Hips, chest and head. `back` is how a throw bends and turns them.
func _stand_body(back: Vector3) -> void:
	if _seated:
		var turned := clampf(_look, -1.3, 1.3)
		_pelvis.position = Vector3(0, .50, .09)
		_pelvis.basis = Basis(Vector3.UP, (_look - turned) * .8 + turned * .15) * Basis(Vector3.RIGHT, .18)
		var upper := Basis(Vector3.UP, (_look - turned) + turned * .75) * Basis(Vector3.RIGHT, .10 + _recoil * .03) * Basis(Vector3.UP, 0.0 if hands_free() else -.25)
		_torso.basis = _pelvis.basis.inverse() * upper
		_head.basis = upper.inverse() * Basis(Vector3.UP, _look) * Basis(Vector3.RIGHT, soldier.state.pitch * .8)
		return
	if _flight == PlayerState.Move.RIDE:  # on the edge of the floor, legs out of the door
		_pelvis.position = Vector3(0, .91, .06)
		_pelvis.basis = Basis(Vector3.RIGHT, .12)
		_torso.basis = Basis(Vector3.RIGHT, -.10 + sin(_swing * .8) * .015)
		_head.basis = (_pelvis.basis * _torso.basis).inverse() * Basis(Vector3.UP, clampf(_look, -1.2, 1.2)) * Basis(Vector3.RIGHT, soldier.state.pitch * .8)
		return
	if _flight in [PlayerState.Move.FALL, PlayerState.Move.CHUTE]:
		var arch := .20 if _flight == PlayerState.Move.FALL else .04
		_pelvis.position = Vector3(0, SoldierBody.HIP_Y, 0)
		_pelvis.basis = Basis(Vector3.RIGHT, arch)
		_torso.basis = Basis(Vector3.RIGHT, arch)
		_head.basis = Basis(Vector3.RIGHT, .55 if _flight == PlayerState.Move.FALL else clampf(soldier.state.pitch, -.7, .5) * .8)
		return
	if _acted_chest == 1.0:
		_pelvis.transform = _motions.pelvis
		_torso.basis = _pelvis.basis.inverse() * _motions.chest
		_head.basis = _motions.chest.inverse() * _motions.head
		return
	var st := soldier.state
	var shoot: Dictionary = Moves.data().shoot
	var sway := (1 - _going) * lerpf(.35, .15, _aim) * (1 - _slid)
	var stood := Moves.standing(_age) if sway > .001 else [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var upright := 1 - _climb
	var ready := 1 - _smooth(_toss)
	var long_gun := not rifle.pistol

	var hip := lerpf(SoldierBody.HIP_Y - .012, _moves.pelvis.y + Moves.FLOOR - SoldierBody.HIP.y, _going)
	hip = lerpf(hip, .50 + (.075 + _moves.pelvis.y - _moves.height) * _going, st.crouch_amount)
	hip = lerpf(hip, .90, _climb)
	hip = lerpf(hip, .34, _slid) - absf(back.y) * .06
	_pelvis.position = Vector3(_moves.pelvis.x * _going, hip, _moves.pelvis.z * _going + back.x * .25 * (1 - _slid)) + stood[0] * Vector3(1, 0, 1) * sway

	# Standing, the hips follow the feet; striding, they turn towards the way.
	var feet: float = 0.0
	if _plants:
		feet = clampf((angle_difference(_body_yaw, _plants[0][1]) + angle_difference(_body_yaw, _plants[1][1])) * .35, -.7, .7)
	var hips := lerpf(feet, _moves.hips, _going) * upright * (1 - _slid)
	_pelvis.basis = Basis(Vector3.UP, hips + back.y * .4) * Moves.turned(_moves.pelvis_turn * _going * upright + stood[1] * sway)

	# The chest turns side-on behind a shouldered gun, as in the recording but less: in body armor
	# soldiers face what they shoot at. The more the gun has to be steady, the less it swings.
	var side_on: float = shoot.chest_yaw * lerpf(.28, .55, _aim) * (1 - .4 * _going) if long_gun else -.20
	side_on = lerpf(side_on, -.20, _rush)
	side_on = lerpf(-.25, side_on, ready)
	var swing: Vector3 = _moves.chest_turn * _going * lerpf(lerpf(.45, .22, _aim), 1.0, _rush) + stood[2] * sway
	var lean := _moves.lean * _going * lerpf(.5, 1.6, _rush) * (1 - st.crouch_amount)
	var kick := _recoil * .03 + Moves.kicked(_since_shot) * (.06 if long_gun else .03)
	var chest := Basis(Vector3.UP, hips) * Basis(Vector3.RIGHT, -lean) * Basis(Vector3.UP, -hips)
	chest = Moves.turned(Vector3(_tilt.y, 0, -_tilt.x)) * chest
	chest *= Basis.from_euler(Vector3(-.08 - st.crouch_amount * .28 + st.pitch * .35 + kick + _slid * .50 + back.x + swing.x, side_on + swing.y + back.y, back.z + swing.z))
	chest = chest.slerp(_pelvis.basis, _climb)
	if _prone > 0.0:
		var sway_side := sin(_crawl * TAU) * _crawling
		var flat := lain(_rise_back, _look, sway_side)
		_pelvis.position = _pelvis.position.lerp(flat[0].origin, _prone)
		_pelvis.basis = _pelvis.basis.orthonormalized().slerp(flat[0].basis, _prone)
		var bent: Basis = flat[1] * Basis.from_euler(Vector3(clampf(st.pitch, -.25, .45) * .5 + kick * .5, 0, 0))
		chest = chest.orthonormalized().slerp(bent, _prone)
	if _acted > 0.0:
		_pelvis.position = _pelvis.position.lerp(_motions.pelvis.origin, _acted)
		_pelvis.basis = _pelvis.basis.orthonormalized().slerp(_motions.pelvis.basis, _acted)
		chest = chest.orthonormalized().slerp(_motions.chest, _acted_chest)
	_torso.basis = _pelvis.basis.inverse() * chest

	# The eyes stay on the target whatever the rest does, with the cheek on the stock when aiming.
	var cheek: Vector3 = Moves.vector(shoot.head) * (_aim * ready * .6 if long_gun else 0.0)
	var look := Basis.from_euler(Vector3(st.pitch * .95 + back.x * .4 + cheek.x - .40 * _tuck, back.y * .15 - .12 * _tuck, cheek.z))
	if _prone > 0.0:  # a neck only bends so far back
		look = look.orthonormalized().slerp(Basis.from_euler(Vector3(clampf(st.pitch, -.9, .35) - .12 - .2 * _tuck, _look, -.10 * _aim)), _prone)
	if _acted_chest > 0.0:
		look = look.orthonormalized().slerp(_motions.head, _acted_chest)
	_head.basis = chest.inverse() * look


## Brings the head to where bullets meet it, since what is seen is what is hit. Recorded people lean and bob in ways
## that the rules cannot know of, and not everyone need have the recordings. So the chest leans otherwise, and the hips
## make up what that leaves. Nothing moves while the head is within what Soldier._meet_body covers: about Soldier.head(),
## and with more room the further down it is in the body's capsule. Lying down, Motions._under_eye sees to it.
func _hold_head(delta: float) -> void:
	_leant = Basis.IDENTITY
	var st := soldier.state
	# All gone by the time Soldier.lying() has the head somewhere else from one tick to the next.
	var share := (1 - _smooth(clampf(st.prone_amount * 2, 0, 1))) * (1 - _smooth(_climb))
	if _seated or st.flying() or share <= 0.0:
		_brow = Vector3.INF
		return
	var rule := Basis(Vector3.UP, -st.yaw) * (soldier.head() - soldier.feet())
	_brow = _brow.lerp(rule, 1 - exp(-delta * 20)) if _brow.is_finite() else rule
	var top := Basis(Vector3.UP, angle_difference(_body_yaw, st.yaw)) * _brow
	var low := Vector3(0, soldier.height() - Soldier.RADIUS, 0)  # the middle of the capsule's round end
	var chest := _pelvis.basis * _torso.basis
	var waist := _pelvis.transform * _torso.position
	var look := chest * _head.basis
	var at := waist + chest * _head.position + look * BROW
	var down := low - top
	var along := clampf((at - top).dot(down) / maxf(down.length_squared(), .0001), 0, 1)
	var near := top + down * along
	var off := at - near
	var by := (off.limit_length(lerpf(ASTRAY, ROOM, along * along)) - off) * share
	if by.length_squared() < 1e-8:
		return
	var neck := chest * _head.position
	_leant = Basis(Quaternion(neck.normalized(), (neck + by).normalized()))
	_pelvis.position += neck + by - _leant * neck
	_torso.basis = _pelvis.basis.inverse() * _leant * chest
	_head.basis = (_leant * chest).inverse() * look


## Boots and legs. A standing foot stays where it is until the body has gone or turned too
## far from it, and then steps after it.
func _stand_feet(delta: float, back: Vector3) -> void:
	if _seated:
		var steady := Basis(Vector3.RIGHT, .25)
		_put_leg(0, Vector3(-.15, .12, -.36), steady, Vector3(-.3, 1, -.4))
		_put_leg(1, Vector3(.13, .13, -.40), steady, Vector3(.25, 1, -.4))
		return
	if _flight == PlayerState.Move.RIDE:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			_put_leg(i, Vector3(.13 * side, .42, -.42 + .05 * sin(_swing * 1.4 + i * 2.0)), Basis(Vector3.RIGHT, -.15), Vector3(.12 * side, .4, -1))
		return
	if _flight in [PlayerState.Move.FALL, PlayerState.Move.CHUTE]:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var sway := sin(_swing * (2.1 if _flight == PlayerState.Move.FALL else 1.3) + i * 1.9)
			if _flight == PlayerState.Move.FALL:
				_put_leg(i, Vector3(.36 * side, .40 + sway * .03, .42), Basis(Vector3.RIGHT, -1.0), Vector3(.25 * side, 0, -1))
			else:
				_put_leg(i, Vector3(.13 * side, .20 + .03 * side, -.04 + .07 * sway), Basis(Vector3.RIGHT, -.45), Vector3(.12 * side, 0, -1))
		return
	if _acted == 1.0:
		_plants = []
		for i in 2:
			_put_leg(i, _motions.ankles[i], _motions.feet[i], _motions.knees[i])
		return
	var st := soldier.state
	var shoot: Dictionary = Moves.data().shoot
	var loose := _air > .5 or _climb > 0.0 or _slid > .3
	var turned := Basis(Vector3.UP, _body_yaw)
	var goals := []  # where each foot would best stand, in the world, and which way it points
	var stands := _going < 1 or loose or _plants.is_empty()
	for i in 2 if stands else 0:
		var side := -1.0 if i == 0 else 1.0
		var at := Vector3(side * (.12 + .03 * st.crouch_amount), 0, side * .10 - .02 + side * .14 * st.crouch_amount)
		at = at.lerp(Moves.vector(shoot.feet[i]) * Moves.LEG, .35)
		goals.append([global_position + turned * at, _body_yaw - side * .12 + shoot.feet_yaw[i] * .35])
	if stands and (_plants.is_empty() or loose or global_position.distance_to(_plants[0][0]) > 1.6):
		_plants = goals.map(func(g: Array) -> Array: return [g[0], g[1], -1.0, g[0], g[1]])
	if _prone > 0.0 and stands:  # they come along, to be in place when getting up
		for i in 2:
			_plants[i][0] = _plants[i][0].lerp(goals[i][0], 1 - exp(-delta * 10))
			_plants[i][1] = lerp_angle(_plants[i][1], goals[i][1], 1 - exp(-delta * 10))
			_plants[i][2] = -1.0
	elif _going < .5:
		var off := [0, 1].map(func(i: int) -> float: return _plants[i][0].distance_to(goals[i][0]) / .12 + absf(angle_difference(_plants[i][1], goals[i][1])) / .5)
		var worse := 0 if off[0] > off[1] else 1
		if off[worse] > 1.0 and _plants[worse][2] < 0 and _plants[1 - worse][2] < 0:
			_plants[worse] = [_plants[worse][0], _plants[worse][1], 0.0, _plants[worse][0], _plants[worse][1]]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p: Array = _plants[i]
		var lift := 0.0
		if p[2] >= 0 and stands:
			p[2] += delta
			# Hurries if the body is turning fast.
			var u := minf(1, p[2] / lerpf(.27, .17, clampf(absf(angle_difference(p[4], goals[i][1])) - .5, 0, 1)))
			p[0] = p[3].lerp(goals[i][0], _smooth(u))
			p[1] = lerp_angle(p[4], goals[i][1], _smooth(u))
			lift = sin(u * PI) * .07
			if u >= 1:
				p[2] = -1.0
		var place: Vector3 = turned.inverse() * (p[0] - global_position)
		var point := angle_difference(_body_yaw, p[1])
		# Standing still, a throw steps into it with the far foot.
		var ankle := Vector3(place.x, lift + SoldierBody.ANKLE.y, place.z - side * back.y * .22 * (1 - _going))
		var turn: Vector3 = Vector3(-lift * 2.2, point, point).lerp(_moves.foot_turns[i], _going)
		ankle = ankle.lerp(_moves.ankles[i] + Vector3(0, Moves.FLOOR, 0), _going)
		ankle += Vector3(0, .16 + .06 * side, .08) * _air
		if _going > .5:  # where it will stand, should this be the last step
			_plants[i] = [global_position + turned * Vector3(ankle.x, 0, ankle.z), _body_yaw + turn.y, -1.0, p[0], p[1]]
		var foot := Basis.from_euler(Vector3(turn.x, turn.y, 0))
		var knee := Basis(Vector3.UP, turn.z) * Vector3(side * .12, 0, -1)
		if _slid > .01 or _climb > 0.0:
			var sole := ankle - SoldierBody.ANKLE
			sole = sole.lerp(Vector3(side * .13, .10 if i else .02, -.62 if i else -.30), _slid)  # one leg out in front
			if _climb > 0.0:
				var rung := Vector3(side * .13, _ladder.grip(2 + i, global_position.y) - global_position.y + .02, -Ladder.GAP + .16 + .10 * _ladder.reaching(2 + i, global_position.y))
				sole = sole.lerp(rung, _climb)
			var flat := Basis.from_euler(Vector3(-minf(.7, sole.y * 2.2), -side * .12, 0) * (1 - _climb))
			foot = foot.slerp(flat, maxf(_slid, _climb))
			knee = knee.lerp(Vector3(side * .12, 0, -1), maxf(_slid, _climb))
			ankle = sole + SoldierBody.ANKLE
		if _prone > 0.0:
			var lay := lain_leg(side, _rise_back, (.5 - .5 * cos((_crawl + i * .5) * TAU)) * _crawling)
			ankle = ankle.lerp(lay[0], _prone)
			foot = foot.orthonormalized().slerp(lay[1], _prone)
			knee = knee.lerp(lay[2], _prone)
		if _acted > 0.0:
			ankle = ankle.lerp(_motions.ankles[i], _acted)
			foot = foot.orthonormalized().slerp(_motions.feet[i], _acted)
			knee = knee.normalized().lerp(_motions.knees[i].normalized(), _acted)
		_put_leg(i, ankle, foot, knee)


func _put_leg(i: int, ankle: Vector3, foot: Basis, knee: Vector3) -> void:
	_reach(_limbs[i], _pelvis.position + _pelvis.basis * (SoldierBody.HIP * Vector3(1 if i else -1, 1, 1)), ankle, knee, SoldierBody.THIGH, SoldierBody.SHIN)
	# A long stride lifts the boot rather than leaving it behind.
	_feet[i].basis = foot
	_feet[i].position = _limbs[i][1].transform * Vector3(0, -SoldierBody.SHIN, 0) - foot * SoldierBody.ANKLE


## The hips and the chest's turn of someone on their belly with their eye above the origin and their legs
## towards +z, where the ground is `rise` higher at the boots. The chest turns after the view, by `look`.
static func lain(rise: float, look := 0.0, sway := 0.0) -> Array:
	var slope := atan2(rise, Soldier.LIE_LENGTH)
	var half := clampf(look, -1.2, 1.2) * .7
	var chest := Basis(Vector3.UP, half + sway * .10) * Basis(Vector3.BACK, sway * .06) * Basis(Vector3.RIGHT, FLAT + slope * .5)
	# Set out from the neck, which has to be under the eye.
	var neck := Vector3(-.015, Soldier.PRONE_EYE - .155, 0) + Basis(Vector3.UP, look) * Vector3(0, 0, .085)
	var hips := Basis(Vector3.UP, half * .3 - sway * .10) * Basis(Vector3.RIGHT, -PI / 2 + slope)
	var middle := neck - chest * SoldierBody.NECK - hips * Vector3(0, .08, 0)
	middle.y = maxf(middle.y, .135 + rise * middle.z / Soldier.LIE_LENGTH)
	return [Transform3D(hips, middle), chest]


## One leg of the same: ankle, how the foot is turned, and where the knee points. `up` draws it in to crawl.
static func lain_leg(side: float, rise: float, up := 0.0) -> Array:
	var ankle := Vector3(side * lerpf(.23, .36, up), .085, lerpf(1.40, 1.13, up))
	ankle.y += rise * ankle.z / Soldier.LIE_LENGTH
	return [ankle, Basis(Vector3.BACK, side * 1.25) * Basis(Vector3.RIGHT, -PI / 2 + atan2(rise, Soldier.LIE_LENGTH)), Vector3(side, -.25 * (1 - up), -.2)]


func _smooth(x: float) -> float:
	return x * x * (3 - 2 * x)


## The left hand takes the magazine off to the belt and comes back up with a full one. The way it
## goes was recorded; only where it starts and ends is ours. Returns where the elbow points.
func _fetch(done: float, taken: Array, chest: Transform3D) -> Vector3:
	var hand := _body.hands[0]
	var home := hand.transform
	var pulled := smoothstep(RELOAD[0], RELOAD[1], done) * (1 - smoothstep(.88, 1, done))
	home.origin += rifle.basis * Vector3(0, -.09, .015) * pulled
	var into := chest.affine_inverse()
	var start := into * home.origin
	var pouch := start.lerp(POUCH, .45) if rifle.by_shell else POUCH  # shells ride higher
	var going := done < RELOAD[2]
	var share := smoothstep(RELOAD[1], RELOAD[2], done) if going else smoothstep(RELOAD[3], .94, done)
	var way: Array = Moves.data().belt["down" if going else "up"]
	var ends := [start, pouch] if going else [pouch, start]
	var row: PackedVector3Array = way[0]
	var at := Moves.along(row, share)
	var elbow := Moves.along(way[1], share) - (at + Vector3(-.21, .03, 0)) / 2  # from the middle of the arm
	at += (ends[0] - row[0]).lerp(ends[1] - row[-1], share)
	var low := share if going else 1 - share
	# At the belt the fingers point down and the thumb is in front.
	var dipped := chest.basis.orthonormalized() * Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
	var turn := home.basis.orthonormalized().slerp(dipped, low * .85)
	hand.transform = Transform3D(turn.scaled(Vector3.ONE * HandModel.SIZE), chest * at)
	if done > RELOAD[1] or rifle.by_shell:
		rifle.magazine.transform = rifle.transform.affine_inverse() * Transform3D(turn, chest * at) * HandModel.place(taken, true).affine_inverse() * Transform3D(Basis.IDENTITY, rifle.mag_rest)
	rifle.magazine.visible = not rifle.by_shell or done > RELOAD[2]
	return Vector3(-.30, -1, -.05).lerp(chest.basis * elbow.normalized(), smoothstep(0, .3, low))


## The same as it was recorded with a rifle. The hand is taken off the magazine well and back to it here,
## since the recorded gun was another one; in between it goes where the recorded one went.
func _swap_magazine(at: float, shoulder: Vector3) -> void:
	var hand := _body.hands[0]
	var free := smoothstep(.17, .25, at) * (1 - smoothstep(.42, Motions.RELOAD_IN, at))
	var pull := rifle.basis * Vector3(0, -.10, .01) * smoothstep(.14, .20, at) * (1 - smoothstep(.45, Motions.RELOAD_IN, at))
	# At the belt the fingers point down and the thumb is in front.
	var dipped := _pelvis.basis.orthonormalized() * _torso.basis.orthonormalized() * Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
	var turn := hand.basis.orthonormalized().slerp(dipped, free * .8)
	var wrist := (hand.transform * HandModel.WRIST + pull).lerp(shoulder + _motions.wrists[0], free)
	hand.basis = turn.scaled(Vector3.ONE * HandModel.SIZE)
	hand.position = wrist - hand.basis * HandModel.WRIST
	rifle.magazine.transform = rifle.transform.affine_inverse() * hand.transform.orthonormalized() * HandModel.place(rifle.mag_hold, true).affine_inverse() * Transform3D(Basis.IDENTITY, rifle.mag_rest)
	rifle.magazine.visible = at < .32 or at > .38


## Turns an elbow outwards until it is no longer in the ground.
func _rested(from: Vector3, to: Vector3, bend: Vector3) -> Vector3:
	for i in 8:
		var elbow := SoldierBody.reach(from, to, bend, SoldierBody.UPPER_ARM, SoldierBody.FOREARM)[1].origin
		if elbow.y > .055:
			break
		bend = bend.normalized() + Vector3(signf(bend.x) * .15, .25, 0)
	return bend


## Arms with no gun in them: by the sides, swinging, spread out in a fall, on a parachute's lines, on a
## steering wheel, or striking out.
func _free_arms(left: Vector3, right: Vector3, chest: Transform3D) -> void:
	var st := soldier.state
	var car := st.move == PlayerState.Move.DRIVE
	var turned := chest.basis.orthonormalized()
	var blow := 0.0
	if st.action == PlayerState.Act.MELEE:
		blow = smoothstep(.05, .18, st.action_time()) * (1 - smoothstep(.24, .60, st.action_time()))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var shoulder := left if i == 0 else right
		var hand := _body.hands[i]
		var elbow := Vector3(.35 * side, -1, .5)
		var fist := .25
		var wrist: Vector3
		if car:
			var wheel := FieldModels.STEER - Car.SEATS[0]
			var turn := Basis(Vector3.RIGHT, FieldModels.STEER_TILT)
			var rim := wheel + turn * Vector3(side * .18, 0, 0)
			hand.transform = (Transform3D(turn, rim) * HandModel.on_rung(Vector3.ZERO, i == 0)).scaled_local(Vector3.ONE * HandModel.SIZE)
			hand.bend(HandModel.FIST)
			wrist = hand.transform * HandModel.WRIST
			elbow = Vector3(.5 * side, -1, .3)
		elif _flight == PlayerState.Move.CHUTE:
			var line := Vector3(.21 * side, FieldModels.RISERS + .27, -.02)
			hand.transform = HandModel.on_rung(line, i == 0).scaled_local(Vector3.ONE * HandModel.SIZE)
			hand.bend(HandModel.FIST)
			wrist = hand.transform * HandModel.WRIST
			elbow = Vector3(1.0 * side, -.6, -.2)
		else:
			if _flight == PlayerState.Move.FALL:
				wrist = shoulder + Vector3(.34 * side, .30 + .02 * sin(_swing * 2.3 + i), -.05)
				elbow = Vector3(.6 * side, -.7, .5)
			else:
				# In step with the other side's leg, higher and bent when running.
				var stride: float = (_moves.ankles[1 - i].z if _acted < .5 else _motions.ankles[1 - i].z) * _going
				var run := _smooth(_rush)
				wrist = shoulder + Vector3(.07 * side, lerpf(-.50, -.27, run), -.05 - lerpf(.10, .26, run) + stride * lerpf(.45, .55, run))
				fist = lerpf(.25, .9, run)
				if _climb > 0.0:
					wrist = shoulder + Vector3(.06 * side, -.3, -.3)
				if i == 1 and blow > 0.0 or st.action == PlayerState.Act.MELEE and i == 0:
					var guard := shoulder + turned * Vector3(-.06 * side, -.10, -.30)
					wrist = wrist.lerp(guard if i == 0 else shoulder + turned * Vector3(-.14, .04, -.54), blow)
					fist = 1.0
			var away := (wrist - shoulder).normalized()
			var fore := away.lerp(Vector3(-.2 * side, .1, -1), lerpf(.25, .75, maxf(_rush, blow))).normalized()
			if _flight == PlayerState.Move.FALL:
				fore = Vector3(.25 * side, 1, -.1).normalized()
			hand.basis = Basis.looking_at(fore, turned * Vector3(-side, 0, .15)).scaled(Vector3.ONE * HandModel.SIZE)
			hand.bend(HandModel.between(HandModel.RELAXED, HandModel.FIST, fist))
			hand.position = wrist - hand.basis * HandModel.WRIST
		if _climb > 0.0:
			var y := _ladder.grip(i, global_position.y) - global_position.y
			var reached := _ladder.reaching(i, global_position.y)
			var rung := HandModel.on_rung(Vector3(-.17 if i == 0 else .17, y, -Ladder.GAP + .07 * reached), i == 0)
			hand.transform = hand.transform.interpolate_with(rung.scaled_local(Vector3.ONE * HandModel.SIZE), _smooth(_climb))
			hand.bend(HandModel.opened(HandModel.FIST, reached * .8))
			wrist = hand.transform * HandModel.WRIST
		if _prone > 0.0:
			elbow = _rested(shoulder, wrist, elbow)
		_reach(_limbs[2 + i], shoulder, hand.transform * HandModel.WRIST, elbow, SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
	_grenade.visible = false
	_hand_at = Vector3.ZERO


## Arms and hands of the body. The hands take the gun as the player's own do.
func _hold(delta: float, left: Vector3, right: Vector3, chest: Transform3D) -> void:
	var st := soldier.state
	if hands_free() and _toss <= 0.0:
		_free_arms(left, right, chest)
		_place_body()
		return
	rifle.magazine.transform = Transform3D(Basis.IDENTITY, rifle.mag_rest)
	rifle.magazine.visible = not rifle.by_shell
	var hold := HandModel.between(rifle.left_hold, rifle.rest_hold, _smooth(st.mount)) if st.mount > 0.0 else rifle.left_hold
	if rifle.launcher:
		rifle.magazine.visible = not _spent
	var elbow := Vector3(-.30, -1, -.05)
	var fetch := -1.0  # how far a reload has got, 1 when the rounds are in
	var taken := []
	var loading := _recorded_reload() if _acted_arms > .5 and not rifle.by_shell else -1.0
	if st.reloading() and rifle.launcher:  # brings a rocket up to the front of the tube and slides it in
		var t := (st.reload_total - st.reload_left) / st.reload_total
		_spent = t < .25
		var out := Vector3(-.10, -.40, .20) * (1 - smoothstep(.22, .46, t)) + Vector3(0, 0, -.28) * (1 - smoothstep(.50, .68, t))
		rifle.magazine.position += out
		hold = HandModel.between(hold, HandModel.moved(rifle.mag_hold, out, true), smoothstep(.04, .20, t) * (1 - smoothstep(.76, .92, t)))
	elif loading >= 0.0:
		hold = HandModel.between(hold, rifle.mag_hold, smoothstep(.04, .12, loading) * (1 - smoothstep(.52, .60, loading)))
		if _from_empty() and not rifle.bolted:  # and work the action
			hold = HandModel.between(hold, rifle.rack_hold, smoothstep(.52, .60, loading) * (1 - smoothstep(.68, .76, loading)))
	elif st.reloading():
		var spent := _from_empty()
		var loaded := soldier.weapon.loaded_at(st.reload_total, spent) / st.reload_total
		var t := (st.reload_total - st.reload_left) / st.reload_total
		fetch = t / loaded
		taken = HandModel.moved(HandModel.on("any", "shell"), rifle.mag_rest, true) if rifle.by_shell else rifle.mag_hold
		hold = HandModel.between(hold, taken, smoothstep(0, RELOAD[0], fetch) * (1 - smoothstep(loaded + .04, lerpf(loaded, 1, .6), t)))
		if spent and not rifle.bolted:  # and work the action
			hold = HandModel.between(hold, rifle.rack_hold, smoothstep(lerpf(loaded, 1, .15), lerpf(loaded, 1, .42), t) * (1 - smoothstep(lerpf(loaded, 1, .60), 1, t)))
	var hands := _body.hands
	hands[1].take(rifle.right_hold)
	hands[1].transform = rifle.transform * hands[1].transform
	hands[0].take(hold)
	hands[0].transform = rifle.transform * hands[0].transform
	if fetch > RELOAD[0] and fetch < 1 and _toss <= 0.0 and _climb <= 0.0:
		elbow = _fetch(fetch, taken, chest)
	elif _toss > 0.0:
		var on_gun := hands[0].transform
		var grip := HandModel.on("any", "grenade")
		var at := _upright(chest) * Transform3D(Basis.from_euler(_toss_pose[1]), _toss_pose[0])
		var released := 0.0 if soldier.holds_grenade() else smoothstep(0, .06, st.action_time() - GrenadeModel.release_at()) if st.action == PlayerState.Act.THROW else 1.0
		hands[0].take(HandModel.opened(grip, released))
		var share := _smooth(_toss)
		if _acted_arms > 0.0:  # the hand is turned as if it held a gun by the grip
			var turn: Basis = _motions.thrown * Basis(Quaternion(THROWING.normalized(), THROWING.length()))
			var wrist: Vector3 = left + _motions.wrists[0]
			var recorded := Transform3D(turn.scaled(Vector3.ONE * HandModel.SIZE), wrist - turn * HandModel.WRIST * HandModel.SIZE)
			at = (at * hands[0].transform).interpolate_with(recorded, _acted_arms) * hands[0].transform.affine_inverse()
		hands[0].transform = on_gun.interpolate_with(at * hands[0].transform, share)
		elbow = Vector3(-.6, -1, .1).lerp(_toss_pose[2], share)
		_grenade.transform = hands[0].transform.orthonormalized() * HandModel.place(grip, true).affine_inverse()
	elif _climb > 0.0:
		for i in 2:
			var y := _ladder.grip(i, global_position.y) - global_position.y
			var away := _ladder.reaching(i, global_position.y)
			var rung := HandModel.on_rung(Vector3(-.17 if i == 0 else .17, y, -Ladder.GAP + .07 * away), i == 0)
			hands[i].transform = hands[i].transform.interpolate_with(rung.scaled_local(Vector3.ONE * HandModel.SIZE), _smooth(_climb))
			hands[i].bend(HandModel.opened(HandModel.FIST, away * .8))
	elif loading > .14 and loading < Motions.RELOAD_IN:
		_swap_magazine(loading, left)
	elif fetch < 0.0 or fetch >= 1.0:
		# The player's hand is further out along the gun than this shorter arm can reach.
		var reach := SoldierBody.UPPER_ARM + SoldierBody.FOREARM - .035
		for i in 8:
			var back_to := left - hands[0].transform * HandModel.WRIST
			var short := back_to.length() - reach
			var nearer := back_to.dot(rifle.basis.z)  # no further than beside the shoulder, as a gun across the chest may lead past it
			if short <= 0.0 or nearer <= 0.0 or rifle.pistol:
				break
			hands[0].position += rifle.basis.z * minf(short + .004, nearer)
	_grenade.visible = soldier.holds_grenade() and _toss > .3
	if _grenade.visible:
		_grenade.kind = soldier.held_kind()
	_grenade.show_pin(st.action == PlayerState.Act.COOK and st.action_time() < GrenadeModel.PIN_OUT)
	# A reload cut short, or another gun, does not make the hand jump.
	var hand_at := chest.affine_inverse() * hands[0].position
	_hand_behind = Moves.caught_up(_hand_behind, _hand_at, hand_at, delta, 3.0) if _toss <= 0.0 and _hand_at else Vector3.ZERO
	_hand_at = hand_at
	hands[0].position += chest.basis * _hand_behind
	var other := Vector3(.8, lerpf(-1, -.65, _aim), lerpf(.3, .14, _aim))
	if _acted_arms > 0.0:
		if fetch < 0.0:
			elbow = elbow.normalized().lerp(_leant * _motions.elbows[0].normalized(), _acted_arms)
		other = other.normalized().lerp(_leant * _motions.elbows[1].normalized(), _acted_arms)
	if _prone > 0.0:  # elbows on the ground, not in it
		elbow = _rested(left, hands[0].transform * HandModel.WRIST, elbow.lerp(Vector3(-.7, -1, 0), _prone))
		other = _rested(right, hands[1].transform * HandModel.WRIST, other.lerp(Vector3(.7, -1, .1), _prone))
	if not rifle.pistol and _climb <= 0.0:  # out to the side, or the wrist would bend further than a real one goes
		other = other.normalized().lerp(Vector3(1, -.25, .35).normalized(), .75 * (1 - _prone))
	# Folded up short, as on the Scorpion, the arm may come to lie along the way its elbow should point. That says
	# nothing of a side then, and the elbow would leap from one to the other; so it goes outwards.
	var along := (hands[0].transform * HandModel.WRIST - left).normalized().dot(elbow.normalized())
	elbow = elbow.normalized() + Vector3.LEFT * smoothstep(.75, .97, absf(along))
	_reach(_limbs[2], left, hands[0].transform * HandModel.WRIST, elbow, SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
	_reach(_limbs[3], right, hands[1].transform * HandModel.WRIST, other, SoldierBody.UPPER_ARM, SoldierBody.FOREARM)

	_place_body()


func _place_body() -> void:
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
