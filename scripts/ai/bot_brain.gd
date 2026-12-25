class_name BotBrain
extends RefCounted
## Plays one soldier by producing PlayerCommands, just as a person's keyboard does.
## It only knows what it can see or hear.

const VIEW_RANGE := 75.0
const VIEW_COS := 0.34  ## about 70 degrees either side

var me: Soldier
var game: Match
var skill := 0.5  ## 0 easy .. 1 hard

var _yaw := 0.0
var _pitch := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _think := 0.0
var _target: Soldier
var _visible := false
var _seen_for := 0.0
var _lost_for := 99.0
var _last_known := Vector3.ZERO
var _error := Vector2.ZERO
var _error_time := 0.0
var _burst := 0.0
var _pause := 0.0
var _strafe := 0.0
var _strafe_time := 0.0
var _crouch := false
var _stuck := 0.0
var _slot := 0
var _beat := 0.0
var _throwing := 0.0  ## time left lining up a grenade
var _considered := true  ## already decided about a grenade for this lost target
var _rng := RandomNumberGenerator.new()


func _init(p_me: Soldier, p_match: Match, p_skill: float) -> void:
	me = p_me
	game = p_match
	skill = p_skill
	_rng.randomize()
	_think = _rng.randf() * 0.15
	me.kicked.connect(func(up: float, side: float) -> void:
		_pitch += up * 0.6
		_yaw += side * 0.6)


func reset() -> void:
	_yaw = me.state.yaw
	_pitch = 0.0
	_path.clear()
	_target = null
	_visible = false
	_lost_for = 99.0
	_repath = 0.0
	_slot = 0
	_throwing = 0.0
	_considered = true


## The match tells bots about gunfire they could hear.
func hear(at: Vector3, from_team: int, reach := WeaponStats.HEARD_FROM) -> void:
	if from_team == me.state.team or _visible or me.global_position.distance_to(at) > reach:
		return
	_last_known = at
	_lost_for = 0.0
	_repath = minf(_repath, 0.3)


func hurt_from(at: Vector3) -> void:
	if not _visible:
		_last_known = at
		_lost_for = 0.0


func command(delta: float) -> PlayerCommand:
	_think -= delta
	if _think <= 0.0:
		_think = 0.15
		_look_for_enemies()
	_seen_for = _seen_for + delta if _visible else 0.0
	_lost_for = 0.0 if _visible else _lost_for + delta
	var c := PlayerCommand.new()
	if _visible:
		_fight(c, delta)
	else:
		_travel(c, delta)
	var low := me.state.ammo < me.weapon.magazine * (.2 if _visible else .6)
	_choose_gun(c, delta, low)
	c.reload = low and _slot == me.state.slot
	_use_grenade(c, delta)
	_flee_grenades(c)
	c.yaw = _yaw
	c.pitch = _pitch
	return c


## Draws the pistol when the rifle runs low in a close fight.
func _choose_gun(c: PlayerCommand, delta: float, low: bool) -> void:
	var st := me.state
	if _slot == 0 and _visible and st.slot == 0 and low and st.stowed_ammo > 0 and me.global_position.distance_to(_target.global_position) < 18.0:
		_slot = 1
	elif _slot == 1 and ((not _visible and _lost_for > 1.5) or (st.slot == 1 and st.ammo == 0)):
		_slot = 0
	c.slot = _slot
	_beat += delta
	if me.weapon.fire_mode != "auto":  # one click per shot
		c.fire = c.fire and fmod(_beat, .26) < .1


## Sometimes sends a grenade after an enemy who has just gone behind cover.
func _use_grenade(c: PlayerCommand, delta: float) -> void:
	if _visible:
		_considered = false
		_throwing = 0.0
		return
	if not _considered and _lost_for > .8:
		_considered = true
		var d := me.global_position.distance_to(_last_known)
		if me.state.grenades > 0 and d > 10.0 and d < 24.0 and _rng.randf() < lerpf(.25, .6, skill) and _clear_throw(d):
			_throwing = .7
	if _throwing <= 0.0:
		return
	_throwing -= delta
	c.grenade = _throwing > 0.0
	c.move = Vector2.ZERO
	c.sprint = false
	var to := _last_known - me.eye()
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), minf(1.0, 9.0 * delta))
	_pitch = lerpf(_pitch, _throw_angle(Vector2(to.x, to.z).length()) - Soldier.THROW_LOFT, minf(1.0, 9.0 * delta))
	c.yaw = _yaw
	c.pitch = _pitch


## Angle above level that lands a throw short of `distance`, leaving room to roll.
func _throw_angle(distance: float) -> float:
	var v2 := pow(Armory.equipment("frag").throw_mps, 2)
	var g := Grenade.GRAVITY
	var d := maxf(distance - 4.0, 3.0)
	var drop := me.eye_height()
	return atan((v2 - sqrt(maxf(0.0, v2 * v2 - g * (g * d * d - 2 * drop * v2)))) / (g * d))


func _clear_throw(distance: float) -> bool:
	var to := _last_known - me.eye()
	var dir := Vector3(to.x, 0, to.z).normalized() + Vector3.UP * tan(_throw_angle(distance))
	var q := PhysicsRayQueryParameters3D.create(me.eye(), me.eye() + dir * 6.0, Soldier.LAYER_WORLD)
	return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Runs from a grenade that could hurt it.
func _flee_grenades(c: PlayerCommand) -> void:
	for g in game.grenades:
		if g.thrower.state.team == me.state.team and g.thrower != me:
			continue
		var away := me.global_position - g.global_position
		away.y = 0
		if away.length() < 6.5 and g.fuse < lerpf(1.8, 3.0, skill):
			var local := Basis(Vector3.UP, _yaw).inverse() * away.normalized()
			c.move = Vector2(local.x, -local.z)
			c.crouch = false
			return


