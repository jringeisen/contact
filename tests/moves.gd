extends Node3D
## Measures every way of moving and checks it against the targets.
## Run: godot --headless --fixed-fps 60 --path . res://tests/moves.tscn
## Any frame rate must print the same numbers; the last line sums them up.

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

const T := 1.0 / 60
const YARD := Vector3(-300, .05, 0)  ## a bare floor far from the level

var game: Match
var level: Level
var hand := Hand.new()
var s: Soldier
var failures := 0
var trail := []  ## every measured number, to compare frame rates
var said := []


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1
	trail.append(what)


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func flat() -> float:
	return Vector2(s.velocity.x, s.velocity.z).length()


## A press lasts one tick.
func press(what: String) -> void:
	hand.cmd.set(what, true)
	await tick()
	hand.cmd.set(what, false)


func fresh(at := YARD, yaw := 0.0, sprint := false) -> void:
	hand.cmd = PlayerCommand.new()
	hand.cmd.yaw = yaw
	s.spawn(at, yaw)
	await tick(5)
	if sprint:
		hand.cmd.move = Vector2(0, 1)
		hand.cmd.sprint = true
		await tick(30)


func block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	body.add_child(c)
	add_child(body)
	body.global_position = at + Vector3.UP * size.y / 2


class Yard extends Match:
	func _step(delta: float) -> void:  # without the level's edges
		for x in soldiers:
			x.step(brains[x].command(delta), delta)


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	game = Yard.new()
	game.level = level
	add_child(game)
	Tuning.reload()
	s = game.add_soldier("A", 0, false)
	game.brains[s] = hand
	s.moved.connect(func(how: String) -> void: said.append(how))
	block(YARD + Vector3(0, -1.05, 0), Vector3(200, 1, 200))
	block(YARD + Vector3(20, 0, 0), Vector3(1, 6, 60))  # a long wall
	for i in 3:
		block(YARD + Vector3(-20 - i * 10, 0, -10), Vector3(4, [1.0, 2.59, 1.3][i], 4))  # crate, container, block
	block(YARD + Vector3(-40, 2.6, -10), Vector3(4, 1, 4))  # a gap 1.3 m high above that block
	block(YARD + Vector3(-60, 0, -10), Vector3(6, 1.0, .24))  # a barrier
	for f: String in ["ground", "jumps", "slide", "thrust", "wall", "mantle", "chain", "yard", "switch", "replay"]:
		await call(f)
	print("%d failures, fingerprint %d" % [failures, hash(trail)])
	get_tree().quit(1 if failures else 0)


func ground() -> void:
	for sprint: bool in [false, true]:
		await fresh()
		hand.cmd.move = Vector2(0, 1)
		hand.cmd.sprint = sprint
		var target: float = 7.0 if sprint else 4.8
		var n := 0
		while flat() < target * .99 and n < 60:
			await tick()
			n += 1
		await tick(20)
		check(absf(flat() - target) < .02 and n * T <= .15, "%s %.2f m/s, reached in %.3f s" % ["sprint" if sprint else "run", flat(), n * T])
		hand.cmd.move = Vector2.ZERO
		var z := s.global_position.z
		n = 0
		while flat() > .01:
			await tick()
			n += 1
		check(n * T <= .1, "stops in %.3f s, %.2f m" % [n * T, z - s.global_position.z])
	await fresh(YARD, 0, true)
	await tick(600)
	check(flat() > 6.9, "still sprinting after 10 s")
	for what: String in ["fire", "aim"]:
		await fresh(YARD, 0, true)
		var shots := s.state.shots_fired
		hand.cmd.set(what, true)
		await tick()
		check(not s.state.sprinting, "%s cancels sprint at once" % what)
		if what == "fire":
			var n := 1
			while s.state.shots_fired == shots:
				await tick()
				n += 1
			check(absf(n * T - .2) < .02, "sprint to first shot %.3f s" % (n * T))


