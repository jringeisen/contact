extends Node3D
## Lying down: getting there and back, room for the legs, what bullets hit, and a mounted bipod.
## Run: godot --headless --fixed-fps 60 --path . res://tests/prone.tscn [-- down room bullets bipod looks online]

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd


class Yard extends Match:
	func _step(delta: float) -> void:  # without the level's edges
		for x in soldiers:
			if x.state.alive:
				x.step(brains[x].command(delta), delta)


const T := 1.0 / 60
const YARD := Vector3(-300, .02, 0)

var game: Yard
var hand := Hand.new()
var other := Hand.new()
var s: Soldier
var foe: Soldier
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func fresh(at := YARD, yaw := 0.0) -> void:
	hand.cmd = PlayerCommand.new()
	hand.cmd.yaw = yaw
	s.spawn(at, yaw)
	await tick(5)


func lie_down(at := YARD, yaw := 0.0) -> void:
	await fresh(at, yaw)
	hand.cmd.prone = true
	await tick(60)


func block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	body.add_child(c)
	add_child(body)
	body.global_position = at + Vector3.UP * size.y / 2


func _ready() -> void:
	game = Yard.new()
	game.level = Level.new()
	add_child(game)
	s = game.add_soldier("A", 0, false)
	foe = game.add_soldier("B", 1, false)
	game.brains[s] = hand
	game.brains[foe] = other
	block(YARD + Vector3(0, -1.02, 0), Vector3(100, 1, 100))
	block(YARD + Vector3(10, 0, 0), Vector3(6, 3, .3))  # a wall
	block(YARD + Vector3(20, -.02, 0), Vector3(4, .2, 4))  # a low step
	block(YARD + Vector3(30, .9, 0), Vector3(4, .3, 4))  # a slab 0.9 m up, to crawl under
	block(YARD + Vector3(-20, -.02, 0), Vector3(6, 3, 6))  # a roof
	foe.spawn(YARD + Vector3(0, 0, 40), 0)
	await tick(3)
	var only := OS.get_cmdline_user_args()
	for f: String in only if only else PackedStringArray(["down", "room", "bullets", "bipod", "looks", "online"]):
		await call(f)
	print("%d failures" % failures)
	await get_tree().process_frame
	var level := game.level
	game.free()
	level.free()
	get_tree().quit(1 if failures else 0)


func down() -> void:
	await fresh()
	hand.cmd.prone = true
	var n := 0
	while s.state.prone_amount < 1.0 and n < 120:
		await tick()
		n += 1
	check(n * T > .3 and n * T < .7, "lies down in %.2f s, eye %.2f m up" % [n * T, s.eye_height()])
	hand.cmd.move = Vector2(0, 1)
	await tick(40)
	check(absf(s.velocity.z) > .5 and absf(s.velocity.z) < 1.2, "crawls at %.2f m/s" % -s.velocity.z)
	hand.cmd.sprint = true
	hand.cmd.jump = true
	await tick(10)
	hand.cmd.jump = false
	check(not s.state.sprinting and s.state.on_floor and s.state.prone_amount == 1.0, "cannot sprint or jump from there")
	hand.cmd = PlayerCommand.new()
	hand.cmd.crouch = true
	await tick(40)
	check(s.state.prone_amount == 0.0 and s.state.crouch_amount == 1.0, "gets up to a crouch")
	hand.cmd.prone = true
	await tick(60)
	hand.cmd = PlayerCommand.new()
	n = 0
	while (s.state.prone_amount > 0.0 or s.state.crouch_amount > 0.0) and n < 120:
		await tick()
		n += 1
	check(n * T < .8, "stands up in %.2f s" % (n * T))
	await fresh()
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.sprint = true
	await tick(30)
	hand.cmd.prone = true
	await tick(50)
	check(s.state.prone_amount == 1.0, "goes down out of a sprint")


