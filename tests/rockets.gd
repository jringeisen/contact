extends Node3D
## The rocket launcher: flight, what a hit does, and shooting down a helicopter.
## Run: godot --headless --fixed-fps 60 --path . res://tests/rockets.tscn

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

const OPEN := Vector3(-44, .05, -28)  ## 20 m of open ground towards +z

var level: Level
var game: Match
var failures := 0
var ends := []  ## [Rocket.End, metres flown, where], as they happen


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await ticks(5)
	for part: String in ["handling", "direct", "blast", "too_close", "own_side", "helicopter", "late", "bots"]:
		await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## A has a launcher in hand, at OPEN and looking along +z. The rest are enemies out of the way.
func stage(enemies := 1) -> Array:
	if game:
		game.queue_free()
		await ticks(1)
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	add_child(game)
	var out := [game.add_soldier("A", 0, false, null, WeaponStats.from_table("rpg7"))]
	for i in enemies:
		out.append(game.add_soldier("E%d" % i, 1, false))
	for s: Soldier in out:
		game.brains[s] = Hand.new()
		s.spawn(OPEN if s == out[0] else Vector3(44, .05, 25 - 2 * s.state.id), PI)
		game.brains[s].cmd.yaw = PI
	ends = []
	game.rocket_ended.connect(func(r: Rocket, how: Rocket.End, _n: Vector3) -> void: ends.append([how, r.flown, r.global_position]))
	await ticks(5)
	game.brains[out[0]].cmd.slot = 1
	await ticks(60)
	game.brains[out[0]].cmd.aim = true
	await ticks(30)
	return out


func aim(s: Soldier, at: Vector3) -> void:
	var to := at - s.eye()
	game.brains[s].cmd.yaw = atan2(-to.x, -to.z)
	game.brains[s].cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func shoot(s: Soldier) -> void:
	game.brains[s].cmd.fire = true
	await ticks(1)
	game.brains[s].cmd.fire = false


## Until every rocket is gone.
func settle() -> int:
	var n := 0
	while game.rockets and n < 400:
		await ticks(1)
		n += 1
	return n


func handling() -> void:
	var a: Soldier = (await stage())[0]
	check(a.weapon.id == "rpg7" and a.state.ammo == 1 and a.state.reserve == 1, "carried in the pistol's place, one loaded and one spare")
	aim(a, OPEN + Vector3(0, 0, 18))
	await ticks(2)
	await shoot(a)
	await ticks(1)
	check(game.rockets.size() == 1 and a.state.ammo == 0, "one click, one rocket")
	var took := await settle()
	check(ends.size() == 1 and ends[0][0] == Rocket.End.BLAST and ends[0][2].distance_to(OPEN + Vector3(0, 0, 18)) < 1.5, "goes where the sights point: %.1f m in %.2f s" % [ends[0][1], took / 60.0])
	var n := 0
	while not a.state.reloading() and n < 60:
		game.brains[a].cmd.reload = n % 2 == 0
		await ticks(1)
		n += 1
	game.brains[a].cmd.reload = false
	n = 0
	while a.state.reloading() and n < 600:
		await ticks(1)
		n += 1
	check(a.state.ammo == 1 and a.state.reserve == 0 and absf(n / 60.0 - 3.8) < .1, "loads the spare in %.2f s" % (n / 60.0))
	game.brains[a].cmd.slot = 0
	await ticks(60)
	n = 0
	game.brains[a].cmd.slot = 1
	while (a.state.slot != 1 or a.state.action == PlayerState.Act.SWITCH) and n < 120:
		await ticks(1)
		n += 1
	check(absf(n / 60.0 - a.weapon.draw_time) < .06, "takes %.2f s to bring up" % (n / 60.0))
	aim(a, a.eye() + Vector3(0, 5, 5))
	await ticks(1)
	await shoot(a)
	await settle()
	check(ends[-1][0] == Rocket.End.GONE, "one fired at the sky is gone after %.0f m" % ends[-1][1])


func direct() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	e.spawn(OPEN + Vector3(0, 0, 14), 0)
	await ticks(2)
	aim(a, e.global_position + Vector3.UP)
	await ticks(2)
	var how := []
	game.killed.connect(func(_v: Soldier, k: Soldier, _h: bool, by: String) -> void: how.append([k, by]))
	await shoot(a)
	await settle()
	check(how == [[a, "rocket"]] and a.state.kills == 1 and a.state.streak == 1, "a hit kills once, and counts")


