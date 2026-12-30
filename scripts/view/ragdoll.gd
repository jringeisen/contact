class_name Ragdoll
extends Node3D
## A body that has just died: thirteen weights joined where a person bends, no further than
## a person bends. Someone shot on their feet or lying still first staggers and drops as in a recording (Motions),
## where there is one, and goes limp on the way down. Otherwise the muscles hold for a moment; then the knees go
## and it falls the way it was moving and was pushed. Only for show: it touches the level and other fallen
## bodies, never anyone alive, and each computer works out its own.

const LAYER := 16
const PUSHER := 32  ## what a car pushes bodies with, see CarView

## Part -> [mass in kg, shape, its size, its middle, its turn], in the terms of SoldierBody.
const PARTS := {
	"pelvis": [12.0, "box", Vector3(.30, .19, .20), Vector3(0, -.03, .005)],
	"torso": [27.0, "box", Vector3(.33, .40, .35), Vector3(0, .24, .035)],
	"head": [6.0, "ball", .125, Vector3(0, .15, 0)],
	"thigh": [8.5, "rod", Vector2(.078, .40), Vector3(0, -.21, 0)],
	"shin": [4.0, "rod", Vector2(.062, .34), Vector3(0, -.17, 0)],
	"foot": [1.5, "box", Vector3(.10, .09, .27), Vector3(0, .05, -.03)],
	"upper_arm": [2.6, "rod", Vector2(.052, .30), Vector3(0, -.15, 0)],
	"forearm": [2.2, "rod", Vector2(.045, .34), Vector3(0, -.17, 0)],
}
const LIMP := {"shot": .30, "head": .04, "melee": .22, "grenade": .06, "car": .03}  ## seconds the legs still hold

const STAGGER_RATE := 2.0  ## how fast a recording is shown until they drop, so that nobody dead stands about
const DROP_RATE := 1.25  ## and from then on
const TOO_FAST := 3.0  ## m/s; someone running is thrown forward instead

var bodies := {}  ## part, with _l or _r -> RigidBody3D
var time := 0.0
var put_away := false  ## taken off the level, to spare the computer; there is nothing left to show
var own := false  ## the player's own, which is never put away
var bumped := 0.0  ## seconds until a car is felt to drive over it again
var acting := ""  ## the recording that moves it, until it goes limp

var _at := 0.0  ## seconds into that
var _stand := Transform3D.IDENTITY  ## where they stood
var _stood := false
var _crouched := false
var _lay := false
var _drift := Vector3.ZERO  ## how fast they still go
var _began := {}  ## part -> where it was at death
var _speeds := {}  ## part -> [speed, spin] in the recording
var _push := Vector3.ZERO
var _limp_at := 0.0  ## `time` when it went limp
var _links := []  ## [parent, child, how they were turned at death, how they fold, strength]
var _joints: Array[RID] = []
var _legs_hold := .3
var _slack := 1.0  ## how much the muscles still do
var _way := Vector3.ZERO  ## which way it goes over, if it ends up sitting
var _second_knee := randf_range(.04, .22)  ## how much later the other does
var _side := 0.0  ## and to which side of itself
var _first_knee := 0  ## the leg that gives way first

static var lying: Array[Ragdoll] = []  ## every one there is, the oldest first