func room() -> void:
	await lie_down(YARD + Vector3(10, 0, -.8))  # its back to the wall
	check(s.state.prone_amount == 0.0 and s.state.crouch_amount == 1.0, "only crouches with a wall close behind")
	hand.cmd.move = Vector2(0, 1)
	await tick(40)
	hand.cmd.move = Vector2.ZERO
	await tick(40)
	check(s.state.prone_amount == 1.0, "and lies down once it has gone far enough from it")
	await lie_down(YARD + Vector3(10, 0, -2.2))
	hand.cmd.move = Vector2(0, -1)
	var back := s.global_position.z
	await tick(200)
	var boots := (s.global_position + s.lie()).z - YARD.z
	check(s.global_position.z > back + .05 and boots < -.1, "crawling back stops with the boots %.2f m from the wall" % (-.15 - boots))
	hand.cmd.move = Vector2.ZERO
	await lie_down(YARD + Vector3(10, 0, -1.2))
	check(s.state.prone_amount == 1.0 and absf(s.state.lie_yaw) > .3, "nearer to it, the legs go %.0f degrees to one side" % rad_to_deg(absf(s.state.lie_yaw)))
	await lie_down(YARD + Vector3(10, 0, -.6), PI)  # facing the wall, body away from it
	hand.cmd.yaw = PI + .8
	await tick(60)
	check(s.state.prone_amount == 1.0 and absf(angle_difference(s.state.lie_yaw, hand.cmd.yaw)) < .02, "turns with the view where there is room")
	hand.cmd.yaw = 0.0
	await tick(60)
	check(s.state.prone_amount == 0.0, "gets up rather than put its legs through the wall")
	await lie_down(YARD + Vector3(-20, 3, -2.7), 0.0)
	check(s.state.prone_amount == 1.0, "lies on a roof looking out over its edge")
	hand.cmd.yaw = PI * .99
	await tick(90)
	check(s.state.prone_amount == 0.0 and s.global_position.y > 2.9, "but not with its legs over that edge")
	await lie_down(YARD + Vector3(20, 0, -2.9))  # boots on the step
	check(s.state.prone_amount == 1.0 and absf(s.state.lie_rise - .18) < .03, "its boots rest %.2f m higher on a step behind" % s.state.lie_rise)
	await lie_down(YARD + Vector3(30, 0, 3.6))
	hand.cmd.move = Vector2(0, 1)
	await tick(200)
	hand.cmd.prone = false
	hand.cmd.move = Vector2.ZERO
	await tick(60)
	check(s.state.prone_amount == 1.0 and absf(s.global_position.z - YARD.z) < 2.0, "crawls under a slab 0.9 m up, and stays down there")


func hit(from: Vector3, at: Vector3) -> Dictionary:
	var hurt := {}
	foe.global_position = from - Vector3.UP * foe.eye_height()
	foe._trace(from, (at - from).normalized(), hurt)
	return hurt


func bullets() -> void:
	foe.next_weapon = WeaponStats.from_table("m4")
	foe.spawn(YARD + Vector3(0, 0, -20), PI)
	await lie_down()
	await tick(2)
	var base := foe.weapon.damage_at(3.0)
	var here := s.global_position
	check(hit(here + Vector3(0, 1, -4), here + Vector3(0, .9, 0)).is_empty(), "a shot at chest height passes over")
	var head := hit(here + Vector3(0, .38, -4), here + Vector3(0, .38, 0))
	check(s in head and head[s][1], "one at the face counts as a headshot")
	for spot: Array in [[.5, 1.0, "the back"], [1.3, foe.weapon.limb_multiplier, "a leg"]]:
		var struck := hit(here + Vector3(3, 1.5, spot[0]), here + Vector3(0, .2, spot[0]))
		check(s in struck and not struck[s][1] and absf(struck[s][0] - base * spot[1]) < .01, "one from the side hits %s" % spot[2])
	check(hit(here + Vector3(3, .2, 1.9), here + Vector3(0, .2, 1.9)).is_empty(), "and misses behind the boots")
	check(hit(here + Vector3(3, .2, -.4), here + Vector3(0, .2, -.4)).is_empty(), "and ahead of the head")
	check(foe.game.clear(foe.eye(), s.heart()), "what bots aim at is in the open")
	s.state.health = 100
	game.explode(here + Vector3(0, .1, 3.0), foe)
	check(s.state.health < 100, "a blast behind the boots hurts (%d left)" % s.state.health)
	foe.spawn(YARD + Vector3(0, 0, 40), 0)


## How far a gun climbs over a few shots, in degrees, without anyone holding it down.
func climb(gun: String, build: Dictionary, prone: bool, crouch := false) -> float:
	s.next_weapon = WeaponStats.from_table(gun, {"attachments": build})
	await fresh()
	hand.cmd.prone = prone
	hand.cmd.crouch = crouch
	hand.cmd.aim = true
	await tick(90)
	var sum := [0.0]
	var add := func(up: float, _side: float) -> void: sum[0] += rad_to_deg(up)
	s.kicked.connect(add)
	for i in 3:
		hand.cmd.fire = true
		await tick(2)
		hand.cmd.fire = false
		await tick(110)
	s.kicked.disconnect(add)
	return sum[0]


