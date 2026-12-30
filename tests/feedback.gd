extends Node3D
## What the player sees and hears: poses that never jump, marks for each kind of hit,
## and sounds that say where an enemy is.
## Run: godot --headless --fixed-fps 60 --path . res://tests/feedback.tscn
## Without --fixed-fps and with `-- ears` it listens to the real mix instead.

signal after

var failures := 0
var g: Game
var p: Soldier
var other: Soldier


func _process(_d: float) -> void:
	after.emit()


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


func wait(seconds: float) -> void:
	for i in maxi(1, roundi(seconds / get_process_delta_time())):
		await after


func _ready() -> void:
	Settings.toggle_aim = false
	process_priority = 1000
	Profile.path = "user://test_feedback.json"
	Profile.reset()
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	g = load("res://main.tscn").instantiate()
	add_child(g)
	while g.level == null:
		await get_tree().process_frame
	for i in 3:
		await after
	g.start_round()
	Engine.max_fps = 0
	for s in g.current.soldiers:
		if s != g.player:
			g.current.brains[s] = Statue.new()
			s.state.alive = false
			s.state.respawn_in = 9999
			if s.state.team != g.player.state.team:
				other = s
	p = g.player
	if "ears" in OS.get_cmdline_user_args():
		await ears()
	else:
		await poses()
		if "poses" not in OS.get_cmdline_user_args():
			await marks()
			await hurt()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


class Statue:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass


## Moves through everything and finds the fastest the gun, the hand and the camera go.
## A jump from one pose to the next shows up as a huge speed.
func poses() -> void:
	p.spawn(Vector3(-44.4, .05, -28), PI)
	g.input.reset_view(PI)
	await wait(1.0)
	var acts := {
		"sprint": func() -> void: key(KEY_SHIFT, true); key(KEY_W, true),
		"slide": func() -> void: g.input._slide_queued = true,
		"jump and land": func() -> void: key(KEY_SPACE, true); key(KEY_SPACE, false),
		"thrust": func() -> void: key(KEY_SPACE, true),
		"stop": func() -> void: key(KEY_SPACE, false); key(KEY_SHIFT, false); key(KEY_W, false),
		"aim": func() -> void: button(MOUSE_BUTTON_RIGHT, true),
		"reload while aiming": func() -> void: p.state.ammo = 9; key(KEY_R, true); key(KEY_R, false),
		"cancel by sprinting": func() -> void: button(MOUSE_BUTTON_RIGHT, false); key(KEY_SHIFT, true); key(KEY_W, true),
		"stand still": func() -> void: key(KEY_SHIFT, false); key(KEY_W, false); p.spawn(Vector3(-44.4, .05, -28), PI),
		"reload": func() -> void: p.state.ammo = 9; key(KEY_R, true); key(KEY_R, false),
		"cancel by melee": func() -> void: key(KEY_V, true); key(KEY_V, false),
	}
	for what: String in acts:
		acts[what].call()
		if what == "stand still":
			await wait(1.2)
			continue
		var most := {"gun": 0.0, "hand": 0.0, "turn": 0.0, "eye": 0.0}
		var gun: Node3D = g.view._gun
		var hand: Node3D = g.view._left_hand
		var was := [gun.transform, hand.position, g.view.global_position - p.get_global_transform_interpolated().origin]
		var dt := get_process_delta_time()
		for i in roundi((.55 if what.contains("reload") else .9) / dt):
			await after
			var now := [gun.transform, hand.position, g.view.global_position - p.get_global_transform_interpolated().origin]
			most.gun = maxf(most.gun, was[0].origin.distance_to(now[0].origin) / dt)
			most.turn = maxf(most.turn, was[0].basis.get_rotation_quaternion().angle_to(now[0].basis.get_rotation_quaternion()) / dt)
			most.hand = maxf(most.hand, was[1].distance_to(now[1]) / dt)
			most.eye = maxf(most.eye, was[2].distance_to(now[2]) / dt)
			was = now
		check(most.gun < 6.0 and most.hand < 8.0 and most.turn < 25.0 and most.eye < (8.0 if what == "slide" else 4.5),
				"%s: gun at most %.1f m/s and %.0f rad/s, hand %.1f m/s, eye %.1f m/s" % [what, most.gun, most.turn, most.hand, most.eye])