## `from` is where each part of the body is, `speed` how fast it was going.
func start(from: Dictionary, speed: Vector3) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	top_level = true
	global_transform = Transform3D.IDENTITY
	_first_knee = randi() % 2
	lying.append(self)
	for part: String in from:
		var spec: Array = PARTS[part.trim_suffix("_l").trim_suffix("_r")]
		var b := RigidBody3D.new()
		var c := CollisionShape3D.new()
		c.position = spec[3]
		match spec[1]:
			"box":
				c.shape = BoxShape3D.new()
				c.shape.size = spec[2]
			"ball":
				c.shape = SphereShape3D.new()
				c.shape.radius = spec[2]
			"rod":
				c.shape = CapsuleShape3D.new()
				c.shape.radius = spec[2].x
				c.shape.height = spec[2].y + spec[2].x
		b.add_child(c)
		b.mass = spec[0]
		_set_up(b)
		add_child(b)
		b.global_transform = (from[part] as Transform3D).orthonormalized()
		b.reset_physics_interpolation()
		b.linear_velocity = speed
		bodies[part] = b
	if from.torso.basis.orthonormalized().y.y < .5 and from.torso.origin.y - from.foot_l.origin.y < .5:
		_slack = .25  # lying down already, so there is nothing to fold up
	var side_of := {"_l": -1.0, "_r": 1.0}
	_ball("pelvis", "torso", Vector3(0, .08, 0), _turn(-.25), 27, 18, _turn(-.20), .5)
	_ball("torso", "head", SoldierBody.NECK, _turn(0), 42, 45, _turn(-.35), .35)
	for s: String in side_of:
		var out := Vector3(side_of[s], 1, 1)
		_ball("pelvis", "thigh" + s, SoldierBody.HIP * out, _turn(.75) * Basis(Vector3.BACK, .15 * out.x), 52, 22, _turn(.55), 1.0)
		_hinge("thigh" + s, "shin" + s, Vector3(0, -SoldierBody.THIGH, 0), 2.4, 1.75)
		_ball("shin" + s, "foot" + s, Vector3(0, -SoldierBody.SHIN, 0), _turn(-.25), 30, 15, _turn(-.35), .4, SoldierBody.ANKLE)
		_ball("torso", "upper_arm" + s, SoldierBody.SHOULDER * out, SoldierBody.along(Vector3.ZERO, Vector3(.55 * out.x, -.65, -.35), Vector3(.3 * out.x, -.2, 1)).basis, 78, 65, Basis.IDENTITY, 0.0)
		_hinge("upper_arm" + s, "forearm" + s, Vector3(0, -SoldierBody.UPPER_ARM, 0), 2.35, .5)
	# Parts that already overlap where they meet must not push each other away.
	for pair: Array in [["thigh_l", "thigh_r"], ["torso", "thigh_l"], ["torso", "thigh_r"], ["upper_arm_l", "head"], ["upper_arm_r", "head"],
			["pelvis", "shin_l"], ["pelvis", "shin_r"], ["forearm_l", "forearm_r"], ["forearm_l", "torso"], ["forearm_r", "torso"], ["forearm_l", "head"], ["forearm_r", "head"]]:
		bodies[pair[0]].add_collision_exception_with(bodies[pair[1]])


## They were on their feet, or lying down with their eye above there, when they died: there may be a recording.
func stood(there: Transform3D, crouched: bool, lay := false) -> void:
	_lay = lay
	_stood = true
	_stand = there
	_crouched = crouched


static func _set_up(b: RigidBody3D) -> void:
	b.collision_layer = LAYER
	b.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS | LAYER | PUSHER
	b.continuous_cd = true
	b.linear_damp = .1
	b.angular_damp = .9
	b.gravity_scale = 1.35  # people here fall faster than in life too, see "gravity" in the tuning
	var m := PhysicsMaterial.new()
	m.friction = .85
	m.bounce = 0.0
	b.physics_material_override = m


## Bent forward (a leg) or back (a spine) by this much, in radians.
static func _turn(by: float) -> Basis:
	return Basis(Vector3.RIGHT, by)


## A joint that swings `swing` degrees any way from `rest` and twists by `twist`.
func _ball(a: String, b: String, at: Vector3, rest: Basis, swing: float, twist: float, fold: Basis, strength: float, own := Vector3.ZERO) -> void:
	var down := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)  # x along the limb
	var j := PhysicsServer3D.joint_create()
	PhysicsServer3D.joint_make_cone_twist(j, bodies[a].get_rid(), Transform3D(rest * down, at), bodies[b].get_rid(), Transform3D(down, own))
	PhysicsServer3D.cone_twist_joint_set_param(j, PhysicsServer3D.CONE_TWIST_JOINT_SWING_SPAN, deg_to_rad(swing))
	PhysicsServer3D.cone_twist_joint_set_param(j, PhysicsServer3D.CONE_TWIST_JOINT_TWIST_SPAN, deg_to_rad(twist))
	_link(j, a, b, fold, strength)


