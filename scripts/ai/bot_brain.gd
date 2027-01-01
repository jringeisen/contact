class_name BotBrain
extends RefCounted
## Plays one soldier by producing PlayerCommands, just as a person's keyboard does.
## It only knows what it can see or hear.

const VIEW_RANGE := 75.0
const VIEW_COS := 0.34  ## about 70 degrees either side
const PERCHED_LONGER := 3.0  ## how much more time a marksman spends in one place
const SEES_AGAIN := .5  ## seconds of a flash still to wear off when it can make people out again

var me: Soldier
var game: Match
var skill := 0.5  ## 0 easy .. 1 hard
var view_range := VIEW_RANGE
## What an operation's enemy does differently, see Responses: "flank" is how often it goes round, "closes_to" how near it
## wants to be, "perched" keeps it on high places, "suppress" is how long it goes on firing where someone just was,
## and "downs_air" has it fire rockets at helicopters.
var orders := {}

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
var _lane := 0  ## -1 north, 0 middle, 1 south: where it looks for enemies in this life
var _reaction := 0.5  ## for the enemy now in sight
var _survey: LevelSurvey
var _cover: LevelSurvey.Spot  ## going to it, or behind it
var _cover_time := 0.0
var _exposed := 0.0
var _cover_wait := 0.0  ## until looking for cover again
var _way: LevelSurvey.Way  ## being climbed, vaulted or dropped from
var _way_time := 0.0
var _flank := Vector3.INF  ## where to go round to first
var _flank_considered := true
var _trick := 0.0  ## until the next chance to slide, wall run or thrust
var _hold_jump := 0.0
var _lookout := Vector3.INF  ## a high place it is going up to, or watching from
var _ride_to: Vector3  ## the far end of a ride it wants to take
var _ride_until := 0.0  ## and the tick at which it gives that up
var _watch := 0.0  ## time left up there
var _gaze := Vector3.ZERO
var _storm_considered := true  ## already decided whether to go up after an enemy on a high place
var _storming := false
var _reward_wait := 0.0
var _post: ControlPoint  ## the point it is going to, or standing on
var _press := false  ## keeps going there while shooting at the enemy now in sight
var _smoked := 0.0  ## time left firing into smoke that an enemy has just gone behind
var _pinning := 0.0  ## time left firing at where an enemy went out of sight
var _bird: Support  ## a helicopter it means to bring down
var _bird_seen := 0.0  ## for how long it has had that in view
var _bird_look := 0.0
var _throw_at := Vector3.ZERO
var _throw_smoke := false
var _guard := 0.0  ## time it stays on one that is already safe
var _lure: Devices.Decoy  ## taken for an enemy, and being looked for
var _seen_through: Devices.Decoy  ## found to be nobody
var _routes := 0  ## Level.routes when it last chose its way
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
	_lane = _rng.randi_range(-1, 1)
	_cover = null
	_way = null
	_ride_until = 0.0
	_flank = Vector3.INF
	_flank_considered = true
	_hold_jump = 0.0
	_lookout = Vector3.INF
	_watch = 0.0
	_storm_considered = true
	_storming = false
	_post = null
	_smoked = 0.0
	_pinning = 0.0
	_bird = null
	_lure = null


## The match tells bots about gunfire they could hear.
func hear(at: Vector3, from_team: int, reach := WeaponStats.HEARD_FROM) -> void:
	if from_team == me.state.team or _visible or _lure or me.global_position.distance_to(at) > reach * game.level.hush(game.tick):
		return
	_last_known = at
	_lost_for = 0.0
	_repath = minf(_repath, 0.3)


## A decoy fires. It goes to look, past other shots, until it is there, sees someone or is hurt.
func fooled_by(d: Devices.Decoy, reach: float) -> void:
	if d.by.state.team == me.state.team or d == _seen_through or _visible or me.global_position.distance_to(d.at) > reach * game.level.hush(game.tick):
		return
	if _lure != d:
		_lure = d
		_flank = Vector3.INF
		_flank_considered = true
		_repath = minf(_repath, .3)
	_last_known = d.at
	_lost_for = 0.0


func hurt_from(at: Vector3) -> void:
	_lure = null
	if not _visible:
		_last_known = at
		_lost_for = 0.0


func command(delta: float) -> PlayerCommand:
	if _lure and (_visible or game.tick >= _lure.ends or me.global_position.distance_to(_lure.at) < 4.0):
		if not _visible:
			_seen_through = _lure
			_lost_for = 99.0
			_repath = 0.0
		_lure = null
	_think -= delta
	if _think <= 0.0:
		_think = 0.15
		_look_for_enemies()
	_seen_for = _seen_for + delta if _visible else 0.0
	_cover_wait -= delta
	_trick -= delta
	_hold_jump -= delta
	if _routes != game.level.routes and _way == null:  # a door has opened or is about to shut
		_routes = game.level.routes
		if _path_i < _path.size():
			_go_to(_path[-1])
	if _cover == null and _way == null and _cover_wait <= 0.0 and _needs_cover():
		_find_cover()
	_lost_for = 0.0 if _visible else _lost_for + delta
	if orders.has("downs_air") and not me.guns[1].rocket.is_empty():
		_watch_sky(delta)
	var c := PlayerCommand.new()
	if _way:
		_use_way(c, delta)
	elif me.state.blind > SEES_AGAIN:
		_stumble(c, delta)
	elif _cover:
		_hide(c, delta)
	elif _bird:
		_aim_rocket(c, delta)
	elif _pinning > 0.0 and not _visible:
		_pin_down(c, delta)
	elif _smoked > 0.0 and not _visible:
		_fire_into_smoke(c, delta)
	elif _visible and orders.has("closes_to") and me.global_position.distance_to(_target.global_position) > orders.closes_to + 11.0:
		_close_in(c, delta)
	elif _visible and _pressing():
		_press_on(c, delta)
	elif _visible:
		_fight(c, delta)
	else:
		_travel(c, delta)
	var low := me.state.ammo < me.weapon.magazine * (.2 if _visible else .6)
	_choose_gun(c, delta, low)
	c.reload = low and _slot == me.state.slot
	if _way == null and _cover == null and _bird == null and _smoked <= 0.0 and _pinning <= 0.0 and me.state.blind <= SEES_AGAIN:
		_use_grenade(c, delta)
	_flee_grenades(c)
	if game.level.train:
		_mind_train(c)
	c.jump_held = _hold_jump > 0.0
	c.yaw = _yaw
	c.pitch = _pitch
	_use_rewards(c, delta)
	return c


