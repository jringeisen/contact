extends "res://tests/together.gd"
## Two people in one operation: tools and specialties of the one who joins, the resupply stop, leaving
## and coming back, and a host who goes away.
## Run: SCENE=together_operation python3 tests/together.py [delay] [jitter] [loss] [godot]
## With PICTURES=<folder> and a screen, it takes pictures of both.


func button(starts: String) -> Button:
	for b: Button in game.menu._box.find_children("*", "Button", true, false):
		if (b.text.begins_with(starts) or b.name == starts) and not b.disabled and not b.is_queued_for_deletion():
			return b
	return null


func press(starts: String) -> void:
	await until(func() -> bool: return button(starts) != null, 6)
	var b := button(starts)
	check(b != null, "there is a button \"%s\"" % starts)
	if b:
		b.pressed.emit()
	await wait(.1)


func says(words: String) -> bool:
	return game.menu._box.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return words in l.text)


func picture(named: String) -> void:
	var folder := OS.get_environment("PICTURES")
	if folder:
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(folder.path_join("%s_%s.jpg" % [role, named]), .9)
		RenderingServer.render_loop_enabled = false


func calm(m: Match) -> void:
	for s in m.soldiers:
		if s.state.is_bot:
			m.brains.erase(s)
			s.state.armor = 0.0


func in_round() -> bool:
	return game.current != null and not game.current.over and game.player.life > 0


func host() -> void:
	RenderingServer.render_loop_enabled = OS.get_environment("PICTURES").is_empty()
	Settings.player_name = "Ann"
	Settings.together = true
	Settings.mode = "kills"
	Settings.side = "us"
	Settings.level = "crash"
	game.menu.show_together()
	await wait(.2)
	check(game.session.host() == "", "opens a game")
	game.menu.show_lobby()
	var s := game.session
	FileAccess.open(shared.path_join("port"), FileAccess.WRITE).store_string("%d\n" % s._port)
	say("code", [s.code, s._port, s._key])
	check(await until(func() -> bool: return s.lobby.people.size() == 2, 30), "someone joins")
	await picture("lobby")
	await press("Play an operation")
	await press("cold_iron")
	await hear("in_round", 60)
	var m := game.current
	calm(m)
	var me := game.player
	var her := m.soldiers[1]
	check(m.soldiers.size() == 12 and her.state.team == 0 and not her.state.is_bot and m.soldiers.filter(func(o: Soldier) -> bool: return o.state.team == 0).size() == 6, "six against six, both on one side")
	check(her.kit.get("specialties") == ["sapper"] and her.kit.get("tools") == [] and her.state.devices == {"sapper": 2}, "they bring their specialty")
	put(her, long_walk(), 0)
	put(me, corner(1), 0)
	say("lay")
	await hear("laid")
	check(m.devices.mines.size() == 1 and m.devices.mines[0].by == her and her.state.devices == {"sapper": 1}, "they lay a mine")
	var foe := m.soldiers[7]
	await wait(1.2)
	put(foe, m.devices.mines[0].at + Vector3.UP * .05, 0)
	check(await until(func() -> bool: return her.state.kills == 1, 3), "an enemy treads on it")
	m.devices.mark(m.soldiers[8], me)
	await hear("saw_mark")
	await wait(.3)
	m.over = true
	m.finished.emit(0)
	check(Profile.operation.supply == 60 and Profile.operation.held == 1, "the host's own Supply counts only their own part")
	await press("Go to resupply")
	check(says("Still choosing: Bea"), "the host sees who is not ready")
	say("stop")
	await hear("bought", 40)
	check(await until(func() -> bool: return says("Everyone is ready"), 5), "and when they are")
	var person: Dictionary = s._known()[0]
	check(person.brought.tools == ["plates", "trade", "second"] and person.brought.specialties == ["sapper", "decoy"], "their tools have come over (%s)" % person.brought)
	await picture("stop")
	await press("safe")
	await hear("in_round_2", 60)
	m = game.current
	me = game.player
	calm(m)
	her = m.soldiers[1]
	check(her.state.plates == 2 and her.state.devices == {"sapper": 2, "decoy": 1}, "they have them in the next round")
	put(her, long_walk(), 0)
	put(me, corner(1), 0)
	say("fit")
	await hear("fitted")
	check(her.state.armor == 50.0 and her.state.plates == 1, "they fit a plate (%s, %s)" % [her.state.armor, her.state.plates])
	her.state.rewards = [2, 0, 0, 0]
	say("trade")
	await hear("traded")
	check(her.state.rewards == [0, 1, 0, 0], "they trade two rewards for a better one")
	await hear("thrown")
	check(m.devices.decoys.size() == 1 and her.state.devices.decoy == 0, "they throw a decoy")
	m.devices.put_beacon(m.level.spawns[0][0].origin, Vector3.UP, me)
	await hear("saw_beacon")
	m.soldiers[8].spawn(m.devices.beacons[0].at + Vector3(0, .05, 1), 0)
	check(await until(func() -> bool: return m.devices.beacons.is_empty(), 3), "an enemy breaks the beacon")
	m.soldiers[8].spawn(m.level.spawns[1][0].origin, 0)
	await hear("saw_broken")
	foe = m.soldiers[7]
	put(foe, long_walk() + Vector3(0, 0, -8), 0)
	m.apply_damage(foe, her, 500, false)
	await hear("saw_plate")
	put(her, m.plates[0][0] + Vector3.UP * .05, 0)
	her.state.plates = 1  # a new life has both again
	check(await until(func() -> bool: return m.plates.is_empty() and her.state.plates == 2, 3), "they pick up a plate")
	await hear("saw_taken")
	say("go")
	check(await until(func() -> bool: return her.state.is_bot, 10), "they leave")
	check(not her.kit.has("tools"), "and the bot does not keep their tools")
	say("return")
	await hear("back_again", 40)
	check(her.kit.get("tools") == ["plates", "trade", "second"], "they are back with them")
	m.over = true
	m.finished.emit(1)
	await press("Go to resupply")
	await hear("second_stop", 30)
	s.leave()
	await wait(.3)


