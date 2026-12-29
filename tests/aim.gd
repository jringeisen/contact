extends Node3D
## From the mouse to the screen: how soon a click shows, and whether bullets go where the sight points.
## Run at several rates: godot --headless --fixed-fps 144 --path . res://tests/aim.tscn

signal after  ## everything for this frame is in place

var failures := 0
var g: Game
var p: Soldier
var flashes := 0
var shots := 0


func _process(_d: float) -> void:
	after.emit()


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func frames(n: int) -> void:
	for i in n:
		await after


## The sight's place on the screen, in degrees from the middle.
func sight_off() -> float:
	var r := g.view.rifle
	var at := g.view.camera.global_transform.affine_inverse() * (r.global_transform * Vector3(0, r.sight_y, 0))
	return rad_to_deg(at.angle_to(Vector3.FORWARD))


func _ready() -> void:
	Settings.toggle_aim = false
	process_priority = 1000
	Profile.path = "user://test_aim.json"
	Profile.reset()
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	g = load("res://main.tscn").instantiate()
	add_child(g)
	while g.level == null:
		await get_tree().process_frame
	await frames(3)
	g.start_round()
	Engine.max_fps = 0
	for s in g.current.soldiers:
		if s != g.player:
			s.state.alive = false
			s.state.respawn_in = 9999
	p = g.player
	p.spawn(Vector3(-44.4, .05, -25), PI)
	g.input.reset_view(PI)
	p.fired.connect(func(_a: Vector3, _b: Array) -> void: shots += 1)
	await frames(60)
	await clicks()
	await zoom()
	await line()
	await settle()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## The gun has just been seen to fire if its kick was given a push.
func clicks() -> void:
	var late := 0
	var lost := 0
	var twice := 0
	for i in 40:
		p.state.ammo = 30
		await frames(40 + i % 7)
		var before := shots
		var was := g.view._kick_v
		button(MOUSE_BUTTON_LEFT, true)
		if i % 2:  # let go within the same frame
			button(MOUSE_BUTTON_LEFT, false)
		await after
		late += int(g.view._kick_v < was + .3)
		button(MOUSE_BUTTON_LEFT, false)
		var pushes := 0
		var last := g.view._kick_v
		for k in 8:
			await after
			pushes += int(g.view._kick_v > last + .6)
			last = g.view._kick_v
		twice += int(pushes > 0)
		lost += int(shots != before + 1)
	check(late == 0, "a click shows on the next picture (%d of 40 late)" % late)
	check(lost == 0, "every click fires once, however short (%d of 40 wrong)" % lost)
	check(twice == 0, "and is shown once (%d of 40 twice)" % twice)


func zoom() -> void:
	button(MOUSE_BUTTON_RIGHT, true)
	await after
	var stuck := 0
	var total := 0
	var last := g.view.camera.fov
	while p.state.aim_amount < 1.0 and total < 300:
		await after
		if p.state.aim_amount > .1 and p.state.aim_amount < .9:
			total += 1
			stuck += int(is_equal_approx(last, g.view.camera.fov))
		last = g.view.camera.fov
	check(stuck == 0, "zooming in moves on every picture (%d of %d still)" % [stuck, total])
	await frames(30)


func line() -> void:
	var seen := [Vector3.ZERO, Vector3.ZERO]
	var worst := [0.0, 0.0]
	var note := func() -> void:
		seen[0] = -g.view.camera.global_basis.z
		seen[1] = g.view.camera.global_position
	p.fired.connect(func(from: Vector3, hits: Array) -> void:
		worst[0] = maxf(worst[0], rad_to_deg(seen[0].angle_to(hits[0].point - from)))
		worst[1] = maxf(worst[1], seen[1].distance_to(from)))
	for how: String in ["still", "strafing", "being hit"]:
		p.state.health = 100.0
		p.state.ammo = 30
		if how == "strafing":
			key(KEY_D, true)
		for i in 20:
			await after
			note.call()
		worst[0] = 0.0
		worst[1] = 0.0
		var top := 0.0
		var before := shots
		button(MOUSE_BUTTON_LEFT, true)
		for i in roundi(1.4 / get_process_delta_time()):
			if how == "being hit" and i % 10 == 0:
				p.damaged.emit(28.0, Vector3.ZERO)
			await after
			note.call()
			top = maxf(top, sight_off())
		button(MOUSE_BUTTON_LEFT, false)
		key(KEY_D, false)
		check(shots > before + 3 and top < .02 and worst[0] < .03 and worst[1] < .006,
				"aimed, %s: sight %.3f degrees from the middle; bullets %.3f degrees and %.1f mm off the picture" % [how, top, worst[0], worst[1] * 1000])
		await frames(60)


## Recoil settles back quickly by itself, and never beyond what the player pulled back.
func settle() -> void:
	p.state.ammo = 30
	var start := Vector2(g.input.yaw, g.input.pitch)
	var rate := 1.0 / get_process_delta_time()
	button(MOUSE_BUTTON_LEFT, true)
	await frames(roundi(rate * .4))
	button(MOUSE_BUTTON_LEFT, false)
	await frames(roundi(rate * .05))
	var climbed := g.input.pitch - start.y
	await frames(roundi(rate * .35))
	var left := g.input.pitch - start.y
	check(climbed > .015 and left < climbed * .25, "recoil climbs %.2f degrees and %.2f are left .4 s later" % [rad_to_deg(climbed), rad_to_deg(left)])
	await frames(roundi(rate))
	start = Vector2(g.input.yaw, g.input.pitch)
	p.state.ammo = 30
	button(MOUSE_BUTTON_LEFT, true)
	for i in roundi(rate * .5):  # hold the sight in place by hand
		await after
		var e := InputEventMouseMotion.new()
		e.screen_relative = Vector2(0, maxf(0.0, g.input.pitch - start.y) * 700)
		e.relative = e.screen_relative
		Input.parse_input_event(e)
	button(MOUSE_BUTTON_LEFT, false)
	await after
	var held := g.input.pitch
	await frames(roundi(rate * .6))
	check(g.input.pitch > start.y - deg_to_rad(.45), "after holding it down by hand it settles %.2f degrees, to %.2f from the start" % [rad_to_deg(held - g.input.pitch), rad_to_deg(g.input.pitch - start.y)])