## Blinded: backs away without shooting, turning a little.
func _stumble(c: PlayerCommand, delta: float) -> void:
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(.4, .9)
		_strafe = _rng.randf_range(-1.0, 1.0)
		_crouch = _rng.randf() < .4
	_yaw = wrapf(_yaw + _strafe * .8 * delta, -PI, PI)
	c.move = Vector2(_strafe, -.6)
	c.crouch = _crouch
	_path.clear()


## Shoots for a moment at where someone was when smoke hid them, then mostly gives them up.
func _fire_into_smoke(c: PlayerCommand, delta: float) -> void:
	_smoked -= delta
	_turn_to(_last_known + Vector3.UP * 1.1, delta, _error * 1.5)
	c.aim = true
	c.move = Vector2(_strafe, 0.0)
	c.fire = _angle_off(_last_known + Vector3.UP * 1.1) < .15 and fmod(_beat, .7) < .3
	_path.clear()
	if _smoked <= 0.0 and _rng.randf() < .6:
		_lost_for = 99.0
		_considered = true
		_repath = 0.0


## Goes on firing past the corner someone went behind, so that coming out again there is a bad idea.
func _pin_down(c: PlayerCommand, delta: float) -> void:
	_pinning -= delta
	var at := _last_known + Vector3.UP * 1.1
	_turn_to(at, delta, _error)
	c.aim = true
	c.fire = _angle_off(at) < .1 and fmod(_beat, .9) < .55 and me.state.ammo > me.weapon.magazine * .25
	_path.clear()
	if _pinning <= 0.0:
		_repath = 0.0


## Looks for an enemy helicopter while it still has a rocket. Someone shooting at it comes first.
func _watch_sky(delta: float) -> void:
	_bird_look -= delta
	if _bird and (_bird not in game.supports or _bird.health <= 0.0):
		_bird = null
	if _bird_look <= 0.0:
		_bird_look = .25
		var st := me.state
		var rockets := st.ammo + st.reserve if st.slot == 1 else st.stowed_ammo + st.stowed_reserve
		var near := _visible and me.global_position.distance_to(_target.global_position) < 25.0
		var was := _bird
		_bird = null
		for sup: Support in game.supports:
			if sup.kind != Support.Kind.HELICOPTER or sup.owner.state.team == me.state.team or rockets == 0 or near:
				continue
			var at := sup.place(game.tick)
			var d := me.eye().distance_to(at)
			if d > 12.0 and d < 160.0 and game.clear(me.eye(), at) and not game.smoky(me.eye(), at):
				_bird = sup
		if _bird != was and _bird:
			_bird_seen = 0.0
			_guess_lead()
	if _bird and _bird.age(game.tick) > Support.ARRIVE:
		_bird_seen += delta
	elif _slot == 1 and not me.guns[1].rocket.is_empty():
		_slot = 0


func _guess_lead() -> void:
	_error = Vector2(_rng.randfn(), _rng.randfn()) * deg_to_rad(lerpf(4.5, 2.5, skill))


## Stands still with the launcher up, leads the helicopter and fires once settled. That takes long
## enough for its gunner to see them first.
func _aim_rocket(c: PlayerCommand, delta: float) -> void:
	_slot = 1
	var rule := me.guns[1].rocket
	var eye := me.eye()
	var at := _bird.place(game.tick)
	for i in 3:  # where it will be once the rocket gets there
		var d := eye.distance_to(at)
		var up_to: float = (rule.top_mps - rule.speed_mps) / rule.thrust_mps2
		var gone: float = (rule.speed_mps + rule.top_mps) / 2 * up_to
		at = _bird.place(game.tick + (up_to + maxf(0.0, d - gone) / rule.top_mps) * 60.0)
	_turn_to(at, delta, _error)
	c.aim = true
	c.move = Vector2.ZERO
	c.fire = me.state.slot == 1 and me.state.aim_amount > .95 and _bird_seen > lerpf(6.0, 3.0, skill) and _angle_off(at) < .2 and fmod(_beat, .26) < .1
	if me.state.slot == 1 and me.state.since_shot < delta * 1.5:
		_guess_lead()
	c.reload = me.state.slot == 1 and me.state.ammo == 0
	_path.clear()


## Calls in what it has earned: an airstrike on an enemy in the open, the rest at once.
func _use_rewards(c: PlayerCommand, delta: float) -> void:
	_reward_wait -= delta
	if _reward_wait > 0.0:
		return
	_reward_wait = .5
	var held := me.state.rewards
	for kind: int in [Support.Kind.BARRAGE, Support.Kind.HELICOPTER, Support.Kind.RECON]:
		if held[kind] > 0 and not game.supports.any(func(s: Support) -> bool: return s.kind == kind and s.owner.state.team == me.state.team):
			c.reward = kind + 1
			return
	if held[Support.Kind.AIRSTRIKE] == 0 or not _visible or me.global_position.distance_to(_target.global_position) < 18.0:
		return
	var to := _target.global_position - me.eye()
	var spot := game.strike_spot(me.eye(), to.normalized())
	if spot.distance_to(_target.global_position) < 5.0 and game.open_sky(_target.eye()):
		c.yaw = atan2(-to.x, -to.z)  # a glance at the ground there
		c.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		c.fire = false
		c.reward = Support.Kind.AIRSTRIKE + 1