## A knee or an elbow: straight, or bent up to `most` radians one way.
func _hinge(a: String, b: String, at: Vector3, most: float, fold: float) -> void:
	var across := Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)  # z along the axis
	var j := PhysicsServer3D.joint_create()
	PhysicsServer3D.joint_make_hinge(j, bodies[a].get_rid(), Transform3D(across, at), bodies[b].get_rid(), Transform3D(across, Vector3.ZERO))
	PhysicsServer3D.hinge_joint_set_flag(j, PhysicsServer3D.HINGE_JOINT_FLAG_USE_LIMIT, true)
	PhysicsServer3D.hinge_joint_set_param(j, PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, .02)  # counted the other way round from Basis
	PhysicsServer3D.hinge_joint_set_param(j, PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, most)
	_link(j, a, b, _turn(-fold), 1.0)


func _link(j: RID, a: String, b: String, fold: Basis, strength: float) -> void:
	PhysicsServer3D.joint_disable_collisions_between_bodies(j, true)
	_joints.append(j)
	var now: Basis = bodies[a].basis.inverse() * bodies[b].basis
	_links.append([bodies[a], bodies[b], now.get_rotation_quaternion(), fold.get_rotation_quaternion(), strength * randf_range(.6, 1.1), b])


## What killed them, as blow() tells it. `push` is a change of speed in m/s, for whatever was hit.
func hit(push: Vector3, how: String, blast: Vector3) -> void:
	_way = Vector3(push.x, 0, push.z).normalized()
	if _act(push, how):
		return
	_legs_hold = LIMP[how] * randf_range(.7, 1.4)
	match how:
		"grenade":  # thrown bodily, whatever was nearest the most, so that it turns over in the air
			_slack = minf(_slack, .3)
			for part: String in bodies:
				var b: RigidBody3D = bodies[part]
				var away := b.global_position - blast
				var near := clampf(1.5 / maxf(away.length(), .6), .55, 1.8)
				b.linear_velocity += (push + away.normalized() * push.length() * .35) * near
			var turn := Vector3.UP.cross(_way) * randf_range(2.8, 4.8) * (1.0 if randf() < .6 else -1.0) + Vector3(randf_range(-1, 1), randf_range(-2.5, 2.5), randf_range(-1, 1))
			var middle: Vector3 = bodies.pelvis.global_position
			for part: String in bodies:
				bodies[part].linear_velocity += turn.cross(bodies[part].global_position - middle)
				bodies[part].angular_velocity += turn
		"car":  # what the hood and the bumper meet takes on the speed of the car, and the rest is dragged after it
			var t := Tuning.crash()
			_slack = minf(_slack, .25)
			var full := push * t.body_push
			var rise := clampf(push.length() * t.body_lift, 0.0, 4.5)
			for part: String in bodies:
				var b: RigidBody3D = bodies[part]
				var above := b.global_position.y - blast.y
				var share := lerpf(1.0, .45, smoothstep(.15, .85, above))
				b.linear_velocity = b.linear_velocity.lerp(full, share) + Vector3.UP * rise * lerpf(1.0, .55, share)
			var over := Vector3.UP.cross(_way) * -clampf(push.length() * .22, 0.0, 4.0)  # the head goes back over the hood
			for part: String in bodies:
				bodies[part].angular_velocity += over + Vector3(0, randf_range(-2, 2), 0)
			# Struck at one point, so that whoever is met by a corner is spun aside.
			bodies.pelvis.apply_impulse(push * bodies.pelvis.mass * .15, (blast - bodies.pelvis.global_position).limit_length(.35))
		"head":
			bodies.head.linear_velocity += push * 1.5
			bodies.torso.linear_velocity += push * .35
		_:
			# Off the middle, so that it turns the shoulders too.
			var across := Vector3.UP.cross(push.normalized()) * randf_range(-.14, .14)
			bodies.torso.apply_impulse(push * bodies.torso.mass, bodies.torso.basis * Vector3(0, randf_range(.22, .38), 0) + across)
			bodies.pelvis.linear_velocity += push * .3


