extends Node3D
## Two or more copies of the real game playing together. Run through tests/together.py.
## Args: host|join, a shared folder, and for join an address and port to use instead of the invite's.

var failures := 0
var role := ""
var shared := ""
var game: Game
var aim_at: Soldier  ## joiner: keeps the sights on them


## A place in Kestrel Yard, or as near the same corner of a smaller level.
func fit(x: float, z: float) -> Vector3:
	var h := game.level.half - Vector2(3.5, 3.0)
	return Vector3(clampf(x, -h.x, h.x), .05, clampf(z, -h.y, h.y))


## Where a straight way north begins, with nothing on it.
func long_walk() -> Vector3:
	match game.level.id:
		"ship": return Vector3(-47.4, .05, 16.5)
		"silo": return Vector3(-36.4, .05, 18.5)
	return fit(-44.5, 25)


## Far apart at opposite ends, in sight of whatever flies there.
func corner(side: int) -> Vector3:
	match game.level.id:
		"ship": return Vector3(47.4, .05, 16.5) if side > 0 else Vector3(-47.4, .05, -10)
		"silo": return Vector3(side * 8, .05, side * 2.2)
	return fit(44, 25) if side > 0 else fit(-44, -28)


func check(ok: bool, what: String) -> void:
	print("%s %s: %s" % ["ok   " if ok else "FAIL ", role, what])
	failures += 0 if ok else 1


func say(what: String, value: Variant = true) -> void:
	var f := FileAccess.open(shared.path_join(what + ".new"), FileAccess.WRITE)
	f.store_var(value)
	f.close()
	DirAccess.rename_absolute(shared.path_join(what + ".new"), shared.path_join(what))


func hear(what: String, seconds := 20.0) -> Variant:
	var path := shared.path_join(what)
	if not await until(func() -> bool: return FileAccess.file_exists(path), seconds):
		check(false, "waited for '%s'" % what)
		finish()
		return null
	return FileAccess.open(path, FileAccess.READ).get_var()


func until(what: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().physics_frame
	return true


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)


func finish() -> void:
	print("%s: %d failures" % [role, failures])
	get_tree().quit(1 if failures else 0)


## Where two can face each other 20 m apart, and step 2 m aside with nothing between them.
func clear_strip() -> Array:
	var space := get_viewport().world_3d.direct_space_state
	var tries := [[corner(-1), corner(-1) + Vector3(0, 0, 20)]]
	for x in range(-44, 25):
		for z in range(maxi(-28, int(-game.level.half.y) + 3), mini(29, int(game.level.half.y) - 2)):
			tries.append([Vector3(x, .05, z), Vector3(x + 20, .05, z)])
	if game.level.indoors:  # along the ends, where no door comes between
		tries.clear()
		for x in range(62, 80):
			for z in range(-25, 5):
				tries.append([Vector3(x * .5, .05, z), Vector3(x * .5, .05, z + 20)])
	for pair: Array in tries:
		var along: Vector3 = (pair[1] - pair[0]).normalized()
		var side := along.cross(Vector3.UP)
		var free := true
		for i in range(-12, 13):  # from the eye of the first, wherever the other steps to
			for up: float in [.9, 1.6]:
				var line := PhysicsRayQueryParameters3D.create(pair[0] + Vector3.UP * 1.6, pair[1] + side * i * .2 + Vector3.UP * up, Soldier.LAYER_WORLD)
				line.hit_from_inside = true
				free = free and space.intersect_ray(line).is_empty()
		if free:
			return pair
	check(false, "a clear strip to shoot along")
	return tries[0]


func level_end(team: int) -> Vector3:
	return game.level.spawns[team][0].origin


## Somewhere to stand on a point.
func foothold(p: ControlPoint, turn := 0.0) -> Vector3:
	var map := game.get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p.at + Vector3(3.0, .1, 0).rotated(Vector3.UP, turn)) + Vector3.UP * .05


func put(s: Soldier, at: Vector3, yaw: float) -> void:
	s.spawn(at, yaw)
	game.current.spawned.emit(s)


func _ready() -> void:
	Settings.toggle_aim = false
	process_physics_priority = -20
	var args := OS.get_cmdline_user_args()
	role = args[0]
	shared = args[1]
	Profile.path = "user://test_together.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	# The one who joins has picked another level, which must give way to the host's.
	var hosted := Levels.known(OS.get_environment("LEVEL"))
	Settings.level = hosted if role == "host" else ("crane" if hosted == "crash" else "crash")
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null:
		await get_tree().process_frame
	await wait(.2)
	if role == "host":
		await host()
	else:
		await join(args)
	finish()


