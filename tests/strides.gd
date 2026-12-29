extends Node3D
## Measures how soldiers move their feet and hands, as others see them: whether a boot on the ground
## stays put, whether anything goes into the ground, and whether anything jumps from one place to another.
## Run: godot --headless --fixed-fps 60 --path . res://tests/strides.tscn

const WAYS := {"walk": Vector2(0, .3), "run": Vector2(0, 1), "sprint": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0), "ahead_left": Vector2(-1, 1),
		"back": Vector2(0, -1), "back_right": Vector2(1, -1), "aim_ahead": Vector2(0, 1), "aim_left": Vector2(-1, 0), "crouch": Vector2(0, 1), "crouch_right": Vector2(1, 0), "crouch_back": Vector2(0, -1)}

var failures := 0


class Puppet:
	var cmd := PlayerCommand.new()
	func command(_delta: float) -> PlayerCommand:
		return cmd


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	failures += 0 if ok else 1


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	seed(3)
	var ground := StaticBody3D.new()
	ground.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = Vector3(90, 1, 60)
	ground.add_child(c)
	ground.position.y = -.5
	add_child(ground)
	var m := Match.new()
	m.level = Level.new()
	add_child(m)
	var effects := Effects.new()
	add_child(effects)
	var a := m.add_soldier("Voss", 0, false, WeaponStats.from_table("m4"))
	m.add_soldier("Foe", 1, false).spawn(Vector3(40, 0, 25), 0)
	var p := Puppet.new()
	m.brains[a] = p
	var v := SoldierView.new()
	a.spawn(Vector3.ZERO, 0)
	v.setup(a, effects, "us")
	add_child(v)
	v.set_process(false)

	print("%-13s %6s %8s %8s %8s %8s" % ["", "m/s", "slip m/s", "boot low", "knee low", "steps/s"])
	for way: String in WAYS:
		p.cmd = PlayerCommand.new()
		p.cmd.move = WAYS[way]
		p.cmd.sprint = way == "sprint"
		p.cmd.crouch = way.begins_with("crouch")
		p.cmd.aim = way.begins_with("aim")
		a.spawn(Vector3(0, .02, 0), 0)
		var slip := []
		var boot := 9.0
		var knee := 9.0
		var steps := 0
		var before := []
		var down := [false, false]
		for t in 170:
			await get_tree().physics_frame
			v._process(1 / 60.0)
			var now := _soles(v)
			if t > 50:
				for i in 2:
					boot = minf(boot, minf(now[i][0].y, now[i][1].y))
					knee = minf(knee, v._limbs[i][1].global_position.y)
					# The part of the boot nearest the ground, while it is on it.
					var low := 0 if now[i][0].y < now[i][1].y else 1
					var on: bool = now[i][low].y < .025
					if on and down[i]:
						slip.append(Vector2(now[i][low].x - before[i][low].x, now[i][low].z - before[i][low].z).length() * 60)
					if on and not down[i]:
						steps += 1
					down[i] = on
			before = now
		slip.sort()
		var typical: float = slip[slip.size() / 2] if slip else 0.0
		var speed := Vector2(a.velocity.x, a.velocity.z).length()
		print("%-13s %6.2f %8.2f %8.3f %8.3f %8.1f" % [way, speed, typical, boot, knee, steps / 2.0])
		check(typical < .22 * speed, "%s: a boot on the ground stays put" % way)
		check(boot > -.045 and knee > .06, "%s: nothing goes into the ground" % way)

	# Everything at once, at random, with a pistol and then a launcher as the second gun: nothing may jump.
	for second: String in ["glock", "rpg7"]:
		a.next_sidearm = WeaponStats.from_table(second)
		a.spawn(Vector3(0, .02, 0), 0)
		a.state.reserve = 9000
		p.cmd = PlayerCommand.new()
		for i in 30:  # let him get over being put somewhere else
			await get_tree().physics_frame
			v._process(1 / 60.0)
		var most := {}
		var was := {}
		var off := 0.0
		var turn := 0.0
		var dice := RandomNumberGenerator.new()  # its own, so that a new sound elsewhere does not change the walk
		dice.seed = 3
		var lying := RandomNumberGenerator.new()
		lying.seed = 5
		for t in 3600:
			if t % 24 == 0:
				p.cmd.move = Vector2(dice.randi_range(-1, 1), dice.randi_range(-1, 1))
				p.cmd.sprint = dice.randf() < .3
				p.cmd.crouch = dice.randf() < .25
				p.cmd.aim = dice.randf() < .4
				p.cmd.reload = dice.randf() < .2
				p.cmd.fire = dice.randf() < .3
				p.cmd.slot = int(dice.randf() < .15)
				turn = dice.randf_range(-.06, .06)
			if t % 72 == 0:
				p.cmd.prone = lying.randf() < .3
			p.cmd.jump = t % 97 == 0
			p.cmd.yaw += turn
			p.cmd.pitch = sin(t * .013) * .9
			if t % 600 == 599:
				a.spawn(Vector3(0, .02, 0), p.cmd.yaw)
				was = {}
			await get_tree().physics_frame
			v._process(1 / 60.0)
			if a.state.aim_amount == 1 and not a.state.reloading() and not a.state.busy() and v._aim > .97 and a.state.prone_amount == 0.0:
				# Recorded, the body turns after the gun; otherwise the gun turns with the body.
				var ahead := angle_difference(v._body_yaw, a.state.yaw) if v._acted_arms == 1.0 else 0.0
				off = maxf(off, (-v.rifle.basis.orthonormalized().z).angle_to(Basis.from_euler(Vector3(a.state.pitch, ahead, 0)) * Vector3.FORWARD))
			var at := {"left foot": v._feet[0].position, "right foot": v._feet[1].position, "head": v._pelvis.transform * v._torso.transform * v._head.position, "hips": v._pelvis.position,
					"left hand": v._body.hands[0].position, "right hand": v._body.hands[1].position}
			for part: String in at:
				if was:
					var d: float = at[part].distance_to(was[part])
					if d > most.get(part, [0.0])[0]:
						most[part] = [d, t, a.state.move, a.state.slot, a.state.reloading()]
			was = at
		for part: String in most:
			var limit: float = {"head": .12, "hips": .12, "right hand": .45}.get(part, .36)  # that hand goes from gun to gun
			check(most[part][0] < limit, second + ": the %s never jumps: %.0f cm in one frame at most %s" % [part, most[part][0] * 100, most[part].slice(1)])
		check(off < .08, second + ": an aimed gun points where the player looks, within %.1f degrees" % rad_to_deg(off))
	# Hurt again and again, as by a machine gun: the chest gives, and does not jump.
	p.cmd = PlayerCommand.new()
	a.spawn(Vector3(0, .02, 0), 0)
	var before := Vector3.ZERO
	var rest := Vector3.ZERO
	var gave := 0.0
	var jump := 0.0
	for t in 110:
		await get_tree().physics_frame
		if t >= 60 and t < 84 and t % 6 == 0:
			a.take_damage(5, Vector3(0, 1.5, -10))
		v._process(1 / 60.0)
		var head: Vector3 = v._pelvis.transform * v._torso.transform * v._head.position + v._pelvis.basis * v._torso.basis * Vector3(0, 0, -.3)
		if t == 59:
			rest = head
		if t >= 60:
			gave = maxf(gave, head.distance_to(rest))
			jump = maxf(jump, head.distance_to(before))
		before = head
	print("a hit moves the chest %.1f cm, at most %.1f in one frame" % [gave * 100, jump * 100])
	check(jump < .08, "being hit does not make anyone jump")
	if Motions.on():
		check(gave > .03, "being hit shows")
	print("%d failed" % failures)
	var level := m.level
	m.free()
	level.free()
	get_tree().quit(failures)


## Heel and ball of each boot.
func _soles(v: SoldierView) -> Array:
	return v._feet.map(func(f: Node3D) -> Array: return [f.global_transform * Vector3(0, 0, .10), f.global_transform * Vector3(0, 0, -.12)])