## Whether there is a recording to show for this. The body then follows it, and only touches things again
## once limp.
func _act(push: Vector3, how: String) -> bool:
	var speed: Vector3 = bodies.torso.linear_velocity
	if not _stood or time > .1 or how in ["grenade", "car"] or _way == Vector3.ZERO or speed.length() > TOO_FAST or not Motions.on():
		return false
	acting = Motions.death(_stand.basis.inverse() * push, how == "head", _crouched, _lay)
	if acting == "":
		return false
	_drift = speed * Vector3(1, 0, 1)
	_push = push
	for part: String in bodies:
		var b: RigidBody3D = bodies[part]
		_began[part] = _stand.affine_inverse() * b.global_transform
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
	return true


func _follow(delta: float) -> void:
	var falls: Array = Motions.FALLS[acting]
	_at += delta * (STAGGER_RATE if _at < falls[0] else DROP_RATE)
	_stand.origin += _drift * delta
	_drift *= exp(-delta * 5)
	var share := smoothstep(0, .30, _at)
	var pose := Motions.body(acting, _at)
	var to := {}
	for part: String in pose:
		to[part] = _stand * (_began[part] as Transform3D).interpolate_with(pose[part], share)
	if _at >= falls[1] or _blocked(to):
		_go_limp()
		return
	for part: String in to:
		var b: RigidBody3D = bodies[part]
		var turn: Quaternion = (to[part].basis.orthonormalized() * b.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
		if turn.w < 0.0:
			turn = -turn
		_speeds[part] = [(to[part].origin - b.global_position) / delta, turn.get_axis() * turn.get_angle() / delta if turn.get_angle() > .001 else Vector3.ZERO]
		b.global_transform = to[part]


## Whether something is in the way of that, or the floor ends or rises there.
func _blocked(to: Dictionary) -> bool:
	var space := get_world_3d().direct_space_state
	var solid := Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
	for spot: Array in [["pelvis", Vector3.ZERO, .16], ["torso", Vector3(0, .3, 0), .20], ["head", Vector3(0, .15, 0), .16]]:
		var from: Vector3 = bodies[spot[0]].global_transform * spot[1]
		var way: Vector3 = to[spot[0]] * spot[1] - from
		if way.length() > .0005 and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way + way.normalized() * spot[2], solid)):
			return true
	var hips: Vector3 = to.pelvis.origin
	var floor_at := space.intersect_ray(PhysicsRayQueryParameters3D.create(hips, Vector3(hips.x, _stand.origin.y - .25, hips.z), solid))
	return not floor_at or floor_at.position.y > _stand.origin.y + .15


## From here on it is weights and joints, going on as fast as the recording did.
func _go_limp() -> void:
	acting = ""
	_limp_at = time
	_legs_hold = .05
	_second_knee = 0.0
	_slack = minf(_slack, .5)
	for part: String in bodies:
		var b: RigidBody3D = bodies[part]
		b.freeze = false
		if _speeds.has(part):
			b.linear_velocity = (_speeds[part][0] as Vector3).limit_length(6)
			b.angular_velocity = (_speeds[part][1] as Vector3).limit_length(12)
	bodies.torso.linear_velocity += _push * .25
	for l: Array in _links:
		l[2] = ((l[0] as RigidBody3D).basis.inverse() * (l[1] as RigidBody3D).basis).get_rotation_quaternion()


## Takes the oldest bodies away when there are too many, or after some time: at once if nobody is looking.
func _tidy() -> void:
	var t := Tuning.crash()
	var after := 0
	for r in lying:
		after += int(not r.own)
	var late := time - t.body_time
	if lying.find(self) < after - int(t.most_bodies):
		late = maxf(late, time - 4.0)
	if late <= 0.0:
		return
	var eye := get_viewport().get_camera_3d()
	var to: Vector3 = bodies.pelvis.global_position - eye.global_position if eye else Vector3.INF
	if late > 10.0 or eye == null or to.length() > 60.0 or to.normalized().dot(-eye.global_basis.z) < .3:
		put_away = true
		lying.erase(self)
		set_physics_process(false)
		for c in get_children():
			if c is RigidBody3D:
				c.freeze = true
				c.collision_layer = 0
				c.collision_mask = 0