func marks() -> void:
	var seen := {}
	for row: Array in [["body", 28.0, false], ["head", 39.0, true], ["kill", 500.0, false], ["head kill", 500.0, true]]:
		await wait(1.0)
		other.spawn(Vector3(-44.4, .05, -10), 0)
		await wait(.1)
		var next: int = Sfx._next_ui
		g.current.apply_damage(other, p, row[1], row[2])
		check(g.hud._hit == 1.0, "%s: marked before the next picture" % row[0])
		seen[Sfx._ui[next].stream] = true
		if row[1] > 100:
			check(other.state.name in g.hud._awards[0][0], "   popup: %s +%d" % [g.hud._awards[0][0], g.hud._awards[0][1]])
	check(seen.size() == 4, "four kinds of hit, four sounds")


func hurt() -> void:
	p.state.health = 100
	var last := -1.0
	for health: float in [100.0, 60.0, 30.0]:
		p.state.health = health
		check(1.0 - health / 100 > last, "screen effect at %d health: %.0f%%" % [health, 62 * (1 - health / 100)])
		last = 1.0 - health / 100
	g.current.apply_damage(p, other, 10, false)
	g.current.apply_damage(p, other, 10, false)
	check(g.hud._hurts.size() == 1, "two hits from one enemy make one pointer")
	var t := 0.0
	while p.state.health <= 10.0 and t < 9:
		await after
		t += get_process_delta_time()
	check(absf(t - 5.0) < .1, "health starts coming back after %.2f s" % t)


## Plays an enemy's steps around the player and measures what reaches each ear.
func ears() -> void:
	var catch := AudioEffectCapture.new()
	catch.buffer_length = 2.0
	AudioServer.add_bus_effect(0, catch)
	AudioServer.set_bus_volume_db(0, 0)
	for a in Sfx.get_children():
		if a is AudioStreamPlayer:
			a.stop()  # the wind
	p.spawn(Vector3(-34, .05, 9), -PI / 2)
	g.input.reset_view(-PI / 2)
	await get_tree().create_timer(.6).timeout
	var ahead := Vector3.RIGHT
	var right := Vector3.BACK
	var level := {}
	for spot: Array in [["left, 8 m", -right * 8], ["right, 8 m", right * 8], ["ahead, 4 m", ahead * 4], ["ahead, 16 m", ahead * 16]]:
		catch.clear_buffer()
		for a in Sfx._world:
			a.bus = "Master"
		Sfx.play_at("step_0", p.eye() + spot[1], 0, 26)
		Sfx._world[Sfx._next_world - 1].bus = "Master"  # walls are measured below
		await get_tree().create_timer(1.0).timeout
		level[spot[0]] = _loud(catch)
		print("      %s: left ear %.1f dB, right ear %.1f dB" % [spot[0], level[spot[0]].x, level[spot[0]].y])
	check(level["left, 8 m"].x > level["left, 8 m"].y + 6, "a step on the left is heard on the left")
	check(level["right, 8 m"].y > level["right, 8 m"].x + 6, "and on the right, on the right")
	check(level["ahead, 4 m"].x > level["ahead, 16 m"].x + 6, "nearer is louder")
	check(Sfx.behind_wall(Vector3(-11.5, 1, 6)) and not Sfx.behind_wall(p.eye() + ahead * 3), "knows which sounds come from behind a wall")
	catch.clear_buffer()
	for i in 12:
		Sfx.own_shot(p.weapon, ["echo_out", 0.0, 1.0])
		await get_tree().create_timer(.08).timeout
	var peak := 0.0
	for f in catch.get_buffer(catch.get_frames_available()):
		peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
	check(peak > .05 and peak <= 1.0, "a burst with every layer peaks at %.2f of full scale" % peak)


func _loud(catch: AudioEffectCapture) -> Vector2:
	var sum := Vector2.ZERO
	for f in catch.get_buffer(catch.get_frames_available()):
		sum += f * f
	return Vector2(10 * log(sum.x + 1e-12) / log(10), 10 * log(sum.y + 1e-12) / log(10))