func blast() -> void:
	# Hurt by distance from the blast, and not through a wall.
	var all := await stage(3)
	var a: Soldier = all[0]
	var line := ""
	var left := []
	for i in 3:
		var e: Soldier = all[1 + i]
		e.spawn(OPEN + Vector3([1.6, 3.6, 6.8][i], 0, 15), 0)
	await ticks(2)
	aim(a, OPEN + Vector3(0, 0, 15))
	await ticks(2)
	await shoot(a)
	await settle()
	for i in 3:
		left.append(roundi(all[1 + i].state.health) if all[1 + i].state.alive else 0)
		line += " %d" % left[-1]
	check(left[0] == 0 and left[1] > 0 and left[1] < 100 and left[2] == 100, "health left at 1.6, 3.6 and 6.8 m:" + line)


func too_close() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	aim(a, OPEN + Vector3(0, 0, 3))
	await ticks(2)
	await shoot(a)
	await settle()
	check(ends[0][0] == Rocket.End.DUD and a.state.health == 100, "does not go off %.1f m away" % ends[0][1])
	a.state.ammo = 1
	e.spawn(OPEN + Vector3(0, 0, 3), 0)
	await ticks(2)
	aim(a, e.global_position + Vector3.UP)
	await ticks(60)
	await shoot(a)
	await settle()
	check(ends[1][0] == Rocket.End.DUD and not e.state.alive and a.state.health == 100, "but still kills whoever it hits")
	a.state.ammo = 1
	aim(a, OPEN + Vector3(0, 0, 5.6))
	await ticks(60)
	await shoot(a)
	await settle()
	check(ends[2][0] == Rocket.End.BLAST and a.state.health < 100, "just past that it does, and hurts its owner (%d left)" % a.state.health)


## Sets a helicopter of `owner`'s going round and has `a` shoot when it can be seen. Returns it.
func hunt(owner: Soldier, a: Soldier, lead := true) -> Support:
	owner.state.rewards[2] = 1
	game.use_reward(owner, 2)
	var sup := game.supports[-1]
	await ticks(260)
	var before := a.state.shots_fired
	for n in 1500:
		a.state.health = 100.0
		# Where it will be when the rocket gets there.
		var t := 0.0
		var at := sup.place(game.tick)
		for i in 4 if lead else 0:
			var d := at.distance_to(a.eye())
			t = (.5 * d / 100.0 + .5 * d / 120.0)
			at = sup.place(game.tick + t * 60)
		aim(a, at)
		if n > 5 and a.state.aim_amount == 1.0 and game.clear(a.eye(), at) and a.eye().distance_to(at) < 70:
			game.brains[a].cmd.fire = true
		await ticks(1)
		if a.state.shots_fired > before:
			break
	game.brains[a].cmd.fire = false
	while game.rockets:
		a.state.health = 100.0
		await ticks(1)
	return sup


func helicopter() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var ended := []
	game.support_ended.connect(func(_s: Support, by: Soldier) -> void: ended.append(by))
	var shots := 0
	while ended.is_empty() and shots < 3:
		a.state.ammo = 1
		await hunt(all[1], a)
		shots += 1
	check(ended == [a] and shots == 1, "one hit brings down a helicopter (%s, %d fired)" % [ends, shots])
	check(game.supports.is_empty(), "and it is gone")


func own_side() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var friend := game.add_soldier("F", 0, false)
	game.brains[friend] = Hand.new()
	friend.spawn(Vector3(44, .05, 20), 0)
	var sup := await hunt(friend, a)
	check(sup.health == Tuning.streaks().helicopter_health and sup in game.supports, "passes by its own side's helicopter")


## Fired from another computer: the rocket meets things where the shooter saw them.
func late() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	e.spawn(OPEN + Vector3(-1, 0, 16), 0)
	await ticks(30)
	var was := e.global_position
	aim(a, was + Vector3.UP)
	await ticks(1)
	game.brains[e].cmd.move = Vector2(1, 0)
	await ticks(14)
	game.brains[e].cmd.move = Vector2.ZERO
	await ticks(1)
	var moved := e.global_position.distance_to(was)
	var r := Rocket.new(a, a.weapon, 99, (was + Vector3.UP - a.eye()).normalized())
	r.behind = 25.0
	game._add_rocket(r, a.eye())
	var hit := {}
	for i in 60:
		if r not in game.rockets:
			break
		hit = {"at": r.global_position}
		await ticks(1)
	check(moved > .5 and not e.state.alive, "hits someone who has since moved %.1f m" % moved)


## A bot that takes over from someone who left fights on without the launcher.
func bots() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	game.brains[a] = BotBrain.new(a, game, 1.0)
	e.spawn(OPEN + Vector3(0, 0, 14), 0)
	a.state.stowed_ammo = 3  # few rounds and an enemy near: another bot would draw its pistol
	var drew := false
	for i in 240:
		e.state.health = 100.0
		await ticks(1)
		drew = drew or (i > 90 and a.state.slot == 1)
	check(not drew, "a bot in their place puts it away")
