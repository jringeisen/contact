class_name Drop
extends RefCounted
## Falling from a helicopter and hanging under a parachute. Like Mover it keeps everything in PlayerState, so
## that a tick can be played again.

const LANDING := 40.0  ## metres off the coast within which the wind turns people back
const LEVEL_OUT := .35  ## radians below level from which looking down dives


static func step(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.royale()
	var st := s.state
	st.move_time += delta
	st.on_floor = false
	st.sprinting = false
	st.aim_amount = 0.0
	st.origin_y = s.global_position.y
	var chute := st.move == PlayerState.Move.CHUTE
	var move := cmd.move.limit_length(1.0)
	var steep := clampf((-st.pitch - LEVEL_OUT) / .9, 0, 1) * maxf(0.0, move.y)
	var sink: float = lerpf(t.chute_sink, t.chute_dive, steep) if chute else lerpf(t.fall_sink, t.fall_dive, steep)
	var pace: float = t.chute_glide if chute else lerpf(t.fall_glide, t.fall_glide * .4, steep)
	var wish := Basis(Vector3.UP, st.yaw) * Vector3(move.x, 0, -move.y) * pace
	var level: Level = s.game.level
	if level.inland(s.global_position) < LANDING:  # never out to sea
		var home := level.homeward(s.global_position)
		wish += home * maxf(0.0, pace * 1.1 - wish.dot(home))
	var flat := Vector3(s.velocity.x, 0, s.velocity.z).move_toward(wish, (t.chute_turn if chute else t.fall_turn) * delta)
	var down := move_toward(s.velocity.y, -sink, (30.0 if chute and s.velocity.y < -sink else 22.0) * delta)
	if not chute and st.move_time > .4 and (cmd.jump or _ground_within(s, t.chute_opens)):
		st.move = PlayerState.Move.CHUTE
		st.move_time = 0.0
		s.moved.emit("chute")
	s.velocity = Vector3(flat.x, down, flat.z)
	var before := s.global_position.y
	s.move_and_slide()
	# On the ground, or caught on something too steep to stand on.
	if s.is_on_floor() or (s.get_slide_collision_count() > 0 and before - s.global_position.y < .01):
		st.move = PlayerState.Move.NORMAL
		st.on_floor = s.is_on_floor()
		st.move_time = 0.0
		st.origin_y = s.global_position.y
		s.velocity = Vector3(flat.x, 0, flat.z).limit_length(4.0)
		s.fit_layers()
		s.landed.emit(5.0)


static func _ground_within(s: Soldier, metres: float) -> bool:
	var from := s.global_position
	if from.y - maxf(0.0, s.game.level.floor_at(from)) < metres:
		return true
	return not s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * metres, Soldier.LAYER_WORLD)).is_empty()