func _physics_process(delta: float) -> void:
	time += delta
	bumped -= delta
	if not own and Engine.get_physics_frames() % 30 == 0:
		_tidy()
		if put_away:
			return
	if acting:
		_follow(delta)
		return
	var limp := time - _limp_at
	if limp > 2.4:
		return
	# Nobody dead stays sitting or kneeling: a chest still held up goes over to the side it leans.
	var torso: RigidBody3D = bodies.torso
	var chest := chest_height()
	if limp > .55 and chest > .36 and chest < 1.0:
		var right := (bodies.pelvis as RigidBody3D).basis.x.slide(Vector3.UP).normalized()
		if _side == 0.0:
			_side = 1.0 if torso.basis.y.dot(right) + torso.linear_velocity.dot(right) > 0.0 else -1.0
		var over := (right * _side + _way * .5) * 9.0 * delta
		torso.linear_velocity += over
		bodies.head.linear_velocity += over
	for l: Array in _links:
		var a: RigidBody3D = l[0]
		var b: RigidBody3D = l[1]
		var part: String = l[5]
		var leg := part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot")
		var hold := _legs_hold if leg else _legs_hold * .8
		if leg and part.ends_with("_l") != (_first_knee == 0):
			hold += _second_knee
		var gone := smoothstep(hold * .6, hold + .1, limp)
		# First the pose they died in, then folding up, then nothing.
		var pull: float = lerpf(1.0, .55 * l[4], gone) * _slack * (1 - smoothstep(hold + .25, hold + .75, limp))
		if pull < .01:
			continue
		var want: Quaternion = (l[2] as Quaternion).slerp(l[3], gone if l[4] > 0.0 else 0.0)
		var off: Quaternion = a.basis.get_rotation_quaternion() * want * b.basis.get_rotation_quaternion().inverse()
		if off.w < 0.0:
			off = -off
		var turn := off.get_axis() * off.get_angle() if off.get_angle() > .001 else Vector3.ZERO
		var speed := (turn * 9.0).limit_length(9.0)
		var change := (speed + a.angular_velocity - b.angular_velocity) * pull * .35
		# Shared by weight, so that a shin does not swing the chest about.
		var share := b.mass / (a.mass + b.mass)
		b.angular_velocity += change * (1 - share)
		a.angular_velocity -= change * share


## How high the chest is above the lower foot.
func chest_height() -> float:
	return (bodies.torso.transform * Vector3(0, .3, 0)).y - minf(bodies.foot_l.position.y, bodies.foot_r.position.y)


## Where a part is on this picture, between two ticks.
func at(part: String) -> Transform3D:
	return (bodies[part] as RigidBody3D).get_global_transform_interpolated()


## Lets go of something carried, such as the gun. `size` and `middle` are its box in its own space.
func drop(what: Node3D, size: Vector3, middle: Vector3) -> RigidBody3D:
	var b := RigidBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	c.position = middle
	b.add_child(c)
	b.mass = 3.5
	_set_up(b)
	b.collision_layer = 0
	b.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
	add_child(b)
	# A barrel held through a wall must not fall on the far side of it.
	var from := what.global_transform.orthonormalized()
	var heart: Vector3 = bodies.torso.global_transform * Vector3(0, .25, 0)
	var tip := from * (middle + Vector3(0, 0, -size.z / 2))
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(heart, tip, Soldier.LAYER_WORLD))
	if wall:
		from.origin += (wall.position - tip) + wall.normal * .06
	b.global_transform = from
	b.reset_physics_interpolation()
	b.linear_velocity = bodies.torso.linear_velocity * .8 + Vector3(randf_range(-.4, .4), .3, randf_range(-.4, .4))
	b.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	return b