func bipod() -> void:
	for gun: String in ["m24", "m82", "svd", "m249", "m16"]:
		var stood: float = await climb(gun, {}, false)
		var plain: float = await climb(gun, {}, true)
		var knelt: float = await climb(gun, {"grip": "bipod"}, false, true)
		var on_legs: float = await climb(gun, {"grip": "bipod"}, true)
		check(s.state.mount == 1.0 and on_legs < knelt * .7 and knelt < stood and plain < stood,
				"%s climbs %.1f° standing, %.1f° lying, %.1f° crouched with a bipod, %.1f° mounted" % [gun, stood, plain, knelt, on_legs])
	s.next_weapon = WeaponStats.from_table("m24", {"attachments": {"grip": "bipod"}})
	await lie_down()
	check(s.state.mount == 1.0, "mounts by itself when lying still")
	hand.cmd.move = Vector2(0, 1)
	await tick(20)
	check(s.state.mount == 0.0, "comes off the ground to crawl")
	hand.cmd.move = Vector2.ZERO
	await tick(40)
	var span := []
	for way: float in [1.0, -1.0]:
		var pitch := 0.0
		while absf(pitch) < 1.4:
			hand.cmd.pitch = pitch
			await tick(24)
			if s.state.mount < 1.0:
				break
			pitch += way * .035
		span.append(rad_to_deg(pitch))
	check(span[0] > 10 and span[0] < 40 and span[1] < -8, "stays on its legs from %.0f to %.0f degrees" % [span[1], span[0]])
	hand.cmd.pitch = 0.0
	await tick(40)
	hand.cmd.slot = 1
	await tick(60)
	check(s.state.mount == 0.0, "not with the pistol out")
	await lie_down(YARD + Vector3(-20, 3, -2.9), 0.0)
	check(s.state.prone_amount == 1.0 and s.state.mount == 0.0, "nor with the legs over the edge of a roof")


## The model's feet: on the ground, and still while the gun moves a little.
func looks() -> void:
	var effects := Effects.new()
	add_child(effects)
	for gun: String in ["m24", "m82", "svd", "m249", "m16"]:
		s.next_weapon = WeaponStats.from_table(gun, {"attachments": {"grip": "bipod"}})
		await fresh()
		var input := LocalInput.new()
		var own := FirstPersonView.new()
		own.setup(s, input, effects, "us")
		var seen := SoldierView.new()
		seen.setup(s, effects, "us")
		for v: Node3D in [own, seen]:
			add_child(v)
			v.set_process(false)
		hand.cmd.prone = true
		var off := 0.0
		var slip := 0.0
		var before := {}
		var stood := {}
		for t in 260:
			await tick()
			hand.cmd.aim = t > 150
			hand.cmd.yaw = clampf((t - 180) / 60.0, 0, 1) * .10
			input.yaw = hand.cmd.yaw
			for v: Node3D in [own, seen]:
				v._process(T)
				if t < 100:
					continue
				var feet: Array = v.rifle.bipod.feet()
				for i in 2:
					off = maxf(off, absf(feet[i].y - YARD.y + .02))
					if before.has(v):
						slip = maxf(slip, feet[i].distance_to(before[v][i]) if v.rifle.bipod._feet[i][1] < 0.0 and stood[v][i] else 0.0)
				before[v] = feet
				stood[v] = v.rifle.bipod._feet.map(func(f: Array) -> bool: return f[1] < 0.0)
		check(off < .045 and slip < .012, "%s: both feet stay on the ground (%.1f cm off at most, stepping) and do not slide (%.1f cm)" % [gun, off * 100, slip * 100])
		var low := 9.0
		for m: MeshInstance3D in own.rifle.find_children("*", "MeshInstance3D", true, false):
			if not own.rifle.bipod.is_ancestor_of(m):
				low = minf(low, (m.global_transform * m.get_aabb()).position.y - YARD.y + .02)
		print("      lowest part of the gun is %.2f m up" % low)
		own.free()
		seen.free()
		input.free()
	effects.free()


## What is sent to others, and starting again from the host's word.
func online() -> void:
	s.next_weapon = WeaponStats.from_table("m24", {"attachments": {"grip": "bipod"}})
	await lie_down(YARD, .7)
	hand.cmd.prone = true
	check(Wire.as_sent(hand.cmd).prone, "the command survives being sent")
	var row: Dictionary = Wire.unpack_match(Wire.pack_match(1, game, s, 0), 1, 2).soldiers[0]
	check(row.prone_amount == 1.0 and row.mount == 1.0 and absf(row.lie_yaw - .7) < .01, "so does how a soldier lies")
	var saved := s.save()
	var cmds := []
	var ends := []
	for i in 60:
		var c := PlayerCommand.new()
		c.prone = i < 40
		c.yaw = .7 + i * .03
		c.move = Vector2(0, 1 if i > 10 else 0)
		cmds.append(c)
	for again in 2:
		s.load_save(saved)
		for c: PlayerCommand in cmds:
			s.step(c, T)
		ends.append(s.save())
	check(not Soldier.differs(ends[0], ends[1]), "the same commands end in the same place when played again")
