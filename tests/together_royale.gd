extends "res://tests/together.gd"
## Two people in one squad in Closing Ground, from the flight to the last squad.
## Run: SCENE=together_royale python3 tests/together.py [delay] [jitter] [loss] [godot]

var m: Match  ## host


## Host: puts someone in a place on the ground.
func place(s: Soldier, at: Vector3, yaw := 0.0) -> void:
	s.spawn(at, yaw)
	m.spawned.emit(s)


## Host: until they are dead, not only wounded.
func put_down(v: Soldier, by: Soldier) -> void:
	m.apply_damage(v, by, 999, false)
	if v.state.wounded:
		m.royale.downs[v].tick -= Royale.GRACE
		m.apply_damage(v, by, 999, false)


func host() -> void:
	Settings.player_name = "Ann"
	Settings.together = true
	Settings.mode = "kills"
	Settings.side = "us"
	Settings.level = "island"
	game.menu.show_together()
	await wait(.2)
	check(game.session.host() == "", "opens a game")
	game.menu.show_lobby()
	var s := game.session
	FileAccess.open(shared.path_join("port"), FileAccess.WRITE).store_string("%d\n" % s._port)
	say("code", [s.code, s._port, s._key])
	check(await until(func() -> bool: return s.lobby.people.size() == 2, 30), "someone joins")
	game.menu.play_pressed.emit()
	await hear("in_round", 60)
	m = game.current
	var r := m.royale
	var me := game.player
	var her := m.soldiers[1]
	check(m.soldiers.size() == 24 and her.state.team == 0 and me.state.team == 0 and m.soldiers[2].state.is_bot, "two people and a bot in the first squad")
	for o in m.soldiers:
		if o.state.team != 0:
			m.brains.erase(o)
	var size := Wire.pack_match(s._round, m, her, 0).size()
	check(size < 1800, "the state of 24 soldiers takes %d bytes" % size)
	say("cars", r.cars.map(func(c: Car) -> Vector3: return c.at))
	say("loot", [r.loot.size(), r.loot.values().slice(0, 40).map(func(l: Royale.Loot) -> Array: return l.pack())])
	say("areas", r.areas)

	# They jump and come down.
	await hear("down", 60)
	await wait(.5)
	var there: Vector3 = await hear("down")
	check(her.global_position.distance_to(there) < .1, "agrees where they came down (%.2f m apart)" % her.global_position.distance_to(there))
	me.spawn(there + Vector3(4, .5, 0), 0)
	m.spawned.emit(me)

	# A gun on the ground.
	m.brains.erase(m.soldiers[2])
	var gun: Royale.Loot
	for l: Royale.Loot in r.loot.values():
		if l.kind == "gun" and l.gun in ["m4", "ak47", "mp5", "famas", "m249"] and l.at.y < game.level.floor_at(l.at) + 1.0:
			gun = l
			break
	place(her, gun.at + Vector3(0, .1, 0), 0)
	say("gun", [gun.id, gun.gun])
	await hear("took")
	check(her.weapon.id == gun.gun and not r.loot.has(gun.id) and her.state.ammo > 0, "they pick up the %s" % gun.gun)
	var foe := m.soldiers[5]
	foe.hold(0, WeaponStats.from_table("m4"), 30, 60)
	place(foe, her.global_position + Vector3(0, .1, 0), 0)
	her.state.reserve = her.weapon.reserve  # or they would pick up the ammo at once
	var count := r.loot.size()
	put_down(foe, her)
	await wait(.6)
	say("left", [r.loot.size(), r.loot.size() - count])
	await hear("saw_left")

	# What each points out to the other, how each is, and plates.
	var told := []
	r.marked.connect(func(k: Royale.Mark) -> void: told.append(k))
	m.apply_damage(me, foe, 37, false)
	say("hurt", ceili(me.state.health))
	var open := Vector3(-60, game.level.floor_at(Vector3(-60, 0, 26)) + .05, 26)
	place(her, open, 0)
	place(foe, Vector3(-60, game.level.floor_at(Vector3(-60, 0, 12)) + .05, 12), 0)
	await wait(.3)
	her.state.armor = 0.0
	her.state.plates = 1
	say("point", foe.state.id)
	check(await until(func() -> bool: return not told.is_empty(), 6) and told[0].by == her and told[0].kind == "enemy" and told[0].at.distance_to(foe.heart(.6)) < .6, "they point out an enemy")
	r._mark_wait.clear()
	me.state.pitch = -.6
	r.mark(me)
	var theirs := Royale.Mark.new()
	theirs.by = m.soldiers[5]
	theirs.at = her.global_position
	theirs.ends = m.tick + 300
	r.point_out(theirs)
	await hear("saw_marks")
	check(await until(func() -> bool: return her.state.armor == 50.0, 5) and her.state.plates == 0, "their spare plate goes on")
	say("plated")
	await hear("saw_plate")
	place(foe, Vector3(-120, game.level.floor_at(Vector3(-120, 0, 60)) + .05, 60), 0)  # out of the way of the car

	# The host lies wounded and they help; then the other way round.
	place(me, her.global_position + Vector3(1.2, .1, 0), 0)
	m.apply_damage(me, foe, 500, false)
	check(me.state.wounded, "the host is wounded")
	say("host_down")
	check(await until(func() -> bool: return not me.state.wounded, 12) and me.state.alive and me.state.health <= 31.0, "they help the host up")
	await hear("host_up")
	her.state.armor = 0.0
	m.apply_damage(her, foe, 500, false)
	say("you_down")
	await hear("am_down")
	var h0 := her.state.health
	await wait(1.0)
	check(her.state.health < h0, "they bleed")
	place(me, her.global_position + Vector3(0, .1, 1.0), 0)
	key(KEY_F, true)
	await until(func() -> bool: return not her.state.wounded, 8)
	key(KEY_F, false)
	check(not her.state.wounded, "and are helped up")
	say("you_up")
	await hear("am_up")
	her.state.health = 100.0
	me.state.health = 100.0

	# A car: they drive, we ride.
	var c: Car = r.cars[0]
	place(her, c.place() * Vector3(-2, .3, 0), 0)
	say("car", c.id)
	check(await until(func() -> bool: return c.driver() == her), "they get into a car")
	place(me, c.place() * Vector3(2, .3, 0), 0)
	await wait(.3)
	r.use(me)
	check(me.state.move == PlayerState.Move.SEAT, "and we beside them")
	var from := c.place().origin
	say("drive")
	var end: Vector3 = await hear("drove")
	await wait(.6)
	check(c.place().origin.distance_to(from) > 15 and her.global_position.distance_to(end) < .15, "they drive %.0f m, and both agree where to (%.2f m apart)" % [c.place().origin.distance_to(from), her.global_position.distance_to(end)])
	r.use(me)
	say("out")
	check(await until(func() -> bool: return her.state.move == PlayerState.Move.NORMAL), "and get out")
	say("car_at", c.at)
	await hear("saw_car")

	# They drive into someone, and then into a crate.
	var hits := []
	m.impact.connect(func(h: Impact) -> void: hits.append(h))
	var back := Vector3(-60, 0, 26)
	back.y = game.level.floor_at(back) + .05
	c.at = back
	c.yaw = 0.0
	c.settle()
	m.car_moved.emit(c)
	place(her, c.place() * Vector3(-2, .3, 0), 0)
	var victim := m.soldiers[8]
	for o: Soldier in r.squad(victim.state.team):
		if o != victim:
			o.state.alive = false  # or they would only be wounded
	place(victim, Vector3(-60, game.level.floor_at(Vector3(-60, 0, -6)) + .05, -6), 0)
	place(me, Vector3(-80, game.level.floor_at(Vector3(-80, 0, 20)) + .05, 20), 0)
	say("run_over", [c.id, victim.state.id])
	check(await until(func() -> bool: return not victim.state.alive, 12), "they run someone over")
	var ram: Array = hits.filter(func(h: Impact) -> bool: return h.victim == victim.state.id)
	await wait(1.0)
	say("rammed", [ram[0].into if ram else 0.0, c.health, c.zones])
	await hear("saw_ram")
	place(her, her.global_position + Vector3(3, .3, 0), 0)

	# Outside the area, and then the end.
	m.tick = r.areas[0][1] - 60
	var far := Vector3.ZERO
	for i in 40:
		var p: Vector3 = r.areas[0][3] + Vector3.FORWARD.rotated(Vector3.UP, i * .16) * (r.areas[0][5] + 30.0)
		if game.level.inland(p) > 10.0:
			far = Vector3(p.x, game.level.floor_at(p) + .1, p.z)
			break
	place(her, far, 0)
	say("outside", far)
	await hear("hurt_by_area", 15)
	check(her.state.health < 100, "the area hurts them (%.0f left)" % her.state.health)
	put_down(her, foe)
	await hear("watches")
	# Their tag, a radio, and back they come.
	await wait(.3)
	var tags := r.loot.values().filter(func(l: Royale.Loot) -> bool: return l.kind == "tag" and l.ammo == 1)
	check(tags.size() == 1, "they left a tag")
	place(me, tags[0].at + Vector3(0, .1, 0), 0)
	check(await until(func() -> bool: return r.tags.get(1) == me, 3), "we take it")
	var calls := []
	r.called.connect(func(c: Royale.Call) -> void: calls.append(c))
	place(me, r.radios[0].at + Vector3(0, .1, 1.2), 0)
	await wait(.3)
	me.state.health = 100.0
	key(KEY_F, true)
	check(await until(func() -> bool: return not calls.is_empty(), 9), "and call from the %s" % r.radios[0].place)
	key(KEY_F, false)
	me.state.health = 100.0
	place(me, calls[0].over + Vector3(6, .5, 0), 0)
	say("called", [calls[0].radio.id, calls[0].tick, calls[0].over])
	check(await until(func() -> bool: return her.state.alive and her.state.flying(), 24), "they jump again")
	var fell_to: Vector3 = await hear("back_down", 40)
	check(her.global_position.distance_to(fell_to) < .2, "and both agree where they came down (%.2f m apart)" % her.global_position.distance_to(fell_to))
	me.state.health = 100.0
	# What else the radios do.
	var all_three := []
	for kind: String in ["sweep", "supply", "lamp"]:
		r._call(r.radios.filter(func(o: Royale.Radio) -> bool: return o.kind == kind)[0], me)
		all_three.append([r.on_air[-1].radio.id, r.on_air[-1].tick, r.on_air[-1].over])
	say("powers", [all_three, r.foreseen(0, m.tick)])
	check(await until(func() -> bool: return r.on_air[-2].out == 1, 40), "the supplies are down")
	var lie := r.near(r.on_air[-2].over, 4.0).map(func(l: Royale.Loot) -> Array: return [l.id, l.kind, l.gun])
	lie.sort()
	say("supplies", lie)
	await hear("saw_powers", 20)
	put_down(her, foe)
	for o in m.soldiers:
		if o.state.team != 0 and o.state.alive:
			o.spawn(me.global_position + Vector3(0, 1, 0), 0)  # nobody told them to jump
			m.apply_damage(o, me, 500, false)
	check(m.over and r.places.get(0) == 1, "the last squad wins")
	await hear("done")


