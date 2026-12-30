extends Node3D
## Plays an operation through the real game and its menus: buying, both roads, leaving a round, coming
## back, the final and the report.
## Run: godot --headless --fixed-fps 60 --path . res://tests/operation_game.tscn
## With `-- <folder>` and a screen, it takes pictures on the way.

var game: Game
var failures := 0
var folder := ""


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func button(starts: String) -> Button:
	for b: Button in game.menu._box.find_children("*", "Button", true, false):
		if (b.text.begins_with(starts) or b.name == starts) and not b.disabled and not b.is_queued_for_deletion():
			return b
	return null


func press(starts: String) -> void:
	var b := button(starts)
	check(b != null, "there is a button \"%s\"" % starts)
	if b:
		b.pressed.emit()
	await ticks(5)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func says(words: String) -> bool:
	return game.menu._box.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return words in l.text)


func picture(named: String) -> void:
	if folder:
		await ticks(20)
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(folder.path_join(named + ".jpg"), .9)
		RenderingServer.render_loop_enabled = false  # nothing is drawn meanwhile, which needs --fixed-fps


func round_up() -> void:
	for i in 1200:
		if game.current and game.hud and game.input and game.input.enabled:
			break
		await ticks(1)
	await ticks(10)


## Ends the round with so many kills by the player.
func play(won: bool, kills: int, from_far := false) -> void:
	var m := game.current
	for i in kills:
		var foe: Soldier = m.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == 1 and s.state.on_foot())[0]
		foe.global_position = game.player.global_position + Vector3(0, 0, 40 if from_far else 3)
		m.apply_damage(foe, game.player, 500, false)
		foe.spawn(m.level.spawns[1][0].origin, 0)
	m.over = true
	m.finished.emit(0 if won else 1)
	await ticks(110)


