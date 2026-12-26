extends Node3D
## Checks ladders: getting on and off at both ends, what the hands may do, and playing it again.
## Run: godot --headless --fixed-fps 60 --path . res://tests/climb.tscn
## Any frame rate must print the same numbers; the last line sums them up.

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

class Yard extends Match:
	func _step(delta: float) -> void:  # without the level's edges
		for x in soldiers:
			x.step(brains[x].command(delta), delta)

class Bare extends Level:
	func walkable() -> bool:  # no bots here, and no places for them to start
		return false

const T := 1.0 / 60
const YARD := Vector3(-300, .05, 0)  ## a bare floor far from the level
const HIGH := 7.0

var game: Match
var hand := Hand.new()
var s: Soldier
var failures := 0
var trail := []


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1
	trail.append(what)


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func press(what: String) -> void:
	hand.cmd.set(what, true)
	await tick()
	hand.cmd.set(what, false)


func block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	body.add_child(c)
	add_child(body)
	body.global_position = at + Vector3.UP * size.y / 2


func on() -> bool:
	return s.state.move == PlayerState.Move.LADDER


func up() -> float:
	return s.global_position.y - YARD.y + .05


## Stands at a place facing yaw (0 is towards the ladder) and walks forward.
func from(at: Vector3, yaw := 0.0) -> void:
	hand.cmd = PlayerCommand.new()
	hand.cmd.yaw = yaw
	s.spawn(YARD + at, yaw)
	await tick(5)
	hand.cmd.move = Vector2(0, 1)


func part_way(height := 3.0) -> void:
	await from(Vector3(0, 0, 2))
	while up() < height:
		await tick()


func _ready() -> void:
	var level := Bare.new()
	add_child(level)
	game = Yard.new()
	game.level = level
	add_child(game)
	Tuning.reload()
	s = game.add_soldier("A", 0, false)
	game.brains[s] = hand
	block(YARD + Vector3(0, -1.05, 0), Vector3(60, 1, 60))
	block(YARD + Vector3(0, HIGH - .25, -3 - Ladder.GAP), Vector3(6, .2, 6))
	level.ladders = [Ladder.new(YARD + Vector3(0, -.05, 0), YARD.y - .05 + HIGH, Vector3.BACK)] as Array[Ladder]

	await from(Vector3(.2, 0, 2))
	var n := 0
	while not on() and n < 90:
		await tick()
		n += 1
	check(on(), "walking into a ladder takes hold of it")
	n = 0
	while on() and n < 600:
		await tick()
		n += 1
	check(not on() and absf(up() - HIGH) < .08, "climbs %.1f m in %.2f s" % [HIGH, n * T])
	hand.cmd.move = Vector2.ZERO
	await tick(30)
	check(absf(up() - HIGH) < .05 and s.state.on_floor, "and stands on the floor above without pressing on (%.2f m from the edge)" % (YARD.z - Ladder.GAP - s.global_position.z))

	for facing: float in [PI, 0.0]:
		await from(Vector3(0, HIGH, -2.0), facing)
		if facing == 0.0:
			hand.cmd.move = Vector2(0, -1)
		n = 0
		while not on() and n < 120:
			await tick()
			n += 1
		var held := on()
		n = 0
		while on() and n < 600:
			await tick()
			n += 1
		check(held and up() < .1 and s.state.on_floor, "walking %s over the edge at the top climbs down, in %.2f s" % ["forwards" if facing else "backwards", n * T])

	await part_way()
	hand.cmd.pitch = -1.0
	await tick(30)
	check(up() < 3.0, "looking steeply down turns forward into down")
	await part_way()
	hand.cmd.move = Vector2.ZERO
	await tick(5)
	var y := up()
	await tick(60)
	check(on() and absf(up() - y) < .01, "stays put with no key pressed")
	hand.cmd.fire = true
	hand.cmd.aim = true
	hand.cmd.grenade = true
	hand.cmd.reload = true
	s.state.ammo -= 3
	var shots := s.state.shots_fired
	await tick(40)
	check(s.state.shots_fired == shots and s.state.aim_amount == 0.0 and not s.state.busy() and not s.state.reloading(), "no shooting, aiming, reloading or throwing on a ladder")
	hand.cmd.grenade = false
	hand.cmd.reload = false
	await press("jump")
	n = 0
	while s.state.shots_fired == shots and n < 120:
		await tick()
		n += 1
	check(not on() and n * T < .4, "jumping off, the gun is up after %.2f s" % (n * T))
	await part_way()
	hand.cmd.jump_held = false
	var z := s.global_position.z
	await press("jump")
	hand.cmd.move = Vector2.ZERO
	await tick(12)
	check(s.global_position.z - z > .6, "jumping leaves it, %.1f m out after 0.2 s" % (s.global_position.z - z))
	await part_way(5.0)
	hand.cmd.move = Vector2.ZERO
	await press("slide")
	n = 0
	while not s.state.on_floor and n < 120:
		await tick()
		n += 1
	check(s.state.on_floor and up() < .1 and n * T < .9, "letting go drops to the ground in %.2f s, unhurt (%d)" % [n * T, s.state.health])
	await part_way(5.0)
	hand.cmd.move = Vector2(0, -1)
	hand.cmd.sprint = true
	n = 0
	while on() and n < 200:
		await tick()
		n += 1
	check(n * T < .8, "with sprint held it slides down 5 m in %.2f s" % (n * T))

	# Playing the same commands again must lead to the same place, for online play.
	await from(Vector3(.1, 0, 1.2))
	var start := s.save()
	var cmds := []
	for i in 300:
		var c := PlayerCommand.new()
		c.move = Vector2(.1, 1)
		c.yaw = sin(i * .05) * .3
		c.jump = i == 130
		cmds.append(Wire.as_sent(c))
	game.set_physics_process(false)
	var ends := []
	var climbed := false
	for k in 2:
		await get_tree().physics_frame
		s.load_save(start)
		for c: PlayerCommand in cmds:
			s.step(c, T)
			climbed = climbed or on()
		ends.append(s.save())
	check(climbed and not Soldier.differs(ends[0], ends[1]), "five seconds with a climb played twice end the same (%.4f m apart)" % ends[0][0].distance_to(ends[1][0]))
	print("%d failures, fingerprint %d" % [failures, hash(trail)])
	get_tree().quit(1 if failures else 0)