func join(args: PackedStringArray) -> void:
	Settings.player_name = "Bea"
	var s := game.session
	var code: Array = await hear("code", 60)
	var to := Invite.decode(code[0])
	game.menu.show_together()
	game.menu._join({"address": args[2], "port": int(args[3]), "key": to.key}, "Ann")
	check(await until(func() -> bool: return game.current != null and game.player.life > 0, 40), "joins and the round starts")
	var r: Replica = game.current
	var ro := r.royale
	var me := game.player
	check(ro != null and game.level.id == "island" and me.state.team == 0 and me.state.move == PlayerState.Move.RIDE, "in a helicopter over the island")
	say("in_round")
	var cars: Array = await hear("cars")
	var loot: Array = await hear("loot")
	check(cars == ro.cars.map(func(c: Car) -> Vector3: return c.at), "the same %d cars" % cars.size())
	check(loot[0] == ro.loot.size() and loot[1] == ro.loot.values().slice(0, 40).map(func(l: Royale.Loot) -> Array: return l.pack()), "the same %d things lying about" % loot[0])
	check(await hear("areas") == ro.areas, "and the same areas")

	var how := []
	me.moved.connect(func(what: String) -> void: how.append(what))
	check(await until(func() -> bool: return ro.may_jump(r.now()), 30), "over land")
	await wait(3.0)
	var before := r.corrections
	tap(KEY_SPACE)
	key(KEY_W, true)
	await wait(2.0)
	tap(KEY_SPACE)
	check(await until(func() -> bool: return me.state.move == PlayerState.Move.CHUTE, 3), "jumps and opens the parachute %s" % [how])
	game.input.yaw += 1.0
	check(await until(func() -> bool: return not me.state.flying(), 45), "lands")
	key(KEY_W, false)
	check(r.corrections - before <= 2, "the host corrected %d times on the way down" % (r.corrections - before))
	await wait(.8)
	say("down", me.global_position)

	var gun: Array = await hear("gun")
	var l: Royale.Loot = ro.loot[gun[0]]
	await until(func() -> bool: return me.global_position.distance_to(l.at) < 1.0)
	await wait(.4)
	game.input.pitch = -1.2
	await wait(.2)
	check(ro.in_reach(me) == l, "sees the %s at their feet" % gun[1])
	tap(KEY_F)
	check(await until(func() -> bool: return me.weapon.id == gun[1], 3), "and has it in hand")
	check(not ro.loot.has(gun[0]) and me.state.ammo > 0, "with %d rounds" % me.state.ammo)
	await wait(1.0)
	var had := me.state.ammo
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait(.4)
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait(.4)
	check(me.state.ammo < had, "it fires (%d to %d)" % [had, me.state.ammo])
	say("took")
	var left: Array = await hear("left")
	check(await until(func() -> bool: return ro.loot.size() == left[0], 3) and left[1] >= 2, "what a dead enemy carried lies there: %d things" % left[1])
	say("saw_left")

	var host: Soldier = r.soldiers[0]
	var hurt: int = await hear("hurt")
	check(await until(func() -> bool: return host.state.health <= hurt and host.state.health > 0, 2), "sees how badly hurt the host is (%.0f)" % host.state.health)
	var foe: int = await hear("point")
	await wait(.6)
	var line := r.soldiers[foe].heart(.6) - me.eye()
	game.input.yaw = atan2(-line.x, -line.z)
	game.input.pitch = atan2(line.y, Vector2(line.x, line.z).length())
	await wait(.2)
	tap(KEY_H)
	check(await until(func() -> bool: return ro.marks_of(0).size() == 2, 6), "sees their own mark and the host's")
	check(ro.marks_of(0).any(func(k: Royale.Mark) -> bool: return k.by == me and k.kind == "enemy"), "theirs is the enemy")
	await wait(.5)
	check(ro.marks_of(1).is_empty(), "and nothing of what another squad points out")
	for bad: Array in [["mark", 99, "place", Vector3.ZERO, 0, 9], ["mark", 1, "tank", Vector3.ZERO, 0, 9], ["mark", 1, "place", Vector3.INF, 0, 9], ["mark", 1, "place"]]:
		check(not s._valid_event(bad), "a damaged mark is dropped")
	say("saw_marks")
	await hear("plated")
	check(await until(func() -> bool: return me.state.armor == 50.0 and me.state.plates == 0, 3), "has the plate on")
	say("saw_plate")

	await hear("host_down", 20)
	check(await until(func() -> bool: return host.state.wounded and host.lying(), 3), "sees the host lie wounded")
	key(KEY_F, true)
	check(await until(func() -> bool: return me.state.action == PlayerState.Act.TEND, 2), "kneels to help")
	check(await until(func() -> bool: return not host.state.wounded, 8), "and sees them up")
	key(KEY_F, false)
	say("host_up")
	await hear("you_down", 20)
	check(await until(func() -> bool: return me.state.wounded and me.lying(), 3) and me.state.alive, "lies wounded")
	var shots := me.state.shots_fired
	var lay := me.global_position
	key(KEY_W, true)
	game.input._down[KeyBindings.LEFT] = true
	await wait(.8)
	key(KEY_W, false)
	game.input._down.erase(KeyBindings.LEFT)
	await wait(.3)
	check(me.state.shots_fired == shots and me.global_position.distance_to(lay) > .1, "crawls, and cannot shoot")
	say("am_down")
	await hear("you_up", 20)
	check(await until(func() -> bool: return not me.state.wounded, 3), "is helped up")
	say("am_up")

	var c: Car = ro.cars[await hear("car")]
	await until(func() -> bool: return me.global_position.distance_to(c.at) < 3.0)
	await wait(.5)
	game.input.pitch = 0.0
	tap(KEY_F)
	check(await until(func() -> bool: return me.state.move == PlayerState.Move.DRIVE, 3), "gets into the car")
	await hear("drive")
	await wait(.5)
	before = r.corrections
	key(KEY_W, true)
	await wait(2.5)
	key(KEY_A, true)
	await wait(.6)
	key(KEY_A, false)
	await wait(1.0)
	key(KEY_W, false)
	key(KEY_SPACE, true)
	await wait(2.0)
	key(KEY_SPACE, false)
	check(r.corrections - before <= 3, "the host corrected %d times while driving" % (r.corrections - before))
	check(c.riders().size() == 2, "with the host beside them")
	say("drove", me.global_position)
	await hear("out")
	tap(KEY_F)
	var at: Vector3 = await hear("car_at")
	await wait(.5)
	check(me.state.move == PlayerState.Move.NORMAL and c.at.distance_to(at) < .2, "gets out, and the car stays (%.2f m apart)" % c.at.distance_to(at))
	say("saw_car")

	var road: Array = await hear("run_over")
	var seen := []
	r.impact.connect(func(h: Impact) -> void: seen.append([h.victim, h.into]))
	var fell := []
	r.killed.connect(func(v: Soldier, k: Soldier, _h: bool, why: String) -> void: fell.append([v.state.id, k, why, Ragdoll.blow(v, k, false, why)[1]]))
	c = ro.cars[road[0]]
	await until(func() -> bool: return me.global_position.distance_to(c.at) < 3.0)
	await wait(.5)
	tap(KEY_F)
	check(await until(func() -> bool: return me.state.move == PlayerState.Move.DRIVE, 3), "gets in again")
	before = r.corrections
	key(KEY_W, true)
	check(await until(func() -> bool: return not fell.is_empty(), 10), "hears of the death")
	key(KEY_W, false)
	key(KEY_SPACE, true)
	var ram: Array = await hear("rammed")
	key(KEY_SPACE, false)
	check(fell[0] == [road[1], me, "car", "car"], "by their own car, and the body goes with it: %s" % [fell[0].slice(2)])
	check(seen.any(func(h: Array) -> bool: return h[0] == road[1] and absf(h[1] - ram[0]) < .01), "and sees the same blow, %.1f m/s" % ram[0])
	check(absf(c.health - ram[1]) < .01 and c.zones == ram[2], "the car is as damaged here as there: %.0f left, %s" % [c.health, c.zones])
	check(r.corrections - before <= 4, "the host corrected %d times" % (r.corrections - before))
	say("saw_ram")

	await hear("outside")
	check(await until(func() -> bool: return me.state.health < 99.0 and me.state.alive, 12), "hurt outside the area")
	check(ro.safe_by(me.global_position, r.now()) < 0, "which this computer knows too")
	say("hurt_by_area")
	check(await until(func() -> bool: return not me.state.alive, 5), "dies")
	await wait(3.5)
	check(game.view.watched != null and game.view.watched.state.team == 0 and game.view.watched != me, "and watches someone of the squad")
	var told := []
	ro.called.connect(func(c: Royale.Call) -> void: told.append(c))
	say("watches")
	check(await until(func() -> bool: return ro.tags.get(1) == r.soldiers[0], 6), "hears that the host has their tag")
	var call: Array = await hear("called", 20)
	await until(func() -> bool: return not told.is_empty(), 2)
	check(told.size() == 1 and told[0].radio.id == call[0] and told[0].tick == call[1] and told[0].over == call[2] and ro.coming.has(1), "hears the call, and is waited for")
	check(await until(func() -> bool: return me.state.alive, 24) and me.state.flying(), "is in the air again")
	before = r.corrections
	check(me.weapon.unarmed() and game.view.watched == null, "with empty hands, looking out of their own eyes")
	check(await until(func() -> bool: return me.state.on_floor and not me.state.flying(), 40), "and lands")
	check(r.corrections - before <= 4, "the host corrected %d times on the way" % (r.corrections - before))
	await wait(.5)
	say("back_down", me.global_position)
	var powers: Array = await hear("powers", 20)
	await until(func() -> bool: return told.size() == 4, 3)
	check(told.slice(1).map(func(c: Royale.Call) -> Array: return [c.radio.id, c.tick, c.over]) == powers[0], "hears of the radar, the supplies and the lamp")
	check(ro.foreseen(0, r.tick) == powers[1] and not powers[1].is_empty(), "sees the same area after the next")
	check(ro.sweeping(0, r.tick) != Vector3.INF, "has the radar too")
	var lie: Array = await hear("supplies", 45)
	var mine := func() -> Array:
		var there := ro.near(told[2].over, 4.0).map(func(l: Royale.Loot) -> Array: return [l.id, l.kind, l.gun])
		there.sort()
		return there
	check(await until(func() -> bool: return mine.call() == lie, 3) and lie.size() >= 7, "finds the same %d things where they came down" % lie.size())
	say("saw_powers")
	check(await until(func() -> bool: return not me.state.alive, 8), "dies for good")
	await wait(3.5)
	check(await until(func() -> bool: return r.over, 10) and ro.places.get(0) == 1, "and still wins with them")
	await wait(2.5)
	say("done")