## Draws the pistol when the rifle runs low in a close fight.
func _choose_gun(c: PlayerCommand, delta: float, low: bool) -> void:
	var st := me.state
	if _slot == 0 and _visible and st.slot == 0 and low and me.guns[1].rocket.is_empty() and st.stowed_ammo > 0 and me.global_position.distance_to(_target.global_position) < 18.0:
		_slot = 1
	elif _slot == 1 and me.guns[1].rocket.is_empty() and ((not _visible and _lost_for > 1.5) or (st.slot == 1 and st.ammo == 0)):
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
	if _throwing <= 0.0 and orders.has("smokes") and me.state.specials > 0:
		_cover_with_smoke()
	if not _considered and _lost_for > .8:
		_considered = true
		var d := me.global_position.distance_to(_last_known)
		if me.state.grenades > 0 and d > 10.0 and d < 24.0 and _rng.randf() < lerpf(.25, .6, skill) and _clear_throw(_last_known):
			_throw_smoke = false
			_throw_at = _last_known
			_throwing = .7
	if _throwing <= 0.0:
		return
	_throwing -= delta
	c.set("special" if _throw_smoke else "grenade", _throwing > 0.0)
	c.move = Vector2.ZERO
	c.sprint = false
	var to := _throw_at - me.eye()
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), minf(1.0, 9.0 * delta))
	_pitch = lerpf(_pitch, _throw_angle(Vector2(to.x, to.z).length()) - Soldier.THROW_LOFT, minf(1.0, 9.0 * delta))
	c.yaw = _yaw
	c.pitch = _pitch


## On its way to a point that is not theirs, it hides the way in first.
func _cover_with_smoke() -> void:
	if _post == null or _post.team == me.state.team and _post.here[1 - me.state.team] == 0:
		return
	var d := me.global_position.distance_to(_post.at)
	if d > 11.0 and d < 23.0 and absf(_post.at.y - me.global_position.y) < 4.0 and not game.smoky(me.eye(), _post.at + Vector3.UP) and _clear_throw(_post.at):
		_throw_smoke = true
		_throw_at = _post.at
		_throwing = .7


## Angle above level that lands a throw short of `distance`, leaving room to roll.
func _throw_angle(distance: float) -> float:
	var v2 := pow(Armory.equipment("frag").throw_mps, 2)
	var g := Grenade.GRAVITY
	var d := maxf(distance - 4.0, 3.0)
	var drop := me.eye_height()
	return atan((v2 - sqrt(maxf(0.0, v2 * v2 - g * (g * d * d - 2 * drop * v2)))) / (g * d))


func _clear_throw(goal: Vector3) -> bool:
	var to := goal - me.eye()
	var dir := Vector3(to.x, 0, to.z).normalized() + Vector3.UP * tan(_throw_angle(me.global_position.distance_to(goal)))
	var q := PhysicsRayQueryParameters3D.create(me.eye(), me.eye() + dir * 6.0, Soldier.LAYER_WORLD)
	return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Runs from a grenade that could hurt it.
func _flee_grenades(c: PlayerCommand) -> void:
	for g in game.grenades:
		if g.kind != "frag" or (g.thrower.state.team == me.state.team and g.thrower != me):
			continue
		var away := me.global_position - g.global_position
		away.y = 0
		if away.length() < 6.5 and g.fuse < lerpf(1.8, 3.0, skill):
			var local := Basis(Vector3.UP, _yaw).inverse() * away.normalized()
			c.move = Vector2(local.x, -local.z)
			c.crouch = false
			return


	for f: Support.Falling in game.falling:
		var away := me.global_position - f.at
		away.y = 0
		if (f.by.state.team != me.state.team or f.by == me) and away.length() < 9.0 and f.lands - game.tick < lerpf(50, 90, skill):
			var local := Basis(Vector3.UP, _yaw).inverse() * away.normalized()
			c.move = Vector2(local.x, -local.z)
			c.crouch = false
			return


## Keeps off the track while a train is coming, and gets off it in time.
func _mind_train(c: PlayerCommand) -> void:
	const CLEAR := 2.05  # metres from the middle of the track
	var train := game.level.train
	var here := me.global_position
	var off := here.x - train.x
	if here.y > Wagons.TOP or absf(off) > 5.0:
		return
	var due := train.due(here.z, game.tick)
	if due > 3.2:
		return
	var turn := Basis(Vector3.UP, _yaw)
	if absf(off) < CLEAR:
		if due > 2.4:
			return
		var out := signf(me.velocity.x) if absf(me.velocity.x) > 1.5 and due > .6 else (signf(off) if off else 1.0)
		var local := turn.inverse() * Vector3(out, 0, 0)
		c.move = Vector2(local.x, -local.z)
		c.sprint = false
		c.slide = false
		c.crouch = false
		return
	var way := turn * Vector3(c.move.x, 0, -c.move.y)
	if way.x * off < 0.0 and (absf(off) < 3.2 or me.velocity.x * off < -2.0):  # waits for it to pass
		way.x = 0.0
		if absf(way.z) < .5:
			way.z = 0.0
		if absf(off) < 2.4:
			way.x = signf(off) * .6
		var local := turn.inverse() * way
		c.move = Vector2(local.x, -local.z)
		c.sprint = false
		c.slide = false
		c.jump = false
		_stuck = 0.0


## How far off it can make someone out: less at night, unless a shot has just given them away.
func _sight(s: Soldier) -> float:
	if game.level.dark >= 1.0 or (s.state.since_shot < 1.5 and s.weapon.heard_from >= WeaponStats.HEARD_FROM):
		return view_range
	return view_range * minf(1.0, game.level.dark * (1.4 if s == _target and _visible else 1.0))


