extends Node3D
## Plays the real game through simulated keys and mouse.
## Run: godot --headless --fixed-fps 60 --path . res://tests/controls.tscn

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)


## Ctrl and a left click, the way Godot reports them on a Mac.
func ctrl_click(down: bool, others := 0) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	e.ctrl_pressed = true
	e.button_mask = others | (MOUSE_BUTTON_MASK_LEFT if down else 0)
	Input.parse_input_event(e)


func look(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	e.screen_relative = by
	Input.parse_input_event(e)


func button(menu: Menu, text: String) -> Button:
	for b: Node in menu._box.find_children("*", "Button", true, false):
		if b is Button and b.text == text:
			return b
	return null


func press(menu: Menu, text: String) -> void:
	button(menu, text).pressed.emit()


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	if not FileAccess.file_exists(Settings.PATH):
		check(Settings.toggle_aim, "one right click aims, for an Apple mouse, unless set otherwise")
	Settings.toggle_aim = false
	var own_keys: Dictionary = Settings.keys
	Settings.keys = {}
	Profile.path = "user://test_controls.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null:
		await get_tree().process_frame
	await ticks(5)
	check(game.menu.visible, "menu shows first")
	Settings.max_fps = 60
	Settings.changed.emit()
	check(Engine.max_fps == 30, "menu draws 30 frames a second")
	var chosen: String = Settings.side
	for side: String in ["russia", "us"]:
		press(game.menu, "Play")
		check(game.menu.visible and game.current == null, "Play asks which side to join")
		(game.menu.find_child(side, true, false) as Button).pressed.emit()
		await ticks(5)
		var wrong := 0
		for v in game._round.find_children("*", "SoldierView", true, false):
			var model: String = Sides.ALL[side if v.soldier.state.team == 0 else Sides.other(side)].model
			if v._body.model != model:
				wrong += 1
		check(game.current.sides == [side, Sides.other(side)] and wrong == 0, "picking %s puts your team on that side and the enemy on the other" % side)
		if side == "russia":
			game.leave_round()
			await ticks(3)
	Settings.side = chosen
	Settings.save()
	await ticks(20)
	check(not game.menu.visible and game.player.state.alive, "picking a side starts the round")
	check(Engine.max_fps == 60, "playing draws up to the limit")
	game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(Engine.max_fps == 10 and game.paused, "switching to another app pauses and slows drawing")
	game.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	game.set_paused(false)
	check(Engine.max_fps == 60, "coming back restores the limit")
	key(KEY_F3, true); key(KEY_F3, false)
	await ticks(3)
	check(game.frame_info.visible and "60" in game.frame_info.text, "F3 shows the frame rate")
	var full := get_window().size
	get_window().size = Vector2i(3456, 2234)
	await ticks(3)
	var drawn: float = get_viewport().scaling_3d_scale * get_viewport().size.y
	check(drawn < 1500, "a Retina-sized window is drawn smaller and scaled up (%d of %d lines)" % [drawn, get_viewport().size.y])
	get_window().size = full
	for s in game.current.soldiers:
		if s != game.player:
			s.state.alive = false
			s.state.respawn_in = 9999
	var p := game.player
	var from := p.global_position
	var yaw := p.state.yaw
	Settings.smooth_mouse = false  # all of the movement at once
	look(Vector2(-200, 50))
	await ticks(3)
	check(wrapf(p.state.yaw - yaw, -PI, PI) > .3 and p.state.pitch < -.05, "mouse turns the view the right way")
	Settings.smooth_mouse = true
	var steps := []
	var was: float = game.input.yaw
	var began := was
	for i in 12:  # as a mouse does that reports 90 times a second
		look(Vector2(-20 if i % 2 else -10, 0))
		Input.flush_buffered_events()  # in this frame, not whenever they are next read
		await get_tree().process_frame
		steps.append(wrapf(game.input.yaw - was, -PI, PI))
		was = game.input.yaw
	await ticks(3)
	Settings.smooth_mouse = false
	var turned := wrapf(game.input.yaw - began, -PI, PI)
	steps = steps.slice(3)
	check(steps.max() - steps.min() < .0001 and absf(turned - 180 * LocalInput.BASE_SENSITIVITY * Settings.sensitivity) < .0001,
			"a smoothed mouse turns evenly and as far (%.4f to %.4f a frame, %.4f in all)" % [steps.min(), steps.max(), turned])
	for s in game.current.soldiers:
		if s != p and s.state.team == p.state.team:
			s.spawn(Vector3(40, .05, 20 + s.state.id), 0)  # out of the way
	p.spawn(Vector3(-44, .05, 5), -PI / 2)
	game.input.reset_view(-PI / 2)
	from = p.global_position
	key(KEY_W, true)
	await ticks(30)
	key(KEY_W, false)
	check(p.global_position.x - from.x > 1.5, "W walks forward, out of the spawn")
	key(KEY_D, true)
	await ticks(30)
	key(KEY_D, false)
	check(p.global_position.z - from.z > 1.5, "D steps right")
	await ticks(20)
	key(KEY_SPACE, true)
	await ticks(8)
	key(KEY_SPACE, false)
	check(p.global_position.y > .4, "Space jumps")
	await ticks(60)
	key(KEY_C, true); key(KEY_C, false)
	await ticks(20)
	check(p.state.crouch_amount == 1.0, "C crouches")
	key(KEY_C, true); key(KEY_C, false)
	await ticks(20)
	key(KEY_CTRL, true); key(KEY_CTRL, false)
	await ticks(45)
	check(p.state.prone_amount == 1.0, "Ctrl lies down")
	key(KEY_C, true); key(KEY_C, false)
	await ticks(40)
	check(p.state.prone_amount == 0.0 and p.state.crouch_amount == 1.0, "C comes up to a crouch")
	key(KEY_Z, true); key(KEY_Z, false)
	await ticks(40)
	key(KEY_SPACE, true)
	await ticks(3)
	key(KEY_SPACE, false)
	await ticks(45)
	check(p.state.prone_amount == 0.0 and p.state.crouch_amount == 0.0 and p.state.on_floor, "Space stands up")
	p.spawn(Vector3(-44, .05, 28), 0)
	game.input.reset_view(0)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await ticks(20)
	key(KEY_C, true); key(KEY_C, false)
	await ticks(3)
	check(p.state.move == PlayerState.Move.SLIDE and p.velocity.length() > 8, "C slides while sprinting")
	key(KEY_SPACE, true)
	await ticks(20)
	check(p.state.energy < 1.0 and p.global_position.y > 1.2, "holding Space boosts out of the slide")
	key(KEY_SPACE, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await ticks(60)
	check(p.state.crouch_amount == 0.0 and p.state.on_floor, "and lands standing")
	key(KEY_F4, true); key(KEY_F4, false)
	await ticks(3)
	check(not Tuning.movement().advanced_movement and "off" in game.hud._notice, "F4 switches thrust jump and wall run off")
	key(KEY_F4, true); key(KEY_F4, false)
	await ticks(3)
	check(Tuning.movement().advanced_movement, "and on again")
	# A saved change to the tuning file counts at once.
	DirAccess.remove_absolute(Tuning.OWN)
	Tuning.write_copy()
	var own := FileAccess.get_file_as_string(Tuning.OWN)
	FileAccess.open(Tuning.OWN, FileAccess.WRITE).store_string(own.replace("\"sprint_speed\": 7.0", "\"sprint_speed\": 9.5").replace("\"rpm\": 750", "\"rpm\": 333"))
	Tuning._stamp = 0  # the clock on files only counts whole seconds
	await get_tree().create_timer(.7).timeout
	check(Tuning.movement().sprint_speed == 9.5, "saving the tuning file changes the game")
	check(p.weapon.id == "m4" and p.weapon.rounds_per_minute == 333, "and the gun in hand")
	DirAccess.remove_absolute(Tuning.OWN)
	Tuning._stamp = 0
	await get_tree().create_timer(.7).timeout
	check(p.weapon.rounds_per_minute == 750, "taking the file away puts it back")
	key(KEY_W, true)
	for sprint: bool in [false, true]:
		key(KEY_SHIFT, sprint)
		await ticks(25)
		var sprinting := p.state.sprinting
		var had := p.state.ammo
		mouse(MOUSE_BUTTON_LEFT, true)
		mouse(MOUSE_BUTTON_LEFT, false)
		await ticks(20)
		check(sprinting == sprint and p.state.ammo == had - 1, "a click fires while %s" % ("sprinting" if sprint else "running"))
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	p.state.ammo = 30
	await ticks(30)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(25)
	check(p.state.aim_amount == 1.0, "right click aims")
	var pitch := p.state.pitch
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(40)
	var climbed := p.state.pitch - pitch
	check(p.state.aim_amount == 1.0, "still aiming with both buttons held")
	mouse(MOUSE_BUTTON_LEFT, false)
	check(p.state.ammo < 25 and climbed > .02, "left click fires; recoil climbs %.1f degrees" % rad_to_deg(climbed))
	await ticks(40)
	check(p.state.pitch - pitch < climbed * .75, "recoil settles to %.1f degrees" % rad_to_deg(p.state.pitch - pitch))
	mouse(MOUSE_BUTTON_RIGHT, false)
	key(KEY_R, true); key(KEY_R, false)
	await ticks(140)
	check(p.state.ammo == 30, "R reloads")
	await _aim_ways(p)
	await _other_keys(game, p)
	key(KEY_2, true); key(KEY_2, false)
	await ticks(35)
	check(p.weapon.id == "glock" and game.view.rifle.id == "glock" and game.view.rifle.visible, "2 draws the pistol")
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(3)
	mouse(MOUSE_BUTTON_LEFT, false)
	check(p.state.ammo == 14, "pistol fires")
	mouse(MOUSE_BUTTON_WHEEL_UP, true); mouse(MOUSE_BUTTON_WHEEL_UP, false)
	mouse(MOUSE_BUTTON_WHEEL_UP, true); mouse(MOUSE_BUTTON_WHEEL_UP, false)
	await ticks(50)
	check(p.weapon.id == "m4" and p.state.ammo == 30, "one flick of the wheel goes back to the rifle")
	key(KEY_V, true); key(KEY_V, false)
	await ticks(5)
	check(p.state.action == PlayerState.Act.MELEE, "V strikes")
	await ticks(50)
	key(KEY_E, true)
	await ticks(60)
	check(p.state.action == PlayerState.Act.COOK and game.view._throw_arm.visible, "holding E holds the grenade")
	key(KEY_E, false)
	await ticks(5)
	check(p.state.grenades == 2 and game.current.grenades.is_empty(), "letting go swings the arm first")
	await ticks(8)
	check(p.state.grenades == 1 and game.current.grenades.size() == 1 and game.current.grenades[0].get_child_count() == 2, "letting go throws it")
	game.input.yaw = -PI / 2
	await ticks(210)
	check(game.current.grenades.is_empty(), "it goes off")
	# Map and markers.
	var map: Minimap = game.hud.get_child(0)
	p.spawn(Vector3(-44, .05, 5), 0)
	game.input.reset_view(0)
	var other: Soldier = game.current.soldiers[1]
	other.spawn(Vector3(-34, .05, 5), 0)
	await ticks(12)
	var brains := game.current.brains.duplicate()
	for s: Soldier in brains:
		if s != p:
			game.current.brains.erase(s)  # hold still
	p.spawn(Vector3(-44, .05, 5), 0)
	other.spawn(Vector3(-34, .05, 5), 0)
	await ticks(5)
	var spot := map.place(other.global_position)
	check(absf(spot.x - 10.0 / Minimap.REACH * Minimap.RADIUS) < 1 and absf(spot.y) < 1, "someone 10 m east is to the right on the map when facing north")
	game.input.yaw = -PI / 2
	check(map.place(other.global_position).y < -30, "and straight up when facing them")
	check(other in game.hud._allies(), "teammates get a marker")
	var enemy: Soldier = game.current.soldiers[-1]
	enemy.spawn(Vector3(-24, .05, 5), PI / 2)
	enemy.fired.emit(enemy.eye(), [{"point": Vector3(-24, 0, 0), "normal": Vector3.UP, "kind": "none"}])
	check(map.pings.has(enemy), "an enemy who fires shows on the map")
	await ticks(150)
	check(map.pings.is_empty(), "and fades again")
	game.current.brains = brains
	for s: Soldier in [other, enemy]:
		s.state.alive = false
		s.state.respawn_in = 9999
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await ticks(3)
	check(game.paused and game.menu.visible, "Esc pauses")
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await ticks(3)
	check(not game.paused and not game.menu.visible, "Esc resumes")
	game.current.apply_damage(p, game.current.soldiers[-1], 500, false)
	await ticks(60)
	check(not p.state.alive, "player can die")
	await ticks(170)
	check(p.state.alive and p.global_position.x < -40, "player respawns at the west end")
	# Money, buying mid-round and swapping at the next spawn.
	var foe: Soldier = game.current.soldiers[-1]
	foe.spawn(Vector3(0, .05, 0), 0)
	game.current.apply_damage(foe, p, 500, true)
	check(Profile.money == 150 and Profile.xp.m4 == 525, "headshot kill pays $%d and %d XP" % [Profile.money, Profile.xp.m4 - 400])
	Profile.money = 7000
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await ticks(3)
	game.menu.armory_pressed.emit()
	await ticks(3)
	check(game.armory.visible and not game.menu.visible, "armory opens from the pause menu")
	check(get_viewport().disable_3d, "the level is not drawn behind the armory")
	game.armory._gun = "m82"
	game.armory._refresh()
	for b in game.armory._action.get_children():
		if b is Button:
			b.pressed.emit()
	check(Profile.owns("m82") and Profile.money == 500, "Buy button buys")
	for slot: String in ArmoryScreen.SLOTS:
		game.armory._slot = slot
		game.armory._refresh()
		for card in game.armory._options.get_children():
			card.mouse_entered.emit()
			card.mouse_exited.emit()
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await ticks(3)
	check(not game.armory.visible and game.menu.visible and game.paused, "Esc goes back to the pause menu")
	check(not get_viewport().disable_3d, "the level is drawn again after the armory")
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await ticks(3)
	check(p.weapon.id == "m4", "still holding the old rifle until the next spawn")
	game.current.apply_damage(p, foe, 500, false)
	await ticks(230)
	check(p.state.alive and p.weapon.id == "m82" and p.state.ammo == 10 and game.view.rifle.id == "m82", "respawns with the new rifle in hand")
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(40)
	check(p.looks_through_scope() and absf(game.view.camera.fov - 10.7) < 1, "scope zooms the view 6x (%.1f degrees)" % game.view.camera.fov)
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(4)
	mouse(MOUSE_BUTTON_LEFT, false)
	mouse(MOUSE_BUTTON_RIGHT, false)
	check(p.state.ammo == 9, "the Barrett fires")
	key(KEY_R, true); key(KEY_R, false)
	await ticks(260)
	check(p.state.ammo == 10, "the Barrett reloads")
	var purse := Profile.money
	game.current.score[1] = 29
	game.current.apply_damage(p, game.current.soldiers[-1], 500, false)
	await get_tree().create_timer(2.0).timeout
	check(game.menu.visible and game.current.over, "round ends at 30 with a result screen")
	check(Profile.money == purse + 250, "finishing pays $250 even when you lose")
	press(game.menu, "Change side")
	press(game.menu, "Back")
	check(button(game.menu, "Play again") != null, "Change side goes back to the result")
	game.menu.play_pressed.emit()
	await ticks(10)
	check(game.current.score == [0, 0] and not game.menu.visible, "Play again starts fresh")
	Settings.keys = own_keys
	Settings.save()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## The Aim setting, and firing with Ctrl held.
func _aim_ways(p: Soldier) -> void:
	var before := Settings.toggle_aim
	Settings.toggle_aim = true
	mouse(MOUSE_BUTTON_RIGHT, true); mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(25)
	check(p.state.aim_amount == 1.0, "Aim on Click: one right click keeps aiming")
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(10)
	mouse(MOUSE_BUTTON_LEFT, false)
	await ticks(5)
	check(p.state.ammo < 30 and p.state.aim_amount == 1.0, "a left click then fires, still aiming")
	mouse(MOUSE_BUTTON_RIGHT, true); mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "the next right click stops aiming")
	mouse(MOUSE_BUTTON_RIGHT, true); mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(25)
	key(KEY_SHIFT, true); key(KEY_SHIFT, false)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "and so does Shift")
	Settings.toggle_aim = false
	var had := p.state.ammo
	ctrl_click(true)
	await ticks(10)
	check(p.state.ammo < had and p.state.aim_amount == 0.0, "Ctrl and a left click fires, and does not aim")
	ctrl_click(false)
	await ticks(5)
	had = p.state.ammo
	await ticks(15)
	check(p.state.ammo == had, "letting go stops firing")
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(25)
	ctrl_click(true, MOUSE_BUTTON_MASK_RIGHT)
	await ticks(10)
	ctrl_click(false, MOUSE_BUTTON_MASK_RIGHT)
	await ticks(10)
	check(p.state.ammo < had and p.state.aim_amount == 1.0, "the same while aiming fires and keeps aiming")
	mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "letting go of right stops aiming")
	Settings.toggle_aim = before
	p.state.ammo = 30


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


