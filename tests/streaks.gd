extends Node3D
## Rewards for kills in a row: earning, calling in, what each does and what stops it.
## Run: godot --headless --fixed-fps 60 --path . res://tests/streaks.tscn
## With `-- worth [rounds]` it measures how many kills each one gets among ten bots, and with
## `-- ride [rounds]` how many someone gets at the minigun who aims about as well as a person.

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
	if "ride" in args:
		await ride(int(args[1]) if args.size() > 1 else 8)
	elif "worth" in args:
		await worth(int(args[1]) if args.size() > 1 else 12)
	else:
		for part: String in ["earning", "airstrike", "recon", "helicopter", "gunner", "barrage", "bots", "wire"]:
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
	check(map.found.size() == 2, "and the sweep has found both, for the markers over them")
	await ticks(60 * 19)
	check(map.pings.size() == 2, "19 s later too")
	await ticks(60 * 4)
	check(map.pings.is_empty() and map.found.is_empty() and game.supports.is_empty(), "and it ends")
	map.queue_free()
	input.queue_free()


func helicopter() -> void:
	var all := await stage(2)
	var a: Soldier = all[0]
	a.state.is_bot = true  # a person rides along, see `gunner`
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


## Riding in the helicopter and firing its minigun.
func gunner() -> void:
	var all := await stage(3)
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	var hand: Hand = game.brains[a]
	var home := a.global_position
	a.state.ammo = 17
	a.state.rewards = [0, 0, 2, 0]
	hand.cmd.reward = 3
	await ticks(1)
	hand.cmd.reward = 0
	var sup := game.supports[0]
	check(sup.crewed and a.ride() == sup and a.state.rewards[2] == 1, "the one who calls it gets in")
	hand.cmd.reward = 3
	await ticks(1)
	hand.cmd.reward = 0
	check(game.supports.size() == 1 and a.state.rewards[2] == 1, "and cannot call a second one from inside")
	game.explode(a.global_position, e)
	game.apply_damage(a, e, 500, false)
	check(a.state.alive and a.state.health == 100, "nothing hurts them in there")
	a.state.specials = 1
	hand.cmd.special = true
	game.go_off("flash", a.eye() + Vector3(0, 0, -1), e)
	await ticks(1)
	check(a.state.blind == 0 and a.state.action == PlayerState.Act.NONE and a.state.specials == 1, "nor does a flash, and they throw nothing while at the minigun")
	hand.cmd.special = false
	a.state.specials = 0
	var shots := [0, 0]
	game.support_fired.connect(func(_s: Support, _f: Vector3, _t: Vector3, _n: Vector3, _k: String) -> void: shots[0] += 1)
	hand.cmd.fire = true
	await ticks(60)
	check(shots[0] == 0, "no firing from too far out")
	hand.cmd.fire = false
	await ticks(200)
	check(shots[0] == 0, "it does not fire by itself")
	check(a.eye().distance_to(sup.gunner_eye(game.tick, a.state.yaw, a.state.pitch)) < .3, "they are carried along with it")
	hand.cmd.yaw = sup.door_yaw(game.tick) + PI
	hand.cmd.pitch = 1.0
	await ticks(1)
	check(absf(angle_difference(a.state.yaw, sup.door_yaw(game.tick))) < Support.SWING + .02 and a.state.pitch < Support.HIGHEST + .01, "the gun cannot turn back through the door")
	hand.cmd.pitch = -.5
	await _steady(a, e, sup)
	# Over a second at someone in the open.
	var kills := a.state.kills
	var took := 0
	var fired_from := 0
	hand.cmd.fire = true
	while a.state.kills == kills and took < 900:
		var target := e if e.state.alive else all[2] as Soldier
		var to := target.global_position + Vector3.UP - a.eye()
		hand.cmd.yaw = atan2(-to.x, -to.z)
		hand.cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		if fired_from == 0 and game.clear(a.eye(), target.global_position + Vector3.UP):
			fired_from = took
		await ticks(1)
		took += 1
	check(a.state.kills > kills, "kills someone in sight in %.1f s" % ((took - fired_from) / 60.0))
	check(a.state.streak == 0, "which does not count towards the next reward")
	shots[0] = 0
	await ticks(60)
	check(absi(shots[0] - int(Tuning.streaks().gunner_rounds_s)) <= 1, "%d rounds in a second" % shots[0])
	hand.cmd.fire = false
	for o: Soldier in all.slice(1):  # nobody to watch the place
		o.spawn(Vector3(38 + 2 * o.state.id, .05, 28), 0)
	while a.ride() and took < 4000:
		await ticks(1)
		took += 1
	check(a.state.on_foot() and a.global_position.distance_to(home) < .3, "then they are put down where they were (%.2f m off)" % a.global_position.distance_to(home))
	check(a.state.ammo == 17 and a.weapon == a.guns[0], "with their gun as it was")
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.yaw = PI
	await ticks(60)
	check(a.global_position.distance_to(home) > 2.0, "and can walk again")
	hand.cmd.move = Vector2.ZERO
	await ticks(60 * 5)
	check(game.supports.is_empty(), "and it leaves")
	# With somebody standing in that place.
	game.use_reward(a, 2)
	var left := a.global_position
	e.spawn(left, 0)
	await ticks(60)
	sup = game.supports[0]
	game.put_down(a)
	check(a.global_position.distance_to(left) > 5.0 and a.state.on_foot(), "somewhere else if that place is taken")
	sup.began -= 60 * 60
	await ticks(2)
	# Shot down.
	a.state.rewards[2] = 1
	game.use_reward(a, 2)
	await ticks(400)
	var how := []
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, w: String) -> void: how.append([v, k, w]))
	var before := e.state.kills
	game.hurt_support(game.supports[0], 5000, e)
	check(how == [[a, e, "shot_down"]] and e.state.kills == before + 1 and not a.state.alive, "whoever shoots it down gets the gunner too")
	await ticks(60 * 5)
	check(a.state.on_foot() and game.level.has_room(a.global_position), "who comes back on the ground")
	# Someone who leaves the game while riding is played by a bot.
	a.state.rewards[2] = 1
	game.use_reward(a, 2)
	a.state.is_bot = true
	game.brains[a] = BotBrain.new(a, game, .5)
	e.spawn(OPEN, 0)
	shots[0] = 0
	await ticks(60 * 25)
	check(shots[0] > 20 and game.rescues == 0, "the helicopter fights by itself for someone who has left (%d rounds)" % shots[0])
	await ticks(60 * 12)
	check(a.state.on_foot() or not a.state.alive, "and the bot goes on from the ground")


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


