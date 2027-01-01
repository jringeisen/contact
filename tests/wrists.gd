extends Node3D
## How far each wrist is bent, for every gun and way of holding it: a soldier's as others see it, and the player's own.
## Run: godot --headless --path . res://tests/wrists.tscn -- [gun ...]
## Each wrist is in degrees: altogether, then sideways (towards the little finger is positive) and back (towards the palm is positive).
## A pistol that bends one too far fails, and so does any gun but the launcher whose right wrist does when a soldier stands and aims, or in the player's own view.
## The rest are only told of as "bent": one hold has to do for every pose, so sprinting or lying down some wrists still are.
## Without models/motions.res the arms are laid out more plainly and nothing fails for being bent.

const LIMIT := 55.0  ## about as far as a wrist goes before it looks broken
const HOLDING := 35.0  ## the same on average while a grenade is held ready
const JUMP := .15  ## metres an elbow moves in one frame at most
const POSES := ["stand", "aim", "run", "sprint", "crouch", "up", "down", "prone", "prone_aim"]

var _bad := 0


func _ready() -> void:
	Profile.path = "user://test_wrists.json"
	var guns := Array(OS.get_cmdline_user_args())
	if guns.is_empty():
		guns = Armory.for_sale()
	var game := Match.new()
	game.level = Level.new()  # never built, only asked for its edges and ladders
	game.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(game)
	var effects := Effects.new()
	add_child(effects)
	for gun: String in guns:
		var held := WeaponStats.from_table(gun)
		var second := Armory.sidearm(gun)
		for own: bool in [false, true]:
			for pose: String in (["hip", "aim", "prone", "prone_aim"] if own else POSES):
				var s := Soldier.new()
				s.setup(game, 0, "Voss", 0, not own, WeaponStats.from_table("m4") if second else held, held if second else WeaponStats.from_table("glock"))
				add_child(s)
				s.set_physics_process(false)
				s.spawn(Vector3.ZERO, 0.0)
				var st := s.state
				st.slot = 1 if second else 0
				s.weapon = s.guns[st.slot]
				st.on_floor = true
				st.aim_amount = 1.0 if pose.ends_with("aim") else 0.0
				st.sprinting = pose == "sprint"
				st.crouch_amount = 1.0 if pose == "crouch" or pose.begins_with("prone") else 0.0
				st.prone_amount = 1.0 if pose.begins_with("prone") else 0.0
				st.pitch = {"up": .6, "down": -.6}.get(pose, 0.0)
				s.velocity = {"run": Vector3(0, 0, -4.5), "sprint": Vector3(0, 0, -6.5)}.get(pose, Vector3.ZERO)
				var v: Node3D
				if own:
					v = FirstPersonView.new()
					v.setup(s, LocalInput.new(), effects, "us")
				else:
					v = SoldierView.new()
					v.setup(s, effects, "us")
				add_child(v)
				v.set_process(false)
				for i in 97:
					v._process(1 / 60.0)
				var bends := []
				for left: bool in [false, true]:
					var hand: HandModel
					var along: Vector3
					if own:
						hand = v._left_hand if left else v._right_hand
						along = (v._left_arm if left else v._right_arm).basis.z
					else:
						hand = v._body.hands[0 if left else 1]
						along = v._limbs[2 if left else 3][1].transform.basis.y
					bends.append(_bend(hand.basis, along, left))
				_tell("%s %s %s" % [gun, "own" if own else "seen", pose], second and gun != "rpg7" and Motions.on(), (own or pose == "aim") and gun != "rpg7" and Motions.on(), bends)
				v.free()
				s.free()
		_follow(gun, game, effects)
	print("%d things wrong" % _bad)
	get_tree().quit(1 if _bad else 0)