## Presses the button for one of an action's keys on the Keys screen.
func ask(menu: Menu, action: String, slot: int) -> void:
	(menu._box.find_child("%s_%d" % [action, slot], true, false) as Button).pressed.emit()


## Aiming without a mouse, and changing keys.
func _other_keys(game: Game, p: Soldier) -> void:
	var before := Settings.toggle_aim
	Settings.toggle_aim = true
	tap(KEY_X)
	await ticks(25)
	check(p.state.aim_amount == 1.0, "X aims, for a trackpad")
	tap(KEY_X)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "and X again stops")
	Settings.toggle_aim = false
	key(KEY_X, true)
	await ticks(25)
	check(p.state.aim_amount == 1.0, "Aim on Hold: X aims")
	key(KEY_X, false)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "while it is held")

	tap(KEY_ESCAPE)
	await ticks(3)
	var menu := game.menu
	press(menu, "Settings and controls")
	press(menu, "Change keys")
	ask(menu, "fire", 1)
	tap(KEY_ESCAPE)
	await ticks(3)
	check(game.paused and menu.visible and Settings.keys.is_empty(), "Esc keeps the old key and stays on the screen")
	ask(menu, "fire", 1)
	tap(KEY_F3)
	await ticks(3)
	check(Settings.keys.is_empty() and "cannot" in (menu._box.get_child(1) as Label).text, "F3 is refused")
	ask(menu, "fire", 1)
	mouse(MOUSE_BUTTON_WHEEL_UP, true); mouse(MOUSE_BUTTON_WHEEL_UP, false)
	tap(KEY_F)
	await ticks(3)
	check(KeyBindings.codes("fire") == [KeyBindings.LEFT, KEY_F] and KeyBindings.codes("special") == [KEY_Q], "F fires, and no longer throws smoke")
	ask(menu, "jump", 0)
	mouse(MOUSE_BUTTON_MIDDLE, true); mouse(MOUSE_BUTTON_MIDDLE, false)
	await ticks(3)
	ask(menu, "prone", 0)
	tap(KEY_DELETE)
	await ticks(3)
	check(KeyBindings.codes("prone") == [KEY_Z], "Delete takes a key away")
	ask(menu, "forward", 0)
	tap(KEY_I)
	await ticks(3)
	ask(menu, "airstrike", 0)
	tap(KEY_H)
	await ticks(3)
	var file := ConfigFile.new()
	file.load(Settings.PATH)
	var kept: Dictionary = file.get_value("settings", "keys")
	KeyBindings.fill({})
	KeyBindings.fill(kept)
	# The six above, and pointing things out, which has lost the middle button and H to two of them.
	check(KeyBindings.codes("forward") == [KEY_I] and kept.size() == 7 and kept.get("mark") == [], "the changes are saved, and only those")
	press(menu, "Back")
	check("Walk forward, climb\nI\n" in _texts(menu), "the settings screen names the new keys")
	press(menu, "Back")
	check(button(menu, "Resume") != null, "and goes back to the pause screen")
	tap(KEY_ESCAPE)
	await ticks(5)
	check(not game.paused, "Esc then resumes")

	var had := p.state.ammo
	key(KEY_F, true)
	await ticks(10)
	key(KEY_F, false)
	await ticks(5)
	check(p.state.ammo < had, "F fires")
	had = p.state.ammo
	await ticks(15)
	check(p.state.ammo == had, "until it is let go")
	mouse(MOUSE_BUTTON_MIDDLE, true)
	await ticks(8)
	mouse(MOUSE_BUTTON_MIDDLE, false)
	check(not p.state.on_floor, "the middle button jumps")
	await ticks(60)
	tap(KEY_SPACE)
	await ticks(5)
	check(p.state.on_floor, "and Space does not")
	var from := p.global_position
	key(KEY_W, true)
	await ticks(20)
	key(KEY_W, false)
	var by_w := p.global_position.distance_to(from)
	key(KEY_I, true)
	await ticks(20)
	key(KEY_I, false)
	check(by_w < .05 and p.global_position.distance_to(from) > .5, "I walks, and W does not")
	await ticks(20)
	p.state.rewards[Support.Kind.AIRSTRIKE] = 1
	key(KEY_H, true)
	await ticks(3)
	check(game.input.choosing_strike, "H held chooses the place for an airstrike")
	key(KEY_X, true); key(KEY_X, false)
	await ticks(3)
	check(not game.input.choosing_strike and p.state.rewards[Support.Kind.AIRSTRIKE] == 1, "and the aim key calls that off")
	key(KEY_H, false)
	p.state.rewards[Support.Kind.AIRSTRIKE] = 0
	ctrl_click(true)
	await ticks(25)
	check(p.state.aim_amount == 1.0, "with Ctrl taken off, Ctrl and a click aims, as a Mac has it")
	ctrl_click(false)
	await ticks(25)
	check(p.state.aim_amount == 0.0, "and letting go stops it")

	# A damaged file, and one from before an action existed.
	KeyBindings.fill({"jump": "x", "reload": [KEY_ESCAPE, "r", KEY_E, KEY_P, KEY_O], "nothing": [KEY_K]})
	check(KeyBindings.codes("jump") == [KEY_SPACE] and KeyBindings.codes("reload") == [KEY_E, KEY_P] and KeyBindings.codes("grenade") == [KEY_G], "a damaged file does no harm, and no key does two things")
	tap(KEY_ESCAPE)
	await ticks(3)
	press(menu, "Settings and controls")
	press(menu, "Change keys")
	press(menu, "Put all keys back")
	check(Settings.keys.is_empty() and KeyBindings.codes("forward") == [KEY_W] and KeyBindings.codes("aim") == [KeyBindings.RIGHT, KEY_X], "Put all keys back does")
	tap(KEY_ESCAPE)
	await ticks(5)
	Settings.toggle_aim = before
	p.state.ammo = 30


func _texts(menu: Menu) -> String:
	return "\n".join(menu._box.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