func _physics_process(_delta: float) -> void:
	if aim_at and game.current and game.player.state.alive:
		var to := aim_at.global_position + Vector3.UP * aim_at.height() * .62 - game.player.eye()
		game.input.yaw = atan2(-to.x, -to.z)
		game.input.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func host() -> void:
	Settings.player_name = "Ann"
	Profile.rank_xp = Ranks.xp_at(12)
	Settings.together = false
	Settings.bots_each = 0
	Settings.mode = "kills"
	Settings.side = "us"
	game.menu.show_together()  # looks for games first, as a person would
	await wait(.2)
	check(game.session.host() == "", "opens a game")
	game.menu.show_lobby()
	var s := game.session
	FileAccess.open(shared.path_join("port"), FileAccess.WRITE).store_string("%d\n" % s._port)
	say("code", [s.code, s._port, s._key])
	check(await until(func() -> bool: return s.lobby.people.size() == 2, 15), "someone joins")
	check(s.lobby.people[1].name == "Bea" and s.lobby.people[1].team == 1, "with their name, on the other team")
	check(s.lobby.people[1].card == {"rank": 7, "badges": [["wins", 2]]}, "and their rank and badges")
	game.menu.play_pressed.emit()
	await hear("in_round")
	var m := game.current
	var me := game.player
	var her := m.soldiers[1]
	check(m.soldiers.size() == 2 and not her.state.is_bot, "a round for two")
	if game.level.carriers:
		await host_ride(m, me, her)
		return

	# Walking about.
	put(me, long_walk() * Vector3(-1, 1, 1), 0)
	put(her, long_walk(), 0)
	say("walk")
	var lies: Array = await hear("lying")
	check(her.wading() > 0.0 and her.state.prone_amount == 0.0 or her.state.prone_amount > .99 and absf(angle_difference(her.state.lie_yaw, lies[1])) < .05, "sees them lie down, unless in water")
	check(her.global_position.distance_to(lies[0]) < .05, "agrees where they crawled to (%.3f m apart)" % her.global_position.distance_to(lies[0]))
	say("saw_lying")
	var ended: Vector3 = await hear("walked")
	await wait(.5)
	check(her.global_position.distance_to(ended) < .05, "agrees where they walked to (%.3f m apart)" % her.global_position.distance_to(ended))

	her.global_position += Vector3(0, 0, -1.5)
	say("pushed")
	await hear("junk")

	# A moving target, shot at from the other computer.
	var strip := clear_strip()
	var to_me: Vector3 = strip[1] - strip[0]
	put(her, strip[0], atan2(-to_me.x, -to_me.z))
	put(me, strip[1], atan2(to_me.x, to_me.z))
	var hits := [0]
	var heals := [true]
	me.damaged.connect(func(_a: float, _f: Vector3) -> void:
		hits[0] += 1
		if heals[0]:
			me.state.health = 100.0)
	say("shoot")
	while not FileAccess.file_exists(shared.path_join("shot")):
		for k: Key in [KEY_A, KEY_D]:
			key(k, true)
			await wait(.45)
			key(k, false)
	var shots: int = await hear("shot")
	await wait(.5)
	check(hits[0] >= shots * .85, "%d of %d shots at a moving target hit" % [hits[0], shots])
	check(her.state.ammo == 30 - shots, "agrees on ammo (%d left)" % her.state.ammo)

	# A grenade.
	var thrown := [0, 0]
	m.grenade_thrown.connect(func(_g: Grenade) -> void: thrown[0] += 1)
	m.exploded.connect(func(_a: Vector3, _size: float) -> void: thrown[1] += 1)
	put(me, corner(1), 0)
	say("throw")
	await hear("threw")
	check(thrown == [1, 1], "sees their grenade fly and go off")

	# Smoke and flash. They choose smoke, pay for it as they throw it, and both have the same cloud.
	await hear("chose_smoke")
	put(her, corner(-1), PI)
	say("smoke")
	await hear("smoked")
	check(m.smokes.size() == 1 and her.state.specials == 0 and her.state.grenades == 1, "they throw smoke")
	say("cloud", [m.smokes[0].at, m.smokes[0].began, m.smokes[0].low, m.smokes[0].high] if m.smokes else [])
	await hear("saw_cloud")
	check(her.next_kit.get("throw", her.kit.get("throw")) == "frag" and her.next_kit.gear == {"face": "mask_skull"}, "and tell us what they wear")
	m.smokes.clear()
	m._flash(her.eye() + her.view_basis() * Vector3(0, 0, -3), me)
	check(her.state.blind > 3, "a flash blinds them (%.1f s)" % her.state.blind)
	say("flash")
	await hear("saw_flash")

	# A rocket each way: theirs brings down a helicopter, and then ours is seen by them.
	put(her, corner(-1), PI)
	put(me, corner(1), 0)
	me.state.rewards = [0, 0, 1, 0]
	m.use_reward(me, 2)
	var target := m.supports[-1]
	var flights := []
	m.rocket_ended.connect(func(r: Rocket, how: Rocket.End, _n: Vector3) -> void: flights.append([r.by, how]))
	var keep := func(_a: float, _f: Vector3) -> void: her.state.health = 100.0
	her.damaged.connect(keep)
	say("launcher")
	await hear("fitted")
	put(her, corner(-1), PI)
	await hear("launched", 45)
	check(flights == [[her, Rocket.End.BLAST]] and target not in m.supports, "their rocket hits the helicopter (%s)" % [flights])
	put(me, strip[0], atan2(-to_me.x, -to_me.z))
	put(her, corner(1), 0)
	me.next_sidearm = WeaponStats.from_table("rpg7")
	put(me, strip[0], atan2(-to_me.x, -to_me.z))
	say("yours")
	await hear("watching")
	m._add_rocket(Rocket.new(me, me.guns[1], 1, (to_me.normalized() + Vector3.DOWN * .08).normalized()), me.eye())
	await hear("saw_rocket")
	her.damaged.disconnect(keep)

	# Rewards for kills in a row, called in from the other computer.
	her.spawn(corner(-1), PI)
	m.spawned.emit(her)
	var calls := []
	m.support_called.connect(func(sup: Support) -> void: calls.append([sup.kind, sup.began, sup.at, sup.place(sup.began + 400)]))
	her.state.streak = 9
	her.state.rewards = [1, 1, 1, 1]
	say("earned")
	await hear("called")
	check(calls.size() == 2 and her.state.rewards == [0, 0, 1, 1], "they call in two rewards: %s" % [calls.map(func(c: Array) -> int: return c[0])])
	say("calls", calls)
	await hear("saw_calls")
	if not me.state.alive:
		put(me, corner(1), 0)
	heals[0] = false
	her.state.streak = 9
	m.apply_damage(me, her, 500, false)
	check(her.state.streak == 10 and her.state.rewards[3] == 2, "the tenth kill in a row earns the last reward (%s, %s, %s)" % [her.state.streak, her.state.rewards, her.state.alive])
	await hear("saw_fall", 40)
	check(her.state.rewards == [0, 0, 1, 0], "and the last one after the tenth kill")

	# They ride in the helicopter and fire at us; then we shoot it down.
	put(me, corner(1), 0)
	put(her, corner(-1), PI)
	var home := her.global_position
	var struck := [0]
	var rounds := [0]
	var heal := func(_a: float, _f: Vector3) -> void:
		struck[0] += 1
		me.state.health = 100.0
	me.damaged.connect(heal)
	m.support_fired.connect(func(sup: Support, _f: Vector3, _t: Vector3, _n: Vector3, _k: String) -> void: rounds[0] += int(sup.owner == her))
	say("ride")
	var theirs: Array = await hear("rode", 40)
	check(rounds[0] > 60 and absi(rounds[0] - theirs[0]) <= 2, "agrees on the rounds fired from the helicopter (%d and %d)" % [rounds[0], theirs[0]])
	check(struck[0] > 5, "and is hit by %d of them" % struck[0])
	me.damaged.disconnect(heal)
	m.put_down(her)
	say("put_down", home)
	await hear("on_ground")
	her.state.rewards = [0, 0, 1, 0]
	say("again")
	check(await until(func() -> bool: return her.ride() != null, 5), "they get into another one")
	await wait(2.5)
	m.hurt_support(her.ride(), 300, me)
	await wait(.5)
	m.hurt_support(her.ride(), 5000, me)
	check(not her.state.alive, "which goes down with them")
	await hear("fell")
	check(await until(func() -> bool: return her.state.on_foot(), 6), "and they come back")

	# Being shot, dying, coming back with a different gun.
	say("die")
	await hear("bought")
	await wait(.4)
	m.apply_damage(her, me, 40, false)
	await wait(.6)
	m.apply_damage(her, me, 500, true)
	await hear("back")
	check(her.weapon.id == "ak47" and her.state.alive, "they come back with the rifle they bought")

	# Losing them and getting them back.
	say("go")
	check(s.lobby.people[1].card.rank == 8 and Ranks.card_of(her).rank == 8, "they were promoted for the kill, and we see it")
	check(await until(func() -> bool: return her.state.is_bot), "a bot takes over when they leave")
	check(Ranks.card_of(her).is_empty() and not her.kit.has("card"), "without their rank")
	check(her.state.name == "Bea (bot)" and m.brains[her] is BotBrain, "and says so")
	await wait(1)
	say("return")
	check(await until(func() -> bool: return m.brains[her] is RemoteBrain), "they get their place back")
	await hear("returned")

	# The end.
	put(me, corner(1), 0)
	m.score[0] = 29
	m.apply_damage(her, me, 500, false)
	await wait(2.5)
	check(m.over and game.menu.visible, "the round ends")
	game.leave_round()
	check(game.menu.visible and s.in_lobby() and s.lobby.people.size() == 2, "back to the lobby together")
	await hear("in_lobby")

	# Capturing points against each other.
	Settings.mode = "points"
	game.menu.play_pressed.emit()
	m = game.current
	me = game.player
	her = m.soldiers[1]
	var b := m.points[1]
	check(m.points.size() == 3 and m.score_limit == Modes.limit("points"), "a round for three points")
	check(her.state.health == 125 and her.state.rewards == [0, 1, 0, 0] and me.state.health == 100, "they paid for armor and an airstrike")
	put(me, level_end(0), 0)
	put(her, foothold(b), 0)
	say("points")
	check(await until(func() -> bool: return b.team == 1, 12), "they take one")
	put(me, foothold(b, PI), 0)
	await wait(1.0)
	check(b.contested() and b.team == 1, "both on it, and nothing moves")
	say("both")
	await hear("saw_both")
	put(her, level_end(1), 0)
	check(await until(func() -> bool: return b.team == 0, 20), "the host takes it back")
	await hear("saw_taken")
	m.points[1].hold = 1.0
	m.score = [Modes.limit("points") - 1, 3]
	await wait(5.0)
	check(m.over and m.score[1] == 3, "holding it wins the round")
	await hear("saw_points_end")
	game.leave_round()

	# On one team, against bots.
	Settings.together = true
	Settings.enemies = 6
	Settings.teammates = 4
	game.menu.play_pressed.emit()
	m = game.current
	check(m.soldiers.size() == 12 and m.soldiers[1].state.team == 0, "a team of two people and four bots against six")
	say("coop")
	await hear("coop_done", 40)
	check(m.score[0] + m.score[1] > 0, "bots fight (%d to %d)" % m.score)
	s.leave()
	await hear("closed")


