extends Node3D
## Explosions, fire and smoke, in a level: pictures of them, or what they cost to draw.
## After `--`: a folder for pictures, or `cost`; then the names of those wanted (see CASES).

const YARD := [Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02]
const LANE := [Vector3(-26, .05, -22), -PI / 2 + .1, 0.0]
## name: [level, where the player stands, how many ticks after it begins to take each picture]
const CASES := {
	"nothing": ["kestrel", YARD, [30]],
	"grenade": ["kestrel", YARD, [2, 8, 16, 28, 50, 90, 130]],
	"near": ["kestrel", YARD, [2, 10, 30, 60, 110]],
	"barrage": ["kestrel", YARD, [6, 24, 60]],
	"in_air": ["kestrel", YARD, [4, 16, 60]],
	"hits": ["kestrel", YARD, [6, 20]],
	"launch": ["kestrel", YARD, [4, 14, 40]],
	"muzzle": ["kestrel", YARD, [1, 12, 24]],
	"muzzles": ["kestrel", YARD, [1]],
	"burst_hip": ["kestrel", YARD, [43, 54]],
	"burst_aimed": ["kestrel", YARD, [41, 42, 43, 44, 45, 46, 54]],
	"shooters": ["kestrel", YARD, [41, 42, 43, 44, 45, 46]],
	"people": ["kestrel", YARD, [3, 12]],
	"flash": ["kestrel", YARD, [2, 14, 40]],
	"smoke": ["kestrel", LANE, [30, 200]],
	"smoke_in": ["kestrel", [Vector3(-17.5, .05, -22), -PI / 2 + .1, 0.0], [200]],
	"wreck": ["crash", [Vector3(-3, .05, 13), -.35, .12], [30, 60]],
}

var game: Game


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	Profile.path = "user://test_blasts.json"
	Profile.reset()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if OS.has_environment("SHOT_QUALITY"):
		Settings.quality = int(OS.get_environment("SHOT_QUALITY"))
	var wanted := args.slice(1)
	Settings.level = "crash" if "wreck" in wanted else "kestrel"
	RenderingServer.render_loop_enabled = false  # needs --fixed-fps, and only CPU particles
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	game.start_round()
	game.input.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # it may be wanted in another window
	for s in game.current.soldiers:
		game.current.brains[s] = Still.new()
		if s != game.player:
			s.spawn(Vector3(-30 + s.state.id, .05, 30), 0.0)
	for i in 40:
		await get_tree().process_frame
	for what: String in CASES:
		if (wanted and what not in wanted) or CASES[what][0] != Settings.level:
			continue
		var at: Array = CASES[what][1]
		game.player.spawn(at[0], at[1])
		(game.current.brains[game.player] as Still).look = Vector2(at[1], at[2])
		game.input.yaw = at[1]
		game.input.pitch = at[2]
		await skip(20)
		print("set up at %d ms" % Time.get_ticks_msec())
		seed(4)
		begin(what)
		if out == "cost":
			await cost(what)
		else:
			var tick := 0
			for t: int in CASES[what][2]:
				await skip(t - tick - 1)
				tick = t
				await RenderingServer.frame_post_draw
				print("%s %d at %d ms" % [what, t, Time.get_ticks_msec()])
				get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [out, what, t])
		game.current.smokes.clear()
		game.effects.clear()
		for c in game.effects.get_children():
			if c != game.effects.marks:
				c.queue_free()
		(game.current.brains[game.player] as Still).firing = false
		(game.current.brains[game.player] as Still).aiming = false
		await skip(4)
	get_tree().quit()


func begin(what: String) -> void:
	var fx := game.effects
	match what:
		"grenade":
			game._on_exploded(Vector3(-25, .1, 9.5))
		"near":
			game._on_exploded(Vector3(-30.5, .1, 9.4))
		"barrage":
			for i in 4:
				game._on_exploded(Vector3(-27 + i * 3, .1, 7.5 + i * 1.7), 1.3)
		"in_air":
			fx.explode(Vector3(-20, 6, 9), 1.5, false)
		"hits":
			for i in 5:
				fx.impact(Vector3(-31, .7 + i * .2, 8.2 + i * .45), Vector3.LEFT, ["hard", "dirt", "metal", "wood", "body"][i])
		"muzzle":
			game.view._show_shot()
		"muzzles":  # of a pistol, a rifle and a shotgun, from the side and from ahead
			for i in 6:
				var at := Marker3D.new()
				fx.add_child(at)
				at.global_position = Vector3(-31.5, 2.1 - i / 3 * .8, 8.6 + i % 3 * .8)
				at.rotation.y = -PI / 2 if i < 3 else PI + .2
				fx.muzzle_flash(at, false, 1.0, 1.0, Effects.FLASHES.keys()[i % 3])
		"burst_hip", "burst_aimed":
			(game.current.brains[game.player] as Still).firing = true
			(game.current.brains[game.player] as Still).aiming = what == "burst_aimed"
		"shooters":  # 12 and 30 m away, firing just past the player
			var n := 0
			for s in game.current.soldiers:
				if s.state.team != game.player.state.team and n < 2:
					var at: Vector3 = [Vector3(-22, .05, 8.0), Vector3(-4, .05, 5.5)][n]
					s.spawn(at, PI / 2)
					var b := game.current.brains[s] as Still
					b.look = Vector2(atan2(at.x + 34, at.z - 9) + [.16, .07][n], 0)
					b.firing = true
					n += 1
		"people":
			for i in 3:
				fx.impact(Vector3(-31, 1.5, 8.5 + i * .7), Vector3.LEFT, ["body", "plate", "helmet"][i])
		"launch":
			fx.launch(Vector3(-31, 1.4, 9), Vector3(-30, 1.4, 9), Vector3(-1, 0, .3).normalized())
			for i in 40:
				fx.trail(Vector3(-28 + i * .32, 1.5 + i * .05, 7.5))
		"flash":
			fx.flash(Vector3(-27, .1, 9.2))
		"smoke", "smoke_in":
			game.current.go_off("smoke", Vector3(-15, .1, -22.5), game.player)


## The middle and the worst frame over the first second and a half, drawn every fourth tick.
func cost(what: String) -> void:
	var took := []
	for i in 24:
		await skip(3)
		var from := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		took.append((Time.get_ticks_usec() - from) / 1000.0)
	var sum := 0.0
	for t: float in took:
		sum += t
	took.sort()
	print("%-10s mean %7.1f ms   middle %7.1f   worst %7.1f" % [what, sum / took.size(), took[took.size() / 2], took[-1]])


## Lets ticks go by without drawing them. Needs --fixed-fps 60.
func skip(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await get_tree().physics_frame
		if game.paused:  # another window came to the front
			game.set_paused(false)
			game.input.enabled = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	RenderingServer.render_loop_enabled = true


class Still:
	var look := Vector2.ZERO
	var firing := false
	var aiming := false
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = look.x
		c.pitch = look.y
		c.fire = firing
		c.aim = aiming
		return c
	func reset() -> void:
		pass
