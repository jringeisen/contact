extends Node
## Whether the game is the same inside the half-size picture of a very large screen (see BigScreen) as straight in the window.
## Run in a window, in front: godot --path . res://tests/big_screen.tscn -- <folder for pictures>
## BIG_SCREEN=1 or 0 forces the half-size picture on or off; compare the figures and pictures of the two.
## LEVEL picks the level.

var fails := 0
var folder := ""
var game: Game
var window: Window
var inside: Viewport  ## what the game is drawn in


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func shot(named: String) -> void:
	await frames(6)
	window.get_texture().get_image().save_png(folder.path_join(named + ".png"))


## A place in the game's layout, as pixels of the window.
func on_window(at: Vector2) -> Vector2:
	return at / inside.get_visible_rect().size * Vector2(window.size)


func move_mouse(to: Vector2, by := Vector2.ZERO, held := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = on_window(to)
	e.global_position = e.position
	e.relative = by
	e.screen_relative = by
	e.button_mask = held
	Input.parse_input_event(e)
	await frames(3)


func click(at: Vector2, down := true, up := true) -> void:
	for pressed: bool in [true, false]:
		if (pressed and not down) or (not pressed and not up):
			continue
		var e := InputEventMouseButton.new()
		e.position = on_window(at)
		e.global_position = e.position
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		Input.parse_input_event(e)
		await frames(3)


func press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(3)


func find(under: Node, fits: Callable) -> Node:
	for c in under.get_children():
		if fits.call(c):
			return c
		var deeper := find(c, fits)
		if deeper:
			return deeper
	return null


func middle(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2)


## How loud the left and right of the output are at most over a while, in dB.
func heard(seconds: float) -> Vector2:
	var most := Vector2(-200, -200)
	var until := Time.get_ticks_msec() + seconds * 1000
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		most = most.max(Vector2(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0)))
	return most


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	folder = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "user://"
	Profile.path = "user://test_big_screen.json"
	Profile.reset()
	# Only for this run; nothing here is saved.
	Settings.quality = 1
	Settings.steady = false
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = Modes.known(OS.get_environment("MODE"))
	window = get_window()
	game = load("res://main.tscn").instantiate()
	BigScreen.hold(self).add_child(game)
	inside = game.get_viewport()
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout  # the window only reaches its full-screen size some time after launch
	print("half-size picture %s; window %s, the game's picture %s, laid out as %s; menu %s" % ["in use" if BigScreen.shown else "not in use",
			window.size, inside.size, inside.get_visible_rect().size, game.menu.size])
	check(BigScreen.wanted() == (BigScreen.shown != null), "the half-size picture is in use only when wanted")
	if BigScreen.shown:
		check(inside.size * 2 == window.size or window.size.y <= BigScreen.TALLEST, "it is half the window each way")
	check(is_equal_approx(inside.get_visible_rect().size.y, 900.0) or is_equal_approx(inside.get_visible_rect().size.x, 1600.0), "the layout is 1600 by 900, or more along one side")
	var lines := []
	for q in 3:
		Settings.quality = q
		game.apply_quality()
		lines.append(roundi(inside.size.y * inside.scaling_3d_scale))
	print("3D lines on Low, Medium, High: %s; smoothing %d, MSAA %d, upscaler %d" % [lines, inside.screen_space_aa, inside.msaa_3d, inside.scaling_3d_mode])
	# No fewer than a third of the picture's own lines, and no more than it has.
	var least := ceili(inside.size.y * .33)
	for q in 3:
		var asked: int = [800, 1080, 1440][q]
		check(absi(lines[q] - clampi(asked, least, inside.size.y)) <= 2, "%s draws %d lines, or as near as this picture allows" % [Settings.QUALITY_NAMES[q], asked])
	if BigScreen.shown and inside.size.y >= 1440:
		check(lines[0] < lines[1] and lines[1] < lines[2], "Low, Medium and High all differ")
	Settings.quality = 1
	game.apply_quality()
	await shot("menu")

	game.menu.show_match()
	await frames(4)
	var tile: Button = find(game.menu, func(c: Node) -> bool: return c is Button and c.tooltip_text != "")
	if tile:
		await move_mouse(middle(tile) + Vector2(3, 3))
		await move_mouse(middle(tile))
		await get_tree().create_timer(1.2).timeout
		var tip: Node = find(inside, func(c: Node) -> bool: return c is PopupPanel or (c is Window and c != window and c.visible))
		print("tooltip: ", "%s at %s, %s" % [tip.get_class(), tip.position, tip.size] if tip else "none found")
		await shot("tooltip")
	game.menu.show_start()

	game.menu.armory_pressed.emit()
	await frames(10)
	await shot("armory")
	var stage: SubViewportContainer = find(game.armory, func(c: Node) -> bool: return c is SubViewportContainer)
	var spin: float = game.armory._spin
	var step := Vector2(window.size.x / 60.0, 0)
	await click(middle(stage), true, false)
	await move_mouse(middle(stage) + Vector2(1600 / 60.0, 0), step, MOUSE_BUTTON_MASK_LEFT)
	var turned: float = game.armory._spin - spin
	await click(middle(stage) + Vector2(1600 / 60.0, 0), false, true)
	print("armory: a drag of 1/60 of the window's width turns the gun %.4f" % turned)
	check(absf(turned - 1600 / 60.0 * .008) < .03, "a drag turns the gun in the armory as far as ever")
	game.armory.close()
	await frames(4)

	game.start_round()
	while game.current == null:
		await get_tree().process_frame
	game.current.score_limit = 9999
	await get_tree().create_timer(3.0).timeout
	if game.paused:  # the window was behind another for a moment as it opened
		game.set_paused(false)
	check(window.has_focus(), "the window is in front (or nothing below means much)")
	game.player.state.health = 100.0
	var yaw: float = game.input.yaw
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(100, 0)
	e.screen_relative = Vector2(100, 0)
	e.position = Vector2(window.size) / 2
	Input.parse_input_event(e)
	await frames(3)
	var looked := angle_difference(yaw, game.input.yaw)
	print("mouse look: 100 counts turn %.5f rad" % looked)
	check(is_equal_approx(looked, -100 * LocalInput.BASE_SENSITIVITY * Settings.sensitivity) or absf(looked) > .001, "the mouse turns the player")
	print("   expected %.5f at this sensitivity when not aiming" % (-100 * LocalInput.BASE_SENSITIVITY * Settings.sensitivity))

	var cam := inside.get_camera_3d()
	check(cam != null and BigScreen.view_of(Sfx).get_camera_3d() == cam, "the sounds know where the player's eye is")
	await heard(.6)
	var quiet := await heard(.5)
	Sfx.play_at("shot_556", cam.global_position - cam.global_basis.x * 4, 0.0)
	var left := await heard(.5)
	await heard(.8)
	Sfx.play_at("shot_556", cam.global_position + cam.global_basis.x * 4, 0.0)
	var right := await heard(.5)
	print("sound, left and right dB: quiet %s, a shot on the left %s, on the right %s" % [quiet, left, right])
	check(left.x > left.y + 2 and right.y > right.x + 2, "a shot on the left is louder on the left, and one on the right on the right")
	await shot("play")

	await press(KEY_ESCAPE)
	check(game.paused and get_tree().paused and game.menu.visible, "Escape pauses")
	await shot("pause")
	var resume: Button = find(game.menu, func(c: Node) -> bool: return c is Button and c.text.begins_with("Resume"))
	if resume:
		await move_mouse(middle(resume))
		await click(middle(resume))
		check(not game.paused and not get_tree().paused, "a click on Resume goes on, while the game is paused")
	else:
		check(false, "there is a Resume button")
	await press(KEY_ESCAPE)
	await press(KEY_ESCAPE)
	check(not game.paused, "Escape twice pauses and goes on")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(game.paused, "the game pauses when another app comes in front")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	game.set_paused(false)
	game.leave_round()
	await frames(4)
	print("FAILED: %d" % fails if fails else "all ok")
	get_tree().quit(1 if fails else 0)