func _look_for_enemies() -> void:
	if me.state.blind > SEES_AGAIN:
		_visible = false
		return
	var best: Soldier = null
	var best_d := view_range * game.level.sight(game.tick) / VIEW_RANGE
	var low: Soldier = null  # wounded: only when nobody who can shoot back is in sight
	var low_d := best_d
	var facing := -me.view_basis().z
	for s in game.soldiers:
		if s.state.team == me.state.team or not s.state.on_foot() or _spares(s):
			continue
		var to := s.eye() - me.eye()
		var d := to.length()
		# Glint off a big scope draws the eye even from the side.
		var glint := d > s.weapon.glint_beyond and s.state.aim_amount > 0.5
		if d > minf(best_d, _sight(s)) or (d > 4.0 and s != _target and facing.dot(to / d) < (0.0 if glint else VIEW_COS)):
			continue
		if s.state.wounded:
			if d < low_d and can_see(s):
				low = s
				low_d = d
		elif can_see(s):
			best = s
			best_d = d
	if best == null and low:
		best = low
		best_d = low_d
	if best and (best != _target or not _visible):
		# Longer to notice someone far off or to the side; quicker if they were just there.
		var t := Tuning.rounds()
		var to := (best.eye() - me.eye()).normalized()
		_reaction = lerpf(t.bot_reaction_easy, t.bot_reaction_hard, skill) * _rng.randf_range(.8, 1.25)
		_reaction += .15 * (1 - maxf(0, facing.dot(to))) + .15 * best_d / view_range
		if best == _target and _lost_for < 2.0:
			_reaction *= .6
		_seen_for = 0.0
		_press = _rng.randf() < Tuning.points().bot_press_chance
		_flank_considered = false
		_storm_considered = false
	if best:
		_target = best
		_last_known = best.global_position
	elif _visible and game.smoky(me.eye(), _last_known + Vector3.UP * 1.2):
		_smoked = _rng.randf_range(.4, 1.4)
	elif _visible and orders.has("suppress") and me.global_position.distance_to(_last_known) > 6.0:
		_pinning = orders.suppress * _rng.randf_range(.7, 1.2)
	_visible = best != null
	if not _visible and maxf(game.level.step_reach, game.steps_heard) > 0.0:
		_listen_for_steps()


## Where a level says so, and in operations, it hears enemies run close by, if nothing drowns them.
func _listen_for_steps() -> void:
	for s in game.soldiers:
		if s.state.team != me.state.team and s.state.on_foot() and s.state.on_floor and s.state.velocity.length() > 3.5 and s.state.crouch_amount < .5 and not s.has_specialty("quiet"):
			hear(s.global_position, s.state.team, maxf(game.level.step_reach, game.steps_heard) * (1.0 if s.state.sprinting else .6))


## Whether it leaves someone alone for now.
func _spares(_s: Soldier) -> bool:
	return false


func can_see(s: Soldier) -> bool:
	for at: Vector3 in [s.eye(), s.heart(.55)]:
		if game.sees(me.eye(), at):
			return true
	return false


func _fight(c: PlayerCommand, delta: float) -> void:
	_shoot(c, delta)
	var dist := me.eye().distance_to(_target.heart())
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(0.5, 1.4)
		_strafe = [-1.0, 0.0, 1.0][_rng.randi() % 3]
		_crouch = dist > 12.0 and _rng.randf() < 0.3
		if dist < 16.0 and _rng.randf() < Tuning.rounds().bot_move_chance * skill:
			c.jump = true
	c.crouch = _crouch or (_watch > 0.0 and me.state.health < 60.0)
	var near: float = orders.get("closes_to", 30.0)
	c.move = Vector2(_strafe, (1.0 if orders.has("closes_to") else 0.6) if dist > near else (-0.5 if dist < minf(5.0, near * .5) else 0.0))
	if _on_perch():  # it stays there, and must not step off
		c.move = Vector2.ZERO
		c.jump = false
	if _needed_here():  # shoots without walking off
		c.move = _towards(_post.at) if Vector2(me.global_position.x - _post.at.x, me.global_position.z - _post.at.z).length() > _post.reach - 1.2 else Vector2(_strafe, 0.0)
	_path.clear()


## Turns to the enemy in sight and fires in bursts once it has reacted.
func _shoot(c: PlayerCommand, delta: float) -> void:
	var aim_at := _target.heart()
	var dist := me.eye().distance_to(aim_at)
	_error_time -= delta
	if _error_time <= 0.0:
		_error_time = _rng.randf_range(0.25, 0.5)
		# Aim starts loose and tightens the longer the target stays in view.
		var t := Tuning.rounds()
		var loose := lerpf(t.bot_loose_easy_deg, t.bot_loose_hard_deg, skill) * lerpf(1.0, t.bot_settled_share, clampf(_seen_for / maxf(.1, t.bot_settle_time), 0.0, 1.0))
		loose += clampf(_target.velocity.length() * 0.12, 0.0, 1.3)
		_error = Vector2(_rng.randfn(), _rng.randfn() * 0.7) * deg_to_rad(loose)
	_turn_to(aim_at, delta, _error)

	c.aim = dist > 7.0
	var off := _angle_off(aim_at)
	if _pause > 0.0:
		_pause -= delta
	elif _seen_for > _reaction and off < 0.12 + 0.6 / maxf(dist, 1.0):
		c.fire = true
		_burst -= delta
		if _burst <= 0.0:
			_burst = _rng.randf_range(0.2, 0.5)
			_pause = _rng.randf_range(0.25, 0.7) * lerpf(1.4, 0.8, skill)

	if dist < 1.9 and _seen_for > _reaction:
		c.melee = true


