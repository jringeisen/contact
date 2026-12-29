extends Node3D
## Where a frame's time goes, and what happens the first time something is seen.
## Run headless for the processor's side of a whole round (`-- round`), or with a screen
## for the first shot, blast and spawn (`-- firsts`, and `-- train`).

class Edge extends Node:
	var on_frame: Callable
	var on_tick: Callable
	func _process(_d: float) -> void:
		on_frame.call()
	func _physics_process(_d: float) -> void:
		on_tick.call()

class Script_ extends RefCounted:
	var cmd := PlayerCommand.new()
	var fire := false
	func command(_d: float) -> PlayerCommand:
		cmd.fire = fire
		return cmd
	func reset() -> void:
		pass

var game: Game
var frame_from := 0
var tick_from := 0
var frame_ms := 0.0
var tick_ms := 0.0
var failures := 0
var late := 0  ## things prepared in the middle of a round


func edge(first: bool) -> void:
	var e := Edge.new()
	e.process_priority = -9999 if first else 9999
	e.process_physics_priority = e.process_priority
	e.process_mode = Node.PROCESS_MODE_ALWAYS
	if first:
		e.on_frame = func() -> void: frame_from = Time.get_ticks_usec()
		e.on_tick = func() -> void: tick_from = Time.get_ticks_usec()
	else:
		e.on_frame = func() -> void: frame_ms = (Time.get_ticks_usec() - frame_from) / 1000.0
		e.on_tick = func() -> void: tick_ms += (Time.get_ticks_usec() - tick_from) / 1000.0
	add_child(e)


func _ready() -> void:
	Profile.path = "user://test_perf.json"
	Profile.reset()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	edge(true)
	edge(false)
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = Modes.known(OS.get_environment("MODE"))
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	seed(1)
	for part: String in OS.get_cmdline_user_args():
		await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func pipelines() -> int:
	var n := 0
	for what in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(what)
	return n


## Every frame of a bot round: the time in physics ticks and in everything per frame.
func round() -> void:
	game.start_round()
	game.current.score_limit = 9999
	game.input.enabled = false
	game.current.brains[game.player] = BotBrain.new(game.player, game.current, .4)
	var ticks := []
	var frames := []
	var worst := []
	for i in 60 * 60:
		tick_ms = 0.0
		await get_tree().process_frame
		ticks.append(tick_ms)
		frames.append(frame_ms)
		worst.append([tick_ms + frame_ms, i, snappedf(tick_ms, .01), snappedf(frame_ms, .01)])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for row: Array in [["ticks", ticks], ["per frame", frames]]:
		var v: Array = row[1]
		v.sort()
		print("%-10s usual %.2f ms, 99%% under %.2f, 99.9%% under %.2f, worst %.2f" % [row[0], v[v.size() / 2], v[int(v.size() * .99)], v[int(v.size() * .999)], v[-1]])
	print("worst frames (total, frame, ticks, per frame): ", worst.slice(0, 8))
	game.leave_round()


