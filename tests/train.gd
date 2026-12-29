extends Node3D
## The train of the night yard: where it is, what it stops and whom it kills, and whether bots keep off it.
## Run: LEVEL=nightjar godot --headless --fixed-fps 60 --path . res://tests/train.tscn [-- seconds]

class Still:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

var level: Level
var game: Match
var train: Train
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


## The tick at which the front of train `n` is at z.
func when(n: int, z: float) -> int:
	return roundi(train.starts(n) + (z * train.way(n) + train.edge) / Train.SPEED * 60.0)


func across(z: float) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-4, 1.6, z), Vector3(4, 1.6, z), Soldier.LAYER_WORLD))


func _ready() -> void:
	seed(4)
	level = Levels.make("nightjar")
	add_child(level)
	train = level.train
	while LevelSurvey.of(level) == null:
		await get_tree().physics_frame
	_places()
	await _kills()
	await _bots()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func _new_match(salt: int) -> void:
	if game:
		game.queue_free()
		await get_tree().physics_frame
	game = Match.new()
	game.level = level
	game.salt = salt
	game.score_limit = 9999
	add_child(game)


func _places() -> void:
	var other := Train.new(level)
	other.long = train.long
	var same := true
	var gaps := []
	var ways := {}
	for salt: int in [1, 7, 123456789, 4294967295]:
		train.salt = salt
		other.salt = salt
		for n in 12:
			ways[train.way(n)] = true
			gaps.append((train.starts(n + 1) - train.starts(n)) / 60.0)
			for t in range(train.starts(n) - 200, train.starts(n) + 900, 37):
				same = same and is_equal_approx(train.front(t), other.front(t))
	check(same, "the same place at the same tick, asked twice")
	check(ways.size() == 2, "it comes from both sides")
	check(gaps.min() > 40.0 and gaps.max() < 80.0, "from one train to the next: %.0f to %.0f s" % [gaps.min(), gaps.max()])
	other.free()
	train.salt = 7
	# The solid part, moved within one tick, and back.
	var t := float(when(0, 0))
	train.place(t - 60)
	check(across(0.0).is_empty(), "a second before, one sees across the track")
	train.place(t + 60)
	check(not across(0.0).is_empty(), "a second after, it stops a shot, at once")
	train.place(t - 60)
	check(across(0.0).is_empty(), "put back to where someone saw it, the shot passes again")
	var gone := t + (train.long + 2) / Train.SPEED * 60
	train.place(gone)
	check(across(0.0).is_empty(), "it is past %.1f s later" % ((gone - t) / 60))
	check(train.due(0, t - 120) > 1.9 and train.due(0, t - 120) < 2.1 and train.due(0, t + 60) == 0.0 and train.due(0, gone + 5) == INF, "how long until it comes is right")
	for c: float in [t + 30, t + 100]:
		var where := train.front(c) - train.way(0) * 3.0
		train.place(c)
		var hit := across(where)
		check(not hit.is_empty() and absf(absf(hit.position.x) - 1.4) < .5, "its side is where it is drawn")


func _kills() -> void:
	await _new_match(7)
	var on := game.add_soldier("On", 0, false)
	var by := game.add_soldier("By", 0, false)
	var up := game.add_soldier("Up", 0, false)
	var how := []
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, h: String) -> void: how.append([v, k, h]))
	for s: Soldier in [on, by, up]:
		game.brains[s] = Still.new()
	on.spawn(Vector3(0, .05, 0), 0)
	by.spawn(Vector3(2.0, .05, 0), 0)
	up.spawn(Vector3(0, 5.3, -27), 0)
	var due := when(0, 0)
	game.tick = due - 90
	var died := 0
	for i in 60 * 11:
		await game.ticked
		if not on.state.alive and died == 0:
			died = game.tick
			on.state.respawn_in = 99
	check(absi(died - due) < 4, "someone on the track dies as it arrives (%d ticks off)" % (died - due))
	check(how.size() == 1 and how[0][1] == on and how[0][2] == "train", "only they do, and by the train")
	check(by.state.alive and by.global_position.distance_to(Vector3(2, 0, 0)) < .3, "beside the track it passes by")
	check(up.state.alive and up.global_position.y > 5.0, "on the footbridge it passes under")
	check(game.score == [0, 0] and on.state.deaths == 1, "it costs a life and gives nobody a point")
	# A crate's width before it, a joiner who saw it a moment ago is judged by what they saw.
	on.spawn(Vector3(0, .05, 0), 0)
	train.salt = 7
	var next := when(1, 0)
	game.tick = next - 1
	game.brains[on].cmd.seen = next - 14
	for i in 8:
		game.brains[on].cmd.seen = game.tick - 13
		await game.ticked
	check(on.state.alive, "someone who sees it 13 ticks late is still alive when it is there for the host")
	for i in 14:
		game.brains[on].cmd.seen = game.tick - 13
		await game.ticked
	check(not on.state.alive, "and dies when it reaches them on their own screen")


## Bots play with a train all the time.
func _bots() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := int(args[0]) if args else 240
	await _new_match(99)
	game.set_mode("points")
	var by_train := [0]
	var kills := [0]
	var crossed := {}
	var side := {}
	game.killed.connect(func(v: Soldier, _k: Soldier, _h: bool, h: String) -> void:
		kills[0] += 1
		if h == "train":
			by_train[0] += 1
			print("      %s killed by the train at %s, moving %s" % [v.name, v.global_position, v.velocity]))
	for i in 12:
		var s := game.add_soldier("Bot%d" % i, i % 2, true)
		game.brains[s] = BotBrain.new(s, game, .4)
	game.spawned.connect(func(s: Soldier) -> void:
		game.brains[s].reset()
		side.erase(s)
		check(not train.on_track(s.global_position), "born off the track") if train.on_track(s.global_position) else null)
	for s in game.soldiers:
		game.respawn(s)
	var count := 0
	var before := {}
	var idle := 0
	for i in seconds * 60:
		await game.ticked
		if i % 300 == 0:
			for s in game.soldiers:
				var brain: BotBrain = game.brains[s]
				var at := s.global_position
				if s.state.alive and brain._cover == null and brain._watch <= 0.0 and before.get(s, Vector3.INF).distance_to(at) < .4 and absf(at.x) > 6.0 and not game.points.any(func(p: ControlPoint) -> bool: return p.inside(at)):
					idle += 1
					print("      idle 5 s at ", at)
				before[s] = at
		for s in game.soldiers:
			if s.state.alive and absf(s.global_position.x) > 2.5:
				var now := signf(s.global_position.x)
				if side.get(s, now) != now:
					count += 1
				side[s] = now
	print("      %d kills, %d by the train, track crossed %d times in %d s" % [kills[0], by_train[0], count, seconds])
	check(by_train[0] <= maxi(1, kills[0] / 25), "bots hardly ever die under it")
	check(count > seconds / 24, "and still cross")
	check(idle <= seconds / 60, "nobody is stuck away from the track (%d idle spells)" % idle)