## On a level with cable cars: the joiner rides one, and shoots from it at the host, who stands still.
func host_ride(m: Match, me: Soldier, her: Soldier) -> void:
	var car := game.level.carriers[0]
	put(me, Vector3(-8, 6.05, -18), 0)
	put(her, car.decks[0] + Vector3.UP * .05, -PI / 2)
	me.damaged.connect(func(_a: float, _f: Vector3) -> void: me.state.health = 100.0)
	var hits := [0]
	me.damaged.connect(func(_a: float, _f: Vector3) -> void: hits[0] += 1)
	say("ride")
	var there: Array = await hear("riding", 70)
	check(her.state.rides == 1, "they ride in the car")
	var shots: int = await hear("shot", 30)
	await wait(.5)
	check(shots > 3 and hits[0] >= shots * .8, "%d of %d shots from the moving car hit" % [hits[0], shots])
	var stood: Vector3 = await hear("stood", 40)
	check(her.state.ride_at.distance_to(stood) < .05, "agrees where in it they stand (%.3f m apart)" % her.state.ride_at.distance_to(stood))
	check(there[0] == 1 and car.stop(m.now()) == 1, "at the upper stop")
	# Now they watch the host ride down, standing still in the other half of the car.
	put(me, car.at(m.now()) + Vector3(0, .05, -1.6), 0)
	say("both")
	await hear("rode", 60)


