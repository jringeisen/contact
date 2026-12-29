extends Node3D
## The live range: that nothing is earned or used up there, and that it ends by itself.
## Run: godot --headless --fixed-fps 60 --path . res://tests/range.tscn
## With `-- pace [seconds] [seed]` a bot takes the player's place, and it reports how quickly fights come and end.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "pace" in args:
		await how_quick(int(args[1]) if args.size() > 1 else 300, int(args[2]) if args.size() > 2 else 1)
	else:
		await nothing_earned()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func nothing_earned() -> void:
	Profile.path = "user://test_range.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.reset()
	Profile.money = 9000
	Profile.throws = "smoke"
	Profile.boosts = ["armor", "airstrike"]
	Settings.level = "kestrel"
	Settings.mode = "range"
	Settings.enemies = 2
	Settings.teammates = 0
	var main: Game = load("res://main.tscn").instantiate()
	add_child(main)
	while main.level == null or not main.menu.visible:
		await get_tree().process_frame
	await main.start_round()
	var m := main.current
	var me := main.player
	check(m.practice and Settings.kind() == "range", "every ordinary level has a live range")
	check(me.max_health() == 100 and me.special_kind() == "frag" and me.state.rewards == [0, 0, 0, 0], "nothing paid for comes along")
	check(Profile.boosts == ["armor", "airstrike"], "and it is kept for a real round")
	main._hand_over()  # as after a visit to the armory
	check(me.next_kit["throw"] == "frag", "nor after a visit to the armory")
	var before := FileAccess.get_file_as_string(Profile.path)
	var kept := [Profile.money, Profile.xp.duplicate(), Profile.rank_xp, Profile.feats.duplicate()]
	for s: Soldier in m.soldiers:
		if s != me:
			m.brains.erase(s)
	var foes := m.soldiers.filter(func(s: Soldier) -> bool: return s != me)
	for i in 10:
		var foe: Soldier = foes[i % 2]
		m.respawn(foe)
		await ticks(10)
		m.apply_damage(foe, me, 30, false)
		await ticks(6)
		m.apply_damage(foe, me, 500, true)
	check(me.state.kills == 10 and m.score == [0, 0], "ten kills, and no score")
	check(me.state.rewards == [0, 0, 0, 0] and me.state.streak == 0, "ten in a row, and no support")
	check(main.hud._awards.is_empty() and main.hud._levels.is_empty(), "nothing on the screen says otherwise")
	check(main.hud._hit_lethal, "but kills are marked")
	check(main.pace.to_kill.size() == 10 and absf(main.pace.report().to_kill - .1) < .03, "a kill took %.2f s from the first hit" % main.pace.report().to_kill)
	check(main.pace.between.size() == 10 and absf(main.pace.report().between - 10 / 60.0) < .05, "and the next fight began after %.2f s" % main.pace.report().between)
	m.tick = Modes.RANGE_S * 60 - 5
	await ticks(3)
	check(not m.over and m.seconds_left() > 0, "it goes on for %d minutes" % (Modes.RANGE_S / 60))
	await ticks(5)
	check(m.over and m.seconds_left() == 0, "and then ends")
	await ticks(130)
	check(main.menu.visible and main.menu._screen.get_method() == "show_practice", "with a screen of its own")
	check(kept == [Profile.money, Profile.xp, Profile.rank_xp, Profile.feats] and FileAccess.get_file_as_string(Profile.path) == before, "money, XP, rank and badges are as they were")
	Settings.mode = "kills"
	await main.start_round()
	check(not main.current.practice and main.player.max_health() == 125 and main.player.state.rewards[1] == 1, "the next real round has what was paid for")
	main.current.apply_damage(main.current.soldiers[1], main.player, 500, false)
	check(Profile.money > kept[0] and Profile.rank_xp > kept[2], "and pays again")
	DirAccess.remove_absolute(Profile.path)


func how_quick(seconds: int, from: int) -> void:
	seed(from)
	var level := Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await ticks(4)
	var m := Match.new()
	m.level = level
	m.set_mode("range")
	add_child(m)
	for i in 8:  # as the settings start out: the player and two others against five
		var s := m.add_soldier("Bot%d" % i, 0 if i < 3 else 1, true, WeaponStats.from_table("m4" if i < 3 else "ak47"))
		var brain := BotBrain.new(s, m, .4)
		m.brains[s] = brain
		s.damaged.connect(func(_a: float, at: Vector3) -> void: brain.hurt_from(at))
		s.fired.connect(func(at: Vector3, _h: Array) -> void:
			for o: Soldier in m.brains:
				if o.state.alive:
					m.brains[o].hear(at, s.state.team, s.weapon.heard_from))
	m.spawned.connect(func(s: Soldier) -> void: m.brains[s].reset())
	var paces := []
	for i in 3:
		paces.append(Pace.new())
		paces[i].watch(m, m.soldiers[i])
	for s in m.soldiers:
		m.respawn(s)
	var n := 0
	while not m.over and n < seconds * 60:
		n += 1
		await m.ticked
	for p: Pace in paces:
		var r := p.report()
		print("      %s seed %d: %d fights, the next usually after %.1f s; %d kills, usually %.2f s after the first hit" % [level.id, from, r.fights, r.between, r.kills, r.to_kill])
	check(paces.all(func(p: Pace) -> bool: return p.between.size() > 3), "everyone gets to fight")