func join(_args: PackedStringArray) -> void:
	RenderingServer.render_loop_enabled = OS.get_environment("PICTURES").is_empty()
	Settings.player_name = "Bea"
	Profile.specialties = ["sapper", "decoy"]
	Profile.specialty = "sapper"
	Profile.seasoned = true
	var to: Array = await hear("code")
	var address := OS.get_cmdline_user_args()[2]
	var port := int(OS.get_cmdline_user_args()[3])
	game.menu.show_together()
	game.menu._join({"address": address, "port": port, "key": to[2]}, "Ann")
	check(await until(func() -> bool: return game.session.in_lobby(), 15), "gets into the lobby")
	await picture("lobby")
	check(await until(in_round, 60), "the round begins")
	await wait(1.0)
	var r := game.current as Replica
	check(game.level.id == "kestrel" and game.operation == Profile.joined and game.operation.stage == "round_1" and game.operation.id == "cold_iron", "it is a round of the host's operation")
	say("in_round")
	await hear("lay")
	await wait(.4)
	tap_long(KEY_B)
	await wait(1.6)
	check(r.devices.mines.size() == 1 and game.player.state.devices == {"sapper": 1}, "lays a mine and sees it")
	say("laid")
	check(await until(func() -> bool: return r.devices.mines.is_empty() and game._did.kills == 1, 8), "it goes off and the kill is theirs")
	check(await until(func() -> bool: return r.devices.marked(r.soldiers[8], 0), 5), "sees whom the host has marked")
	say("saw_mark")
	await hear("stop", 30)
	await press("Go to resupply")
	var o := game.operation
	check(o.stage == "resupply_1" and o.supply == 70 and o.held == 1, "has Supply of their own (%s, %d, %d)" % [o.stage, o.supply, o.held])
	check(button("safe") == null and says("Ann hosts"), "the host chooses the road")
	o.supply = 450
	game.menu.refresh()
	for id: String in ["plates", "trade", "second"]:
		await press(id)
	await press("second_decoy")
	check(o.supply == 0 and o.along() == ["sapper", "decoy"], "buys tools of their own")
	await picture("stop")
	await press("ready")
	say("bought")
	check(await until(func() -> bool: return in_round() and game.operation.stage == "round_2", 60), "goes along to the next round")
	await wait(1.0)
	r = game.current
	check(game.level.id == "highline" and game.player.state.plates == 2, "with the plates")
	say("in_round_2")
	await hear("fit")
	await wait(.4)
	var before := r.corrections
	tap_long(KEY_T)
	await wait(1.6)
	check(game.player.state.armor == 50.0 and game.player.state.plates == 1, "T fits one")
	say("fitted")
	await hear("trade")
	await wait(.4)
	tap_long(KEY_7)
	await wait(.5)
	check(game.player.state.rewards == [0, 1, 0, 0], "7 trades up")
	say("traded")
	tap_long(KEY_Y)
	check(await until(func() -> bool: return r.devices.decoys.size() == 1, 6), "the decoy goes off here too")
	check(r.corrections - before <= 1, "%d corrections meanwhile" % (r.corrections - before))
	await wait(.3)
	say("thrown")
	check(await until(func() -> bool: return r.devices.beacons.size() == 1, 6), "sees the host's beacon")
	say("saw_beacon")
	check(await until(func() -> bool: return r.devices.beacons.is_empty(), 6), "and that it is broken")
	say("saw_broken")
	check(await until(func() -> bool: return r.plates.size() == 1, 6), "sees the plate of a fallen enemy")
	say("saw_plate")
	check(await until(func() -> bool: return r.plates.is_empty() and game.player.state.plates == 2, 6), "and has it")
	say("saw_taken")
	await hear("go")
	game.set_paused(true)
	await press("Leave round")
	check(game.current == null and not game.session.active() and Profile.joined.results.size() == 2, "leaving the round loses it")
	await hear("return")
	game.menu._join({"address": address, "port": port, "key": to[2]}, "Ann")
	check(await until(in_round, 40), "comes back into the same round")
	await wait(1.0)
	check(game.operation.stage == "round_2" and game.operation.results.size() == 1 and game.operation.tools == ["plates", "trade", "second"], "which counts again, with everything they had")
	say("back_again")
	check(await until(func() -> bool: return game.current != null and game.current.over, 20), "the round ends")
	await press("Go to resupply")
	check(await until(func() -> bool: return game.operation.stage == "resupply_2", 5) and game.operation.held == 1, "a lost round on the safe road costs nothing")
	var had := Profile.commendations
	say("second_stop")
	check(await until(func() -> bool: return not game.session.active(), 20), "the host goes away")
	check(Profile.commendations == had + 1 and says("You keep the 1 commendation"), "what was held is paid and said")
	check(Profile.joined.held == 0 and game.operation == null, "and is not held any more")


func tap_long(code: Key) -> void:
	key(code, true)
	await wait(.12)
	key(code, false)