func join_ride(r: Replica, me: Soldier, ann: Soldier) -> void:
	var car := game.level.carriers[0]
	await hear("ride")
	check(await until(func() -> bool: return me.global_position.distance_to(car.decks[0]) < 1.0), "is put on the dock")
	await wait(1.0)  # being put somewhere is put right once or twice
	game.input.yaw = -PI / 2
	await until(func() -> bool: return car.stop(r.now()) == 0 and car.left(r.now()) > 3.0, 50)
	var before := r.corrections
	key(KEY_W, true)
	check(await until(func() -> bool: return me.state.rides == 1, 3), "walks into the car")
	await wait(.2)
	key(KEY_W, false)
	await until(func() -> bool: return car.stop(r.now()) < 0, 10)
	say("riding", [me.state.rides])
	await wait(3.0)
	tap(KEY_SPACE)
	await wait(4.0)
	aim_at = ann
	mouse(MOUSE_BUTTON_RIGHT, true)
	await wait(1.0)
	var shots := me.state.shots_fired
	for i in 8:
		mouse(MOUSE_BUTTON_LEFT, true)
		await wait(.05)
		mouse(MOUSE_BUTTON_LEFT, false)
		await wait(.3)
	mouse(MOUSE_BUTTON_RIGHT, false)
	aim_at = null
	say("shot", me.state.shots_fired - shots)
	await until(func() -> bool: return car.stop(r.now()) == 1, 20)
	await wait(.3)
	say("stood", me.state.ride_at)
	check(r.corrections - before <= 1, "put right %d times on the way (%d guesses right)" % [r.corrections - before, r.agreed])
	await hear("both")
	await wait(.5)
	var off := 0.0
	var began := ann.global_position - car.at(r.now())
	await until(func() -> bool: return car.stop(r.now()) < 0, 12)
	for i in 300:
		await get_tree().physics_frame
		off = maxf(off, (ann.global_position - car.at(r.now())).distance_to(began))
	check(r.corrections - before <= 1, "and is put right no more beside someone else")
	check(off < .06, "sees the host stand still in the moving car (%.3f m at most)" % off)
	say("rode")