func _ready() -> void:
	if OS.get_cmdline_user_args():
		folder = OS.get_cmdline_user_args()[0]
	Profile.path = "user://test_operation_game.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	Profile.money = 0
	RenderingServer.render_loop_enabled = folder.is_empty()
	Settings.quality = 0 if folder.is_empty() else 1
	Settings.level = "kestrel"
	Settings.bot_skill = .1
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or button("Operation") == null:
		await get_tree().process_frame
	await picture("start")
	await press("Operation")
	check(says("Cold Iron") and says("High Water") and says("Long Night"), "three operations to choose from")
	await picture("choose")
	await press("cold_iron")
	await round_up()
	check(game.level.id == "kestrel" and game.current.soldiers.size() == 12 and game.current.score_limit == 40, "round 1 is six against six on its own level")
	check(game.current.brains[game.current.soldiers[8]].skill == .4, "bots have at least the usual skill")
	await play(true, 12)
	check(Profile.operation.supply == 180 and Profile.operation.held == 1, "12 kills and a win bring 180 Supply and hold 1 commendation")
	check(button("Play again") == null, "there is no playing it again")
	await press("Go to resupply")
	check(says("Marksmen:") and says("Supply  180"), "the stop says what comes: kills up close bring marksmen")
	await picture("resupply")
	await press("plates")
	check(Profile.operation.supply == 30 and button("pouch") == null, "plates are bought, and nothing more can be")
	await press("Main menu")
	check(game.operation == null and button("Go on with Cold Iron") != null, "one can go back to the menu and leave it for later")
	Profile.load_from_disk()  # as if the game had been closed
	await press("Go on with Cold Iron")
	check(says("Supply  30"), "and find it as it was")
	await press("safe")
	await round_up()
	check(game.level.id == "highline" and game.current.points.size() == 3, "round 2 has points, on the next level")
	check(game.player.state.plates == 2, "with the plates")
	check(game.current.brains.values().filter(func(b: Object) -> bool: return b is BotBrain and b.orders.has("perched")).size() == 2, "against two marksmen")
	await picture("round")
	if folder:
		game.current.apply_damage(game.current.soldiers[7], game.player, 500, false)
		key(KEY_T, true)
		key(KEY_T, false)
		await ticks(10)
		await picture("plate")
		await ticks(60)
	else:
		key(KEY_T, true)
		key(KEY_T, false)
		await ticks(75)
	check(game.player.state.armor == 50.0 and game.player.state.plates == 1, "T fits one")
	game.set_paused(true)
	await ticks(3)
	await press("Leave round, which loses it")
	check(Profile.operation.stage == "resupply_2" and Profile.operation.held == 1 and Profile.operation.supply == 30, "leaving loses the round and brings nothing")
	check(says("You left round 2"), "and it says so")
	await picture("resupply_2")
	check(button("Withdraw and keep 1 commendation") != null, "one can withdraw")
	Profile.operation.supply = 100
	game.menu.refresh()
	await press("pouch")
	await press("final")
	await round_up()
	check(game.level.id == "silo" and Profile.operation.stage == "final", "the final is on the third level")
	var thrown := []
	game.current.grenade_thrown.connect(func(g: Grenade) -> void: thrown.append(g.kind))
	for code: Key in [KEY_F, KEY_Q]:
		if not game.player.state.alive:
			game.player.spawn(game.level.spawns[0][0].origin, 0)
		key(code, true)
		await ticks(35)
		key(code, false)
		await ticks(45)
	check(thrown.has("flash") and thrown.has("smoke"), "F throws the flash of the pouch and Q the smoke: %s" % [thrown])
	check(Profile.throws == "frag" and not game.hud._awards.any(func(a: Array) -> bool: return a[1] < 0), "which cost no money")
	await play(true, 3, true)
	check(Profile.commendations == 3 and Profile.money > 200, "winning it pays all three commendations, and money for Supply")
	await press("See the report")
	check(says("+3 commendations"), "the report names them")
	await picture("report")
	check(says("first specialty is free"), "and that the first specialty is free")
	await press("specialties")
	await picture("specialties_free")
	await press("sapper")
	check(Profile.specialty == "sapper" and Profile.commendations == 3 and button("Going along") != null, "which is taken, and goes along")
	await press("decoy")
	check(Profile.commendations == 1 and Profile.specialty == "decoy", "the second costs two commendations")
	await picture("specialties")
	await press("Back")
	check(says("1 commendation to go"), "the report says what the next one still takes")
	await press("Choose the next operation")
	check(not says("Cold Iron") and says("Broken Wing"), "there is a new one in its place")
	for what: String in ["decoy", "sapper"]:
		if what == "sapper":
			await press("specialties")
			await press("sapper")
			await press("Back")
		await press(Profile.offers[0])
		await round_up()
		check(game.player.state.devices == {what: {"decoy": 1, "sapper": 2}[what]}, "%s goes along to the round" % what)
		if what == "sapper":
			game.player.spawn(game.level.spawns[0][0].origin, game.level.spawns[0][0].basis.get_euler().y)
			game.input.reset_view(game.player.state.yaw)
			await ticks(3)
			game.input.pitch = -.7
		key(KEY_B, true)
		await ticks(35)
		if what == "decoy":
			await picture("decoy_hand")
		key(KEY_B, false)
		await ticks(130 if what == "decoy" else 60)
		check((game.current.devices.decoys if what == "decoy" else game.current.devices.mines).size() == 1, "B uses it")
		await picture(what)
		game.set_paused(true)
		await ticks(3)
		await press("Leave round, which loses it")
		check(says("Along: %s" % what), "the stop says which one is along")
		if what == "sapper":
			Profile.operation.supply = 300
			game.menu.refresh()
			await picture("stop_5")
			await press("second")
			await picture("second")
			await press("second_decoy")
			check(Profile.operation.supply == 100 and says("Along: sapper and decoy"), "a second one can be bought")
			await press("trade")
			Profile.operation.responses = ["air_defense"]
			await press("safe")
			await round_up()
			check(game.player.state.devices == {"decoy": 1, "sapper": 2}, "and both go along")
			var heavy: Array = game.current.soldiers.filter(func(s: Soldier) -> bool: return s.kit.get("fitted", 0) > 0)
			check(heavy.is_empty() == ("heavies" not in Profile.operation.responses), "heavies are there if the stop said so")
			game.player.state.rewards = [2, 0, 0, 0]
			await ticks(3)
			await picture("trade")
			key(KEY_7, true)
			key(KEY_7, false)
			await ticks(3)
			check(game.player.state.rewards == [0, 1, 0, 0], "7 trades up")
			var foe: Soldier = game.current.soldiers[7]
			game.current.outfit(foe, {"throw": "frag", "gear": {}, "fitted": 2})
			foe.spawn(game.player.global_position + Vector3(0, .1, 0) + Basis(Vector3.UP, game.player.state.yaw) * Vector3(0, 0, -1.2), 0)
			game.current.apply_damage(foe, game.player, 500, false)
			await ticks(20)
			check(game._did.packs <= 1, "a pack counts once")
			game.set_paused(true)
			await ticks(3)
			await press("Leave round, which loses it")
		await press("Give up")
		await press("Sure?")
		await press("Choose the next operation")
	Profile.specialties.append("spotter")
	Profile.take_specialty("spotter")
	await press(Profile.offers[0])
	await round_up()
	var foe: Soldier = game.current.soldiers[7]
	for s: Soldier in game.current.soldiers:
		if s != game.player:
			game.current.brains.erase(s)  # nobody else may shoot at them
	foe.spawn(game.player.global_position - Basis(Vector3.UP, game.player.state.yaw).z * 9.0, 0)
	game.input._aim_toggle = true
	Settings.toggle_aim = true
	for i in 200:
		var to := foe.heart(.6) - game.player.eye()
		game.input.yaw = atan2(-to.x, -to.z)
		game.input.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		game.player.state.health = 100
		foe.state.health = 100
		if i == 50:
			await picture("spotting")
		await ticks(1)
		if game.current.devices.marks:
			break
	check(game.current.devices.marked(foe, 0), "aiming at an enemy marks them")
	await picture("spotter")
	game.set_paused(true)
	await ticks(3)
	await press("Leave round, which loses it")
	await press("Main menu")
	await press("Go on with")
	await press("Give up")
	await press("Sure?")
	await press("Choose the next operation")
	await press("Back")
	check(button("Operation") != null and game.operation == null, "back at the menu")
	await press("Operation")
	await press("design")
	check(says("What the enemy does") and button("own") != null, "one can design an operation")
	await press("level_1")
	await press("with_heavies")
	await picture("design")
	var had := Profile.commendations
	await press("own")
	await round_up()
	check(Profile.commendations == had - 1 and game.operation.id == "own" and "heavies" in game.operation.responses, "and play it")
	Profile.specialties = ["two_rifles", "beacon"]
	Profile.owned = ["m4", "glock", "ak47"]
	game.operation.specialty = "two_rifles"
	game._hand_over()
	game.current.respawn(game.player)
	check(game.player.guns[1].id == "ak47", "with two rifles")
	game.input.want_slot(1)
	await ticks(90)
	await picture("second_rifle")
	await play(true, 5)
	await press("Go to resupply")
	check(says("Your own design") and button("hard") == null, "the stop of it has one road")
	await picture("own_stop")
	game.operation.specialty = "beacon"
	await press("safe")
	await round_up()
	check(game.player.guns[1].unarmed() and game.player.state.devices == {"beacon": 1}, "a beacon takes the pistol's place")
	key(KEY_B, true)
	await ticks(110)
	key(KEY_B, false)
	check(game.current.devices.beacons.size() == 1, "B sets it up")
	game.player.global_position -= Basis(Vector3.UP, game.player.state.yaw) * Vector3(.5, 0, -2.0)
	game.input.pitch = -.35
	await ticks(20)
	await picture("beacon")
	game.set_paused(true)
	await ticks(3)
	await press("Leave round, which loses it")
	await press("End it here")
	await picture("own_report")
	await press("specialties")
	await picture("specialties_6")
	await press("Back")
	await press("Choose the next operation")
	await press("Back")
	Settings.mode = "kills"
	game.start_round()
	await round_up()
	check(game.operation == null and game.current.score_limit == 30 and game.player.state.plates == 0, "single rounds are as before")
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)
