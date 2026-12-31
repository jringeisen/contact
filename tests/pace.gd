extends Node3D
## Whether frames come evenly, as the game is played: in its window, with vsync and the game's own frame limit left alone.
## On the island the player goes round a fixed route on the ground, first running and then at the speed of a car,
## while the bots play. Elsewhere a bot plays for the player.
## After `--`: the quality level (1). LEVEL and MODE pick another level and kind of round, SECONDS how long to time (60).

const ROUTE: Array[Vector2] = [Vector2(-5, 40), Vector2(4, 128), Vector2(50, 170), Vector2(140, 122), Vector2(125, 80)]  ## Town, Woods, Holiday camp, and back
const RUN := 6.0  ## m/s
const DRIVE := 15.0
const RUN_FOR := 20.0  ## seconds before driving
const WARM := 4.0  ## seconds that are not timed
const LATE := 20.0  ## ms; a frame this long missed its turn on a 60 Hz screen
const VERY_LATE := 30.0
const MOST_LATE := 3.0  ## late frames a minute that still pass

class Edge extends Node:
	var on_frame: Callable
	var on_tick: Callable
	func _process(_d: float) -> void:
		on_frame.call()
	func _physics_process(_d: float) -> void:
		on_tick.call()

class Led extends RefCounted:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

var game: Game
var frame_from := 0
var tick_from := 0
var frame_ms := 0.0
var tick_ms := 0.0
var led: Led  ## set while the player is taken along the route
var gone := 0.0  ## metres along the route
var ticks := 0
var yaw := 0.0
var astray := 0.0  ## the furthest the player was from the route, m
var deaths := 0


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
		e.on_tick = func() -> void:
			lead()
			tick_ms += (Time.get_ticks_usec() - tick_from) / 1000.0
	add_child(e)


func _ready() -> void:
	Profile.path = "user://test_pace.json"
	Profile.reset()
	edge(true)
	edge(false)
	var args := OS.get_cmdline_user_args()
	# Only for this run; nothing here is saved.
	Settings.quality = clampi(int(args[0]) if args else 1, 0, 2)
	Settings.max_fps = int(OS.get_environment("FPS")) if OS.get_environment("FPS") else 60
	Settings.steady = true
	Settings.level = Levels.known(OS.get_environment("LEVEL") if OS.get_environment("LEVEL") else "island")
	Settings.mode = Modes.known(OS.get_environment("MODE") if OS.get_environment("MODE") else "royale")
	game = load("res://main.tscn").instantiate()
	BigScreen.hold(self).add_child(game)  # as boot.gd does
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	game.apply_quality()
	seed(1)
	var code: int = await timed(float(OS.get_environment("SECONDS")) if OS.get_environment("SECONDS") else 60.0)
	get_tree().quit(code)


func pipelines() -> int:
	var n := 0
	for what in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(what)
	return n


## Where the route is after `far` metres, and which way it goes there. It closes on itself.
func along(far: float) -> Array:
	var total := 0.0
	for i in ROUTE.size():
		total += ROUTE[i].distance_to(ROUTE[(i + 1) % ROUTE.size()])
	far = fposmod(far, total)
	for i in ROUTE.size():
		var a := ROUTE[i]
		var b := ROUTE[(i + 1) % ROUTE.size()]
		var leg := a.distance_to(b)
		if far <= leg:
			var p := a.lerp(b, far / leg)
			var at := Vector3(p.x, 0, p.y)
			at.y = game.level.floor_at(at) + .05
			return [at, atan2(a.x - b.x, a.y - b.y)]
		far -= leg
	return [Vector3.ZERO, 0.0]


## Each tick, after the game's own: puts the player where the route is by now, alive, looking slowly from side to side.
func lead() -> void:
	if led == null or game.current == null or game.player == null:
		return
	ticks += 1
	var t := ticks / 60.0
	gone += (RUN if t < RUN_FOR else DRIVE) / 60.0
	var to: Array = along(gone)
	yaw = lerp_angle(yaw, to[1] + sin(t * .4) * .9, .03)
	var me := game.player
	if not me.state.alive:
		deaths += 1
		me.spawn(to[0], yaw)
	elif ticks > 1:
		astray = maxf(astray, me.global_position.distance_to(along(gone - (RUN if t < RUN_FOR else DRIVE) / 60.0)[0]))
	me.state.health = 100.0
	me.global_position = to[0]
	me.velocity = Vector3.ZERO
	led.cmd.yaw = yaw
	led.cmd.pitch = -.05
	game.input.yaw = yaw
	game.input.pitch = -.05


