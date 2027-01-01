extends Node3D
## Capturing points: the rules, where the points lie, what is sent, and whole rounds of bots.
## Run: godot --headless --fixed-fps 60 --path . res://tests/points.tscn
## With `-- round [seed] [each side]` bots play a round to its end instead. LEVEL picks the level.

var level: Level
var game: Match
var failures := 0
var news := []


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await game.ticked


func new_match(limit := 100) -> void:
	if game:
		game.queue_free()
		await get_tree().physics_frame
	game = Match.new()
	game.level = level
	game.score_limit = limit
	game.set_mode("points")
	add_child(game)
	news.clear()
	game.point_changed.connect(func(p: ControlPoint, team: int, by: Array) -> void:
		news.append([p.letter(), team, by.map(func(s: Soldier) -> String: return s.state.name)]))


## A place on a point where a person can stand.
func on(p: ControlPoint, turn := 0.0) -> Vector3:
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p.at + Vector3(2.5, .1, 0).rotated(Vector3.UP, turn)) + Vector3.UP * .05


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	while level.survey == null:
		await get_tree().physics_frame
	var args := OS.get_cmdline_user_args()
	if "round" in args:
		await round_of_bots(int(args[1]) if args.size() > 1 else 1, int(args[2]) if args.size() > 2 else 5)
	else:
		await places()
		await rules()
		await winning()
		await wire()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## Each can be walked to from both ends, about as far for one team as for the other.
func places() -> void:
	await new_match()
	check(game.points.size() == 3, "three points on %s" % level.id)
	var map := get_world_3d().navigation_map
	var walks := []
	for p in game.points:
		var row := []
		for team in 2:
			var least := INF
			for from: Transform3D in level.spawns[team]:
				for turn: float in [0.0, PI]:
					var path := NavigationServer3D.map_get_path(map, from.origin, on(p, turn), true)
					var far := 0.0
					for i in path.size() - 1:
						far += path[i].distance_to(path[i + 1])
					if path and path[-1].distance_to(on(p, turn)) < 1.0:
						least = minf(least, far)
			row.append(least)
		walks.append(row)
		var room := 0
		for i in 200:
			var at := p.at + Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * sqrt(i / 200.0) * p.reach
			var walk := NavigationServer3D.map_get_closest_point(map, at + Vector3.UP * .1)
			room += int(Vector2(walk.x - at.x, walk.z - at.z).length() < .25 and absf(walk.y - p.at.y) < 1.0)
		check(room > 100, "%s: %d%% of it is free to stand on" % [p.letter(), room / 2])
	print("      walk to A, B, C: %s m for one team, %s m for the other" % [walks.map(func(w: Array) -> int: return roundi(w[0])), walks.map(func(w: Array) -> int: return roundi(w[1]))])
	check(absf(walks[0][0] - walks[2][1]) < 6 and absf(walks[1][0] - walks[1][1]) < 6 and absf(walks[2][0] - walks[0][1]) < 6, "neither team has the shorter way")


func rules() -> void:
	await new_match()
	var t := Tuning.points()
	var a := game.add_soldier("A", 0, false)
	var a2 := game.add_soldier("A2", 0, false)
	var e := game.add_soldier("E", 1, false)
	var p := game.points[1]
	var away := level.spawns[0][0].origin as Vector3
	for s: Soldier in [a, a2, e]:
		s.spawn(away, 0)
	await ticks(5)
	check(p.hold == 0.0 and p.team == -1 and news.is_empty(), "nobody has it at first")
	a.spawn(on(p), 0)
	var whole := roundi(t.capture_time * 60)
	await ticks(whole - 10)
	check(p.team == -1 and p.share(0) > .9, "nearly taken after %.1f s" % (t.capture_time - .17))
	await ticks(14)
	check(p.team == 0 and news == [["B", 0, ["A"]]], "one person takes a free one in %.1f s: %s" % [t.capture_time, news])
	a.spawn(away, 0)
	e.spawn(on(p), 0)
	await ticks(whole / 2)
	check(p.team == 0 and absf(p.share(0) - .5) < .05, "an enemy empties it first")
	a.spawn(on(p, PI), 0)
	var was := p.hold
	await ticks(60)
	check(p.contested() and p.hold == was, "nothing moves while both are there")
	a.spawn(away, 0)
	await ticks(1)
	e.spawn(away, 0)
	await ticks(whole)
	check(p.team == 0 and p.hold == 1.0, "left alone, it goes back to its holder")
	news.clear()
	e.spawn(on(p), 0)
	await ticks(whole + 4)
	check(p.team == -1 and news == [["B", -1, ["E"]]], "then it is nobody's")
	await ticks(whole + 4)
	check(p.team == 1 and news.size() == 2, "and then theirs, after twice the time")
	e.spawn(away, 0)
	a.spawn(on(p), 0)
	a2.spawn(on(p, PI), 0)
	var n := 0
	while p.team != 0 and n < 2000:
		n += 1
		await ticks(1)
	check(absf(n - 2 * whole / (1 + t.extra_speed)) < 8, "two together are faster: %.1f s instead of %.1f" % [n / 60.0, t.capture_time * 2])
	check(news[-1][2] == ["A", "A2"], "and both get the credit")
	var before := game.score.duplicate()
	game.apply_damage(a, e, 500, false)
	check(game.score == before and e.state.kills == 1, "a kill counts for the player, not for the score")
	a2.spawn(p.at + Vector3(2, ControlPoint.HIGH + 3, 0), 0)
	check(not p.inside(a2.global_position), "high above it does not count")