## The sight stays on a place as the helicopter flies, and goes along with an enemy near it.
func _steady(a: Soldier, e: Soldier, sup: Support) -> void:
	var hands := LocalInput.new()
	add_child(hands)
	hands.attach(a)
	await ticks(2)
	hands.yaw = sup.door_yaw(game.tick) + .3
	hands.pitch = -.6
	await ticks(2)
	var spot := hands._sight
	var turned := hands.yaw
	await ticks(90)
	var to := spot - sup.gunner_eye(hands._on_screen(), hands.yaw, hands.pitch)
	var line := Basis.from_euler(Vector3(hands.pitch, hands.yaw, 0)) * Vector3.FORWARD
	check(hands.followed == null and to.cross(line).length() < .05 and absf(angle_difference(turned, hands.yaw)) > .02, "the sight stays on one place while the helicopter flies on (%.3f m off)" % to.cross(line).length())
	var home := e.global_position
	e.global_position = hands._sight + Vector3(.8, .1, 0)
	e.reset_physics_interpolation()
	await ticks(3)
	check(hands.followed == e, "and takes up an enemy next to it")
	var before := hands._sight
	for i in 30:
		e.global_position += Vector3(.05, 0, 0)
		await ticks(1)
	var went := hands._sight.x - before.x
	check(went > .5 and went < 1.0, "going part of the way with them (%.2f of 1.5 m)" % went)
	# Someone lying down can be hit, and a near miss counts for them as well.
	e.state.crouch_amount = 1.0
	e.state.prone_amount = 1.0
	var eye := a.eye()
	var dir := (e.along_body(.5) - eye).normalized()
	check(Soldier._meet_body(eye, dir, e.global_position, e.height(), e.lie()) < INF, "a body on the ground can be hit from the air")
	var miss := e.along_body(.1) + e.lie().cross(dir).normalized() * (Soldier.LIE_RADIUS + .15)
	var past := (miss - eye).normalized()
	check(Soldier._meet_body(eye, past, e.global_position, e.height(), e.lie()) == INF and Soldier._meet_body(eye, past, e.global_position, e.height(), e.lie(), .25) < INF, "and a near miss counts for it too")
	e.state.prone_amount = 0.0
	e.state.crouch_amount = 0.0
	e.global_position = home
	e.reset_physics_interpolation()
	hands.queue_free()


