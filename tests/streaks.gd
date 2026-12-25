extends Node3D
## Rewards for kills in a row: earning, calling in, what each does and what stops it.
## Run: godot --headless --fixed-fps 60 --path . res://tests/streaks.tscn
## With `-- worth [rounds]` it measures how many kills each one gets among ten bots.

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

const OPEN := Vector3(-44, .05, -28)

var level: Level
var game: Match
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func new_match() -> void:
	if game:
		game.queue_free()
		await ticks(1)
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	add_child(game)


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await ticks(5)
	var args := OS.get_cmdline_user_args()
	if "worth" in args:
		await worth(int(args[1]) if args.size() > 1 else 12)
	else:
		for part: String in ["earning", "airstrike", "recon", "helicopter", "barrage", "bots", "wire"]:
			await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## One player and some enemies who stand still.
func stage(enemies: int) -> Array:
	await new_match()
	var out := [game.add_soldier("A", 0, false)]
	for i in enemies:
		out.append(game.add_soldier("E%d" % i, 1, false))
	for s: Soldier in out:
		game.brains[s] = Hand.new()
		s.spawn(OPEN + Vector3(3.0 * s.state.id, 0, 0), 0)
	await ticks(5)
	return out


func kill(by: Soldier, victim: Soldier, how := "shot") -> void:
	if not victim.state.alive:
		victim.spawn(OPEN + Vector3(6, 0, 0), 0)
	game.apply_damage(victim, by, 500, false, how)


func earning() -> void:
	var all := await stage(1)
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	var got := []
	game.reward_earned.connect(func(_s: Soldier, kind: int) -> void: got.append([a.state.streak, kind]))
	for i in 12:
		kill(a, e)
	check(got == [[3, 0], [5, 1], [7, 2], [10, 3]], "earned at 3, 5, 7 and 10 in a row: %s" % [got])
	check(a.state.rewards == [1, 1, 1, 1], "all four are held")
	kill(e, a)
	check(a.state.streak == 0 and a.state.rewards == [1, 1, 1, 1], "dying ends the run but keeps what was earned")
	game.respawn(a)
	kill(a, e)
	kill(a, e, "helicopter")
	kill(a, e, "airstrike")
	kill(a, e, "barrage")
	check(a.state.streak == 1, "kills by the rewards themselves do not count")
	kill(a, e, "grenade")
	kill(a, e, "melee")
	check(a.state.streak == 3 and a.state.rewards == [2, 1, 1, 1], "grenades and melee do")
	game.apply_damage(a, a, 500, false, "grenade")
	check(a.state.streak == 0, "so does your own grenade end it")
	game.use_reward(a, 0)
	check(game.supports.is_empty() and a.state.rewards[0] == 2, "nothing can be called while down")


func airstrike() -> void:
	var all := await stage(3)
	var a: Soldier = all[0]
	a.spawn(Vector3(-44.5, .05, 28), 0)
	for i in 3:
		all[i + 1].spawn(Vector3(-44.5 + i * 1.5, .05, 5), 0)
	a.state.rewards[1] = 1
	var hand: Hand = game.brains[a]
	hand.cmd.pitch = 1.2
	hand.cmd.reward = 2
	await ticks(1)
	check(game.supports.is_empty() and a.state.rewards[1] == 1, "looking at the sky calls nothing and costs nothing")
	hand.cmd.pitch = atan2(-1.6, 23)
	var blasts := []
	game.exploded.connect(func(at: Vector3, _s: float) -> void: blasts.append([game.tick, at]))
	await ticks(1)
	hand.cmd.reward = 0
	var began := game.tick
	check(game.supports.size() == 1 and a.state.rewards[1] == 0 and game.falling.size() == 6, "one airstrike, six bombs")
	await ticks(240)
	check(blasts.size() == 6 and blasts[0][0] - began >= 143, "first bomb after %.2f s, last after %.2f s" % [(blasts[0][0] - began) / 60.0, (blasts[-1][0] - began) / 60.0])
	check(absf(blasts[0][1].z - 5) < 3 and absf(blasts[5][1].z - 5) < 3, "across the view, where it was aimed (z %.1f)" % blasts[0][1].z)
	check(a.state.kills == 3 and a.state.alive, "kills all three in the open (%d) and not the caller" % a.state.kills)
	check(a.state.streak == 0, "without adding to the run")
	# A roof.
	all[1].spawn(Vector3(0, .05, 0), 0)
	var under := all[1] as Soldier
	check(not game.open_sky(under.eye()), "the middle of the warehouse is under a roof")
	var sup := Support.new()
	sup.owner = a
	sup.kind = Support.Kind.AIRSTRIKE
	game.drop(sup, under.global_position, .1)
	await ticks(12)
	check(under.state.alive and under.state.health == 100, "a roof protects from it")


func recon() -> void:
	var all := await stage(2)
	var a: Soldier = all[0]
	var input := LocalInput.new()
	add_child(input)
	input.soldier = a
	var map := Minimap.new()
	map.setup(game, a, input)
	add_child(map)
	all[1].spawn(Vector3(44, .05, 28), 0)
	a.state.rewards[0] = 1
	await ticks(3)
	check(map.pings.is_empty(), "enemies are not on the map before")
	game.use_reward(a, 0)
	await ticks(3)
	check(map.pings.size() == 2, "and are during, at any distance")
	await ticks(60 * 19)
	check(map.pings.size() == 2, "19 s later too")
	await ticks(60 * 4)
	check(map.pings.is_empty() and game.supports.is_empty(), "and it ends")
	map.queue_free()
	input.queue_free()


