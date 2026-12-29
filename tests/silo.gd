extends Node3D
## The missile silo: ways while the doors change, the doors themselves, the shaft, and the rewards
## that work under a roof. With `-- round [seconds] [seed]` bots play, and it counts who falls or is stuck.
## Run: godot --headless --fixed-fps 60 --path . res://tests/silo.tscn

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

const Silo := preload("res://scripts/level/silo.gd")
const WEST := Vector3(-37.9, .05, 2.4)
const EAST := Vector3(37.9, .05, 2.4)
const HALL := Vector3(6.9, .05, -8.2)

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


func stage(count: int) -> Array:
	await new_match()
	var out := []
	for i in count:
		out.append(game.add_soldier("S%d" % i, i % 2, false))
		game.brains[out[i]] = Hand.new()
		out[i].spawn(WEST + Vector3(0, 0, i * 1.5), 0)
	await ticks(3)
	return out


func _ready() -> void:
	level = Levels.make("silo")
	add_child(level)
	while LevelSurvey.of(level) == null:
		await get_tree().physics_frame
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)  # here ticks run faster than time
	var args := OS.get_cmdline_user_args()
	if "round" in args:
		await bots(int(args[1]) if args.size() > 1 else 180, int(args[2]) if args.size() > 2 else 1)
	else:
		for part: String in ["ways", "clockwork", "under", "falling", "rewards"]:
			await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func goes(from: Vector3, to: Vector3) -> float:
	var way := NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	if way.is_empty() or way[-1].distance_to(to) > 1.2:
		return INF
	var long := 0.0
	for i in range(1, way.size()):
		long += way[i].distance_to(way[i - 1])
	return long


func ways() -> void:
	for phase in Silo.PHASES.size():
		level.keep_time((phase * Silo.PERIOD + 10.0) * Silo.TICKS)
		await ticks(4)
		var open := level.doors.filter(func(d: BlastDoor) -> bool: return d.open)
		check(open.size() == level.doors.filter(func(d: BlastDoor) -> bool: return d.lift == 1.0).size(), "arrangement %d: bots count on the %d doors that hang open" % [phase + 1, open.size()])
		var lost := Array(level.patrol_points).filter(func(p: Vector3) -> bool: return goes(WEST, p) == INF)
		check(lost.is_empty(), "arrangement %d: every place can be reached %s" % [phase + 1, lost])
		var a := goes(WEST, EAST)
		check(a < 140, "arrangement %d: from end to end, %.0f m; to the shaft %.0f and %.0f m" % [phase + 1, a, goes(WEST, HALL), goes(EAST, HALL)])
		var cut := []
		for d: BlastDoor in open:  # any one door may be held by the other team
			d.allow(false)
			await ticks(3)
			if goes(WEST, EAST) == INF or goes(WEST, HALL) == INF or goes(EAST, HALL) == INF:
				cut.append(d.global_position)
			d.allow(true)
		check(cut.is_empty(), "arrangement %d: no single door is the only way %s" % [phase + 1, cut])
		await ticks(3)


## Where the doors are depends on the tick alone.
func clockwork() -> void:
	var state := func() -> Array:
		return level.doors.map(func(d: BlastDoor) -> Array: return [d.lift, d.open, d._leaf.position.y, d._words[0].text])
	var seen := {}
	for t in range(0, 4 * 45 * 60 + 600, 7):
		level.keep_time(t)
		seen[t] = state.call()
	var order := seen.keys()
	seed(3)
	order.shuffle()
	var wrong := 0
	for t: int in order:
		level.keep_time(t)
		wrong += 0 if state.call() == seen[t] else 1
	check(wrong == 0, "%d moments in any order show the doors the same" % order.size())
	# A way opens before the others shut.
	var few := 9
	for t: int in seen:
		few = mini(few, seen[t].filter(func(d: Array) -> bool: return d[0] > .85).size())
	check(few >= 3, "at least %d doors are up at any moment" % few)


## Nobody is stuck in a door or gets through a shut one.
func under() -> void:
	var all := await stage(6)
	var door: BlastDoor = level.doors.filter(func(d: BlastDoor) -> bool: return absf(d.global_position.x) > 19)[0]
	game.tick = roundi((Silo.PERIOD - 3.0) * Silo.TICKS)  # the tunnels shut next
	for i in 6:
		all[i].spawn(door.to_global(Vector3(0.0 + (i - 2.5) * .55, .05, [-.45, -.2, -.02, .02, .2, .45][i])), 0)
	var low := 0
	var inside := 0
	for i in 60 * 9:
		await get_tree().physics_frame
		for s: Soldier in all:
			low += 1 if s.state.crouch_amount > .9 else 0
			if door.lift * BlastDoor.HEIGHT < Soldier.CROUCH_HEIGHT and absf(door.to_local(s.global_position).z) < .4:
				inside += 1
	check(door.lift == 0.0, "the door is shut")
	check(low > 0, "whoever is under it ducks")
	check(inside == 0, "and is out before it is down (%d)" % inside)
	check(all.all(func(s: Soldier) -> bool: return s.state.alive and level.has_room(s.global_position)), "nobody is hurt")
	var s: Soldier = all[0]
	s.spawn(door.to_global(Vector3(0, .05, 3)), 0)
	var hand: Hand = game.brains[s]
	hand.cmd.yaw = door.global_rotation.y
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.set("sprint", true)
	await ticks(120)
	check(door.to_local(s.global_position).z > .5, "a shut door stops people")
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(door.to_global(Vector3(.5, 1.5, 3)), door.to_global(Vector3(.5, 1.5, -3)), Soldier.LAYER_WORLD))
	check(not hit.is_empty(), "and bullets")


