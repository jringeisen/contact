extends Node3D
## Reports what a frame costs at fixed viewpoints, one line per viewpoint.
## After `--`: quality levels to try (0 1 2). BENCH_AT=corner,wall tries only those viewpoints, MODE=points draws the points too,
## and VIEWS="wood,-45,112,-170;edge,-20,86,30" adds places of one's own: name, x, z and degrees. GPU time is 0 on Metal, which does not report it.

const PLACES := {"yard": [Vector3(-24.5, .05, 14), -PI / 2 - .5], "rail": [Vector3(-22, .05, -22), -PI / 2 + .1],
		"inside": [Vector3(-11.5, .05, 1), -PI / 2 - .1], "open": [Vector3(-34, .05, 5), -PI / 2],
		"corner": [Vector3(-34, .05, 13), -PI / 2 - .7], "wall": [Vector3(-36, .05, 26), -PI / 2 - .4]}
const ABOARD := {"deck": [Vector3(-40.5, .05, 0), -PI / 2], "side": [Vector3(-47, .05, 16.5), -PI / 2 + .1],
		"house": [Vector3(-7, .05, 1), -PI / 2], "engines": [Vector3(-8.5, -3.95, 0), -PI / 2], "hold": [Vector3(-26, -3.95, 9), 0.0]}
const INDOORS := {"hall": [Vector3(-11.6, .05, 4.5), -PI / 2 + .1], "bridge": [Vector3(-9.5, 4.3, 0), -PI / 2], "tunnel": [Vector3(-29, .05, .3), -PI / 2],
		"servers": [Vector3(-27, .05, -26), -PI / 2 - .5 + 1.0], "pumps": [Vector3(-2, .05, 15.5), PI / 2 + 2.2]}

const SETTLE := 40  ## frames drawn at a place before those that count
const FRAMES := 121  ## that are timed; the middle one is printed

var game: Game


class Still:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass


func _ready() -> void:
	Profile.path = "user://test_bench.json"
	Profile.reset()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.steady = false  # or it draws smaller when slow
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = Modes.known(OS.get_environment("MODE"))
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var levels := Array(OS.get_cmdline_user_args())
	print("%-14s %8s %8s %7s %9s %7s %9s" % ["view", "frame ms", "gpu ms", "draws", "tris", "sh.draw", "sh.tris"])
	for q: String in (levels if levels else ["1"]):
		Settings.quality = int(q)
		game.apply_quality()
		var only := OS.get_environment("BENCH_AT").split(",", false)
		if only.is_empty():
			await measure("menu q" + q)
		game.start_round()
		seed(1)
		while is_instance_valid(game._cover):  # until then every place shows the same
			await get_tree().process_frame
		var island: bool = game.level.has_method("stop")
		for k in game.level.STOPS.size() if island else 0:
			var to: Array = game.level.stop(k)
			if only and to[0].to_lower().get_slice(" ", 0) not in only:
				continue
			game.player.spawn(to[1], to[2])
			game.input.yaw = to[2]
			game.input.pitch = 0.0
			await measure("%s q%s" % [to[0].left(10), q])
		for one: String in OS.get_environment("VIEWS").split(";", false):  # name,x,z,degrees
			var v := one.split(",")
			var at := Vector3(float(v[1]), 0, float(v[2]))
			at.y = game.level.floor_at(at) + .05
			game.player.spawn(at, deg_to_rad(float(v[3])))
			game.input.yaw = deg_to_rad(float(v[3]))
			game.input.pitch = 0.0
			await measure("%s q%s" % [v[0], q])
		var i := 0
		for s in game.current.soldiers:
			if s != game.player:
				game.current.brains[s] = Still.new()
				s.spawn(Vector3(-16 + i * 1.5, .05, 12 + (i % 3)), 1.0)
				i += 1
		var places := INDOORS if game.level.indoors else ABOARD if game.level.id == "ship" else PLACES
		for place: String in places:
			if island:
				break
			if only and place not in only:
				continue
			game.player.spawn(places[place][0], places[place][1])
			game.input.yaw = places[place][1]
			game.input.pitch = 0.0
			await measure("%s q%s" % [place, q])
		for k in game.level.lookouts.size() if only.is_empty() else 0:  # the long views
			var yaw: float = [PI, -PI / 2 - .3, PI / 2 + .3][k % 3]
			game.player.spawn(game.level.lookouts[k], yaw)
			game.input.yaw = yaw
			game.input.pitch = -.3
			await measure("high%d q%s" % [k, q])
		game.leave_round()
	get_tree().quit()


func measure(label: String) -> void:
	for i in SETTLE:  # the first frames at a place load and compile what is in them
		await RenderingServer.frame_post_draw
	Engine.max_fps = 0  # the game sets its own limit again as the round goes on
	var vp := get_viewport().get_viewport_rid()
	var gpu := []
	var wall := []
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		wall.append((Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
	gpu.sort()
	wall.sort()
	if game.paused:
		print("PAUSED: the window must stay in front")
	var info := func(type: int, what: int) -> int: return RenderingServer.viewport_get_render_info(vp, type, what)
	print("%-14s %8.1f %8.1f %7d %9d %7d %9d" % [label, wall[FRAMES / 2], gpu[FRAMES / 2],
			info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