func top() -> float:
	var y := 0.0
	var n := 0
	while (n < 3 or not s.state.on_floor) and n < 200:
		await tick()
		n += 1
		y = maxf(y, s.global_position.y)
	return y - YARD.y + .05


func jumps() -> void:
	await fresh()
	await press("jump")
	var y: float = await top()
	check(absf(y - 1.0) < .03, "jump rises %.2f m" % y)
	# Coyote time: step off a crate.
	for late: int in [4, 9]:
		await fresh(YARD + Vector3(-20, 1.0, -10), 0)
		hand.cmd.move = Vector2(0, 1)
		while s.state.on_floor:
			await tick()
		await tick(late - 1)
		await press("jump")
		check((s.velocity.y > 3) == (late == 4), "jump %.3f s after the edge %s" % [late * T, "works" if late == 4 else "is too late"])
	# Buffer: ask just before landing.
	for early: float in [.06, .2]:
		Tuning.movement().advanced_movement = false
		await fresh()
		await press("jump")
		while s.velocity.y > 0 or s.global_position.y - YARD.y > -s.velocity.y * early - .05:
			await tick()
		await press("jump")
		var again := false
		for i in 14:
			await tick()
			again = again or s.velocity.y > 3
		check(again == (early < .1), "jump pressed %.2f s before landing %s" % [early, "counts" if early < .1 else "does not"])
		Tuning.movement().advanced_movement = true


func slide() -> void:
	await fresh(YARD, 0, true)
	var z := s.global_position.z
	await press("slide")
	var first := flat()
	var n := 1
	while s.state.move == PlayerState.Move.SLIDE:
		await tick()
		n += 1
	check(absf(first / 7.0 - 1.3) < .03 and absf(n * T - .6) < .03, "slide starts at %.2f m/s, lasts %.3f s, covers %.1f m, ends at %.2f m/s" % [first, n * T, z - s.global_position.z, flat()])
	await tick(6)
	check(flat() > 6.9 and s.state.sprinting, "and is back at %.2f m/s 0.1 s later" % flat())
	await fresh(YARD, 0, true)
	await press("slide")
	hand.cmd.aim = true
	hand.cmd.fire = true
	var shots := s.state.shots_fired
	await tick(18)
	check(s.state.move == PlayerState.Move.SLIDE and s.state.aim_amount == 1.0 and s.state.shots_fired > shots, "aims and fires during a slide")
	await fresh(YARD, 0, true)
	await press("slide")
	await tick(5)
	var before := flat()
	await press("jump")
	check(s.velocity.y > 4 and flat() >= before - .2, "jumps out of a slide at %.2f of %.2f m/s" % [flat(), before])


func thrust() -> void:
	await fresh()
	hand.cmd.jump_held = true
	await press("jump")
	var y: float = await top()
	check(absf(y - 2.2) < .06, "holding jump rises %.2f m, %d%% energy left" % [y, s.state.energy * 100])
	await fresh()
	hand.cmd.jump_held = true
	await press("jump")
	await tick(13)
	hand.cmd.jump_held = false
	var half: float = await top()
	check(half > 1.1 and half < y - .2, "letting go early rises %.2f m" % half)
	await fresh()
	var boosts := 0
	hand.cmd.jump_held = true
	for i in 8:
		said.clear()
		await press("jump")
		await top()
		if "thrust" in said:
			boosts += 1
		else:
			break
	check(s.state.energy < 1.0 and s.state.energy >= 0.0, "energy never passes its limits (%d%% after %d boosts in a row)" % [s.state.energy * 100, boosts])
	hand.cmd = PlayerCommand.new()
	s.state.energy = 0.0
	await tick(1)
	hand.cmd.jump_held = true
	await press("jump")
	y = await top()
	check(y < 1.05, "no boost without energy (%.2f m)" % y)
	s.state.energy = 0.0
	s.state.energy_wait = Tuning.movement().energy_wait
	hand.cmd = PlayerCommand.new()
	var n := 0
	while s.state.energy < 1.0:
		await tick()
		n += 1
	check(absf(n * T - 2.5) < .1, "energy refills in %.2f s" % (n * T))