## Hurt, or with nothing in the gun, while an enemy knows where it is.
func _needs_cover() -> bool:
	if not _visible and _lost_for > 1.5:
		return false
	var st := me.state
	if st.health < Tuning.rounds().bot_cover_health:
		return true
	# Up close the pistol is quicker than getting away.
	if _visible and (_slot == 1 or st.slot == 1 or st.stowed_ammo > 0) and me.global_position.distance_to(_target.global_position) < 18.0:
		return false
	return st.reloading() or (st.slot == 0 and st.ammo == 0)


func _find_cover() -> void:
	_cover_wait = 1.0
	_survey = LevelSurvey.of(game.level)
	if _survey == null or me.global_position.distance_to(_last_known) < 5.0 or game.level.above_floor(me.global_position) > 1.0:
		return
	var threat := (_target.eye() if _visible else _last_known + Vector3.UP * 1.5)
	var space := me.get_world_3d().direct_space_state
	var tries := 0
	for s: LevelSurvey.Spot in _survey.cover_from(me.global_position, _last_known, Tuning.rounds().bot_cover_reach):
		tries += 1
		if tries > 8:
			return
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(threat, s.at + Vector3.UP * .95, Soldier.LAYER_WORLD)).is_empty():
			continue
		if s.tall & (1 << LevelSurvey.side_of(_last_known - s.at)) and space.intersect_ray(PhysicsRayQueryParameters3D.create(threat, s.at + Vector3.UP * 1.6, Soldier.LAYER_WORLD)).is_empty():
			continue
		if game.soldiers.any(func(o: Soldier) -> bool: return o != me and o.state.alive and o.global_position.distance_to(s.at) < 1.2):
			continue
		_cover = s
		_cover_time = 0.0
		_exposed = 0.0
		_go_to(s.at)
		return


## Runs to cover, then stays low behind it until healed and loaded.
func _hide(c: PlayerCommand, delta: float) -> void:
	_cover_time += delta
	var st := me.state
	var here := me.global_position
	var left := Vector2(here.x - _cover.at.x, here.z - _cover.at.z).length()
	if left > .5 and _path_i < _path.size():
		if _cover_time > 4.0:
			_leave_cover()
		var ready := _visible and st.ammo > 0 and not st.reloading()
		_follow(c, delta, not ready)
		if ready and _seen_for > _reaction and here.distance_to(_target.global_position) < 15.0:
			_shoot_moving(c, delta)
		elif c.sprint and st.sprinting and left > 2.0 and left < 5.0:
			c.slide = true
		return
	c.crouch = _cover.tall & (1 << LevelSurvey.side_of(_last_known - here)) == 0
	if _visible:
		# They have come round. Fire back if possible, and find a better place.
		_exposed += delta
		_shoot(c, delta)
		if _exposed > .8:
			_leave_cover()
			_cover_wait = .3
			return
	else:
		_slot = 0
		_turn_to(_last_known + Vector3.UP * 1.3, delta)
	c.reload = st.ammo < me.weapon.magazine * .7
	var well := st.health > 75.0 and st.slot == 0 and not st.reloading() and st.ammo >= me.weapon.magazine * .7
	if well or _cover_time > 7.0 or (_visible and here.distance_to(_target.global_position) < 6.0):
		_leave_cover()


func _leave_cover() -> void:
	_cover = null
	_cover_wait = 3.0
	_path.clear()
	_repath = 0.0
	if _lost_for < 8.0:
		_lost_for = minf(_lost_for, 2.0)  # they are likely still there


