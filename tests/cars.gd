extends Node3D
## Checks the cable cars of Highline: getting in and out, standing, jumping and shooting on the way, a
## player who sees everything a moment late, grenades on the floor, and bots that ride.
## Run: godot --headless --fixed-fps 60 --path . res://tests/cars.tscn

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

class Yard extends Match:
	func _step(delta: float) -> void:
		for x in soldiers:
			if x.state.alive:
				x.step(brains[x].command(delta), delta)
		for g: Grenade in grenades.duplicate():
			_carry(g)
			g.step(delta)

const T := 1.0 / 60

var level: Level
var game: Match
var a := Hand.new()
var z := Hand.new()
var s: Soldier
var other: Soldier
var car: Carrier
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func inside(who := s) -> Vector3:
	return who.global_position - car.at(game.now())


## Until a car stands at a stop, with at least `left` seconds to go.
func wait_for(stop: int, left := 5.0) -> void:
	while car.stop(game.now()) != stop or car.left(game.now()) < left:
		await tick()


func _ready() -> void:
	level = Levels.make("highline")
	add_child(level)
	game = Yard.new()
	game.level = level
	add_child(game)
	Tuning.reload()
	s = game.add_soldier("A", 0, false)
	other = game.add_soldier("B", 1, false)
	game.brains[s] = a
	game.brains[other] = z
	other.spawn(Vector3(30, 3.05, 10), 0)
	car = level.carriers[0]  # the west one, low at first
	if OS.get_cmdline_user_args().has("bots"):
		await _bots()
		get_tree().quit(1 if failures else 0)
		return
	for late: float in [0.0, 9.0]:
		print("seeing everything %d ticks late" % late)
		await _ride(late)
	await _grenade()
	await _bots()
	print("cars: %s" % ("all as it should be" if failures == 0 else "%d FAILED" % failures))
	get_tree().quit(1 if failures else 0)


## Keeps telling the match what the player was looking at, as one who joined does.
func late_by(n: float) -> void:
	a.cmd.seen = game.tick + 1 - n if n else -1.0


func go(n: int, late: float) -> void:
	for i in n:
		late_by(late)
		await tick()


