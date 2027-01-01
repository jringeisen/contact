extends Node3D
## Whether a bullet hits a head wherever it is seen: in every pose, over the top of a hill and as far as the eye reaches.
## Run with a screen, since bodies are only posed then: godot --path . res://tests/heads.tscn
## Soldiers move by recordings if models/motions.res is there, and otherwise by what stands in for them. The head must be hit either way,
## so this goes through both, and says so if it cannot.

const POSES := ["stand", "stand aim", "stand aim up", "stand aim down", "stand run", "stand strafe", "stand sprint", "crouch", "crouch aim", "crouch aim up", "crouch aim down",
		"crouch run", "crouch strafe", "crouch strafe left", "crouch back", "slide .15", "slide .35", "slide .58", "prone", "prone aim"]
const GUNS := ["m4", "glock", "rpg7"]  ## each kind is held in its own way, and the body with it
const MOMENTS := 4  ## looked at in each pose, as heads bob

var fails := 0


func check(good: bool, what: String) -> void:
	print("ok    " if good else "FAIL  ", what)
	fails += int(not good)


func _ready() -> void:
	seed(3)
	var m := Match.new()
	m.level = Levels.make("island")
	add_child(m.level)
	add_child(m)
	m.set_physics_process(false)
	var fx := Effects.new()
	add_child(fx)
	var by := _someone(m, 0, "m82")
	var foe := _someone(m, 1, "m4")
	for i in 3:
		await get_tree().physics_frame
	var here: Vector3 = m.level.land.on(Vector2(0, 45)) + Vector3.UP * 40.0  # nothing in the way up there
	if not Motions.on():
		print("no models/motions.res, so this only tries soldiers as they move without it, which is not how a release has them")
	for recorded: bool in [true, false] if Motions.on() else [false]:
		Tuning.feedback().recorded_soldiers = recorded
		for gun: String in GUNS:
			var one := _someone(m, 1, gun)
			var v := SoldierView.new()
			v.setup(one, fx, "us", true)
			add_child(v)
			v.set_process(false)
			for pose: String in POSES:
				await _head_on(one, v, pose, here, "%s, %s, " % ["recorded" if recorded else "plain", gun])
			v.queue_free()
			one.spawn(Vector3(0, 60, 0), 0.0)
	_far_off(m, by, foe)
	_ground(m.level)
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)


func _someone(m: Match, team: int, gun: String) -> Soldier:
	var s := m.add_soldier("S%d" % team, team, true, WeaponStats.from_table(gun))
	s.set_physics_process(false)
	s.spawn(Vector3(0, 60, 0), 0.0)
	return s


## Shoots at the corners of the head as drawn, from the front, a side and behind, at a few moments.
func _head_on(foe: Soldier, v: SoldierView, pose: String, at: Vector3, who: String) -> void:
	foe.spawn(at, .7)
	var st := foe.state
	st.crouch_amount = 0.0 if pose.begins_with("stand") or pose.begins_with("slide") else 1.0
	st.prone_amount = 1.0 if pose.begins_with("prone") else 0.0
	st.lie_yaw = st.yaw
	st.aim_amount = 1.0 if "aim" in pose else 0.0
	st.sprinting = "sprint" in pose or "slide" in pose
	st.on_floor = true
	st.pitch = .4 if "up" in pose else -.4 if "down" in pose else 0.0
	_go(foe, Vector3(0, 0, -6.5 if st.sprinting else -2.0 if "run" in pose else 2.0 if "back" in pose else 0.0)
			+ Vector3.RIGHT * (-2.0 if "left" in pose else 2.0 if "strafe" in pose else 0.0))
	for i in 90:
		v._process(1 / 60.0)
	if "slide" in pose:  # out of a sprint and for as long as Mover has it, since the recording gets up again after that
		st.sprinting = false
		st.move = PlayerState.Move.SLIDE
		for i in roundi(float(pose.get_slice(" ", 1)) * 60):
			st.crouch_amount = minf(1.0, st.crouch_amount + Tuning.movement().crouch_rate * 2 / 60.0)
			_go(foe, Vector3.FORWARD * lerpf(9.0, 5.6, i / 36.0))
			v._process(1 / 60.0)
	var missed := 0
	var all := 0
	var over := [0, 0]  # of the topmost part, which is what shows above a wall or a hill: missed, all
	for moment in 1 if "slide" in pose else MOMENTS:
		for i in 11 if moment else 0:
			v._process(1 / 60.0)
		for i in 2:
			await RenderingServer.frame_post_draw
		var into: Transform3D = v._head.global_transform.affine_inverse()
		var corners := PackedVector3Array()
		var baked := v._body.mesh.bake_mesh_from_current_skeleton_pose()
		for k in baked.get_surface_count():
			for q: Vector3 in baked.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
				var w: Vector3 = v._body.mesh.global_transform * q
				var l := into * w
				if l.y > .06 and l.length() < .32:
					corners.append(w)
		var top := -INF
		for w in corners:
			top = maxf(top, w.y)
		for turn: float in [0.0, PI / 2, PI]:
			var from := at + Vector3.UP * foe.eye_height() + Basis(Vector3.UP, st.yaw + turn) * Vector3.FORWARD * 60.0
			for w in corners:
				var miss := int(Soldier._meet_body(from, from.direction_to(w), foe.feet(), foe.height(), foe.lie(), 0.0, foe.head()) == INF)
				missed += miss
				all += 1
				if w.y > top - .08:
					over[0] += miss
					over[1] += 1
	var share := missed / maxf(1.0, all) * 100
	var high: float = over[0] / maxf(1.0, over[1]) * 100
	check(all > 1500 and share < 8.0 and high < 5.0, "%s%s: %.1f%% of the head as drawn is not hit, and %.1f%% of its top" % [who, pose, share, high])


## Has them move, given as right and back.
func _go(s: Soldier, way: Vector3) -> void:
	s.velocity = Basis(Vector3.UP, s.state.yaw) * way
	s.state.velocity = s.velocity


## One shot to the head kills, right to the far side of the island, also when only the head of someone crouching shows.
func _far_off(m: Match, by: Soldier, foe: Soldier) -> void:
	for far: float in [60.0, 190.0, 260.0, 420.0]:
		var at := Vector3(-200, 150, 0)
		foe.spawn(at + Vector3.RIGHT * far, 0.0)
		foe.state.crouch_amount = 1.0
		by.spawn(at, 0.0)
		m.past[foe].clear()
		var hurt := {}
		by._trace(by.eye(), by.eye().direction_to(foe.head() + Vector3.UP * .1), hurt)
		check(hurt.has(foe) and hurt[foe][1] and hurt[foe][0] >= 100.0, "top of a crouching head at %d m: %s" % [far, hurt.get(foe, "missed")])


## The hills are drawn exactly as they stop bullets, from any distance.
func _ground(level: Level) -> void:
	var drawn := level.find_children("*", "MeshInstance3D", false, false).filter(func(n: MeshInstance3D) -> bool: return n.get_active_material(0) == level._ground)
	check(drawn.size() > 30, "%d pieces of ground" % drawn.size())
	check(drawn.all(func(n: MeshInstance3D) -> bool: return n.visibility_range_begin == 0.0 and n.visibility_range_end == 0.0), "each is drawn the same from near and far")
	check(level.get_node("Ground").get_child_count() == drawn.size(), "and is as solid as it is drawn")