## Fires at the enemy while the feet keep to their path.
func _shoot_moving(c: PlayerCommand, delta: float) -> void:
	var way := Basis(Vector3.UP, _yaw) * Vector3(c.move.x, 0, -c.move.y)
	c.sprint = false
	_shoot(c, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * way
	c.move = Vector2(local.x, -local.z)


func _travel(c: PlayerCommand, delta: float) -> void:
	if _watch > 0.0:
		_keep_watch(c, delta)
		return
	if _post and _path_i >= _path.size() and _post.inside(me.global_position):
		_hold_post(c, delta)
		return
	_repath -= delta
	if _path_i >= _path.size() or _repath <= 0.0:
		_choose_destination()
	_follow(c, delta, true)


## Walks, runs or sprints along the path, using what is on the way.
func _follow(c: PlayerCommand, delta: float, may_sprint: bool) -> void:
	var here := me.global_position
	while _path_i < _path.size() and Vector2(_path[_path_i].x - here.x, _path[_path_i].z - here.z).length() < 0.45:
		if _survey and _path_i + 1 < _path.size():
			var w := _survey.way_between(_path[_path_i], _path[_path_i + 1])
			if w:
				_way = w
				_way_time = 0.0
				_path_i += 1
				_use_way(c, delta)
				return
		_path_i += 1
	if _path_i >= _path.size():
		return
	var to := _path[_path_i] - here
	to.y = 0
	var dir := to.normalized()
	var hunting := _lost_for < 6.0
	var to_enemy := here.distance_to(_last_known)
	if hunting and _cover == null and _flank == Vector3.INF and to_enemy < 25.0 and _lost_for < 2.0:
		_turn_to(_last_known + Vector3.UP * 1.3, delta)
	else:
		_turn_to(me.eye() + dir * 4.0, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * dir
	c.move = Vector2(local.x, -local.z)
	var left := here.distance_to(_path[_path.size() - 1])
	var hurry := _cover != null or _flank != Vector3.INF or not hunting or to_enemy > 22.0
	c.sprint = may_sprint and hurry and left > (3.0 if _cover else 9.0) and local.z < -0.9
	if c.sprint and me.state.sprinting and _trick <= 0.0 and _cover == null:
		_try_trick(c, dir, to.length())

	# If something is in the way, hop once, then try another route.
	if Vector2(me.velocity.x, me.velocity.z).length() < 0.6:
		_stuck += delta
		if _stuck > 0.5:
			c.jump = true
		if _stuck > 1.2:
			_path.clear()
			_cover = null
			_flank = Vector3.INF
			_stuck = 0.0
	else:
		_stuck = 0.0


## On a long straight: run along a wall if there is one, or slide, or thrust over the ground.
func _try_trick(c: PlayerCommand, dir: Vector3, straight: float) -> void:
	_trick = .4
	if not me.state.on_floor or me.wading() > 0.0 or straight < 6.0 or _rng.randf() > Tuning.rounds().bot_move_chance:
		return
	var right := dir.cross(Vector3.UP)
	var thrust: bool = Tuning.movement().advanced_movement
	if thrust and straight > 7.0:
		for side: float in [-1.0, 1.0]:
			if Mover.wall_beside(me, right * side, dir):
				c.jump = true
				_trick = 3.0
				return
	if _rng.randf() < .7 or not thrust:
		c.slide = true
	else:
		c.jump = true
		_hold_jump = .45
	_trick = _rng.randf_range(2.0, 5.0)


## Up, over or down at a place found by the survey.
func _use_way(c: PlayerCommand, delta: float) -> void:
	_way_time += delta
	var here := me.global_position
	var to := _way.to - here
	var flat := Vector3(to.x, 0, to.z)
	if flat.length() < .8 and absf(to.y) < .5 and me.state.rides == 0 and me.state.move == PlayerState.Move.NORMAL:
		_survey.report(_way, true)
		_way = null
		return
	if _way.kind == LevelSurvey.Link.LADDER:
		_use_ladder(c, delta)
		return
	if _way.kind == LevelSurvey.Link.RIDE:
		_ride(c, delta)
		return
	if _way_time > 2.2:
		_survey.report(_way, false)
		_way = null
		_path.clear()
		_repath = 0.0
		return
	_turn_to(me.eye() + flat.normalized() * 4.0, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * flat.normalized()
	c.move = Vector2(local.x, -local.z)
	if _way.kind != LevelSurvey.Link.DROP and me.state.on_floor and local.z < -.9 and fmod(_way_time, .7) < delta * 1.5:
		c.jump = true
		_hold_jump = .6 if _way.kind == LevelSurvey.Link.THRUST else 0.0


## Waits for something that carries people, gets in, and off at the other end. It shoots back
## meanwhile, but does not wait where an enemy can see it.
func _ride(c: PlayerCommand, delta: float) -> void:
	var car := _way.carrier
	var now := game.now()
	var here := me.global_position
	var riding := me.state.rides > 0
	var stop := car.stop(now)
	var end := 0 if _way.to.distance_to(car.decks[0]) < 1.5 else 1
	var out := not riding and absf(here.y - _way.to.y) < 1.5 and here.distance_to(_way.to) < 4.0  # and off again at the other end
	if not riding and (_visible and _way_time > .5 or _way_time > (60.0 if out else 45.0) or not out and absf(here.y - _way.from.y) > 1.5):
		_way = null
		_path.clear()
		_repath = 0.0
		return
	var goal := _way.to if out else _way.from
	if riding:
		goal = car.at(now) + car.seats[me.state.id % car.seats.size()]
		if stop == end:  # out by the middle, where its doors are
			goal = _way.to if absf(here.z - car.at(now).z) < .4 else car.at(now) + Vector3((_way.to.x - car.at(now).x) * .2, 0, 0)
	elif not out and stop == 1 - end and car.left(now) > 1.6:
		goal = car.at(now) if absf(here.z - car.at(now).z) < .5 else _way.from
	var flat := (goal - here) * Vector3(1, 0, 1)
	if _visible:
		_shoot(c, delta)
	elif flat.length() > .5:
		_turn_to(me.eye() + flat.normalized() * 4.0, delta)
	else:
		_strafe_time -= delta
		if _strafe_time <= 0.0:
			_strafe_time = _rng.randf_range(1.0, 2.2)
			_gaze = game.level.patrol_points[_rng.randi() % game.level.patrol_points.size()]
		_turn_to(_gaze + Vector3.UP, delta * .5)
	c.crouch = riding and stop != end and me.state.health < 60.0
	if flat.length() > .25:
		c.move = _towards(goal) * clampf(flat.length() * 2.0, .3, 1.0)


## Up or down a ladder. If it takes too long, someone is in the way.
func _use_ladder(c: PlayerCommand, delta: float) -> void:
	var l := _way.ladder
	var up := _way.to.y > _way.from.y
	var climbing := me.state.move == PlayerState.Move.LADDER
	if _way_time > 4.0 + (l.top - l.at.y) / Tuning.movement().ladder_up:
		c.jump = climbing
		_way = null
		_path.clear()
		_repath = 0.0
		return
	var here := l.local(me.global_position)
	var dir := -l.out if up else l.out
	if not climbing:
		if up and here.y < l.top - l.at.y - .3 or not up and here.y > .5:
			# To a spot in front of it first, then straight at it.
			var front := (l.at + l.out * .25 if up else l.landing()) - me.global_position
			front.y = 0
			if absf(here.x) > .25:
				dir = front.normalized()
		else:  # off it again
			dir = (_way.to - me.global_position) * Vector3(1, 0, 1)
			dir = dir.normalized()
	_turn_to(me.eye() + dir * 4.0, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * dir
	c.move = Vector2(local.x, -local.z)
	c.sprint = climbing and not up


## Looks out over the level from a high place, from one part of it to another.
func _keep_watch(c: PlayerCommand, delta: float) -> void:
	_watch -= delta
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(1.0, 2.2)
		var points := game.level.patrol_points
		_gaze = points[_rng.randi() % points.size()]
	_turn_to(_last_known + Vector3.UP if _lost_for < 3.0 else _gaze, delta * .5)
	if _watch <= 0.0:
		_lookout = Vector3.INF
		_repath = 0.0


## Whether it stands on a point that would be lost, or not taken, without it.
func _needed_here() -> bool:
	return _post != null and _post.inside(me.global_position) and not _post.safe(me.state.team)


## Whether to go on to its point rather than stop for the enemy in sight.
func _pressing() -> bool:
	if _target.global_position.distance_to(me.global_position) > 12.0 and _path_i < _path.size() and orders.has("perched") and not _on_perch():
		return true  # up to its place first
	return _press and _post != null and _path_i < _path.size() and not _post.inside(me.global_position) \
			and me.global_position.distance_to(_target.global_position) > 12.0


## Keeps to its path, firing at the enemy in sight.
func _press_on(c: PlayerCommand, delta: float) -> void:
	var look := Vector2(_yaw, _pitch)
	_follow(c, delta, false)
	if _way:
		return
	var way := Basis(Vector3.UP, _yaw) * Vector3(c.move.x, 0, -c.move.y)
	_yaw = look.x
	_pitch = look.y
	_shoot(c, delta)
	var local := Basis(Vector3.UP, _yaw).inverse() * way
	c.move = Vector2(local.x, -local.z)


## Too far off for its gun: runs round, out of their sight if there is such a way.
func _close_in(c: PlayerCommand, delta: float) -> void:
	_repath -= delta
	if _path_i >= _path.size() or _repath <= 0.0:
		if _flank == Vector3.INF:
			_flank = _way_round()
		_go_to(_flank if _flank != Vector3.INF else _target.global_position)
		_flank_considered = true
		_repath = 2.0
	_follow(c, delta, true)


## The keys that lead to a place, whichever way it faces.
func _towards(at: Vector3) -> Vector2:
	var way := (at - me.global_position) * Vector3(1, 0, 1)
	var local := Basis(Vector3.UP, _yaw).inverse() * way.normalized()
	return Vector2(local.x, -local.z)


## Stays on a point until it is theirs, then guards it for a moment. Looks about, and
## changes place now and then.
func _hold_post(c: PlayerCommand, delta: float) -> void:
	if _post.safe(me.state.team):
		_guard -= delta
		if _guard <= 0.0:
			_post = null
			_repath = 0.0
			return
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(1.2, 3.0)
		_crouch = _rng.randf() < .4
		_gaze = _post.at + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * 15.0
		for i in 6:  # rather at somewhere they could come from
			var p := game.level.patrol_points[_rng.randi() % game.level.patrol_points.size()]
			if p.distance_to(me.global_position) > 7.0 and p.distance_to(me.global_position) < 30.0:
				_gaze = p
				break
		if _rng.randf() < .3:
			_go_to(_spot_on(_post))
			_repath = 5.0
	_turn_to(_last_known + Vector3.UP * 1.3 if _lost_for < 3.0 else _gaze + Vector3.UP * 1.3, delta * .7)
	c.crouch = _crouch


func _spot_on(p: ControlPoint) -> Vector3:
	var map := me.get_world_3d().navigation_map
	for i in 8:
		var at := p.at + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * (p.reach - .8)
		var walk := NavigationServer3D.map_get_closest_point(map, at + Vector3.UP * .2)
		if game.level.train and game.level.train.on_track(walk):
			continue
		if p.inside(walk) and Vector2(walk.x - at.x, walk.z - at.z).length() < .6:
			return walk
	return p.at


## The point to go to: near, not theirs yet, and not already someone else's job. Points of
## their own only draw it when an enemy is on them, or when there is nothing else to do.
func _pick_post() -> ControlPoint:
	var best: ControlPoint
	var least := INF
	var team := me.state.team
	for p in game.points:
		var cost := me.global_position.distance_to(p.at) * .4 + _rng.randf() * 14.0
		for s in game.soldiers:
			if s == me or s.state.team != team or not s.state.on_foot():
				continue
			var brain = game.brains.get(s)
			if brain._post == p if brain is BotBrain else p.inside(s.global_position):
				cost += 16.0
		if p.safe(team):
			cost += 36.0
		elif p.team == team:
			cost -= 14.0
		if p == _post:
			cost -= 10.0
		if cost < least:
			least = cost
			best = p
	return best


## With points to take, only enemies close by, near the point, or up high are worth going after.
func _worth_chasing() -> bool:
	if game.points.is_empty():
		return true
	if _needed_here():
		return false
	if _lure:
		return true
	var reach: float = Tuning.points().bot_chase_reach
	return _last_known.distance_to(me.global_position) < reach or (_post != null and _last_known.distance_to(_post.at) < reach) or _much_higher(_last_known)


## Up on something, not just on higher ground.
func _much_higher(at: Vector3) -> bool:
	return game.level.above_floor(at) > game.level.above_floor(me.global_position) + 5.0


## An enemy up high rules the open ground, so either go up after them or find a place
## further off, with something to hide behind, from which to shoot at them.
func _answer_height() -> Vector3:
	if not _storm_considered:
		_storm_considered = true
		var others := game.soldiers.filter(func(s: Soldier) -> bool:
			return s != me and s.state.team == me.state.team and s.state.alive and game.brains.get(s) is BotBrain and game.brains[s]._storming)
		_storming = others.is_empty() and _rng.randf() < Tuning.rounds().bot_storm_chance
	if _storming:
		return _last_known
	var space := me.get_world_3d().direct_space_state
	var best := Vector3.INF
	var least := INF
	for p: Vector3 in game.level.patrol_points:
		var away := Vector2(p.x - _last_known.x, p.z - _last_known.z).length()
		var cost := p.distance_to(me.global_position) + _rng.randf() * 10.0
		if away < 12.0 or away > 38.0 or cost < 4.0 or cost >= least:
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, _last_known + Vector3.UP * 1.5, Soldier.LAYER_WORLD)).is_empty():
			least = cost
			best = p
	return best if best != Vector3.INF else _last_known


func _choose_destination() -> void:
	if _lookout != Vector3.INF and me.global_position.distance_to(_lookout) < 1.5 and _watch <= 0.0:
		_watch = Tuning.rounds().bot_lookout_time * _rng.randf_range(.6, 1.4) * (PERCHED_LONGER if orders.has("perched") else 1.0)
		_path.clear()
		return
	_repath = _rng.randf_range(6.0, 12.0)
	_survey = LevelSurvey.of(game.level)
	if _survey:
		_survey.allow_thrust(Tuning.movement().advanced_movement)
	var goal: Vector3
	if _flank != Vector3.INF and me.global_position.distance_to(_flank) < 3.0:
		_flank = Vector3.INF  # round the side; now close in
		_lost_for = minf(_lost_for, 3.0)
	if _survey and _wants_ride():
		_flank = Vector3.INF
		goal = _ride_to
	elif _survey and orders.has("perched") and _to_perch():
		_flank = Vector3.INF
		goal = _lookout
		_repath = 25.0
	elif _lost_for < 6.0 and _worth_chasing():
		goal = _last_known
		if not _flank_considered:
			_flank_considered = true
			if _rng.randf() < orders.get("flank", Tuning.rounds().bot_flank_chance):
				_flank = _way_round()
		if _flank != Vector3.INF:
			goal = _flank
		elif _much_higher(_last_known):
			goal = _answer_height()
	elif _survey and (_still_going_up() or _wants_lookout()):
		_flank = Vector3.INF
		goal = _lookout
		_repath = 25.0
	elif game.points:
		_flank = Vector3.INF
		_post = _pick_post()
		_guard = Tuning.points().bot_guard_time * _rng.randf_range(.5, 1.6)
		goal = _spot_on(_post)
	elif _survey and _survey.roofs and _rng.randf() < .12:
		_flank = Vector3.INF
		goal = _survey.roofs[_rng.randi() % _survey.roofs.size()]
	else:
		_flank = Vector3.INF
		var points := game.level.patrol_points
		for i in 8:
			goal = points[_rng.randi() % points.size()]
			if (goal.z > game.level.lane) == (_lane > 0) and (goal.z < -game.level.lane) == (_lane < 0):
				break
	_go_to(goal)


## With points to take, a fight on the way up does not change its mind.
func _still_going_up() -> bool:
	return game.points and _lookout != Vector3.INF and _rng.randf() < .8


## Now and then it takes something that carries people, if that is near and comes soon, and
## it sees nobody. Shots heard elsewhere do not change its mind.
func _wants_ride() -> bool:
	if game.level.carriers.is_empty() or _visible:
		return false
	if game.now() < _ride_until:
		return me.global_position.distance_to(_ride_to) > 2.0
	if _rng.randf() > Tuning.rounds().bot_ride_chance:
		return false
	for car in game.level.carriers:
		for i in 2:
			var away := me.global_position.distance_to(car.decks[i])
			var soon := game.now() + away / 5.0 * 60.0  # when it could be there
			if away < 30.0 and (car.stop(soon) == i and car.left(soon) > 3.0 or car.stop(soon + 420.0) == i):
				_ride_to = car.decks[1 - i]
				_ride_until = soon + 900.0
				return true
	return false


## Now and then, if none of its side is up there already.
func _wants_lookout() -> bool:
	_lookout = Vector3.INF
	var all := game.level.lookouts
	if all.is_empty() or _rng.randf() > Tuning.rounds().bot_lookout_chance:
		return false
	var at := all[_rng.randi() % all.size()]
	if game.soldiers.any(func(s: Soldier) -> bool: return s != me and s.state.team == me.state.team and s.state.alive and s.global_position.distance_to(at) < 8.0):
		return false
	_lookout = at
	return true


## Whether it is a marksman in the place it chose.
func _on_perch() -> bool:
	return orders.has("perched") and _lookout != Vector3.INF and me.global_position.distance_to(_lookout) < 1.6


## A marksman's next high place, not one that another of them has.
func _to_perch() -> bool:
	if _lookout != Vector3.INF and _rng.randf() < .96:  # now and then there is no way up, so not for ever
		return true
	_lookout = Vector3.INF
	var all: Array = Array(game.level.lookouts) if game.level.lookouts else _survey.roofs
	var free := all.filter(func(at: Vector3) -> bool:
		return not game.soldiers.any(func(s: Soldier) -> bool:
			var other = game.brains.get(s)
			return s != me and s.state.team == me.state.team and other is BotBrain and other.orders.has("perched") and other._lookout.distance_to(at) < 6.0))
	if free.is_empty():
		return false
	_lookout = free[_rng.randi() % free.size()]
	return true


## A place to the side of the enemy, out of their sight, from which to close in.
func _way_round() -> Vector3:
	var line := me.global_position - _last_known
	line.y = 0
	if line.length() < 12.0 or line.length() > 45.0:
		return Vector3.INF
	var space := me.get_world_3d().direct_space_state
	var best := Vector3.INF
	var least := INF
	for p: Vector3 in game.level.patrol_points:
		var side := p - _last_known
		var from_enemy := Vector2(side.x, side.z).length()
		var angle := rad_to_deg(Vector3(side.x, 0, side.z).angle_to(line))
		if from_enemy < 8.0 or from_enemy > 20.0 or angle < 55.0 or angle > 130.0:
			continue
		var cost := p.distance_to(me.global_position) + _rng.randf() * 8.0
		if cost < least and not space.intersect_ray(PhysicsRayQueryParameters3D.create(_last_known + Vector3.UP * 1.6, p + Vector3.UP * 1.2, Soldier.LAYER_WORLD)).is_empty():
			least = cost
			best = p
	return best


func _go_to(goal: Vector3) -> void:
	var map := me.get_world_3d().navigation_map
	_path = Ways.path(map, me.global_position, goal)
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