## Aims the minigun with a person's delay and unsteadiness.
class Gunner:
	const NOTICES := .7  ## seconds to notice someone new
	const DELAY := 12  ## ticks from seeing to moving the hand
	const JUDGES := .022  ## radians they misjudge the aim by, less when zoomed in
	var me: Soldier
	var game: Match
	var hands: LocalInput
	var target: Soldier
	var seen := 0.0
	var off := Vector2.ZERO
	var saw := []  ## how far off the aim looked, one for each tick
	var moved := []  ## and what the hand did in each
	func command(delta: float) -> PlayerCommand:
		var cmd := hands.command(delta)
		var sup := me.ride()
		if sup == null:
			return cmd
		var eye := sup.gunner_eye(game.tick, hands.yaw, hands.pitch)
		if target == null or not target.state.on_foot() or not game.clear(eye, target.global_position + Vector3.UP * 1.2):
			target = null
			seen = 0.0
			saw.clear()
			moved.clear()
			var nearest := INF
			for s in game.soldiers:
				if s.state.team != me.state.team and s.state.on_foot() and game.clear(eye, s.global_position + Vector3.UP * 1.2):
					var d := _error(eye, s).length()
					if d < nearest:
						target = s
						nearest = d
		if target == null:
			return cmd
		seen += delta
		var zoom := lerpf(1.0, me.aim_zoom(), me.state.aim_amount)
		off = off * .97 + Vector2(randfn(0, JUDGES), randfn(0, JUDGES)) * .243  # wanders over half a second
		saw.append(_error(eye, target) + off / zoom)
		var hand := Vector2.ZERO
		if seen > NOTICES:
			var left: Vector2 = saw[-DELAY]
			for m: Vector2 in moved.slice(-DELAY + 1):  # they know what they have done since
				left -= m
			hand = (left * .12).limit_length(.07) * randf_range(.8, 1.2)
			hands.yaw += hand.x
			hands.pitch += hand.y
			cmd.aim = left.length() < .14
			cmd.fire = left.length() < .045 / zoom
		moved.append(hand)
		return cmd
	func _error(eye: Vector3, s: Soldier) -> Vector2:
		var to := s.global_position + Vector3.UP - eye
		return Vector2(angle_difference(hands.yaw, atan2(-to.x, -to.z)), atan2(to.y, Vector2(to.x, to.z).length()) - hands.pitch)
	func reset() -> void:
		pass


func ride(rounds: int) -> void:
	var got := []
	await new_match()
	for i in 10:
		var s := game.add_soldier("Bot%d" % i, i % 2, i > 0)
		var brain := BotBrain.new(s, game, .4)
		game.brains[s] = brain
		s.damaged.connect(func(_a: float, from: Vector3) -> void: brain.hurt_from(from))
	var g := Gunner.new()
	g.me = game.soldiers[0]
	g.game = game
	g.hands = LocalInput.new()
	game.add_child(g.hands)
	g.hands.attach(g.me)
	game.brains[g.me] = g
	var mine := [0]
	game.killed.connect(func(_v: Soldier, k: Soldier, _h: bool, how: String) -> void: mine[0] += int(how == "minigun" and k == g.me))
	for s in game.soldiers:
		game.respawn(s)
	await ticks(600)
	for i in rounds:
		mine[0] = 0
		while not g.me.state.alive:
			await ticks(1)
		g.me.state.rewards = [0, 0, 1, 0]
		game.use_reward(g.me, 2)
		while g.me.ride():
			await ticks(1)
		got.append(mine[0])
	var sum := 0
	for n: int in got:
		sum += n
	print("Minigun: %.1f kills a ride  %s" % [float(sum) / rounds, got])