func falling() -> void:
	var all := await stage(1)
	var s: Soldier = all[0]
	var how := []
	game.killed.connect(func(_v: Soldier, k: Soldier, _h: bool, why: String) -> void: how.append([k == s, why]))
	s.spawn(Vector3(3.7, .5, 0), 0)
	var before: int = game.scores[0] if "scores" in game else 0
	await ticks(150)
	check(how == [[true, "fall"]], "falling into the shaft kills: %s" % [how])
	check((game.scores[0] if "scores" in game else 0) <= before, "and is worth nothing")
	s.spawn(Vector3(8.5, .05, 0), PI / 2)
	var hand: Hand = game.brains[s]
	hand.cmd.yaw = PI / 2
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.set("sprint", true)
	await ticks(90)
	check(s.state.alive and s.global_position.y > -.2, "the rail stops whoever runs at it (%s)" % s.global_position)


func rewards() -> void:
	# An attack drone in a low room.
	var all := await stage(4)
	var a: Soldier = all[0]
	a.spawn(Vector3(11.8, .05, 17.2), 0)
	var at := Vector3(3.4, .05, 16.4)
	for i in [1, 3]:
		all[i].spawn(at + Vector3(i * .5 - 1, 0, 0), 0)
	all[2].spawn(at + Vector3(0, 0, -7), 0)  # in the hall, on the caller's side
	a.state.rewards = [1, 1, 1, 1]
	var hand: Hand = game.brains[a]
	var d := at - a.eye()
	hand.cmd.yaw = atan2(-d.x, -d.z)
	hand.cmd.pitch = asin(d.normalized().y)
	await ticks(3)
	game.use_reward(a, Support.Kind.AIRSTRIKE)
	check(game.supports.size() == 1, "a drone strike can be called in a room")
	var lands := []
	for i in 400:
		await get_tree().physics_frame
		for f in game.falling:
			if f not in lands:
				lands.append(f)
	check(lands.size() > 2 and lands.all(func(f: Support.Falling) -> bool: return f.at.y > -.1 and f.at.y < 2.6 and f.at.z > 14.1), "its drones land in that room: %s" % [lands.map(func(f: Support.Falling) -> Vector3: return f.at.snappedf(.1))])
	check(a.state.kills == 2 and a.state.alive, "and reach the enemies there (%d), not the caller" % a.state.kills)
	game.use_reward(a, Support.Kind.BARRAGE)
	lands.clear()
	for i in 1500:
		await get_tree().physics_frame
		for f in game.falling:
			if f not in lands:
				lands.append(f)
	check(lands.size() > 5 and lands.all(func(f: Support.Falling) -> bool: return f.at.y < 6.7), "%d bunker busters land on floors, highest %.1f m" % [lands.size(), lands.map(func(f: Support.Falling) -> float: return f.at.y).max()])
	# The gun drone keeps clear of everything on its round.
	if not a.state.alive:
		game.respawn(a)
	a.state.rewards = [0, 0, 1, 0]
	await ticks(3)
	var n := game.supports.size()
	game.use_reward(a, Support.Kind.HELICOPTER)
	check(game.supports.size() == n + 1, "a gun drone can be called")
	if game.supports.size() == n + 1:
		var sup: Support = game.supports[-1]
		var ball := SphereShape3D.new()
		ball.radius = 1.25
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.collision_mask = Soldier.LAYER_WORLD
		var bumps := []
		for i in range(0, roundi(sup.lasts() * 60), 10):
			q.transform.origin = sup.place(sup.began + i)
			if get_world_3d().direct_space_state.intersect_shape(q, 1):
				bumps.append(q.transform.origin.snappedf(.1))
		check(bumps.is_empty(), "it touches nothing on its round %s" % [bumps.slice(0, 5)])


func bots(seconds: int, from: int) -> void:
	seed(from)
	await new_match()
	for i in 12:
		var s := game.add_soldier("Bot%d" % i, i % 2, true, WeaponStats.from_table("m4" if i % 2 else "ak47"))
		game.brains[s] = BotBrain.new(s, game, .4)
	var causes := {}
	var falls := []
	game.killed.connect(func(v: Soldier, _k: Soldier, _h: bool, why: String) -> void:
		causes[why] = causes.get(why, 0) + 1
		if why == "fall":
			falls.append(v.get_meta("edge", v.global_position)))
	for s in game.soldiers:
		game.respawn(s)
	var still := {}
	var worst := 0.0
	var where := Vector3.ZERO
	var over_60 := 0
	var through := 0
	for i in seconds * 60:
		await get_tree().physics_frame
		for s: Soldier in game.soldiers:
			if not s.state.alive:
				still.erase(s)
				continue
			if s.global_position.y > -.1:
				s.set_meta("edge", s.global_position.snappedf(.1))
			var was: Array = still.get(s, [s.global_position, i])
			if was[0].distance_to(s.global_position) > 1.5:
				was = [s.global_position, i]
			still[s] = was
			if i - was[1] == 60 * 25:
				over_60 += 1
				print("      still for 25 s: ", s.state.name, " at ", s.global_position.snappedf(.1))
			if (i - was[1]) / 60.0 > worst:
				worst = (i - was[1]) / 60.0
				where = was[0]
			for d in level.doors:
				if absf(d.to_local(s.global_position).z) < .2 and absf(d.to_local(s.global_position).x) < d.wide / 2 and s.global_position.y < 2:
					through += 1
	print("deaths %s, put back %d; falls from %s; longest still %.0f s at %s; %d ticks in doorways" % [causes, game.rescues, falls, worst, where.snappedf(.1), through])
	check(falls.size() <= seconds / 60, "%d fell in %d seconds" % [falls.size(), seconds])
	check(game.rescues == 0, "nobody left the level")
	check(over_60 == 0, "nobody stood still for 25 seconds")
