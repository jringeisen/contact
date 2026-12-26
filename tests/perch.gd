extends Node3D
## The high places of a level with ladders: how much they see, whether bots get up and down,
## and how long someone lasts there against five bots.
## Run: LEVEL=crane godot --headless --fixed-fps 60 --path . res://tests/perch.tscn [-- view climbs siege]

var level: Level
var game: Match
var failures := 0


class Still:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	seed(5)
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	while LevelSurvey.of(level) == null:
		await ticks(1)
	for p in level.lookouts:  # the ladders join the ways a moment later
		while true:
			var way := NavigationServer3D.map_get_path(get_world_3d().navigation_map, level.spawns[0][0].origin, p, true)
			if way.size() > 0 and way[-1].distance_to(p) < 1.0:
				break
			await ticks(1)
	var parts := OS.get_cmdline_user_args()
	for part: String in (parts if parts else PackedStringArray(["view", "climbs", "siege"])):
		game = Match.new()
		game.level = level
		game.score_limit = 9999
		add_child(game)
		await call(part)
		game.queue_free()
		await ticks(1)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func view() -> void:
	var map := get_world_3d().navigation_map
	var open := 0
	var all := 0
	var seen := func(at: Vector3) -> bool:
		return Array(level.lookouts).any(func(p: Vector3) -> bool: return game.clear(p + Vector3.UP * 1.66, at + Vector3.UP * 1.5))
	for x in range(-int(level.half.x) + 2, int(level.half.x) - 1, 2):
		for z in range(-int(level.half.y) + 2, int(level.half.y) - 1, 2):
			var at := NavigationServer3D.map_get_closest_point(map, Vector3(x, .1, z))
			if Vector2(at.x - x, at.z - z).length() < .5 and at.y < .5:
				all += 1
				open += int(seen.call(at))
	check(open < all * .55, "the high places together see %d%% of the ground" % (100.0 * open / all))
	if OS.has_environment("PLAN"):  # what they see, from above: # hidden, . seen
		for z in range(-int(level.half.y) + 1, int(level.half.y), 2):
			var row := "%4d " % z
			for x in range(-int(level.half.x) + 1, int(level.half.x), 1):
				var at := NavigationServer3D.map_get_closest_point(map, Vector3(x, .1, z))
				row += " " if Vector2(at.x - x, at.z - z).length() > .5 or at.y > .5 else ("." if seen.call(at) else "#")
			print(row)
	var bare := 0
	for team in 2:
		for t: Transform3D in level.spawns[team]:
			if seen.call(t.origin):
				bare += 1
				print("      sees the spawn at ", t.origin)
	check(bare == 0, "%d first spawns in their sight" % bare)
	var hidden := LevelSurvey.of(level).spawn_spots.filter(func(s: LevelSurvey.Spot) -> bool: return not seen.call(s.at)).size()
	check(hidden > 12, "%d of %d other places to come back at are out of it" % [hidden, LevelSurvey.of(level).spawn_spots.size()])


## A bot goes up to each high place from both ends, watches, and comes down again.
func climbs() -> void:
	var bots := []
	for i in level.lookouts.size() * 2:
		var s := game.add_soldier("B%d" % i, 0, true)
		s.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
		var brain := BotBrain.new(s, game, .5)
		game.brains[s] = brain
		var from: Transform3D = level.spawns[i % 2][i]
		s.spawn(from.origin, 0)
		brain.reset()
		brain._survey = LevelSurvey.of(level)
		brain._lookout = level.lookouts[i / 2]
		brain._go_to(brain._lookout)
		brain._repath = 60.0
		bots.append([s, brain, brain._lookout, -1, -1])
	for i in 60 * 50:
		await ticks(1)
		for b: Array in bots:
			if b[3] < 0 and b[1]._watch > 0.0:
				b[3] = i
				b[1]._watch = 1.0
			elif b[3] > 0 and b[4] < 0 and b[1]._lookout == Vector3.INF:
				b[4] = 0
				b[1]._go_to(level.spawns[0][0].origin)
				b[1]._repath = 60.0
			elif b[4] == 0 and b[0].global_position.y < .5:
				b[4] = i
	for b: Array in bots:
		check(b[3] > 0 and b[4] > 0, "up to %s in %.1f s, watches, back on the ground %.1f s later" % [b[2], b[3] / 60.0, (b[4] - b[3]) / 60.0])
		if b[3] < 0 or b[4] <= 0:
			print("      now at ", b[0].global_position)


## Someone on each high place against five bots, first just standing there and then as good a shot
## as they are.
func siege() -> void:
	var camper := game.add_soldier("Camper", 1, true)
	var foes: Array[Soldier] = []
	for i in 5:
		var f := game.add_soldier("F%d" % i, 0, true)
		foes.append(f)
		var brain := BotBrain.new(f, game, .4)
		game.brains[f] = brain
		f.damaged.connect(func(_a: float, from: Vector3) -> void: brain.hurt_from(from))
	var ended := [false, 0, 0]  # dead, by someone up there, bots killed
	game.killed.connect(func(victim: Soldier, killer: Soldier, _h: bool, _how: String) -> void:
		if victim == camper:
			ended[0] = true
			ended[1] += int(killer.global_position.y > 5.0)
		else:
			ended[2] += 1)
	camper.fired.connect(func(from: Vector3, _h: Array) -> void:
		for f in foes:
			if f.state.alive:
				game.brains[f].hear(from, 1, 60.0))
	for shoots: bool in [false, true]:
		var lasted := []
		ended[1] = 0
		ended[2] = 0
		for i in 9:
			for f in foes:
				game.respawn(f)
			ended[0] = false
			camper.spawn(level.lookouts[i % level.lookouts.size()] + Vector3.UP * .05, 0)
			var brain := BotBrain.new(camper, game, .4)
			game.brains[camper] = brain if shoots else Still.new()
			brain._watch = 9999.0
			var n := 0
			while not ended[0] and n < 60 * 90:
				await ticks(1)
				n += 1
				if n % 180 == 0:  # as the minimap and the shots of others would tell them
					for f in foes:
						if f.state.alive:
							game.brains[f].hear(camper.global_position, 1, 200.0)
			lasted.append(n / 60.0)
		lasted.sort()
		check(lasted[4] < 45.0, "%s up there lasts %.0f s as a rule, %.0f s at the longest; %d of 9 fell to someone who had climbed%s" % ["a fighter" if shoots else "someone standing still", lasted[4], lasted[8], ended[1], "; it killed %.1f a life" % (ended[2] / 9.0) if shoots else ""])