func join(args: PackedStringArray) -> void:
	Settings.player_name = "Bea"
	Profile.rank_xp = Ranks.xp_at(8) - 10  # one kill from the next
	Profile.feats = {"wins": 30}
	Profile.shown = ["wins"]
	var s := game.session
	var code: Array = await hear("code")
	var to := Invite.decode(code[0])
	check(to.port == code[1] and to.key == code[2], "the code %s holds the address" % code[0])
	game.menu.show_together()
	check(await until(func() -> bool: return s.finder.games.size() > 0, 4), "finds the game on the network by itself")
	var address: String = args[2] if args.size() > 2 else to.address
	var port: int = int(args[3]) if args.size() > 2 else to.port
	var said := [""]
	s.ended.connect(func(why: String) -> void: said[0] = why)
	s.join(address, port, to.key + 1 & 0x7fff)
	check(await until(func() -> bool: return "earlier game" in said[0]), "a wrong key is refused")
	game.menu._join({"address": address, "port": port, "key": to.key}, "Ann")
	check(await until(func() -> bool: return game.current != null and game.player.life > 0, 15), "joins and the round starts")
	var r: Replica = game.current
	var me := game.player
	var ann := r.soldiers[0]
	check(game.level.id == Levels.known(OS.get_environment("LEVEL")), "on the level the host picked, not their own")
	check(me.state.team == 1 and ann.state.name == "Ann" and r.sides == ["us", "russia"], "on the other side")
	check(s.lobby.people[0].card.rank == 12 and Ranks.card_of(ann).rank == 12, "sees the host's rank")
	say("in_round")
	if game.level.carriers:
		await join_ride(r, me, ann)
		return

	await hear("walk")
	check(await until(func() -> bool: return me.global_position.distance_to(long_walk()) < .5), "is put where the host says")
	await wait(.5)
	if game.level.doors:
		check(game.level._last > 0.0 and absf(game.level._last - r.now()) < 3.0, "doors stand as the host's clock says (%.1f ticks off)" % (game.level._last - r.now()))
	var before := r.corrections
	var from := me.global_position
	var used := {}
	me.moved.connect(func(how: String) -> void: used[how] = true)
	key(KEY_W, true)
	await wait(.1)
	check(me.global_position.distance_to(from) > .1, "moves at once, without waiting for the host")
	await wait(.7)
	key(KEY_SHIFT, true)
	await wait(.8)
	tap(KEY_SPACE)
	key(KEY_D, true)
	await wait(.8)
	key(KEY_SHIFT, false)
	tap(KEY_C)
	await wait(.6)
	key(KEY_W, false)
	key(KEY_D, false)
	tap(KEY_C)
	tap(KEY_2)
	await wait(1.0)
	tap(KEY_1)
	await wait(1.0)
	# Slide, boost and climb, on the way back.
	game.input.yaw = PI
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	for i in 3:
		await wait(.5)
		tap(KEY_C)
		await wait(.2)
		key(KEY_SPACE, true)
		await wait(.6)
		key(KEY_SPACE, false)
		game.input.yaw += .9
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await wait(1.0)
	check("slide" in used and "thrust" in used, "used %s" % [used.keys()])
	# Lying down and crawling.
	tap(KEY_Z)
	await wait(1.0)
	key(KEY_W, true)
	await wait(.6)
	key(KEY_W, false)
	await wait(1.0)
	check((me.state.prone_amount > .99) != (me.wading() > 0.0), "lies down, unless in water")
	say("lying", [me.global_position, me.state.lie_yaw])
	await hear("saw_lying")
	tap(KEY_Z)
	await wait(1.0)
	check(me.state.prone_amount < .01, "gets up again")
	check(r.agreed > 100 and r.corrections - before <= 2, "the host agreed %d times and corrected %d" % [r.agreed, r.corrections - before])
	say("walked", me.global_position)
	await hear("pushed")
	await wait(.6)
	check(r.corrections > before and me.global_position.distance_to(r._news[-1].me[4][0]) < .03, "follows when the host moves them")
	# Nonsense must not hurt the host.
	for i in 300:
		var junk := Crypto.new().generate_random_bytes(randi_range(1, 200))
		if i % 3 == 0:
			junk = var_to_bytes([["hello", "loadout", "x", 7][randi() % 4], [[{}, 1], ["m4", {"attachments": {"a": 5}, "marks": 3}]], null].slice(0, randi_range(1, 3)))
		elif i % 3 == 1:
			junk[0] = r.round_id
			if junk.size() > 1:
				junk[1] = randi() % 9
			junk.resize(6 + junk[1 % junk.size()] % 9 * 21)
		s._host.send(randi() % 3, junk, 1)
	await wait(.5)
	check(s.active() and me.state.alive, "still connected after sending nonsense")
	say("junk")

	await hear("shoot")
	await until(func() -> bool: return absf(me.global_position.distance_to(ann.global_position) - 20) < 1.5)
	await wait(1.0)
	before = r.corrections
	var marks := [0, 0, 0]
	ann.flinched.connect(func() -> void: marks[2] += 1)
	r.hit_landed.connect(func(by: Soldier, _v: Soldier, _h: bool, _l: bool, _a: float) -> void: marks[0] += int(by == me))
	me.fired.connect(func(_f: Vector3, _h: Array) -> void: marks[1] += 1)
	aim_at = ann
	mouse(MOUSE_BUTTON_RIGHT, true)
	await wait(.6)
	for i in 8:
		mouse(MOUSE_BUTTON_LEFT, true)
		await wait(.12)
		mouse(MOUSE_BUTTON_LEFT, false)
		await wait(.2)
	mouse(MOUSE_BUTTON_RIGHT, false)
	aim_at = null
	await wait(.8)
	check(marks[0] >= marks[1] * .85, "%d hit markers for %d shots, %d corrections" % [marks[0], marks[1], r.corrections - before])
	check(marks[2] >= marks[0] * .8, "and they are seen to flinch %d times" % marks[2])
	say("shot", marks[1])

	await hear("throw")
	var seen := [0, 0]
	r.grenade_thrown.connect(func(_g: Grenade) -> void: seen[0] += 1)
	r.exploded.connect(func(_a: Vector3, _size: float) -> void: seen[1] += 1)
	game.input.yaw = PI
	game.input.pitch = .2
	key(KEY_G, true)
	await wait(.8)
	key(KEY_G, false)
	await wait(5.0)
	check(seen == [1, 1] and r.grenades.is_empty(), "own grenade flies and goes off once")
	check(me.state.grenades == 1, "one grenade left")
	say("threw")

	Profile.money = 12_200
	Profile.buy_gear("mask_skull")
	Profile.choose_throw("smoke")
	game._on_armory_closed()
	await wait(.5)
	Profile.money = 200
	say("chose_smoke")
	await hear("smoke")
	check(await until(func() -> bool: return me.state.specials == 1 and me.state.grenades == 1, 4), "carries smoke from the next spawn")
	check(me.kit.gear == {"face": "mask_skull"}, "and wears a mask")
	seen[0] = 0
	seen[1] = 0
	await wait(.5)
	before = r.corrections
	key(KEY_F, true)
	await wait(.6)
	key(KEY_F, false)
	check(await until(func() -> bool: return r.smokes.size() == 1, 6), "own smoke goes off")
	await wait(.5)
	check(seen == [1, 0] and r.grenades.is_empty() and Profile.money == 50, "once, and paid for once ($%d left)" % Profile.money)
	check(r.corrections == before, "with nothing to correct")
	say("smoked")
	var cloud: Array = await hear("cloud")
	check(cloud == [r.smokes[0].at, r.smokes[0].began, r.smokes[0].low, r.smokes[0].high], "and it is the same cloud")
	say("saw_cloud")
	await hear("flash")
	check(await until(func() -> bool: return me.state.blind > 2.0, 3), "is blinded by a flash")
	check(await until(func() -> bool: return me.state.blind == 0.0, 5), "and sees again")
	Profile.choose_throw("frag")
	say("saw_flash")

	await hear("launcher")
	Profile.money = 99999
	Profile.buy("rpg7")
	game._on_armory_closed()
	await wait(.5)
	say("fitted")
	check(await until(func() -> bool: return me.guns[1].id == "rpg7", 4), "carries a launcher from the next spawn")
	var launches := []
	var stops := []
	r.rocket_launched.connect(func(k: Rocket) -> void: launches.append(k.by))
	r.rocket_ended.connect(func(k: Rocket, how: Rocket.End, _n: Vector3) -> void: stops.append([k.by, how]))
	var fell := []
	r.support_ended.connect(func(_s: Support, by: Soldier) -> void: fell.append(by))
	tap(KEY_2)
	await wait(1.5)
	mouse(MOUSE_BUTTON_RIGHT, true)
	seen[1] = 0
	await until(func() -> bool: return r.supports.size() > 0)
	var heli := r.supports[0]
	var tries := 0
	while me.state.ammo == 1 and tries < 2400:
		var at := heli.place(r.now())
		for i in 3:
			at = heli.place(r.now() + at.distance_to(me.eye()) / 110.0 * 60)
		var to_it := at - me.eye()
		game.input.yaw = atan2(-to_it.x, -to_it.z)
		game.input.pitch = atan2(to_it.y, Vector2(to_it.x, to_it.z).length())
		mouse(MOUSE_BUTTON_LEFT, heli.age(r.now()) > Support.ARRIVE and to_it.length() < 65 and r.clear(me.eye(), at))
		tries += 1
		await get_tree().physics_frame
	mouse(MOUSE_BUTTON_LEFT, false)
	mouse(MOUSE_BUTTON_RIGHT, false)
	check(launches == [me], "their own rocket flies at once, and only once")
	check(await until(func() -> bool: return fell == [me], 4), "and brings down the helicopter")
	check(stops == [[me, Rocket.End.BLAST]] and r.rockets.is_empty() and seen[1] == 1, "with one blast (%s, %d)" % [stops, seen[1]])
	say("launched")
	await hear("yours")
	await wait(.5)
	launches.clear()
	stops.clear()
	seen[1] = 0
	say("watching")
	check(await until(func() -> bool: return stops.size() == 1 and seen[1] == 1, 5) and launches == [ann], "sees one fired by the other")
	tap(KEY_1)
	await wait(1.0)
	say("saw_rocket")

	await hear("earned")
	check(await until(func() -> bool: return me.state.rewards == [1, 1, 1, 1] and me.state.streak == 9), "is told what was earned")
	await wait(.5)
	seen[1] = 0
	var calls := []
	var ended := []
	var got := []
	r.support_called.connect(func(sup: Support) -> void: calls.append([sup.kind, sup.began, sup.at, sup.place(sup.began + 400)]))
	r.support_ended.connect(func(sup: Support, by: Soldier) -> void: ended.append([sup.kind, by]))
	r.reward_earned.connect(func(_s: Soldier, kind: int) -> void: got.append(kind))
	game.input.yaw = PI
	game.input.pitch = -.08
	tap(KEY_3)
	await wait(.3)
	key(KEY_4, true)
	await wait(.4)
	check(game.input.choosing_strike and game.input.strike_ok, "sees where the airstrike would land")
	key(KEY_4, false)
	await wait(1.0)
	check(me.state.rewards == [0, 0, 1, 1], "they are used up")
	say("called")
	var theirs: Array = await hear("calls")
	check(calls == theirs, "both have them at the same time and place")
	await wait(4.0)
	check(seen[1] == 6 and r.falling.is_empty(), "sees all six bombs go off (%d)" % seen[1])
	check(game.hud.get_children().any(func(n: Node) -> bool: return n is Minimap and n.pings.size() == 1), "has the enemy on the map")
	say("saw_calls")
	check(await until(func() -> bool: return got == [3] and me.state.rewards[3] == 2, 4), "hears of the reward for the tenth kill")
	seen[1] = 0
	tap(KEY_6)
	await wait(.3)
	tap(KEY_6)
	check(await until(func() -> bool: return seen[1] == 2 * int(Tuning.streaks().barrage_shells), 20), "sees every shell of two barrages (%d)" % seen[1])
	say("saw_fall")

	await hear("ride")
	await until(func() -> bool: return me.global_position.distance_to(corner(-1)) < 1.0)
	await wait(.5)
	var rounds := [0, 0]
	marks[0] = 0
	r.support_fired.connect(func(sup: Support, _f: Vector3, _t: Vector3, _n: Vector3, _k: String) -> void: rounds[0] += int(sup.owner == me))
	me.damaged.connect(func(_a: float, _f: Vector3) -> void: rounds[1] += 1)
	tap(KEY_5)
	check(await until(func() -> bool: return me.ride() != null, 3), "gets into the helicopter")
	await wait(.5)
	before = r.corrections
	aim_at = ann
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait(14.0)
	mouse(MOUSE_BUTTON_LEFT, false)
	aim_at = null
	await wait(1.0)
	check(me.ride() != null and me.eye().distance_to(me.ride().place(r.now())) < 4.0, "is carried round with it")
	check(r.corrections - before <= 3, "%d corrections while riding and firing" % (r.corrections - before))
	say("rode", [rounds[0]])
	var home: Vector3 = await hear("put_down")
	check(await until(func() -> bool: return me.state.on_foot() and me.global_position.distance_to(home) < 1.0, 3), "is put down where they got in")
	await wait(.3)
	check(absf(angle_difference(game.input.yaw, me.state.faced)) < .1 and absf(game.input.pitch) < .1 and me.weapon == me.guns[0], "looking the way they did, gun in hand")
	say("on_ground")
	await hear("again")
	await until(func() -> bool: return me.state.rewards[2] == 1)
	tap(KEY_5)
	check(await until(func() -> bool: return me.ride() != null, 3), "gets into another")
	var hurt := []
	r.support_hurt.connect(func(sup: Support) -> void: hurt.append(sup.health))
	check(await until(func() -> bool: return not me.state.alive, 6), "goes down with it")
	check(hurt.size() == 2 and hurt[0] == 700.0, "after seeing how badly it was hit: %s" % [hurt])
	check(await until(func() -> bool: return [Support.Kind.HELICOPTER, ann] in ended, 4), "sees by whom it was shot down")
	say("fell")
	check(await until(func() -> bool: return me.state.on_foot(), 6), "and comes back on the ground")

	await hear("die")
	Profile.money = 99999
	Profile.buy("ak47")
	game._on_armory_closed()
	await wait(.3)
	say("bought")
	check(await until(func() -> bool: return me.state.health < 70 and me.state.alive, 4), "is hurt")
	check(await until(func() -> bool: return not me.state.alive, 4), "dies")
	check(await until(func() -> bool: return me.state.alive, 6), "comes back")
	check(me.weapon.id == "ak47" and me.state.health == 100, "with the new rifle and full health")
	await wait(.6)
	check(not Soldier.differs([me.global_position], [r._news[-1].me[4][0]]), "standing where the host has them")
	say("back")

	await hear("go")
	s.leave()
	check(game.menu.visible and game.current == null, "leaving goes to the menu")
	await hear("return")
	game.menu._join({"address": address, "port": port, "key": to.key}, "Ann")
	check(await until(func() -> bool: return game.current != null and game.player.life > 0, 10), "comes back into the same round")
	r = game.current
	check(game.player.state.id == 1 and game.player.state.team == 1, "in the same place")
	await wait(.5)
	say("returned")
	var purse := Profile.money
	check(await until(func() -> bool: return r.over, 10), "sees the round end")
	check(Profile.money == purse + 250, "is paid for finishing")
	check(await until(func() -> bool: return game.current == null, 10) and game.menu._screen == game.menu.show_lobby, "goes back to the lobby")
	Profile.money = 5000
	Profile.buy_boost("armor")
	Profile.buy_boost("airstrike")
	game._on_armory_closed()
	await wait(.4)
	say("in_lobby")

	await hear("points")
	check(await until(func() -> bool: return game.current != null and game.current.points.size() == 3, 10), "is in a round for three points")
	r = game.current
	me = game.player
	check(await until(func() -> bool: return me.state.health == 125 and me.state.rewards == [0, 1, 0, 0], 4), "with the armor and the airstrike they paid for")
	check(Profile.boosts.is_empty(), "which are used up")
	check(s.lobby.mode == "points" and r.score_limit == Modes.limit("points"), "as the host chose")
	var turns := []
	r.point_changed.connect(func(p: ControlPoint, team: int, by: Array) -> void:
		turns.append([p.letter(), team, by.map(func(o: Soldier) -> int: return o.state.id)]))
	purse = Profile.money
	check(await until(func() -> bool: return r.points[1].share(1) > .4 and r.points[1].here == [0, 1], 12), "sees it being taken")
	check(await until(func() -> bool: return turns == [["B", 1, [1]]], 12), "hears that it is theirs: %s" % [turns])
	check(Profile.money == purse + int(Armory.table().shop.earn.objective), "is paid for it")
	await hear("both")
	check(await until(func() -> bool: return r.points[1].contested(), 3), "sees that both are on it")
	say("saw_both")
	check(await until(func() -> bool: return turns.size() == 3, 20) and turns[1].slice(0, 2) == ["B", -1] and turns[2] == ["B", 0, [0]], "sees it lost and taken: %s" % [turns])
	check(await until(func() -> bool: return r.points[1].team == 0, 2), "and the map agrees")
	say("saw_taken")
	check(await until(func() -> bool: return r.over, 12) and r.score[0] >= r.score_limit, "sees the round won on points: %s" % [r.score])
	say("saw_points_end")
	await until(func() -> bool: return game.current == null, 10)

	await hear("coop")
	check(await until(func() -> bool: return game.current != null and game.player.life > 0, 10), "plays on the same team")
	r = game.current
	check(r.soldiers.size() == 12 and game.player.state.team == 0, "with bots")
	await wait(1.0)
	before = r.corrections
	var jumps := [0]
	var was := {}
	for i in 900:
		await get_tree().physics_frame
		if i % 60 == 0:
			key(KEY_W, i % 180 != 0)
			game.input.yaw += .8
		for o in r.soldiers:
			var p := o.global_position
			if o != game.player and o.state.alive and was.has(o) and p.distance_to(was[o]) > .35 and p.distance_to(was[o]) < 3:
				jumps[0] += 1
			was[o] = p
	key(KEY_W, false)
	check(jumps[0] == 0, "everyone moves smoothly (%d jumps)" % jumps[0])
	check(r.corrections - before < 30, "%d corrections in 15 s" % (r.corrections - before))
	say("coop_done")
	check(await until(func() -> bool: return "closed" in said[0], 10) and game.current == null, "is told when the host closes the game")
	say("closed")
