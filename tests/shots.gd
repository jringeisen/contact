extends Node3D
## Saves still pictures of the running game to the folder given after `--`.
## Add --fixed-fps 60 for "blast", or slow drawing skips past it.

var game: Game
var out := ""


func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	var only := OS.get_cmdline_user_args().slice(1)
	Profile.path = "user://test_shots.json"
	Profile.reset()
	for id: String in Armory.for_sale():
		if id != "m82" and id not in Profile.owned:
			Profile.owned.append(id)
		Profile.xp[id] = 7500
	Profile.money = 5250
	Settings.quality = int(OS.get_environment("SHOT_QUALITY")) if OS.has_environment("SHOT_QUALITY") else Settings.quality
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = Modes.known(OS.get_environment("MODE"))
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	await frames(4)
	if only.is_empty() or "menu" in only:
		await save("menu")
	if "card" in only:  # for the level screen; run with --resolution 840x480
		game.menu.hide()
		game._menu_time = 0.0
		await frames(4)
		await save("card")
		get_tree().quit()
		return
	if "credits" in only:
		game.menu.show_credits()
		await frames(4)
		await save("credits")
		var list: ScrollContainer = game.menu.find_children("*", "ScrollContainer", true, false)[0]
		list.scroll_vertical = 99999
		await frames(4)
		await save("credits_end")
	for shot: Array in [["armory", "m4", "optic"], ["armory_ak47", "ak47", "muzzle"], ["armory_glock", "glock", "optic"], ["armory_buy", "m82", "upgrades"], ["armory_famas", "famas", "optic"], ["armory_m24", "m24", "optic"], ["armory_glock18", "glock18", "muzzle"], ["armory_rpg7", "rpg7", "upgrades"]]:
		if shot[0] in only:
			game.menu.hide()
			game.armory.open()
			game.armory._gun = shot[1]
			game.armory._slot = shot[2]
			game.armory._refresh()
			if shot[1] == "ak47":
				game.armory._options.get_child(2).mouse_entered.emit()
			await frames(10)
			await save(shot[0])
			game.armory.hide()
	var pages := {"shop_finish": ["guns", "finish", "tiger"], "shop_prestige": ["guns", "prestige", ""], "shop_helmet": ["soldier", "helmet", "cover_woodland"], "shop_face": ["soldier", "face", "mask_skull"],
			"shop_gloves": ["soldier", "gloves", "gloves_red"], "shop_patch": ["soldier", "patch", "patch_star"], "shop_throw": ["supplies", "throw", ""], "shop_boosts": ["supplies", "boosts", ""]}
	for page: String in pages:
		if page in only:
			Profile.money = 60000
			Profile.xp.m4 = 30000
			Profile.throws = "smoke"
			game.menu.hide()
			game.armory.open()
			game.armory._section = pages[page][0]
			if pages[page][0] == "guns":
				game.armory._slot = pages[page][1]
			else:
				game.armory._shop._kind[pages[page][0]] = pages[page][1]
			game.armory._shop._pick = pages[page][2]
			game.armory._refresh()
			await frames(10)
			await save(page)
			game.armory.hide()
	if "sides" in only:
		game.menu.show_sides()
		await frames(6)
		await save("sides")
	if "russia" in only:
		Settings.side = "russia"
	game.start_round()
	await frames(3)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60
	var p := game.player
	var place := func(at: Vector3, yaw: float, pitch: float) -> void:
		p.spawn(at, yaw)
		game.input.yaw = yaw
		game.input.pitch = pitch
	var hold := Freeze.new()
	for s in game.current.soldiers:
		if s != p:
			game.current.brains[s] = hold
	var todo := {
		"hip": func() -> void: place.call(Vector3(-34, .05, 5), -PI / 2, 0.0),
		"aim": func() -> void:
			place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
			_pose_enemy(Vector3(-24, .05, 9.6), PI / 2)
			game.input._aim_toggle = true,
		"inside": func() -> void:
			game.input._aim_toggle = false
			place.call(Vector3(-11.5, .05, 1), -PI / 2 - .1, .05),
		"rail": func() -> void: place.call(Vector3(-22, .05, -22), -PI / 2 + .1, .02),
		"yard": func() -> void: place.call(Vector3(-24.5, .05, 14), -PI / 2 - .5, .02),
		"north_wall": func() -> void: place.call(Vector3(-10.5, .05, -10.4), -PI / 2, .02),
		"south_row": func() -> void: place.call(Vector3(-17.5, .05, 24.6), -PI / 2 - .1, .02),
		"north_edge": func() -> void: place.call(Vector3(-34, .05, -29), -PI / 2 - .05, .02),
		"divide": func() -> void: place.call(Vector3(-35.5, .05, 13), -PI / 2, .02),
		"reload": func() -> void:
			place.call(Vector3(-20, .05, 12), -PI / 2, 0.0)
			p.state.ammo = 5
			game.input._reload_queued = true,
	}
	# Any place, on any level: at=<name>:<x>,<y>,<z>,<yaw>,<pitch>, then an enemy's x,y,z,yaw if wanted.
	# On the ship it is dark, or lightning if the name starts with "lit".
	if "points" in only:  # with MODE=points: one held by each side, and one being taken
		for i in 3:
			game.current.points[i].team = [0, -1, 1][i]
			game.current.points[i].hold = [1.0, .4, -1.0][i]
	for a: String in only:
		if a.begins_with("at="):
			var v := a.get_slice(":", 1).split_floats(",")
			todo[a] = func() -> void:
				if v.size() > 8:
					_pose_enemy(Vector3(v[5], v[6], v[7]), v[8])
				place.call(Vector3(v[0], v[1], v[2]), v[3], v[4])
				if "storm" in game.level:
					game.level.storm.held = 1.0 if a.begins_with("at=lit") else 0.0
	for key: String in todo:
		if only.is_empty() or key in only:
			todo[key].call()
			await frames(45 if key != "reload" else 42)
			await save(key.trim_prefix("at=").get_slice(":", 0))
	var kit := {
		"tags": func() -> void:
			place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
			game.current.soldiers[1].spawn(Vector3(-25, .05, 10.5), .3)
			game.current.soldiers[2].spawn(Vector3(-8, .05, 4), .3)
			_pose_enemy(Vector3(-20, .05, 11.3), PI / 2)
			var e: Soldier = game.current.soldiers[-1]
			e.fired.emit(e.eye(), [{"point": e.eye(), "normal": Vector3.UP, "kind": "none"}]),
		"cook": func() -> void: _act(PlayerState.Act.COOK, 4.35, .8),
		"throw": func() -> void: _act(PlayerState.Act.THROW, .5, .13),
		"butt": func() -> void: _act(PlayerState.Act.MELEE, .75, .2),
		"warn": func() -> void: game.current.throw_grenade(game.current.soldiers[-1], p.global_position + Vector3(4, .3, -2), Vector3.ZERO, 1.4),
	}
	# Smoke in the open between the player and an enemy, from inside it, and indoors; and a flash wearing off.
	for shot: Array in [["smoke", Vector3(-26, .05, -22), -PI / 2 + .1, Vector3(-15, .1, -22.5)], ["smoke_in", Vector3(-17.5, .05, -22), -PI / 2 + .1, Vector3(-15, .1, -22.5)], ["smoke_room", Vector3(-11.5, .05, 1), -PI / 2 - .1, Vector3(-4, .1, 1.5)]]:
		if shot[0] in only:
			game.current.smokes.clear()
			_pose_enemy(Vector3(-20, .05, 11.3), PI / 2)
			place.call(shot[1], shot[2], 0.0)
			game.current.go_off("smoke", shot[3], p)
			await frames(200)
			await save(shot[0])
	if "wade" in only:  # with LEVEL=market: enemies in the water, and shots into it
		place.call(Vector3(-4, -.85, 6.6), PI / 2 - .25, -.16)
		for i in 2:
			var e: Soldier = game.current.soldiers[-1 - i]
			e.spawn(Vector3(-8.6 - i * 2.4, -.85, 5.0 + i * 1.8), 2.0 + i)
		await frames(40)
		for i in 3:
			game.effects.splash(Vector3(-6.4 - i * .5, 0, 5.4 + i * .5), .5, false)
			game.current.waded.emit(game.current.soldiers[-1 - i % 2], true)
			await frames(5)
		await save("wade")
	if "dressed" in only:  # everything bought, on the player on someone else, and as the one who shot the player
		var gun := func(id: String, finish: String, stars: int) -> Array: return [id, {"attachments": {}, "marks": {}, "finish": finish, "stars": stars}]
		p.carry_next([gun.call("m4", "tiger", 3), p.loadout()[1], Shop.allowed_kit({"throw": "flash", "gear": {"g": "gloves_red"}})])
		place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
		game.current.spawned.emit(p)
		var o: Soldier = game.current.soldiers[-1]
		o.carry_next([gun.call("ak47", "gold", 2), o.loadout()[1], Shop.allowed_kit({"gear": {"a": "cover_digital", "b": "mask_skull", "c": "gloves_red", "d": "patch_star"}})])
		o.spawn(Vector3(-31.2, .05, 8.7), PI / 2)
		game.current.spawned.emit(o)
		await frames(60)
		await save("dressed")
		game.current.apply_damage(p, o, 500, false)
		await frames(20)
		await save("dressed_killer")
	if "blinded" in only:
		game.current.go_off("flash", p.eye() - p.view_basis().z * 4.0, p)
		await frames(150)
		await save("blinded")
	for key: String in kit:
		if key in only:
			kit["tags"].call()
			await frames(16)
			kit[key].call()
			await frames(4)
			await save(key)
			get_tree().paused = false
	if "streaks" in only:  # what kills in a row earn, and each reward at work
		p.state.rewards = [1, 1, 0, 0]
		p.state.streak = 6
		place.call(Vector3(-40, .05, -29), -PI / 2 - .02, -.075)
		for i in 3:
			game.current.soldiers[-1 - i].spawn(Vector3(-19 + i * 2, .05, -29.5 + i * 1.3), PI / 2)
		game.current.reward_earned.emit(p, 1)
		_key(KEY_4, true)
		await frames(24)
		await save("streaks_aim")
		_key(KEY_4, false)
		await frames(3)
		game.input.pitch = .5
		await frames(76)
		await save("streaks_jet")
		game.input.pitch = .1
		await frames(52)
		await save("streaks_bombs")
		await frames(14)
		await save("streaks_blast")
		game.effects.clear()
		p.state.rewards = [1, 0, 1, 1]
		game.current.use_reward(p, 0)
		game.current.use_reward(p, 2)
		for i in 3:
			game.current.soldiers[-1 - i].spawn(Vector3(-19 + i * 2, .05, -29.5 + i * 1.3), PI / 2)
		var sup: Support = game.current.supports[-1]
		place.call(Vector3(-44.5, .05, 25), -PI / 2 + .5, .3)
		for i in 3:
			await frames([110, 170, 60][i])
			var to := sup.place(game.current.tick) - p.eye()
			game.input.yaw = atan2(-to.x, -to.z)
			game.input.pitch = atan2(to.y, Vector2(to.x, to.z).length()) - .06
			await frames(2)
			await save("streaks_heli%d" % i)
		cam.make_current()
		cam.fov = 40
		game.hud.hide()
		for i in 2:
			var at := sup.pose(game.current.tick)
			cam.look_at_from_position(at * [Vector3(-9, 1.5, -9), Vector3(8, 4, 9)][i], at * Vector3(0, .3, 1))
			await save("streaks_heli_near%d" % i)
		var jet := AirModels.jet()
		add_child(jet)
		jet.position = Vector3(0, 40, 0)
		cam.look_at_from_position(Vector3(-13, 45, -14), Vector3(0, 40, 0))
		await save("streaks_jet_near")
		jet.queue_free()
		game.hud.show()
		game.view.camera.make_current()
		place.call(Vector3(-40, .05, -29), -PI / 2 - .02, .05)
		game.current.hurt_support(sup, 5000, p)
		game.current.use_reward(p, 3)
		for i in 3:
			await frames([124, 24, 45][i])
			await save("streaks_shells%d" % i)
	if "silo" in only:  # with LEVEL=silo: doors, alarm and the rewards that work under a roof
		var foes := func(at: Array) -> void:
			for i in at.size():
				game.current.soldiers[-1 - i].spawn(at[i], PI / 2)
		foes.call([Vector3(16.6, .05, -.8), Vector3(23.2, .05, .2)])
		game.current.tick = roundi((45 - 5.4) * 60)
		place.call(Vector3(29.4, .05, .3), PI / 2, 0.0)
		await frames(30)
		await save("silo_alarm")
		foes.call([Vector3(16.6, .05, -.8), Vector3(18.6, .05, .5)])
		game.current.tick = 45 * 60 + 60
		await frames(140)
		await save("silo_falling")
		place.call(Vector3(-11.6, .05, 4.5), -PI / 2 + .1, .10)
		foes.call([Vector3(-6.6, .05, -4.2), Vector3(4.8, 4.3, 0), Vector3(3, .05, -10.8)])
		game.current.tick = 2 * 45 * 60 - 9 * 60
		await frames(40)
		await save("silo_hall")
		place.call(Vector3(11.6, .05, -26.4), PI - 1.0, 0.0)
		foes.call([Vector3(4.4, .05, -20.4), Vector3(8.6, .05, -16.2)])
		game.current.tick = 60 * 60
		await frames(40)
		await save("silo_control")
	if "silo_rewards" in only:
		game.current.tick = 60 * 60
		var foes := func(at: Array) -> void:
			for i in at.size():
				game.current.soldiers[-1 - i].spawn(at[i], PI / 2)
		place.call(Vector3(-11.4, 4.35, 5.0), -PI / 2 + .78, -.32)
		foes.call([Vector3(-1.6, .05, -8), Vector3(1, .05, -8.4), Vector3(7, .05, 6)])
		p.state.rewards = [1, 1, 1, 1]
		p.state.streak = 7
		_key(KEY_4, true)
		await frames(24)
		await save("silo_strike_aim")
		_key(KEY_4, false)
		await frames(60)
		await save("silo_strike_fly")
		await frames(84)
		await save("silo_strike_blast")
		await frames(90)
		game.current.use_reward(p, 3)
		await frames(238)
		await save("silo_busters")
		await frames(500)
		if not p.state.alive:
			place.call(Vector3(-11.4, 4.35, 5.0), -PI / 2 + .78, -.32)
		p.state.rewards = [0, 0, 1, 0]
		game.current.use_reward(p, 2)
		await frames(280)
		foes.call([Vector3(-6.6, .05, -4.2), Vector3(8, .05, 4), Vector3(3, .05, -10.8)])
		await _follow(game.current.soldiers[-1], 30)
		await save("silo_gunner")
		game.hud.hide()
		cam.make_current()
		var up: Support = game.current.supports[-1]
		var there := up.pose(game.current.tick)
		cam.look_at_from_position(there * Vector3(2.4, -.4, -3), there.origin)
		await save("silo_drone")
		game.hud.show()
	if "gunner" in only:  # riding in the helicopter, firing, being shot down
		p.state.rewards = [0, 0, 1, 0]
		place.call(Vector3(-40, .05, -29), -PI / 2, 0.0)
		await frames(5)
		game.current.use_reward(p, 2)
		var sup: Support = game.current.supports[-1]
		await frames(70)
		await save("gunner_in")
		await frames(200)
		await save("gunner_ready")
		for i in 3:  # some way ahead of where the door points now
			var ahead := Basis(Vector3.UP, sup.door_yaw(game.current.now()) + .35) * Vector3(-3 + i * 3, 0, -26 - i * 3) + p.global_position
			game.current.soldiers[-1 - i].spawn(NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(ahead.x, 0, ahead.z)) + Vector3.UP * .05, 0)
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		Input.parse_input_event(press)
		await _follow(game.current.soldiers[-2], 40)
		await save("gunner_fire")
		game.input._aim_toggle = true
		await _follow(game.current.soldiers[-3], 30)
		await save("gunner_zoom")
		game.input._aim_toggle = false
		for look: Array in [["fore", 1.3, -.15], ["aft", -1.3, -.15], ["down", 0.0, -1.2]]:
			game.input.yaw = sup.door_yaw(game.current.now()) + look[1]
			game.input.pitch = look[2]
			await frames(30)
			await save("gunner_" + look[0])
		game.hud.hide()
		cam.make_current()
		cam.fov = 40
		for i in 2:
			game.input.yaw = sup.door_yaw(game.current.now()) + .3
			game.input.pitch = -.4
			await frames(2)
			var at := sup.pose(game.current.tick)
			cam.look_at_from_position(at * [Vector3(9, -.5, -6), Vector3(3.4, .6, -3.2)][i], at * [Vector3(0, .2, .5), Vector3(1.1, -.1, -.9)][i])
			await save("gunner_outside%d" % i)
		game.hud.show()
		game.view.camera.make_current()
		press = press.duplicate()
		press.pressed = false
		Input.parse_input_event(press)
		game.current.hurt_support(sup, 400, game.current.soldiers[-1])
		await frames(3)
		await save("gunner_hit")
		game.current.hurt_support(sup, 5000, game.current.soldiers[-1])
		for i in 4:
			await frames([8, 30, 45, 60][i])
			await save("gunner_down%d" % i)
		await frames(120)
		await save("gunner_back")
	if "deaths" in only:  # one shot, one blown up, one hit while running
		place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
		var foes := game.current.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == 1)
		for i in mini(3, foes.size()):
			foes[i].spawn(Vector3(-28.5 + i * 1.2, .05, 8.4 + i * 1.3), PI / 2)
		await frames(20)
		for i in mini(3, foes.size()):
			foes[i].velocity = Vector3(-6, 0, 0) if i == 2 else Vector3.ZERO
			game.current.last_blast = foes[i].global_position + Vector3(-1.2, .1, .4)
			game.current.apply_damage(foes[i], p, 500, false, "grenade" if i == 1 else "shot")
		for i in 3:
			await frames(18)
			await save("deaths_%d" % i)
	for shot: String in ["slide", "wallrun", "boost", "figures"]:
		if shot in only:
			game.frame_info.visible = shot == "figures"
			place.call(Vector3(-37.0, .05, 14.45), -PI / 2, 0.0)
			_key(KEY_SHIFT, true)
			_key(KEY_W, true)
			await frames(26)
			if shot in ["slide", "figures"]:
				game.input._slide_queued = true
				await frames(12)
			else:
				_key(KEY_SPACE, true)
				await frames(24 if shot == "wallrun" else 16)
			await save(shot)
			for k: Key in [KEY_SHIFT, KEY_W, KEY_SPACE]:
				_key(k, false)
			await frames(40)
	for i in 4:  # the mark for each kind of hit, and being hurt
		if "marks" in only:
			place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
			await frames(40)
			var foe: Soldier = game.current.soldiers[-1]
			foe.spawn(Vector3(-24, .05, 9.6), PI / 2)
			game.current.apply_damage(foe, p, 30 if i < 2 else 500, i % 2 == 1)
			if i == 3:
				game.current.apply_damage(p, game.current.soldiers[-2], 72, false)
			await frames(3)
			await save("mark%d" % i)
	if "blast" in only:
		place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
		await frames(10)
		for i in 3:
			if i == 0:
				game.current.explode(Vector3(-25, .1, 9.5), game.current.soldiers[-1])
			else:  # a bullet in the wall on the left
				game.effects.impact(Vector3(-28, 1.4, 8.2), Vector3.LEFT, "hard")
			await frames([2, 6, 18][i])
			await save("blast%d" % i)
	if "rocket_heli" in only:  # up at an enemy helicopter, and what becomes of it
		var foe: Soldier = game.current.soldiers[-1]
		foe.state.rewards = [0, 0, 1, 0]
		game.current.use_reward(foe, 2)
		var sup: Support = game.current.supports[-1]
		p.next_sidearm = WeaponStats.from_table("rpg7")
		place.call(Vector3(-44.5, .05, 25), 0.0, .3)
		game.input._slot = 1
		game.input._aim_toggle = true
		await frames(300)
		while p.eye().distance_to(sup.place(game.current.tick)) > 60 or not game.current.clear(p.eye(), sup.place(game.current.tick + 40)):
			p.state.health = 100
			await frames(5)
		var to := sup.place(game.current.tick + p.eye().distance_to(sup.place(game.current.tick)) / 115.0 * 60 + 2) - p.eye()
		game.input.yaw = atan2(-to.x, -to.z)
		game.input.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await frames(2)
		await save("rocket_heli0")
		_click()
		for i in 4:
			await frames([7, 9, 14, 20][i])
			await save("rocket_heli%d" % (i + 1))
		game.input._aim_toggle = false
	if "rocket" in only:  # one fired, on its way and going off, then others with a launcher
		p.next_sidearm = WeaponStats.from_table("rpg7")
		place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, .0)
		_pose_enemy(Vector3(-14, .05, 11.0), PI / 2)
		game.input._slot = 1
		await frames(70)
		_click()
		for i in 5:
			await frames([3, 5, 7, 14, 40][i])
			await save("rocket%d" % i)
		var other: Soldier = game.current.soldiers[-1]
		other.next_sidearm = WeaponStats.from_table("rpg7")
		_pose_enemy(Vector3(-22, .05, 12), .5)
		var with := Launcher.new()
		game.current.brains[other] = with
		game.hud.hide()
		cam.make_current()
		cam.look_at_from_position(Vector3(-23.6, 1.5, 9.6), Vector3(-22.1, 1.15, 11.7))
		await frames(90)
		await save("rocket_carried")
		cam.look_at_from_position(Vector3(-19.6, 1.5, 11.0), Vector3(-22.0, 1.15, 11.8))
		await save("rocket_carried_right")
		cam.look_at_from_position(Vector3(-18.6, 2.5, 4.7), Vector3(-23.6, 1.4, 9.0))
		with.fire = true
		for i in 3:
			await frames([6, 4, 14][i])
			await save("rocket_fired%d" % i)
		cam.look_at_from_position(Vector3(-23.6, 1.5, 9.6), Vector3(-22.1, 1.15, 11.7))
		await frames(60)
		with.reload = true
		for i in 3:
			await frames([75, 45, 30][i])
			await save("rocket_loading%d" % i)
		game.hud.show()
		game.view.camera.make_current()
	for id: String in ["m24", "m82", "svd", "m249", "m16"]:
		if "prone_" + id in only:  # lying down with the gun on its bipod, from the eyes and from outside
			p.next_weapon = WeaponStats.from_table(id, {"attachments": {"grip": "bipod"}})
			game.input._slot = 0
			place.call(Vector3(-40, .05, -29), -PI / 2, -.06)
			_pose_enemy(Vector3(-19, .05, -29), PI / 2)
			await frames(5)
			game.input._prone_toggle = true
			await frames(70)
			await save("prone_%s" % id)
			_click()
			await frames(3)
			await save("prone_%s_shot" % id)
			await frames(100)
			game.input._aim_toggle = true
			await frames(45)
			await save("prone_%s_aim" % id)
			game.input._aim_toggle = false
			var o: Soldier = game.current.soldiers[-1]
			o.next_weapon = WeaponStats.from_table(id, {"attachments": {"grip": "bipod"}})
			_pose_enemy(Vector3(-33, .05, -28), PI / 2)
			game.current.brains[o].prone = true
			await frames(80)
			game.hud.hide()
			cam.make_current()
			cam.fov = 40
			for i in 2:
				cam.look_at_from_position(o.global_position + [Vector3(-2.3, .8, 1.7), Vector3(.3, .6, 2.7)][i], o.global_position + Vector3(.35, .15, 0))
				await save("prone_%s_other%d" % [id, i])
			game.hud.show()
			game.view.camera.make_current()
			game.current.brains[o] = hold
	for id: String in Armory.for_sale():
		for pose: String in ["hip", "aim", "reload"]:
			var shot := "%s_%s" % [id, pose]
			if shot in only:
				if Armory.sidearm(id):
					p.next_sidearm = WeaponStats.from_table(id)
				else:
					p.next_weapon = WeaponStats.from_table(id)
				place.call(Vector3(-34, .05, 9.0), -PI / 2 - .1, -.02)
				_pose_enemy(Vector3(-14, .05, 11.0), PI / 2)
				game.input._slot = 0
				if Armory.sidearm(id):
					game.input._slot = 1
					await frames(40)
				game.input._aim_toggle = pose == "aim"
				if pose == "aim":
					game.hud.award("Headshot kill", 150)
					game.hud.level_up("M4", 3, ["Vertical grip"])
				await frames(45)
				if pose == "reload":
					p.state.ammo = 1
					game.input._reload_queued = true
					await frames(roundi(p.weapon.reload_time * (99 if id in ["shotgun", "m1014"] else 26)))
				await save(shot)
				if pose == "reload" and id == "shotgun":  # each stage of loading a shell
					for i in 4:
						await frames(8)
						await save("%s%d" % [shot, i])
	if "train" in only and game.level.train:  # coming, passing, and what it does to the player
		var train := game.level.train
		var n := 0
		while train.way(n) < 0:  # from the north
			n += 1
		var at := func(z: float) -> int: return roundi(train.starts(n) + (z + train.edge) / Train.SPEED * 60.0)
		game.hud.show()
		game.view.camera.make_current()
		for shot: Array in [["train_comes", Vector3(-4.6, .05, 6.4), .16, -10.0], ["train_passes", Vector3(-10.5, .05, 2.0), -PI / 2 + .3, 30.0], ["train_kills", Vector3(-.4, .05, 4.0), 0.0, 3.0]]:
			game.current.tick = at.call(shot[3]) - 40
			_pose_enemy(Vector3(-3.6, .05, -3.0) if shot[0] == "train_comes" else Vector3(-20, .05, 26), PI * .9)
			place.call(shot[1], shot[2], .03)
			await frames(40 if shot[0] != "train_kills" else 75)
			if shot[0] == "train_comes":
				var e: Soldier = game.current.soldiers[-1]
				e.fired.emit(e.eye(), [{"point": Vector3(-6, 1.5, 6), "normal": Vector3.UP, "kind": "none"}])
				await frames(1)
			await save(shot[0])
	if "ladder" in only and game.level.ladders:  # hands on the rungs, then others on theirs
		var l: Ladder = game.level.ladders[0]
		var facing := atan2(l.out.x, l.out.z)
		for i in 4 if not "climbers" in only else 0:
			place.call(l.at + l.out * .3, facing, [.5, .0, -.5, -.9][i])
			_key(KEY_W, true)
			await frames([50, 58, 66, 45][i])
			_key(KEY_W, false)
			await frames(3)
			await save("ladder%d" % i)
		var others := game.current.soldiers.filter(func(s: Soldier) -> bool: return s != p)
		for i in 3:
			var on: Ladder = game.level.ladders[2]
			var climber := Climber.new()
			climber.yaw = atan2(on.out.x, on.out.z)
			climber.left = 40 + i * 33
			others[-1 - i].spawn(on.at + on.out * .3 + Vector3.UP * (.05 + i * 2.1), climber.yaw)
			game.current.brains[others[-1 - i]] = climber
		await frames(110)
		game.hud.hide()
		cam.make_current()
		for i in 2:
			var on: Ladder = game.level.ladders[2]
			var side := on.out.cross(Vector3.UP)
			cam.look_at_from_position(on.at + (on.out * 3.0 - side * 3.4 if i == 0 else -on.out * .6 - side * 4.6) + Vector3.UP * 3.0, on.at + Vector3.UP * 3.4)
			await save("climbers%d" % i)
		game.hud.show()
		game.view.camera.make_current()
	if only.is_empty() or "soldiers" in only:
		_pose_enemy(Vector3(-22, .05, 12), .5)
		var ally: Soldier = game.current.soldiers[1]
		ally.spawn(Vector3(-23.3, .05, 11.5), .2)
		game.hud.hide()
		await frames(20)
		cam.make_current()
		cam.look_at_from_position(Vector3(-23.4, 1.5, 8.6), Vector3(-22.6, 1.0, 12))
		await save("soldiers")
	if only.is_empty() or "above" in only:
		cam.make_current()
		cam.look_at_from_position(Vector3(-52, 42, 46), Vector3(-4, 0, 2))
		game.hud.hide()
		await save("above")
	get_tree().quit()


