extends Node3D
## How well enemies fight, and whether they can use every way over and up.
## Run: godot --headless --fixed-fps 60 --path . res://tests/enemies.tscn [-- duels ways cover high]

class Dummy:
	var cmd := PlayerCommand.new()
	var weave := false
	var t := 0.0
	func command(d: float) -> PlayerCommand:
		t += d
		cmd.move = Vector2(1 if fmod(t, 1.4) < .7 else -1, 0) if weave else Vector2.ZERO
		return cmd
	func reset() -> void:
		pass

var level: Level
var game: Match
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	seed(3)
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	while not level.walkable():
		await ticks(1)
	while LevelSurvey.of(level) == null:
		await ticks(1)
	var parts := OS.get_cmdline_user_args()
	for part: String in (parts if parts else PackedStringArray(["duels", "ways", "cover"])):
		game = Match.new()
		game.level = level
		game.score_limit = 9999
		add_child(game)
		await call(part)
		game.queue_free()
		await ticks(1)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## Time to kill someone who comes into view 15 m away, standing or weaving.
func duels() -> void:
	var bot := game.add_soldier("Bot", 0, true, WeaponStats.from_table("ak47"))
	var foe := game.add_soldier("Foe", 1, false)
	var dummy := Dummy.new()
	game.brains[foe] = dummy
	var first := [0]
	bot.fired.connect(func(_f: Vector3, _h: Array) -> void: first[0] = first[0] if first[0] else game.tick)
	var last := 99.0
	for skill: float in [0.0, .4, 1.0]:
		var line := "skill %d%%:" % roundi(skill * 100)
		var usual := 0.0
		for weave: bool in [false, true]:
			var react := []
			var took := []
			for i in 24:
				dummy.weave = weave
				bot.spawn(Vector3(-44, .05, -28), PI)
				foe.spawn(Vector3(-44, .05, -13), 0)
				bot.state.grenades = 0
				var brain := BotBrain.new(bot, game, skill)
				brain._rng.seed = 100 + i
				game.brains[bot] = brain
				brain.reset()
				first[0] = 0
				var start := game.tick
				while foe.state.alive and game.tick - start < 60 * 12:
					await ticks(1)
				react.append((first[0] - start) / 60.0)
				took.append((game.tick - start) / 60.0)
			react.sort()
			took.sort()
			line += " %s: first shot %.2f s, kill %.2f s" % ["weaving" if weave else "standing", react[12], took[12]]
			usual = took[12]
		check(usual < last, line)
		last = usual


## Every climb and vault the survey found, tried from its start.
func ways() -> void:
	var survey := LevelSurvey.of(level)
	print("      %d places by cover, %d places to come back at, %d roofs" % [survey.spots.size(), survey.spawn_spots.size(), survey.roofs.size()])
	var kinds := {}
	var bots := []
	for w in survey.ways:
		var s := game.add_soldier("B%d" % bots.size(), 0, true)
		s.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
		var brain := BotBrain.new(s, game, .5)
		game.brains[s] = brain
		var dir := w.to - w.from
		s.spawn(w.from + Vector3.UP * .05, atan2(-dir.x, -dir.z))
		brain.reset()
		brain._survey = survey
		brain._way = w
		brain._repath = 99
		bots.append([s, brain, w, 0])
	for i in 3300 if level.carriers else 420 if level.ladders else 140:
		await ticks(1)
		for b: Array in bots:
			if b[1]._way != b[2] and b[3] == 0:  # done, or already on another way
				b[3] = 1 if b[0].global_position.distance_to(b[2].to) < 1.6 else 2
	for b: Array in bots:
		var name: String = LevelSurvey.Link.keys()[b[2].kind].to_lower()
		var row: Array = kinds.get(name, [0, 0])
		row[1] += 1
		if b[3] == 1:
			row[0] += 1
		else:
			print("      failed: %s %s to %s, ended %s" % [name, b[2].from, b[2].to, b[0].global_position])
		kinds[name] = row
	for k: String in kinds:
		check(kinds[k][0] >= kinds[k][1] * .9, "%s: %d of %d work" % [k, kinds[k][0], kinds[k][1]])


## Hurt in the open, it gets out of sight, and comes back healed and loaded.
func cover() -> void:
	var bot := game.add_soldier("Bot", 0, true)
	var foe := game.add_soldier("Foe", 1, false)
	game.brains[foe] = Dummy.new()
	var hid := 0
	var seen := 0
	var back := 0
	var after := []
	for i in 16:
		var at := Vector3([-24.0, -20.0, 20.0, 24.0][i % 4], .05, [1.0, 7.0, 11.5, -10.5][i / 4])
		bot.spawn(at, 0)
		var brain := BotBrain.new(bot, game, .4)
		brain._rng.seed = i
		game.brains[bot] = brain
		var to := Vector3(-at.x, 0, 0).normalized()
		foe.spawn(at + to * -14.0, 0)
		bot.state.yaw = atan2(to.x, to.z)
		brain.reset()
		bot.state.health = 30
		bot.state.since_damage = 0
		bot.state.ammo = 4
		foe.state.health = 1e6
		brain.hurt_from(foe.global_position)
		await ticks(1)
		if brain.can_see(foe):
			seen += 1
		else:
			continue
		var hidden := 0
		for k in 60 * 5:
			await ticks(1)
			if not brain.can_see(foe):
				hidden = k
				break
		hid += int(hidden > 0)
		after.append(hidden / 60.0)
		var before := back
		for k in 60 * 12:
			await ticks(1)
			if bot.state.health > 75 and bot.state.ammo > 20 and bot.state.slot == 0:
				back += 1
				break
		if back == before:
			print("      %d not back: health %d, ammo %d, reloading %s, cover %s, sees %s, alive %s, at %s from %s" % [i, bot.state.health, bot.state.ammo, bot.state.reloading(), brain._cover != null, brain._visible, bot.state.alive, bot.global_position, at])
	after.sort()
	check(hid >= seen * .8 and seen >= 8, "hurt, out of sight in %d of %d, usually after %.1f s" % [hid, seen, after[after.size() / 2]])
	check(back >= seen * .8, "back healed and loaded within 12 s in %d of %d" % [back, seen])


## Walks to every place above the ground that bots are sent to, from the team's own end.
func high() -> void:
	var survey := LevelSurvey.of(level)
	var bots := []
	for p in level.patrol_points:
		if p.y > .1:
			var s := game.add_soldier("B%d" % bots.size(), 0, true)
			s.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
			var brain := BotBrain.new(s, game, .5)
			game.brains[s] = brain
			var start: Transform3D = level.spawns[0][bots.size() % 6]
			s.spawn(start.origin, start.basis.get_euler().y)
			brain.reset()
			brain._survey = survey
			brain._go_to(p)
			brain._repath = 99
			bots.append([s, brain, p, INF])
	for i in 60 * 40:
		await ticks(1)
		for b: Array in bots:
			b[3] = minf(b[3], b[0].global_position.distance_to(b[2]))
			if b[3] < 1.0:
				b[1]._repath = 99
	var there := bots.filter(func(b: Array) -> bool: return b[3] < 1.0).size()
	for b: Array in bots:
		if b[3] >= 1.0:
			print("      only within %.1f m of %s, last at %s" % [b[3], b[2], b[0].global_position])
	check(there == bots.size(), "%d of %d places above the ground reached on foot" % [there, bots.size()])