func winning() -> void:
	await new_match(12)
	var t := Tuning.points()
	var a := game.add_soldier("A", 0, false)
	game.add_soldier("E", 1, false).spawn(level.spawns[1][0].origin, 0)
	a.spawn(level.spawns[0][0].origin, 0)
	var won := [-1]
	game.finished.connect(func(w: int) -> void: won[0] = w)
	for i in 3:
		game.points[i].team = [0, 1, 0][i]
		game.points[i].hold = [1.0, -1.0, 1.0][i]
	await ticks(roundi(t.score_every * 60) + 1)
	check(game.score == [2, 1], "each point held scores one every %.0f s: %s" % [t.score_every, game.score])
	game.score = [11, 11]
	game.points[2].team = -1
	await ticks(roundi(t.score_every * 60))
	check(game.score == [12, 12] and not game.over, "level at the end, they play on")
	game.points[1].team = -1
	await ticks(roundi(t.score_every * 60))
	check(game.over and won[0] == 0, "until one is ahead")


## What someone who joined is told.
func wire() -> void:
	await new_match()
	var a := game.add_soldier("A", 0, false)
	a.spawn(on(game.points[2]), 0)
	game.points[0].team = 1
	game.points[0].hold = -1.0
	await ticks(60)
	var data := Wire.pack_match(9, game, a, 4)
	var got := Wire.unpack_match(data, 9, 1)
	check(got.points.size() == 3 and got.points[0].team == 1 and got.points[0].hold == -1.0 and got.points[2].here == [1, 0]
			and absf(got.points[2].hold - game.points[2].hold) < .001 and got.done == 4 and got.me.size() == 9, "the points arrive as they are (%d bytes)" % data.size())
	var own: Array = [a.life, a.state.health, a.state.since_damage, a.state.respawn_in, a.save(), a.state.streak, a.state.rewards, a.state.armor, []]
	check(var_to_bytes(got.me) == var_to_bytes(own), "one's own state arrives exactly")
	var odd := [null, -3, 255, 256, .1, -0.5, 1.0, Vector3(1, -2, .3), [], [[true]], "words", Vector2(1, 2), {"a": 1}]
	var b := StreamPeerBuffer.new()
	Wire._write(b, odd)
	b.seek(0)
	check(var_to_bytes(Wire._read(b)) == var_to_bytes(odd), "and so would anything else")
	var cut := StreamPeerBuffer.new()
	cut.data_array = b.data_array.slice(0, 20)
	Wire._read(cut)
	check(true, "a list cut short does no harm")
	check(Wire.unpack_match(data.slice(0, 48), 9, 1).is_empty(), "a packet cut short is thrown away")


func round_of_bots(from: int, each: int) -> void:
	seed(from)
	await new_match(Modes.limit("points"))
	var kills := [0]
	var swaps := [0, 0]
	var held := [0, 0, 0]  ## ticks that nobody, team 0 and team 1 had a point
	var by_point := [0, 0, 0]
	var busy := 0
	var standing := 0
	var alive := 0
	var high := [0]
	var overlook := 0
	game.killed.connect(func(_v: Soldier, k: Soldier, _h: bool, _how: String) -> void:
		kills[0] += 1
		high[0] += int(k.global_position.y > 5.0))
	for i in each * 2:
		var s := game.add_soldier("Bot%d" % i, i % 2, true, WeaponStats.from_table("m4" if i % 2 else "ak47"))
		var brain := BotBrain.new(s, game, .4)
		game.brains[s] = brain
		s.damaged.connect(func(_a: float, at: Vector3) -> void: brain.hurt_from(at))
		s.fired.connect(func(at: Vector3, _h: Array) -> void:
			for o: Soldier in game.brains:
				if o.state.alive:
					game.brains[o].hear(at, s.state.team, s.weapon.heard_from))
	game.spawned.connect(func(s: Soldier) -> void: game.brains[s].reset())
	game.point_changed.connect(func(p: ControlPoint, team: int, _by: Array) -> void:
		if team >= 0:
			swaps[team] += 1
			by_point[p.id] += 1)
	for s in game.soldiers:
		game.respawn(s)
	var n := 0
	while not game.over and n < 60 * 900:
		n += 1
		await game.ticked
		for p in game.points:
			held[p.team + 1] += 1
			busy += int(p.contested())
		if n % 10 == 0:
			for s in game.soldiers:
				alive += int(s.state.alive)
				standing += int(s.state.alive and game.points.any(func(p: ControlPoint) -> bool: return p.inside(s.global_position)))
				overlook += int(s.state.alive and s.global_position.y > 12.0)
	var all := 3.0 * n
	print("      %s seed %d: %d to %d in %d:%02d, %d kills (%d from high up)" % [level.id, from, game.score[0], game.score[1], n / 3600, n / 60 % 60, kills[0], high[0]])
	print("      taken %d and %d times, by point %s; held by nobody %d%%, one team %d%%, the other %d%%; contested %d%%; %d%% of soldiers on a point, %.1f%% at the top" % [
			swaps[0], swaps[1], by_point, 100 * held[0] / all, 100 * held[1] / all, 100 * held[2] / all, 100 * busy / all, 100 * standing / maxi(1, alive), 100.0 * overlook / maxi(1, alive)])
	check(game.over and game.rescues == 0, "the round ends, and nobody left the level")
	check(by_point.min() > 0, "every point is taken at some time")