## Why this frame does not count as play, or "".
func idle() -> String:
	if game.current == null:
		return "the round is over"
	if game.menu.visible or game.armory.visible or get_tree().paused:
		return "a menu is up"
	if not get_window().has_focus():
		return "the window is not in front"
	return ""


func timed(seconds: float) -> int:
	game.start_round()
	while game.current == null:
		await get_tree().process_frame
	game.current.score_limit = 9999
	game.input.enabled = false
	if game.level.has_method("stop"):
		var from: Array = along(0.0)
		yaw = from[1]
		game.player.spawn(from[0], yaw)
		led = Led.new()
		game.current.brains[game.player] = led
	else:
		game.current.brains[game.player] = BotBrain.new(game.player, game.current, .4)
	var began := Time.get_ticks_usec()
	while Time.get_ticks_usec() - began < WARM * 1e6:
		await RenderingServer.frame_post_draw
		if game.paused and get_window().has_focus():  # the window was behind another for a moment as it opened
			game.set_paused(false)
	var vp := game.get_viewport()
	var limit := Engine.max_fps
	print("%s, %s, quality %d, window %d x %d, picture %d x %d, 3D at %.2f (%d lines), limit %d, vsync %s, screen %.1f Hz, %s" % [game.level.id, Settings.kind(), Settings.quality,
			get_window().size.x, get_window().size.y, vp.size.x, vp.size.y, vp.scaling_3d_scale, roundi(vp.size.y * vp.scaling_3d_scale), limit,
			["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()], DisplayServer.screen_get_refresh_rate(),
			"in front" if get_window().has_focus() else "NOT in front"])
	var rows := []
	var before := pipelines()
	began = Time.get_ticks_usec()
	var last := began
	while last - began < seconds * 1e6:
		tick_ms = 0.0
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var why := idle()
		if why:
			print("NOT MEASURED  %s after %.1f s, so the frames say nothing about play" % [why, (now - began) / 1e6])
			return 2
		var n := pipelines()
		rows.append([(now - last) / 1000.0, (last - began) / 1e6, frame_ms, tick_ms, n - before])
		before = n
		last = now
	var each: Array = rows.map(func(r: Array) -> float: return r[0])
	each.sort()
	var late: Array = rows.filter(func(r: Array) -> bool: return r[0] > LATE)
	var very := late.filter(func(r: Array) -> bool: return r[0] > VERY_LATE).size()
	print("%d frames in %.0f s: usual %.1f ms, 99%% under %.1f, worst %.1f; %d over %d ms, %d over %d ms; limit %d at the end, sharpness %d%%" % [rows.size(), seconds,
			each[each.size() / 2], each[int(each.size() * .99)], each[-1], late.size(), LATE, very, VERY_LATE, Engine.max_fps, roundi(game._steady.share * 100)])
	if led:
		var eye := game.get_viewport().get_camera_3d().global_position
		astray = maxf(astray, eye.distance_to(game.player.global_position) - 2.5)
		print("the player kept to the route within %.1f m and died %d times; move %d, eye %.1f m above the ground" % [astray, deaths, game.player.state.move, eye.y - game.level.floor_at(eye)])
	var worst := rows.duplicate()
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("worst frames (ms, at s, script ms, ticks ms, compiled):")
	for r: Array in worst.slice(0, 8):
		print("  %5.1f  %5.1f  %5.2f  %5.2f  %d" % r)
	print("late frames at s: ", late.map(func(r: Array) -> float: return snappedf(r[1], .1)))
	var most := MOST_LATE * seconds / 60.0
	var ok := late.size() <= ceili(most) and (led == null or astray < 5.0)
	print("%s  no more than %d frames over %d ms (%d)" % ["ok  " if ok else "FAIL", ceili(most), LATE, late.size()])
	game.leave_round()
	return 0 if ok else 1