## What is compiled or takes long the first time.
func firsts() -> void:
	var b := pipelines()
	var began := Time.get_ticks_usec()
	game.start_round()
	print("start of round: script %.0f ms" % ((Time.get_ticks_usec() - began) / 1000.0))
	var me := Script_.new()
	game.input.enabled = false
	game.current.brains[game.player] = me
	for s in game.current.soldiers:
		if s != game.player:
			game.current.brains[s] = Script_.new()
	game.player.spawn(Vector3(-34, .05, 5), -PI / 2)
	game.input.yaw = -PI / 2
	var foe: Soldier = game.current.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == 1)[0]
	foe.spawn(Vector3(-27, .05, 6.5), PI / 2)
	await watch("round begins", func() -> void: pass, 10, b)
	await watch("standing still", func() -> void: pass, 6)
	for i in 2:
		var n: String = ["first ", "second "][i]
		await watch(n + "shot", func() -> void: me.fire = true, 4)
		me.fire = false
		await watch(n + "enemy shot", func() -> void: foe.fired.emit(foe.eye(), [{"point": Vector3(-34, .6, 7), "normal": Vector3.UP, "kind": "hard"}]), 4)
		for kind: String in ["metal", "wood", "dirt", "hard", "body"]:
			await watch(n + "hit on " + kind, func() -> void: game.effects.impact(Vector3(-30, .8, 5), Vector3.LEFT, kind), 3)
		await watch(n + "grenade", func() -> void: game.current.throw_grenade(foe, Vector3(-29, 1, 5), Vector3.ZERO, 2.0), 3)
		await watch(n + "blast", func() -> void: game._on_exploded(Vector3(-28, .1, 5)), 5)
		await watch(n + "smoke grenade", func() -> void: game.current.throw_grenade(foe, Vector3(-29, 1, 5), Vector3.ZERO, 2.0, "smoke"), 3)
		await watch(n + "smoke", func() -> void: game.current.go_off("smoke", Vector3(-28, .1, 5), foe), 6)
		await watch(n + "flash", func() -> void: game.current.go_off("flash", Vector3(-29, 1, 5), foe), 6)
		await watch(n + "rocket", func() -> void:
			game.current._add_rocket(Rocket.new(foe, WeaponStats.from_table("rpg7"), i, Vector3.LEFT), Vector3(-26, 1, 5))
			game.effects.launch(Vector3(-27, 1, 5), Vector3(-26, 1, 5), Vector3.LEFT), 5)
		await watch(n + "hurt", func() -> void: game.player.take_damage(20, foe.eye()), 3)
		await watch(n + "reload", func() -> void: me.cmd.reload = true, 5)
		me.cmd.reload = false
		await watch(n + "own grenade", func() -> void: me.cmd.grenade = true, 6)
		me.cmd.grenade = false
		await watch(n + "strike", func() -> void: me.cmd.melee = true, 5)
		me.cmd.melee = false
		await watch(n + "enemy death", func() -> void: foe.take_damage(500, game.player.eye()), 6)
		await watch(n + "enemy spawn", func() -> void: foe.spawn(Vector3(-27, .05, 6.5), PI / 2), 4)
		await watch(n + "dressed enemy", func() -> void:
			foe.carry_next([["ak47", {"attachments": {}, "marks": {}, "finish": ["gold", "tiger"][i], "stars": 2}], foe.loadout()[1],
					Shop.allowed_kit({"gear": {"a": "cover_tiger", "b": ["mask_skull", "mask_tan"][i], "c": "gloves_red", "d": "patch_star"}})])
			foe.spawn(Vector3(-27, .05, 6.5), PI / 2)
			game.current.spawned.emit(foe), 6)
		await watch(n + "own spawn", func() -> void: game.player.spawn(Vector3(-34, .05, 5), -PI / 2), 4)
		await watch(n + "pistol", func() -> void: me.cmd.slot = 1, 8)
		await watch(n + "aim", func() -> void: me.cmd.aim = true, 8)
		me.cmd.aim = false
		me.cmd.slot = 0
		game.player.spawn(Vector3(-34, .05, 5), -PI / 2)
		for kind in 4:
			await watch(n + Support.NAMES[kind].to_lower(), func() -> void:
				me.cmd.pitch = -.1
				game.player.state.rewards[kind] = 1
				game.current.use_reward(game.player, kind), 6)
		await watch(n + "bomb", func() -> void: game._on_exploded(Vector3(-24, .1, 5), 1.3), 5)
		for sup: Support in game.current.supports.duplicate():
			if sup.kind == Support.Kind.HELICOPTER:
				await watch(n + "fire from above", func() -> void: game.current.support_fired.emit(sup, Vector3(-20, 8, 5), Vector3(-28, 0, 5), Vector3.UP, "hard"), 4)
				await watch(n + "helicopter shot down", func() -> void: game.current.hurt_support(sup, 5000, game.player), 10)
	print("%s  nothing is prepared in the middle of a round (%d)" % ["FAIL" if late else "ok  ", late])
	failures += int(late > 0)
	game.leave_round()


## The first train of a round, in a level that has one.
func train() -> void:
	var b := pipelines()
	game.start_round()
	var me := Script_.new()
	game.input.enabled = false
	for s in game.current.soldiers:
		game.current.brains[s] = me
	await watch("round begins", func() -> void: game.player.spawn(Vector3(-5, .05, 0), PI), 9, b)
	var line := game.level.train
	late = 0
	for i in 3:
		await watch("train %d s" % [-3, 1, 5][i], func() -> void: game.current.tick = line.starts(0) + [-3, 1, 5][i] * 60, 5)
	print("%s  nothing is prepared when it comes (%d)" % ["FAIL" if late else "ok  ", late])
	failures += int(late > 0)
	game.leave_round()


## Lowers the sharpness when the graphics card is slow, and not when that gains nothing.
func steady() -> void:
	var tell := func(ok: bool, what: String) -> void:
		print("%s  %s" % ["ok  " if ok else "FAIL", what])
		failures += int(not ok)
	var run := func(s: SteadyFrames, seconds: float, cost: Callable) -> int:
		var t := 0.0
		var changes := 0
		while t < seconds:
			var d: float = maxf(1.0 / 60, cost.call(s.share))
			t += d
			changes += int(s.count(d, 60))
		return changes
	var s := SteadyFrames.new()
	tell.call(run.call(s, 60, func(_x: float) -> float: return .010) == 0, "a fast computer keeps full sharpness")
	run.call(s, 20, func(x: float) -> float: return .004 + .020 * x * x)
	tell.call(.004 + .020 * s.share * s.share < .0178, "a slow one gets to 60 within 20 s (%d%% sharp)" % roundi(s.share * 100))
	var n: int = run.call(s, 600, func(x: float) -> float: return .004 + .020 * x * x)
	tell.call(n <= 14, "and seldom changes after that (%d times in 10 minutes)" % n)
	run.call(s, 400, func(_x: float) -> float: return .010)
	tell.call(s.share == 1.0, "sharp again once it can be")
	s = SteadyFrames.new()
	run.call(s, 300, func(_x: float) -> float: return .025)
	tell.call(s.share > .85, "no blur when the processor is the slow part (%d%%)" % roundi(s.share * 100))


func watch(what: String, act: Callable, n: int, before := -1) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	var from := pipelines() if before < 0 else before
	var t := Time.get_ticks_usec()
	act.call()
	var acted := (Time.get_ticks_usec() - t) / 1000.0
	var each := []
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		each.append(roundi((Time.get_ticks_usec() - last) / 1000.0))
		last = Time.get_ticks_usec()
	if not what.begins_with("round") and pipelines() > from:
		late += pipelines() - from
	print("%-22s compiled %3d, script %6.2f ms, frames %s" % [what, pipelines() - from, acted, each])