## How a death pushes the body: what hit() takes.
static func blow(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> Array:
	var chest := victim.global_position + Vector3.UP * victim.height() * .65
	if how in ["grenade", "rocket", "airstrike", "barrage", "mine"]:
		var blast: Vector3 = victim.game.last_blast
		var away := chest - blast
		if away.length() > 12.0:
			away = Vector3.UP
		var strength := remap(clampf(away.length(), 1.0, 7.0), 1.0, 7.0, 4.6, 1.8)
		return [(away.normalized() + Vector3.UP * .2).normalized() * strength, "grenade", blast]
	var train: Train = victim.game.level.train
	if how == "train" and train:
		var ahead := train.way_at(victim.game.now())
		return [(ahead + Vector3.UP * .25 + Vector3.RIGHT * signf(victim.global_position.x - train.x) * .35).normalized() * 6.5, "grenade", chest - ahead]
	var ram: Impact = victim.game.last_ram
	if how == "car" and ram and ram.victim == victim.state.id:
		if ram.normal.y > .9:  # under the wheels: dragged along a little, and left behind
			return [ram.velocity.limit_length(12.0) * .22, "car", ram.at]
		# Off to the side they were struck on: onto the hood from its middle, away from it at a corner.
		var side := ram.velocity.cross(Vector3.UP).normalized() * clampf(ram.local.x / Car.HALF.x, -1, 1)
		var push_ := ram.velocity if ram.zone in [Impact.Zone.FRONT, Impact.Zone.REAR] else -ram.normal * ram.into
		return [push_ + side * push_.length() * .28 * float(ram.zone == Impact.Zone.FRONT), "car", ram.at]
	var push := chest - killer.eye()
	push.y *= .4
	push = push.normalized() if killer != victim and push.length() > .1 else Vector3.ZERO
	if how == "melee":
		return [push * 2.6, "melee", Vector3.ZERO]
	return [push * 1.7 * clampf(sqrt(killer.weapon.recoil_up / .42), .8, 1.9), "head" if headshot else "shot", Vector3.ZERO]


## Where the parts are of someone standing or crouching, for the player's own body, which has no model.
## With `lay`, from under the head to the boots, it is someone lying down.
static func standing(feet: Vector3, yaw: float, crouch: float, lay := Vector3.ZERO) -> Dictionary:
	var lies := lay != Vector3.ZERO
	if lies:
		yaw = atan2(lay.x, lay.z)
	var here := Transform3D(Basis(Vector3.UP, yaw), feet)
	var pelvis := Transform3D(Basis.IDENTITY, Vector3(0, lerpf(SoldierBody.HIP_Y, .50, crouch), 0))
	var torso := pelvis * Transform3D(Basis(Vector3.RIGHT, -.10 - crouch * .28), Vector3(0, .08, 0))
	var out := {"pelvis": pelvis, "torso": torso, "head": torso * Transform3D(Basis(Vector3.RIGHT, .10 + crouch * .28), SoldierBody.NECK)}
	if lies:
		var flat := SoldierView.lain(lay.y)
		pelvis = flat[0]
		torso = Transform3D(flat[1], pelvis * Vector3(0, .08, 0))
		out = {"pelvis": pelvis, "torso": torso, "head": Transform3D(Basis.IDENTITY, torso * SoldierBody.NECK)}
	for i in 2:
		var s: String = "_l" if i == 0 else "_r"
		var side := Vector3(-1 if i == 0 else 1, 1, 1)
		var foot := Vector3(.12, 0, .08 * side.x) * side
		var leg := SoldierBody.reach(pelvis * (SoldierBody.HIP * side), foot + SoldierBody.ANKLE, Vector3.FORWARD, SoldierBody.THIGH, SoldierBody.SHIN)
		var turned := Basis.IDENTITY
		if lies:
			var flat := SoldierView.lain_leg(side.x, lay.y)
			turned = flat[1]
			leg = SoldierBody.reach(pelvis * (SoldierBody.HIP * side), flat[0], flat[2], SoldierBody.THIGH, SoldierBody.SHIN)
		out["thigh" + s] = leg[0]
		out["shin" + s] = leg[1]
		out["foot" + s] = Transform3D(turned, leg[1] * Vector3(0, -SoldierBody.SHIN, 0) - turned * SoldierBody.ANKLE)
		var arm := SoldierBody.reach(torso * (SoldierBody.SHOULDER * side), Vector3(.05 * side.x, .24, -.25) if lies else torso * (Vector3(.05, .32, -.36) * side), Vector3(side.x, .1, .1) if lies else Vector3(.6 * side.x, -1, .1), SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
		out["upper_arm" + s] = arm[0]
		out["forearm" + s] = arm[1]
	for part: String in out:
		out[part] = here * out[part]
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		lying.erase(self)
		for j in _joints:
			PhysicsServer3D.free_rid(j)