## Holds the player part-way through an action. The picture is taken with the game paused.
func _act(act: PlayerState.Act, total: float, at: float) -> void:
	var st := game.player.state
	st.action = act
	st.action_total = total
	st.action_left = total - at
	st.fuse = 2.9
	game.current.brains.erase(game.player)


class Freeze:
	var yaws := {}
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass


func _pose_enemy(at: Vector3, yaw: float) -> void:
	var e: Soldier = game.current.soldiers[-1]
	e.spawn(at, yaw)
	var f := Turned.new()
	f.yaw = yaw
	game.current.brains[e] = f


class Climber:
	var yaw := 0.0
	var left := 0
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = yaw
		left -= 1
		c.move.y = 1.0 if left > 0 else 0.0
		return c
	func reset() -> void:
		pass


class Launcher:
	var fire := false
	var reload := false
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = .5
		c.slot = 1
		c.aim = true
		c.fire = fire
		c.reload = reload
		return c
	func reset() -> void:
		pass


class Turned:
	var yaw := 0.0
	var prone := false
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = yaw
		c.aim = true
		c.prone = prone
		return c
	func reset() -> void:
		pass


## Keeps the sights on someone for some ticks.
func _follow(s: Soldier, n: int) -> void:
	for i in n:
		var to := s.global_position + Vector3.UP - game.player.eye()
		game.input.yaw = atan2(-to.x, -to.z)
		game.input.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		RenderingServer.render_loop_enabled = i >= n - 4
		await get_tree().physics_frame


func _click() -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		if down:
			await get_tree().physics_frame


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


## Only the last few are drawn, which is most of the time saved. Needs --fixed-fps 60, and
## the effects to be CPU particles or shaders, as they are now.
func frames(n: int) -> void:
	for i in n:
		RenderingServer.render_loop_enabled = i >= n - 5
		await get_tree().physics_frame
	RenderingServer.render_loop_enabled = true


func save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot])
	print("saved ", shot)
