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
	Profile.boosts = ["armor"]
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
	check(Profile.boosts == ["armor"] and game.player.max_health() == 100.0, "boosts bought with money stay for other rounds")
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
	await press("Choose the next operation")
	check(not says("Cold Iron") and says("Broken Wing"), "there is a new one in its place")
	await press("Back")
	check(button("Operation") != null and game.operation == null, "back at the menu")
	Settings.mode = "kills"
	game.start_round()
	await round_up()
	check(game.operation == null and game.current.score_limit == 30 and game.player.state.plates == 0, "single rounds are as before")
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)
