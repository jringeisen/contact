class_name Mover
extends RefCounted
## How a soldier gets about: running, jumping, sliding, thrusting, wall running and
## climbing. Everything it remembers is in PlayerState, so that a tick can be played
## again. All numbers are in data/tuning.json.

const EPS := .0005  ## less time than this left on a clock is none
const KNOCKED_DRAG := 9.0  ## m/s each second, for someone thrown along the ground
const PUSH := 1.0  ## m/s into the wall while running along it


## Counts a clock down. Without EPS, rounding makes some of them last a tick too long.
static func down(left: float, delta: float) -> float:
	left -= delta
	return left if left > EPS else 0.0


## Launch speed that rises `height`, given how the fall is stepped.
static func launch(height: float, gravity: float, delta: float) -> float:
	return gravity * (sqrt(delta * delta / 4 + 2 * height / gravity) - delta / 2)


static func step(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	var move := cmd.move.limit_length(1.0)
	var pace: float = s.weapon.walk_speed / t.run_speed  # light guns are quicker in everything
	var wet := s.wading()
	var sprint: float = t.sprint_speed * pace * lerpf(1.0, t.wade_scale, wet)

	st.jump_ask = t.jump_buffer if cmd.jump else down(st.jump_ask, delta)
	st.slide_ask = t.slide_buffer if cmd.slide else down(st.slide_ask, delta)
	st.slide_wait = down(st.slide_wait, delta)
	st.energy_wait = down(st.energy_wait, delta)
	st.low_left = down(st.low_left, delta)
	st.ladder_wait = down(st.ladder_wait, delta)
	st.air_time = 0.0 if st.on_floor else st.air_time + delta
	if st.on_floor:
		st.coyote = t.coyote_time
		st.origin_y = s.global_position.y
		st.wall_runs = 0
		st.wall_normal = Vector3.ZERO
	elif st.move != PlayerState.Move.WALL:
		st.coyote = down(st.coyote, delta)
	if st.energy_wait == 0.0 and not st.thrusting:
		st.energy = minf(1.0, st.energy + t.energy_fill * delta)

	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	var wish := Basis(Vector3.UP, st.yaw) * Vector3(move.x, 0, -move.y)

	# What to be doing this tick.
	if st.move == PlayerState.Move.NORMAL:
		if _try_ladder(s, wish):
			pass
		elif st.on_floor and st.slide_ask > 0.0 and st.slide_wait == 0.0 and wet < .3 and flat.length() > t.run_speed * pace * 1.05:
			_start_slide(s, flat, sprint * t.slide_start_scale)
		elif not st.on_floor and move.y > .3:
			if not _try_mantle(s, wish.normalized(), flat, delta) and t.advanced_movement:
				_try_wall(s, flat, wish, sprint)
	elif st.move == PlayerState.Move.SLIDE and (not st.on_floor or wet > .5):
		_end_slide(st)

	_lie(s, cmd, delta)
	if s.game.royale and st.on_foot() and not st.flying() and s.meets_cars() == (s.collision_mask & Car.LAYER == 0):
		s.fit_layers()
	var want_low := st.prone_amount > 0.0 or cmd.prone and st.on_floor and st.move == PlayerState.Move.NORMAL or cmd.crouch and st.move != PlayerState.Move.LADDER or st.move == PlayerState.Move.SLIDE or st.low_left > 0.0
	if not want_low and st.crouch_amount > 0.0 and not s.can_stand():
		want_low = true
	var hurry := 2.0 if st.move != PlayerState.Move.NORMAL else 1.0
	st.crouch_amount = move_toward(st.crouch_amount, 1.0 if want_low else 0.0, delta * t.crouch_rate * hurry)
	s.fit_height()

	st.sprinting = (cmd.sprint and move.y > .5 and not want_low and st.move == PlayerState.Move.NORMAL
			and st.sprint_wait == 0.0 and not cmd.aim and not cmd.fire and not st.reloading()
			and st.action in [PlayerState.Act.NONE, PlayerState.Act.SWITCH] and (st.on_floor or st.sprinting))

	match st.move:
		PlayerState.Move.SLIDE:
			_slide(s, wish, sprint, delta)
		PlayerState.Move.WALL:
			_wall(s, cmd, move, delta)
		PlayerState.Move.MANTLE:
			_mantle(s, delta)
		PlayerState.Move.LADDER:
			_ladder(s, cmd, wish, delta)
		_:
			_run(s, cmd, move, wish, sprint, delta)

	var fall := -s.velocity.y
	var before := s.velocity
	s.move_and_slide()
	var landed := s.is_on_floor()
	if landed and not st.on_floor and fall > 2.5:
		s.landed.emit(fall)
	if landed and not st.on_floor and st.move == PlayerState.Move.NORMAL:
		# The ground turns some of a fall into sliding along it on slopes; keep the pace instead.
		var after := Vector2(s.velocity.x, s.velocity.z)
		var was := Vector2(before.x, before.z)
		if after.length() > was.length():
			after = after.limit_length(was.length())
			s.velocity.x = after.x
			s.velocity.z = after.y
	st.on_floor = landed
	if landed:
		st.thrusting = false
	if st.move == PlayerState.Move.SLIDE and Vector2(s.velocity.x, s.velocity.z).length() < Vector2(before.x, before.z).length() * .5:
		_end_slide(st)  # ran into something


# --- On foot and in the air ----------------------------------------------------

static func _run(s: Soldier, cmd: PlayerCommand, move: Vector2, wish: Vector3, sprint: float, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	var wet := s.wading()
	var speed: float = sprint if st.sprinting else s.weapon.walk_speed * lerpf(1.0, t.wade_scale, wet) * lerpf(lerpf(1.0, t.crouch_scale, st.crouch_amount), t.prone_scale, st.prone_amount)
	speed *= lerpf(1.0, s.weapon.aim_walk_speed / s.weapon.walk_speed, st.aim_amount)
	if move.y < 0.0:
		speed *= t.backward_scale
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	var fast := flat.length()
	var onward := flat.dot(wish) > 0.0
	if st.on_floor:
		if move == Vector2.ZERO:
			flat = flat.move_toward(Vector3.ZERO, (t.brake if st.down == 0.0 else KNOCKED_DRAG) * delta)
		else:
			# Speed from a slide or a jump wears off rather than stopping dead.
			var target := speed
			if onward and fast > sprint and not cmd.aim:
				target = maxf(speed, fast - t.overspeed_drag * lerpf(1.0, t.wade_drag, wet) * delta)
			flat = flat.move_toward(wish * target, t.accel * delta)
	elif move != Vector2.ZERO:
		# Steering in the air turns the speed rather than losing it.
		flat = flat.move_toward(wish * (maxf(speed, fast) if onward else speed), t.air_accel * delta)
		if onward and flat.length() < fast and flat.length() > .1:
			flat = flat.normalized() * fast
	s.velocity.x = flat.x
	s.velocity.z = flat.z
	if st.prone_amount > 0.0:
		_drag_legs(s, delta)

	if st.jump_ask > 0.0 and st.coyote > 0.0 and not cmd.crouch and st.prone_amount == 0.0 and (st.crouch_amount < .5 or s.can_stand()):
		if st.wall_normal != Vector3.ZERO and not st.on_floor:
			_jump_off_wall(s, delta)
		else:
			_jump(s, delta)
	elif not st.on_floor:
		s.velocity.y -= t.gravity * delta
		_thrust(s, cmd, delta)


static func _jump(s: Soldier, delta: float) -> void:
	var t := Tuning.movement()
	# Out of water one jumps less high, or hopping along would be quicker than wading.
	s.velocity.y = launch(t.jump_height * lerpf(1.0, t.wade_jump, s.wading()), t.gravity, delta)
	s.state.jump_ask = 0.0
	s.state.coyote = 0.0
	s.state.thrusting = false
	s.state.thrust_used = false
	s.state.air_time = 0.0
	s.moved.emit("jump")


## Holding jump, or pressing it again in the air, pushes upwards until the top height
## is certain or the energy runs out.
static func _thrust(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	if not t.advanced_movement or not cmd.jump_held:
		st.thrusting = false
		return
	var room: float = st.origin_y + t.thrust_height - s.global_position.y
	var most := sqrt(2 * t.gravity * room) if room > 0.0 else 0.0
	if not st.thrusting:
		var again := st.jump_ask > 0.0 and not _landing_soon(s)
		if st.energy < t.energy_min or s.velocity.y >= most or not (again or (st.air_time >= t.thrust_delay and s.velocity.y > 0.0 and st.coyote == 0.0)):
			return
		if st.thrust_used and not again:
			return  # one push for each press
		st.thrusting = true
		st.thrust_used = true
		st.jump_ask = 0.0
		s.moved.emit("thrust")
	var push: float = t.gravity + (t.thrust_accel if s.velocity.y >= 0.0 else t.thrust_catch)
	s.velocity.y = minf(s.velocity.y + push * delta, maxf(most, s.velocity.y))
	st.energy = maxf(0.0, st.energy - t.energy_drain * delta)
	st.energy_wait = t.energy_wait
	if st.energy == 0.0 or s.velocity.y >= most:
		st.thrusting = false


## Whether the press should wait for the ground instead.
static func _landing_soon(s: Soldier) -> bool:
	if s.velocity.y >= 0.0:
		return false
	return not _ray(s, s.global_position + Vector3.UP * .1, Vector3.DOWN * (.1 - s.velocity.y * Tuning.movement().jump_buffer)).is_empty()


# --- Lying down ----------------------------------------------------------------

## Goes down once crouched, if the ground behind has room for a body, and turns the legs
## after the view. Where they cannot follow, the body twists, and gets up if that is too much.
static func _lie(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	var here := s.global_position
	var down := cmd.prone and s.wading() < .15 and (st.on_floor or st.coyote > 0.0) and st.move == PlayerState.Move.NORMAL
	if st.prone_amount == 0.0:
		if not down or st.crouch_amount < .6:
			return
		for off: float in [0.0, .4, -.4, .8, -.8, 1.15, -1.15]:  # with the legs to one side if need be
			st.lie_yaw = wrapf(st.yaw + off, -PI, PI)
			st.lie_rise = s.room_to_lie(here, st.lie_yaw)
			if st.lie_rise != INF:
				break
		if st.lie_rise == INF:
			st.lie_yaw = 0.0
			st.lie_rise = 0.0
			return
		s.moved.emit("prone")
	else:
		var off := angle_difference(st.lie_yaw, st.yaw)
		if absf(off) > .001:
			var next := wrapf(st.lie_yaw + clampf(off, -t.prone_turn * delta, t.prone_turn * delta), -PI, PI)
			var rise := s.room_to_lie(here, next)
			if rise != INF:
				st.lie_yaw = next
				st.lie_rise = rise
			elif absf(off) > t.prone_twist and not st.wounded:
				down = false
		if not down and not s.fits(here, Soldier.CROUCH_HEIGHT, Soldier.LAYER_WORLD | (Car.LAYER if s.game.royale else 0)):
			down = true  # under something
	st.prone_amount = move_toward(st.prone_amount, 1.0 if down else 0.0, delta * t.prone_rate)


## Crawling stops where the legs would go into a wall or over an edge.
static func _drag_legs(s: Soldier, delta: float) -> void:
	var st := s.state
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	if flat.length() < .01:
		return
	var here := s.global_position
	var rise := s.room_to_lie(here + flat * delta, st.lie_yaw)
	if rise == INF:
		if s.room_to_lie(here, st.lie_yaw) == INF:
			return  # caught already, so anything that gets them out will do
		var ahead := Basis(Vector3.UP, st.lie_yaw) * Vector3.FORWARD
		flat = ahead * maxf(0.0, flat.dot(ahead))
		rise = s.room_to_lie(here + flat * delta, st.lie_yaw)
		if rise == INF:
			flat = Vector3.ZERO
			rise = st.lie_rise
		s.velocity.x = flat.x
		s.velocity.z = flat.z
	st.lie_rise = rise


# --- Sliding -------------------------------------------------------------------

static func _start_slide(s: Soldier, flat: Vector3, fastest: float) -> void:
	var st := s.state
	st.move = PlayerState.Move.SLIDE
	st.move_time = 0.0
	st.slide_ask = 0.0
	var v := flat.normalized() * maxf(fastest, flat.length())
	s.velocity.x = v.x
	s.velocity.z = v.z
	s.moved.emit("slide")


static func _end_slide(st: PlayerState) -> void:
	st.move = PlayerState.Move.NORMAL
	st.slide_wait = Tuning.movement().slide_cooldown


static func _slide(s: Soldier, wish: Vector3, sprint: float, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	st.move_time += delta
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	if st.jump_ask > 0.0 and s.can_stand():
		_end_slide(st)
		_jump(s, delta)
		return
	var lose: float = sprint * (t.slide_start_scale - t.slide_end_scale) / maxf(t.slide_time, .01) * delta
	var speed := maxf(sprint * t.slide_end_scale, flat.length() - lose)
	flat = flat.move_toward(wish * speed, t.slide_steer * delta) if flat.dot(wish) > 0.0 else flat
	flat = flat.normalized() * speed
	s.velocity.x = flat.x
	s.velocity.z = flat.z
	if st.move_time >= t.slide_time - EPS:
		_end_slide(st)


# --- Running along walls -------------------------------------------------------

static func _ray(s: Soldier, from: Vector3, by: Vector3) -> Dictionary:
	return s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + by, Soldier.LAYER_WORLD))


## The upright wall on one side (`out` points at it): its normal, or zero. It must be
## there at knee and chest height, and a little way behind and ahead.
static func _wall_at(s: Soldier, out: Vector3, along: Vector3, ahead: float) -> Vector3:
	var normal := Vector3.ZERO
	for h: float in [.45, 1.1]:
		for k: float in [0.0, ahead]:
			var hit := _ray(s, s.global_position + Vector3.UP * h + along * k, out * (Soldier.RADIUS + .35))
			if hit.is_empty() or absf(hit.normal.y) > .2:
				return Vector3.ZERO
			if normal == Vector3.ZERO:
				normal = Vector3(hit.normal.x, 0, hit.normal.z).normalized()
			elif normal.dot(hit.normal) < .95:  # posts and pipes are not walls
				return Vector3.ZERO
	return normal


## Whether there is a wall to run along on one side, for bots to look for.
static func wall_beside(s: Soldier, out: Vector3, along: Vector3) -> bool:
	return _wall_at(s, out, along, 1.2) != Vector3.ZERO


static func _try_wall(s: Soldier, flat: Vector3, wish: Vector3, sprint: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	if st.air_time < .08 or st.wall_runs >= int(t.wall_runs) or flat.length() < t.wall_min_speed or s.velocity.y < -7.0:
		return
	if not _ray(s, s.global_position + Vector3.UP * .05, Vector3.DOWN * (t.wall_min_height + .05)).is_empty():
		return
	var ahead := flat.normalized()
	var right := ahead.cross(Vector3.UP)
	for side: float in [1.0, -1.0]:
		var n := _wall_at(s, right * side, ahead, .3)
		if n == Vector3.ZERO or _same_wall(s, n):
			continue
		var along := (ahead - n * ahead.dot(n)).normalized()
		if ahead.dot(along) < .6 or ahead.dot(n) > .1 or wish.dot(along) < .3:  # leaving it, or running into it
			continue
		st.move = PlayerState.Move.WALL
		st.move_time = 0.0
		st.wall_normal = n
		st.wall_place = n.dot(s.global_position)
		st.wall_runs += 1
		st.thrusting = false
		var speed := maxf(flat.length(), sprint)
		s.velocity = along * speed + Vector3.UP * clampf(s.velocity.y, t.wall_lift, t.wall_rise)
		s.moved.emit("wall")
		return


## The wall just left does not count again until the ground or another wall.
static func _same_wall(s: Soldier, n: Vector3) -> bool:
	var st := s.state
	return st.wall_normal != Vector3.ZERO and n.dot(st.wall_normal) > .9 and absf(n.dot(s.global_position) - st.wall_place) < .6


static func _wall(s: Soldier, cmd: PlayerCommand, move: Vector2, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	st.move_time += delta
	st.coyote = t.coyote_time
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	var along := (flat - st.wall_normal * flat.dot(st.wall_normal))
	var speed := along.length()
	along = along.normalized()
	if st.jump_ask > 0.0:
		_jump_off_wall(s, delta)
		return
	var n := _wall_at(s, -st.wall_normal, along, 0.0)
	if st.on_floor or cmd.crouch or cmd.slide or move.y < .1 or speed < t.wall_min_speed * .7 or n == Vector3.ZERO or st.move_time >= t.wall_time - EPS:
		st.move = PlayerState.Move.NORMAL
		s.velocity = along * speed + Vector3.UP * s.velocity.y
		st.origin_y = s.global_position.y - t.jump_height
		return
	st.wall_normal = n
	st.wall_place = n.dot(s.global_position)
	along = (along - n * along.dot(n)).normalized()
	s.velocity = along * speed - n * PUSH + Vector3.UP * (s.velocity.y - t.wall_gravity * delta)


static func _jump_off_wall(s: Soldier, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	flat -= st.wall_normal * flat.dot(st.wall_normal)
	st.move = PlayerState.Move.NORMAL
	st.origin_y = s.global_position.y - t.jump_height
	_jump(s, delta)
	s.velocity = flat + st.wall_normal * t.wall_jump_out + Vector3.UP * launch(t.wall_jump_height, t.gravity, delta)


# --- Climbing ------------------------------------------------------------------

## Starts climbing if there is a ledge within reach ahead with room on it.
static func _try_mantle(s: Soldier, dir: Vector3, flat: Vector3, delta: float) -> bool:
	var t := Tuning.movement()
	var st := s.state
	var feet := s.global_position
	var near := Soldier.RADIUS + .12 + maxf(0.0, flat.dot(dir)) * delta * 2
	var face := {}
	for h: float in [.04, .3, .65, 1.0, 1.35]:
		var hit := _ray(s, feet + Vector3.UP * h, dir * near)
		if hit and absf(hit.normal.y) < .3 and hit.normal.dot(dir) < -.7:
			if face.is_empty() or hit.position.distance_squared_to(feet) < face.position.distance_squared_to(feet):
				face = hit
	if face.is_empty():
		return false
	var into := -Vector3(face.normal.x, 0, face.normal.z).normalized()
	var over := Vector3(face.position.x, feet.y + t.mantle_reach, face.position.z) + into * .08
	var top := _ray(s, over, Vector3.DOWN * (t.mantle_reach - t.mantle_low))
	if top.is_empty() or top.normal.y < .7:
		return false
	var up: float = top.position.y + .03
	var beyond := Vector3(face.position.x, up, face.position.z) + into * (Soldier.RADIUS + .06)
	var tall := Soldier.STAND_HEIGHT
	if not s.fits(Vector3(feet.x, up, feet.z), tall) or not s.fits(beyond, tall):
		tall = Soldier.CROUCH_HEIGHT
		if not s.fits(Vector3(feet.x, up, feet.z), tall) or not s.fits(beyond, tall):
			return false
		st.low_left = .45
	st.move = PlayerState.Move.MANTLE
	st.move_time = 0.0
	st.mantle_y = up
	st.mantle_go = into * maxf(maxf(flat.dot(into), flat.length() * .9), t.mantle_exit_speed)
	st.thrusting = false
	s.moved.emit("mantle")
	return true


static func _mantle(s: Soldier, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	st.move_time += delta
	var left := st.mantle_y - s.global_position.y
	if left <= .005 and (st.low_left == 0.0 or st.crouch_amount == 1.0) or st.move_time > .8:
		st.move = PlayerState.Move.NORMAL
		st.coyote = t.coyote_time
		st.wall_normal = Vector3.ZERO
		st.origin_y = s.global_position.y
		st.thrust_used = false
		s.velocity = st.mantle_go
		return
	# Up first, touching the ledge, then on over it at the old speed.
	s.velocity = st.mantle_go * .3 + Vector3.UP * minf(t.mantle_up_speed, maxf(0.0, left) / delta)


# --- Ladders ---------------------------------------------------------------------

## Takes hold of a ladder when walking into it, or out over the edge at its top.
static func _try_ladder(s: Soldier, wish: Vector3) -> bool:
	var st := s.state
	if st.prone_amount > 0.0 or st.ladder_wait > 0.0 or st.busy() or wish.length() < .3:
		return false
	var ladders: Array[Ladder] = s.game.level.ladders
	for i in ladders.size():
		var l := ladders[i]
		var here := l.local(s.global_position)
		if absf(here.x) > .45:
			continue
		var into := -wish.normalized().dot(l.out)
		var below := here.y > -.3 and s.global_position.y < l.top - .5 and absf(here.z) < .45 and into > .5
		var above := st.on_floor and absf(s.global_position.y - l.top) < .3 and here.z > -.75 and here.z < .2 and into < -.6
		if below or above:
			st.move = PlayerState.Move.LADDER
			st.move_time = 0.0
			st.ladder = i
			st.reload_left = 0.0
			st.thrusting = false
			s.moved.emit("ladder")
			return true
	return false


## Towards the ladder is up and away from it is down, whichever way one faces. Looking
## steeply down at it turns that round.
static func _ladder(s: Soldier, cmd: PlayerCommand, wish: Vector3, delta: float) -> void:
	var t := Tuning.movement()
	var st := s.state
	var l: Ladder = s.game.level.ladders[st.ladder]
	var here := l.local(s.global_position)
	var left := l.top - s.global_position.y  # to climb
	st.move_time += delta
	if st.jump_ask > 0.0:
		_leave_ladder(s)
		st.jump_ask = 0.0
		s.velocity = l.out * t.ladder_jump_out + Vector3.UP * launch(.4, t.gravity, delta)
		s.moved.emit("jump")
		return
	if cmd.slide:  # lets go
		_leave_ladder(s)
		s.velocity = Vector3.ZERO
		return
	var up := clampf(-wish.dot(l.out) * 1.4, -1, 1)
	var look := Basis(Vector3.UP, st.yaw) * Vector3.FORWARD
	if st.pitch < -.7 and look.dot(l.out) < -.3:
		up = -up
	if st.on_floor and up < 0.0 and here.y < .5:
		_leave_ladder(s)
		return
	var aside := l.out.cross(Vector3.UP)
	if left < .02 and up >= 0.0:  # at the top: step off on to the floor
		if here.z < -.75:
			_leave_ladder(s)
			s.velocity = -l.out * 2.0
			return
		s.velocity = -l.out * 3.5 + Vector3.UP * minf(1.0, maxf(0.0, left + .04) / delta) - aside * here.x * 6
		return
	# Back to the middle of the ladder, and not down through the edge of the floor.
	var pull := (-l.out * here.z - aside * here.x).limit_length(3.5 * delta) / delta
	var rate: float = t.ladder_up * up if up > 0.0 else (t.ladder_slide if cmd.sprint else t.ladder_down) * up
	if here.z < -.1 and left < .3:
		rate = maxf(0.0, rate)
	s.velocity = pull + Vector3.UP * minf(rate, maxf(0.0, left + .03) / delta)


static func _leave_ladder(s: Soldier) -> void:
	var st := s.state
	st.move = PlayerState.Move.NORMAL
	st.ladder_wait = .35
	st.wall_normal = Vector3.ZERO
	st.origin_y = s.global_position.y
	st.coyote = 0.0