func _ride(late: float) -> void:
	a.cmd = PlayerCommand.new()
	await wait_for(0)
	s.spawn(car.decks[0] + Vector3.UP * .05, -PI / 2)
	a.cmd.yaw = -PI / 2  # east, towards the car
	await go(5, late)
	a.cmd.move = Vector2(0, 1)
	var n := 0
	while s.state.rides == 0 and n < 120:
		await go(1, late)
		n += 1
	check(s.state.rides == 1, "walks in at the dock in %.2f s" % (n * T))
	await go(12, late)
	a.cmd.move = Vector2.ZERO
	await go(30, late)
	var stood := inside()
	check(absf(stood.y) < .06 and absf(stood.x) < 1.0, "stands on its floor (%.2f, %.2f, %.2f)" % [stood.x, stood.y, stood.z])
	while car.stop(game.now()) == 0:
		await go(1, late)
	var most := 0.0
	var fell := 0
	var rode := 0
	var jumped := 0.0
	var hits := 0
	z.cmd = PlayerCommand.new()
	while car.stop(game.now()) != 1:
		rode += 1
		a.cmd.jump = rode == 300
		if rode > 300 and rode < 380:
			jumped = maxf(jumped, inside().y)
		elif rode < 300 or rode > 400:
			most = maxf(most, (inside() - stood).length())
			fell += 0 if s.state.on_floor else 1
		await go(1, late)
	check(most < .03, "does not slide on the way (%.3f m at most in %.1f s)" % [most, rode * T])
	check(fell == 0, "keeps its feet on the floor (%d ticks off it)" % fell)
	check(jumped > .4 and s.state.rides == 1, "jumps in it (%.2f m) and lands in it" % jumped)
	# Shoots someone who stands on the dock, and is shot through the window, on the way down.
	await wait_for(1, 1.0)
	while car.stop(game.now()) == 1:
		await go(1, late)
	await go(300, late)
	other.global_position = Vector3(-14.5, 6.05, -20.0)
	other.state.health = 100.0
	other.velocity = Vector3.ZERO
	await go(30, late)
	var shots := s.state.shots_fired
	other.state.health = 100.0
	for i in 100:
		var to := other.global_position + Vector3.UP * 1.2 - (s.eye() if late == 0 else s.eye())
		if late:  # aims from where the eye is on their own screen
			to -= car.at(game.tick + 1 - late) - car.at(game.tick)
		a.cmd.yaw = atan2(-to.x, -to.z)
		a.cmd.pitch = asin(to.normalized().y)
		a.cmd.fire = i > 60 and i % 8 < 4
		a.cmd.aim = true
		await go(1, late)
	a.cmd.fire = false
	a.cmd.aim = false
	hits = 1 if other.state.health < 100 or not other.state.alive else 0
	check(s.state.shots_fired > shots and hits == 1, "hits someone from the moving car (%d shots, health %.0f)" % [s.state.shots_fired - shots, other.state.health])
	var health := s.state.health
	for i in 60:
		var to := s.eye() - Vector3.UP * .15 - other.eye()
		z.cmd.yaw = atan2(-to.x, -to.z)
		z.cmd.pitch = asin(to.normalized().y)
		z.cmd.fire = i > 20 and i % 8 < 4
		z.cmd.aim = true
		if not other.state.alive:
			other.spawn(Vector3(-26.0, 3.05, 10.0), 0)
		await go(1, late)
	z.cmd = PlayerCommand.new()
	print("      shot at from outside: health %.0f to %.0f" % [health, s.state.health])
	if not s.state.alive:
		s.spawn(car.at(game.now()) + Vector3(0, .05, 0), 0)
		await go(5, late)
		check(s.state.rides == 1, "who appears in a car rides in it")
	# On the way down, with someone else in the car, who sees the present.
	await wait_for(1, 1.0)
	for who: Soldier in [s, other]:
		who.spawn(car.at(game.now()) + Vector3(-.11, .05, 0.0 if who == s else -1.6), 0)
	a.cmd = PlayerCommand.new()
	await go(40, late)
	stood = s.state.ride_at
	most = 0.0
	while car.stop(game.now()) != 0:
		await go(1, late)
		most = maxf(most, s.state.ride_at.distance_to(stood))
	check(most < .03, "nor on the way down beside someone (%.3f m)" % most)
	# Steps off through the other door on the way.
	await wait_for(0, 1.0)
	while car.stop(game.now()) == 0:
		await go(1, late)
	await go(int((car.travel / 2) * 60), late)
	if s.state.rides != 1:
		s.global_position = car.at(game.now()) + Vector3(0, .02, 0)
		s.velocity = Vector3.ZERO
		await go(10, late)
	s.state.health = 100
	s.global_position = car.at(game.now()) + Vector3(0, .02, 0)
	s.state.ride_at = Vector3(0, .02, 0)
	a.cmd.yaw = -PI / 2
	a.cmd.pitch = 0.0
	a.cmd.move = Vector2(0, 1)
	n = 0
	while s.state.rides and n < 200:
		await go(1, late)
		n += 1
	var way := s.velocity
	check(s.state.rides == 0 and way.z < -2.5, "jumps out on the way and keeps its speed (%.1f m/s along it)" % -way.z)
	a.cmd.move = Vector2.ZERO
	await go(150, late)
	check(s.state.alive and s.state.on_floor, "and lands at %.1f m" % s.global_position.y)


func _grenade() -> void:
	print("a grenade on the floor of a car")
	await wait_for(0, .1)
	while car.stop(game.now()) == 0:
		await tick()
	var g := Grenade.new()
	g.thrower = s
	g.fuse = 60.0
	game.add_child(g)
	game.grenades.append(g)
	g.global_position = car.at(game.now()) + Vector3(.3, .6, .5)
	g.rides = 1
	await tick(120)
	var at := g.global_position - car.at(game.now())
	await tick(360)
	var later := g.global_position - car.at(game.now())
	check(at.distance_to(later) < .05 and absf(later.y - .045) < .06, "goes along with it (moved %.3f m, %.2f above the floor)" % [at.distance_to(later), later.y])
	game.grenades.erase(g)
	g.free()


func _bots() -> void:
	print("bots")
	while level.survey == null:
		await tick()
	var rides := level.survey.ways.filter(func(w: LevelSurvey.Way) -> bool: return w.kind == LevelSurvey.Link.RIDE)
	check(rides.size() == 4, "ways by car: %d" % rides.size())
	for w: LevelSurvey.Way in rides:
		if w.carrier != car:
			continue
		var bot := game.add_soldier("bot", 0, true)
		var brain := BotBrain.new(bot, game, 5)
		game.brains[bot] = brain
		other.state.alive = false
		s.state.alive = false
		bot.spawn(w.from + Vector3(0, .05, 0), 0)
		brain._survey = LevelSurvey.of(level)
		brain._way = w
		brain._way_time = 0.0
		var n := 0
		while brain._way == w and n < 60 * 80:
			await tick()
			n += 1
		check(bot.global_position.distance_to(w.to) < 2.0, "one rides from %.1f to %.1f m in %.0f s (%.1f m from where it gets off)" % [w.from.y, w.to.y, n * T, bot.global_position.distance_to(w.to)])
		bot.state.alive = false
		bot.global_position = Vector3(0, -50, 0)