## Runs beside the long wall and jumps.
func onto_wall() -> void:
	await fresh(YARD + Vector3(19.0, 0, 25), 0, true)
	hand.cmd.yaw = -.12
	await press("jump")
	for i in 40:
		if s.state.move == PlayerState.Move.WALL:
			return
		await tick()


func wall() -> void:
	await onto_wall()
	check(s.state.move == PlayerState.Move.WALL, "jumping beside a wall starts a wall run")
	var y := s.global_position.y
	hand.cmd.fire = true
	hand.cmd.sprint = false
	var shots := s.state.shots_fired
	var n := 1
	var slowest := 99.0
	while s.state.move == PlayerState.Move.WALL and n < 200:
		await tick()
		n += 1
		slowest = minf(slowest, flat())
	check(absf(n * T - 1.5) < .04, "wall run lasts %.2f s at %.1f m/s or more, height %+.2f m" % [n * T, slowest, s.global_position.y - y])
	check(s.state.shots_fired > shots + 5, "fires during a wall run")
	hand.cmd.fire = false
	await tick(3)
	check(s.state.move != PlayerState.Move.WALL, "does not grab the same wall again")
	await onto_wall()
	await tick(20)
	var x := s.global_position.x
	var before := flat()
	await press("jump")
	var up := s.velocity.y
	await tick(12)
	check(up > 4 and x - s.global_position.x > .7 and flat() >= before - .1, "jumps off the wall, %.1f m/s before and %.1f after" % [before, flat()])


func climb(at: Vector3, how: String, held := false) -> Array:
	await fresh(at, 0, true)
	hand.cmd.jump_held = held
	said.clear()
	await press("jump")
	var n := 0
	var climbing := 0
	var slowest := 99.0
	while not ("mantle" in said and s.state.on_floor and s.state.move == PlayerState.Move.NORMAL) and n < 120:
		await tick()
		n += 1
		climbing += int(s.state.move == PlayerState.Move.MANTLE)
		if "mantle" in said and s.state.move == PlayerState.Move.NORMAL:
			slowest = minf(slowest, flat())
	return [climbing * T, slowest, how]


func mantle() -> void:
	# fresh() runs 3.4 m first, and the faces are at z -8.
	var r: Array = await climb(YARD + Vector3(-20, 0, -3.2), "crate")
	check("mantle" in said and s.global_position.y - YARD.y > .9, "climbs a 1 m crate in %.2f s, on top at %.1f m/s" % r.slice(0, 2))
	r = await climb(YARD + Vector3(-30, 0, -2.2), "container")
	check(not "mantle" in said and s.global_position.y - YARD.y < 2.5, "a normal jump does not reach a 2.59 m container")
	r = await climb(YARD + Vector3(-30, 0, -2.2), "container", true)
	check("mantle" in said and s.global_position.y - YARD.y > 2.4, "a thrust jump climbs it in %.2f s, on top at %.1f m/s" % r.slice(0, 2))
	r = await climb(YARD + Vector3(-40, 0, -3.0), "gap")
	await tick(6)
	check("mantle" in said and s.global_position.z < YARD.z - 8.2 and s.state.crouch_amount > .9, "climbs into a gap 1.3 m high, crouched")
	r = await climb(YARD + Vector3(-60, 0, -3.5), "barrier")
	await tick(25)
	check("mantle" in said and s.global_position.z < YARD.z - 11 and s.global_position.y - YARD.y < .1, "vaults a barrier in %.2f s, %.1f m/s over it" % r.slice(0, 2))