func _look_for_enemies() -> void:
	var best: Soldier = null
	var best_d := VIEW_RANGE
	var facing := -me.view_basis().z
	for s in game.soldiers:
		if s.state.team == me.state.team or not s.state.alive:
			continue
		var to := s.eye() - me.eye()
		var d := to.length()
		# Glint off a big scope draws the eye even from the side.
		var glint := d > s.weapon.glint_beyond and s.state.aim_amount > 0.5
		if d > best_d or (d > 4.0 and s != _target and facing.dot(to / d) < (0.0 if glint else VIEW_COS)):
			continue
		if can_see(s):
			best = s
			best_d = d
	if best != _target and best:
		_seen_for = 0.0
	if best:
		_target = best
		_last_known = best.global_position
	_visible = best != null


func can_see(s: Soldier) -> bool:
	var space := me.get_world_3d().direct_space_state
	for h: float in [s.eye_height(), s.height() * 0.55]:
		var q := PhysicsRayQueryParameters3D.create(me.eye(), s.global_position + Vector3.UP * h, Soldier.LAYER_WORLD)
		if space.intersect_ray(q).is_empty():
			return true
	return false


func _fight(c: PlayerCommand, delta: float) -> void:
	var aim_at := _target.global_position + Vector3.UP * _target.height() * 0.68
	var dist := me.eye().distance_to(aim_at)
	_error_time -= delta
	if _error_time <= 0.0:
		_error_time = _rng.randf_range(0.25, 0.5)
		# Aim starts loose and tightens the longer the target stays in view.
		var loose := lerpf(3.4, 1.7, skill) * lerpf(1.0, 0.5, clampf(_seen_for / 2.0, 0.0, 1.0))
		loose += clampf(_target.velocity.length() * 0.12, 0.0, 0.9)
		_error = Vector2(_rng.randfn(), _rng.randfn() * 0.7) * deg_to_rad(loose)
	_turn_to(aim_at, delta, _error)

	c.aim = dist > 7.0
	var reaction := lerpf(0.65, 0.3, skill)
	var off := _angle_off(aim_at)
	if _pause > 0.0:
		_pause -= delta
	elif _seen_for > reaction and off < 0.12 + 0.6 / maxf(dist, 1.0):
		c.fire = true
		_burst -= delta
		if _burst <= 0.0:
			_burst = _rng.randf_range(0.2, 0.5)
			_pause = _rng.randf_range(0.25, 0.7) * lerpf(1.4, 0.8, skill)

	if dist < 1.9 and _seen_for > reaction:
		c.melee = true

	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(0.5, 1.4)
		_strafe = [-1.0, 0.0, 1.0][_rng.randi() % 3]
		_crouch = dist > 12.0 and _rng.randf() < 0.3
	c.crouch = _crouch
	c.move = Vector2(_strafe, 0.6 if dist > 30.0 else (-0.5 if dist < 5.0 else 0.0))
	_path.clear()


func _travel(c: PlayerCommand, delta: float) -> void:
	_repath -= delta
	if _path_i >= _path.size() or _repath <= 0.0:
		_choose_destination()
	if _path_i >= _path.size():
		return
	var here := me.global_position
	while _path_i < _path.size() and Vector2(_path[_path_i].x - here.x, _path[_path_i].z - here.z).length() < 0.45:
		_path_i += 1
	if _path_i >= _path.size():
		return
	var to := _path[_path_i] - here
	to.y = 0
	var dir := to.normalized()
	var hunting := _lost_for < 6.0
	if hunting and here.distance_to(_last_known) < 25.0 and _lost_for < 2.0:
		_turn_to(_last_known + Vector3.UP * 1.3, delta)
	else:
		_turn_to(me.eye() + dir * 4.0, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * dir
	c.move = Vector2(local.x, -local.z)
	c.sprint = not hunting and here.distance_to(_path[_path.size() - 1]) > 9.0 and local.z < -0.9

	# If something is in the way, hop once, then try another route.
	if Vector2(me.velocity.x, me.velocity.z).length() < 0.6:
		_stuck += delta
		if _stuck > 0.5:
			c.jump = true
		if _stuck > 1.2:
			_path.clear()
			_stuck = 0.0
	else:
		_stuck = 0.0


func _choose_destination() -> void:
	_repath = _rng.randf_range(6.0, 12.0)
	var goal: Vector3
	if _lost_for < 6.0:
		goal = _last_known
	else:
		var points := game.level.patrol_points
		goal = points[_rng.randi() % points.size()]
	var map := me.get_world_3d().navigation_map
	_path = NavigationServer3D.map_get_path(map, me.global_position, goal, true)
	_path_i = 0


func _turn_to(point: Vector3, delta: float, error := Vector2.ZERO) -> void:
	var to := point - me.eye()
	var want_yaw := atan2(-to.x, -to.z) + error.x
	var want_pitch := atan2(to.y, Vector2(to.x, to.z).length()) + error.y
	var rate := lerpf(5.0, 9.0, skill)
	var dy := wrapf(want_yaw - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + clampf(dy * minf(1.0, rate * 1.6 * delta), -rate * delta, rate * delta), -PI, PI)
	_pitch = clampf(lerpf(_pitch, want_pitch, minf(1.0, rate * delta)), -1.3, 1.3)


func _angle_off(point: Vector3) -> float:
	return (-Basis.from_euler(Vector3(_pitch, _yaw, 0)).z).angle_to(point - me.eye())