## Takes a soldier through aiming, looking up and down, sprinting and a reload, and looks for an elbow that jumps. Then
## through a throw, and looks at the wrist while the grenade is held. The swing itself bends it further for a few frames.
func _follow(gun: String, game: Match, effects: Effects) -> void:
	var held := WeaponStats.from_table(gun)
	var second := Armory.sidearm(gun)
	var s := Soldier.new()
	s.setup(game, 0, "Voss", 0, true, WeaponStats.from_table("m4") if second else held, held if second else WeaponStats.from_table("glock"))
	add_child(s)
	s.set_physics_process(false)
	s.spawn(Vector3.ZERO, 0.0)
	var st := s.state
	st.slot = 1 if second else 0
	s.weapon = s.guns[st.slot]
	st.on_floor = true
	var v := SoldierView.new()
	v.setup(s, effects, "us")
	add_child(v)
	v.set_process(false)
	var was := []
	var most := [0.0, 0.0]
	var when := [0, 0]
	var bent := 0.0
	var frames := 0
	var frag := Armory.equipment("frag")
	for i in 780:
		var t := i / 60.0
		st.aim_amount = smoothstep(1.5, 1.7, t) * (1 - smoothstep(5.0, 5.2, t))
		st.pitch = sin((t - 2.0) * 2.5) * 1.1 if t > 2.0 and t < 4.5 else 0.0
		st.sprinting = t > 5.5 and t < 6.5
		s.velocity = Vector3(0, 0, -6.5) if st.sprinting else Vector3.ZERO
		st.reload_total = 2.0
		st.reload_left = clampf(9.5 - t, 0, 2) if t > 7.5 else 0.0
		if t >= 10.0 and t < 12.0 + frag.throw_s:
			st.action = PlayerState.Act.COOK if t < 12.0 else PlayerState.Act.THROW
			st.action_total = 4.0 if t < 12.0 else frag.throw_s
			st.action_left = st.action_total - (t - (10.0 if t < 12.0 else 12.0))
		else:
			st.action = PlayerState.Act.NONE
		v._process(1 / 60.0)
		if t > 10.5 and t < 12.0:
			bent += _bend(v._body.hands[0].basis, v._limbs[2][1].transform.basis.y, true).z
			frames += 1
		var now := [v._limbs[2][1].position, v._limbs[3][1].position]
		if i > 60 and t < 10.0:
			for k in 2:
				var far: float = now[k].distance_to(was[k])
				if far > most[k]:
					most[k] = far
					when[k] = i
		was = now
	var fine: bool = maxf(most[0], most[1]) < JUMP
	_bad += int(not fine)
	print("%s %-24s left elbow %.3f m in a frame at %.1f s, right %.3f at %.1f" % ["ok  " if fine else "FAIL", gun + " moving", most[0], when[0] / 60.0, most[1], when[1] / 60.0])
	var straight := bent / frames < HOLDING or not Motions.on() or gun == "rpg7"
	_bad += int(not straight)
	print("%s %-24s left %4.0f on average" % ["ok  " if straight else "FAIL", gun + " grenade in hand", bent / frames])
	v.free()
	s.free()


## Sideways, back, and altogether.
func _bend(hand: Basis, along: Vector3, left: bool) -> Vector3:
	var arm := hand.orthonormalized().inverse() * along.normalized()
	return Vector3(rad_to_deg(asin(clampf(-arm.y, -1, 1))), rad_to_deg(asin(clampf(-arm.x if left else arm.x, -1, 1))), rad_to_deg(arm.angle_to(Vector3.BACK)))


## second: whether either wrist fails if bent too far. right: whether the right one does.
func _tell(what: String, second: bool, right: bool, bends: Array) -> void:
	var worst := maxf(bends[0].z, bends[1].z)
	var says := "ok  " if worst < LIMIT else "FAIL" if second or (right and bends[0].z >= LIMIT) else "bent"
	_bad += int(says == "FAIL")
	print("%s %-24s right %4.0f (%4.0f %4.0f)   left %4.0f (%4.0f %4.0f)" % [says, what, bends[0].z, bends[0].x, bends[0].y, bends[1].z, bends[1].x, bends[1].y])