## Sprint, slide, thrust jump, wall run, mantle, without stopping.
func chain() -> void:
	block(YARD + Vector3(60, 0, 0), Vector3(1, 6, 30))
	block(YARD + Vector3(57.5, 0, 2.5), Vector3(6, 3.0, 4))
	await fresh(YARD + Vector3(58.7, 0, 26), 0, true)
	said.clear()
	var slow := 99.0
	var idle := 0
	var had := -1.0
	var worst_drop := 0.0
	var pressed := false
	for i in 240:
		hand.cmd.slide = i == 1
		hand.cmd.jump = i == 14
		hand.cmd.jump_held = i >= 14 and not "wall" in said
		if "wall" in said:
			hand.cmd.yaw = 0.0
			if not pressed and s.global_position.z < YARD.z + 8.5:
				hand.cmd.jump = true
				pressed = true
		elif i > 14:
			hand.cmd.yaw = -.08
		await tick()
		var v := flat() if s.state.move != PlayerState.Move.MANTLE else had
		slow = minf(slow, v)
		if had > 0:
			worst_drop = maxf(worst_drop, had - v)
		had = v
		idle += int(v < 4.0)
		if "mantle" in said and s.state.on_floor:
			break
	var order := said.filter(func(x: String) -> bool: return x != "jump")
	check(order == ["slide", "thrust", "wall", "mantle"] and s.state.on_floor, "chains %s" % [order])
	check(slow > 5.0 and idle == 0 and worst_drop < 1.2, "slowest %.2f m/s, largest loss in one tick %.2f m/s" % [slow, worst_drop])


## The same moves in the real level.
func yard() -> void:
	await fresh(Vector3(-38.0, .05, 14.45), -PI / 2, true)
	while s.global_position.x < -33.2:
		await tick()
	said.clear()
	await press("jump")
	var n := 0
	for i in 80:
		await tick()
		n += int(s.state.move == PlayerState.Move.WALL)
	check("wall" in said, "runs along a container in Kestrel Yard for %.2f s" % (n * T))
	await fresh(Vector3(-21, .05, 15.0), PI)
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.jump_held = true
	while s.global_position.z < 17.4:
		await tick()
	await press("jump")
	await tick(40)
	check(s.global_position.y > 2.5 and s.state.on_floor, "boosts onto a container (%.2f m up)" % s.global_position.y)


func switch() -> void:
	Tuning.movement().advanced_movement = false
	await fresh()
	hand.cmd.jump_held = true
	await press("jump")
	var y: float = await top()
	check(absf(y - 1.0) < .03, "switched off, holding jump rises %.2f m" % y)
	await onto_wall()
	check(s.state.move != PlayerState.Move.WALL, "and there is no wall run")
	Tuning.movement().advanced_movement = true
	Tuning.adopt({"movement": {"run_speed": "fast", "sprint_speed": INF, "gravity": 20, "nonsense": 4}})
	check(Tuning.movement().run_speed == 4.8 and Tuning.movement().sprint_speed == 7.0 and Tuning.movement().gravity == 20 and not Tuning.movement().has("nonsense"), "numbers from elsewhere are checked")
	Tuning.reload()


## The same commands from the same saved moment must lead to the same place, which online play relies on.
func replay() -> void:
	await onto_wall()
	var start := s.save()
	var cmds := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 180:
		var c := PlayerCommand.new()
		c.move = Vector2(rng.randf_range(-.3, .3), 1)
		c.sprint = true
		c.jump = i % 23 == 0
		c.jump_held = i % 46 < 25
		c.slide = i % 37 == 0
		c.yaw = sin(i * .05)
		cmds.append(Wire.as_sent(c))
	game.set_physics_process(false)
	var ends := []
	for k in 2:
		await get_tree().physics_frame
		s.load_save(start)
		for c: PlayerCommand in cmds:
			s.step(c, T)
		ends.append(s.save())
	game.set_physics_process(true)
	check(not Soldier.differs(ends[0], ends[1]), "three seconds played twice end the same (%.4f m apart)" % ends[0][0].distance_to(ends[1][0]))