func helicopter() -> void:
	var all := await stage(2)
	var a: Soldier = all[0]
	a.spawn(Vector3(0, .05, 0), 0)
	a.state.rewards[2] = 1
	game.use_reward(a, 2)
	var sup := game.supports[0]
	var shots := [0]
	game.support_fired.connect(func(_s: Support, _f: Vector3, _t: Vector3, _n: Vector3, _k: String) -> void: shots[0] += 1)
	await ticks(200)
	check(shots[0] == 0, "does not fire while flying in")
	await ticks(60 * 30)
	check(shots[0] > 40 and a.state.kills > 0, "then fires %d rounds and gets %d kills" % [shots[0], a.state.kills])
	check(game.supports.is_empty(), "and leaves")
	# Shooting it down.
	var e: Soldier = all[1]
	a.state.rewards[2] = 1
	game.use_reward(a, 2)
	sup = game.supports[0]
	var ended := []
	var marks := [0]
	game.support_ended.connect(func(_s: Support, by: Soldier) -> void: ended.append(by))
	game.support_hit.connect(func(_s: Soldier, _d: bool) -> void: marks[0] += 1)
	var hand: Hand = game.brains[e]
	hand.cmd.aim = true
	hand.cmd.fire = true
	var took := 0
	while ended.is_empty() and took < 1500:
		e.state.health = 100
		if not e.state.alive:
			e.spawn(OPEN, 0)
		var to := sup.place(game.tick) - e.eye()
		hand.cmd.yaw = atan2(-to.x, -to.z)
		hand.cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await ticks(1)
		took += 1
	check(ended == [e], "an enemy can shoot it down: %d hits, %.1f s" % [marks[0], took / 60.0])
	# Not by its own side.
	a.state.rewards[2] = 1
	game.use_reward(a, 2)
	sup = game.supports[0]
	await ticks(300)
	var to := sup.place(game.tick) - a.eye()
	a._trace(a.eye(), to.normalized(), {})
	check(sup.health == Tuning.streaks().helicopter_health, "but not its own side")


func barrage() -> void:
	var all := await stage(6)
	var a: Soldier = all[0]
	var hand: Hand = game.brains[a]
	hand.cmd.reward = 4
	await ticks(1)
	check(game.supports.is_empty(), "nothing without having earned it")
	for i in 3:  # these three indoors
		all[i + 1].spawn(Vector3(-2 + i * 2, .05, 0), 0)
	for i in 3:
		all[i + 4].spawn(Vector3(-40 + i * 9, .05, 28), 0)
	a.state.rewards[3] = 1
	a.spawn(Vector3(-39, .05, 27), 0)  # right among them
	var blasts := [0]
	game.exploded.connect(func(_at: Vector3, _s: float) -> void: blasts[0] += 1)
	await ticks(1)
	hand.cmd.reward = 0
	await ticks(60 * 15)
	check(blasts[0] == int(Tuning.streaks().barrage_shells), "%d shells" % blasts[0])
	check(a.state.kills >= 3 and a.state.alive and a.state.health == 100, "%d kills, and the caller is unhurt in the middle of it" % a.state.kills)
	check(range(1, 4).all(func(i: int) -> bool: return all[i].state.deaths == 0), "nobody indoors is hurt")


func bots() -> void:
	await new_match()
	for i in 10:
		var s := game.add_soldier("Bot%d" % i, i % 2, true)
		game.brains[s] = BotBrain.new(s, game, .5)
	for s in game.soldiers:
		game.respawn(s)
	var used := {}
	game.support_called.connect(func(sup: Support) -> void: used[sup.kind] = used.get(sup.kind, 0) + 1)
	for s in game.soldiers:
		s.state.rewards = [1, 1, 1, 1]
	await ticks(60 * 60)
	check(used.size() == 4, "bots call in all four: %s" % [used])
	check(game.rescues == 0, "nobody left the level")


func wire() -> void:
	var cmd := PlayerCommand.new()
	for slot in 2:
		for r in 5:
			cmd.slot = slot
			cmd.reward = r
			var got := Wire.as_sent(cmd)
			if got.slot != slot or got.reward != r:
				check(false, "slot %d and reward %d survive the trip" % [slot, r])
	check(true, "every slot and reward survives the trip")


## Kills by each reward, called by a bot with nine others fighting around it.
func worth(rounds: int) -> void:
	for kind: int in [1, 2, 3]:
		var got := []
		await new_match()
		for i in 10:
			var s := game.add_soldier("Bot%d" % i, i % 2, true)
			var brain := BotBrain.new(s, game, .4)
			game.brains[s] = brain
			s.damaged.connect(func(_a: float, from: Vector3) -> void: brain.hurt_from(from))
			s.fired.connect(func(from: Vector3, _h: Array) -> void:
				for o: Soldier in game.brains:
					if o.state.alive:
						game.brains[o].hear(from, s.state.team, s.weapon.heard_from))
		var mine := [0]
		game.killed.connect(func(_v: Soldier, k: Soldier, _h: bool, how: String) -> void: mine[0] += int(how == Support.KEYS[kind] and k == game.soldiers[0]))
		for s in game.soldiers:
			game.respawn(s)
		await ticks(600)
		for i in rounds:
			mine[0] = 0
			var s := game.soldiers[0]
			for o in game.soldiers:
				o.state.rewards = [0, 0, 0, 0]
			s.state.rewards[kind] = 1
			var waited := 0
			while s.state.rewards[kind] and waited < 3600:
				await ticks(1)
				waited += 1
			while game.supports.any(func(x: Support) -> bool: return x.owner == s and x.kind == kind):
				await ticks(1)
			got.append(mine[0])
			await ticks(120)
		var sum := 0
		for n: int in got:
			sum += n
		print("%s: %.1f kills each  %s" % [Support.NAMES[kind], float(sum) / rounds, got])
