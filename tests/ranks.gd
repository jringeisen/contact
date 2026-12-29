extends Node3D
## Ranks and badges: the table, what each thing done in a round counts for, saving, and cards from
## other computers.
## Run: godot --headless --fixed-fps 60 --path . res://tests/ranks.tscn
## With `-- <folder>` and a screen, it takes pictures of everywhere they show instead.

const OPEN := Vector3(-44, .05, -28)

class Hand:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass

var level: Level
var game: Match
var tally: Tally
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	Profile.path = "user://test_ranks.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	if OS.get_cmdline_user_args():
		await pictures(OS.get_cmdline_user_args()[0])
		get_tree().quit()
		return
	level = Levels.make("kestrel")
	add_child(level)
	await ticks(5)
	table()
	drawn()
	await round_of_kills()
	await other_feats()
	await untouched()
	saving()
	strangers()
	DirAccess.remove_absolute(Profile.path)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func table() -> void:
	var up := true
	for i in range(1, Ranks.top_step() + 1):
		up = up and Ranks.xp_at(i) > Ranks.xp_at(i - 1) and Ranks.step_for(Ranks.xp_at(i)) == i and Ranks.step_for(Ranks.xp_at(i) - 1) == i - 1
	check(up and Ranks.xp_at(0) == 0, "%d steps, each starting where it should" % (Ranks.top_step() + 1))
	check(Ranks.title(0) == "Private I" and Ranks.title(Ranks.top_step()) == "Sergeant Major III", "from Private I to Sergeant Major III (%d XP)" % Ranks.xp_at(Ranks.top_step()))
	check(Ranks.step_for(1 << 40) == Ranks.top_step() and Ranks.share(1 << 40) == 1.0, "and no further")
	var ids := {}
	var good := true
	for b: Dictionary in Ranks.table().badges:
		good = good and not ids.has(b.id) and b.need.size() == 3 and b.need[0] < b.need[1] and b.need[1] < b.need[2]
		ids[b.id] = true
	check(good, "%d badges, each harder from bronze to gold" % ids.size())
	check(Ranks.tier("headshots", 24) == 0 and Ranks.tier("headshots", 25) == 1 and Ranks.tier("headshots", 100) == 2 and Ranks.tier("headshots", 500) == 3, "tiers begin at their counts")
	check(Ranks.table().earn.keys() == Ranks.table().earn_names.keys(), "everything that gives XP has a name")


func drawn() -> void:
	var began := Time.get_ticks_usec()
	var good := true
	var n := 0
	for step in Ranks.top_step() + 1:
		good = good and Insignia.rank(step).get_width() == Insignia.PX
		n += 1
	for b: Dictionary in Ranks.table().badges:
		good = good and Insignia.SIGNS.has(b.id)
		for t in 4:
			good = good and Insignia.badge(b.id, t).get_width() == Insignia.PX
			n += 1
	check(good, "%d pictures can be drawn, %.1f ms each" % [n, (Time.get_ticks_usec() - began) / 1000.0 / n])


## The player, a teammate and two enemies who stand still; only what is told to happen does.
func stage(mode := "kills") -> Array:
	if game:
		game.queue_free()
		await ticks(1)
	Profile.reset()
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	game.set_mode(mode)
	add_child(game)
	var all := [game.add_soldier("You", 0, false), game.add_soldier("Mate", 0, true), game.add_soldier("E", 1, true), game.add_soldier("F", 1, true)]
	for s: Soldier in all:
		game.brains[s] = Hand.new()
	tally = Tally.new()
	tally.watch(game, all[0])
	again(all)
	return all


func again(all: Array, apart := 12.0) -> void:
	for i in all.size():
		if not all[i].state.alive or i > 1:
			all[i].spawn(OPEN + Vector3(i * 1.5, 0, apart if i > 1 else 0.0), 0)
	if all[0].global_position.distance_to(OPEN) > .5:
		all[0].spawn(OPEN, 0)


func round_of_kills() -> void:
	var all: Array = await stage()
	var ups := []
	var won := []
	tally.promoted.connect(func(step: int) -> void: ups.append(step))
	tally.badge_won.connect(func(id: String, tier: int) -> void: won.append([id, tier]))
	game.apply_damage(all[2], all[0], 500, true)
	check(Profile.rank_xp == 150 and Profile.feats == {"kills": 1, "run": 1, "headshots": 1}, "a headshot counts as a kill and a headshot (%d XP)" % Profile.rank_xp)
	for how: String in ["grenade", "melee", "airstrike", "rocket"]:
		again(all)
		game.apply_damage(all[2], all[0], 500, false, how)
	check(Profile.feats.grenades == 1 and Profile.feats.melee == 1 and Profile.feats.support == 1 and Profile.feats.kills == 5, "grenades, strikes and support count for their own badges")
	check(not Profile.feats.has("long_shots"), "none of them was a long shot")
	check(won == [["run", 1]] and Profile.shown == ["run"], "five in one life win a badge, which others see at once")
	again(all, 45.0)
	game.apply_damage(all[2], all[0], 500, false)
	check(Profile.feats.get("long_shots") == 1, "a kill from 45 m is one")
	again(all)
	var before := Profile.rank_xp
	game.apply_damage(all[2], all[1], 500, false)
	check(Profile.rank_xp == before, "a teammate's kill gives nothing")
	again(all)
	game.apply_damage(all[2], all[0], 30, false)
	game.apply_damage(all[2], all[1], 500, false)
	check(Profile.rank_xp == before + 50 and Profile.feats.assists == 1, "helping with it is an assist")
	game.apply_damage(all[0], all[0], 500, false, "grenade")
	check(Profile.rank_xp == before + 50 and Profile.feats.kills == 6, "one's own grenade gives nothing")
	again(all)
	game.apply_damage(all[2], all[0], 500, false)
	check(Profile.feats.run == 6, "the best run stays after dying")
	for i in 6:
		again(all)
		game.apply_damage(all[2], all[0], 500, false)
	check(ups == [1] and Profile.rank() == 1, "promoted once past %d XP" % Ranks.xp_at(1))
	var r := tally.report()
	var sum := 0
	for row: Array in r.gained.values():
		sum += row[1]
	check(r.before == 0 and r.after == Profile.rank_xp and sum == r.after, "the report adds up (%d XP)" % sum)


func other_feats() -> void:
	var all: Array = await stage("points")
	var p := game.points[0]
	game.point_changed.emit(p, 0, [all[1]])
	game.point_changed.emit(p, -1, [all[0]])
	check(Profile.rank_xp == 0, "a point somebody else took, or one only lost, gives nothing")
	game.point_changed.emit(p, 0, [all[0], all[1]])
	check(Profile.rank_xp == 150 and Profile.feats.points == 1, "a point taken counts")
	all[2].state.rewards = [0, 0, 1, 0]
	game.use_reward(all[2], Support.Kind.HELICOPTER)
	game.hurt_support(game.supports[0], 99999, all[0])
	check(Profile.feats.get("helicopters") == 1 and Profile.badge_tier("helicopters") == 1, "so does a helicopter shot down")


func untouched() -> void:
	for case: Array in [[5, false, 0, 1], [4, false, 0, 0], [5, true, 0, 0], [5, false, 1, 0]]:
		var all: Array = await stage()
		if case[1]:
			game.apply_damage(all[0], all[2], 500, false)
		for i: int in case[0]:
			again(all)
			game.apply_damage(all[2], all[0], 500, false)
		game.finished.emit(case[2])
		check(Profile.feats.get("unhurt", 0) == case[3], "%d kills%s and a %s: %s" % [case[0], ", one death" if case[1] else "", "loss" if case[2] else "win", "untouched" if case[3] else "not untouched"])
		if case[2]:
			check(tally.gained.has("finish") and not tally.gained.has("win"), "a lost round still counts as finished")


func saving() -> void:
	Profile.reset()
	Profile.serve(5000, {"headshots": 120, "wins": 5, "kills": 100, "melee": 5})
	check(Profile.shown.size() == 3, "the first three badges are shown by themselves")
	Profile.toggle_shown("melee")
	check(Profile.shown == ["wins", "kills", "melee"], "a fourth takes the place of the first")
	Profile.toggle_shown("wins")
	Profile.toggle_shown("points")
	check(Profile.shown == ["kills", "melee"], "one not won cannot be shown")
	Profile.reset()
	Profile.load_from_disk()
	check(Profile.rank_xp == 5000 and Profile.feats.headshots == 120 and Profile.shown == ["kills", "melee"], "all of it is kept")
	check(Profile.card() == {"rank": Ranks.step_for(5000), "badges": [["kills", 1], ["melee", 1]]}, "the card says so")
	var f := FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string('{"money": 700, "owned": ["m4", "glock"]}')
	f.close()
	Profile.load_from_disk()
	check(Profile.money == 700 and Profile.rank() == 0 and Profile.shown.is_empty(), "a save from before ranks still loads")


func strangers() -> void:
	for bad: Variant in [null, 7, [], "x"]:
		check(not Shop.allowed_kit({"card": bad}).has("card"), "no card from %s" % [bad])
	var c: Dictionary = Shop.allowed_kit({"card": {"rank": 999, "badges": [["wins", 9], ["wins", 1], ["none", 1], ["kills", 1]]}}).card
	check(c == {"rank": Ranks.top_step(), "badges": [["wins", 3]]}, "nonsense in a card is left out")
	check(Ranks.allowed_card({"rank": "x", "badges": [3, [1], [[], 2]]}) == {"rank": 0, "badges": []}, "all of it, if need be")


# --- Pictures ---------------------------------------------------------------------

func shot(folder: String, named: String) -> void:
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg(folder.path_join(named + ".jpg"), .92)


func pictures(folder: String) -> void:
	Settings.quality = 0
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = "kills"
	Settings.player_name = "Jon"
	Profile.rank_xp = Ranks.xp_at(13) + 2500
	Profile.feats = {"kills": 640, "headshots": 131, "long_shots": 12, "run": 9, "melee": 3, "grenades": 55, "support": 14, "helicopters": 26, "assists": 71, "points": 8, "wins": 31, "unhurt": 1}
	Profile.shown = ["helicopters", "headshots", "wins"]
	Profile.save()
	var g: Game = load("res://main.tscn").instantiate()
	add_child(g)
	while g.level == null:
		await get_tree().process_frame
	get_viewport().disable_3d = true
	await sheet(folder)
	await shot(folder, "start")
	g.menu.show_record()
	await shot(folder, "record")
	for together: bool in [true, false]:
		Settings.together = together
		g.session.host()
		g.session.lobby.people.append({"name": "Sam", "team": 0 if together else 1, "card": {"rank": 4, "badges": [["melee", 1], ["points", 2]]}})
		g.menu.show_lobby()
		await shot(folder, "lobby_%s" % ("bots" if together else "versus"))
		g.session.leave()
	get_viewport().disable_3d = false
	Settings.teammates = 3
	g.start_round()
	await get_tree().create_timer(3).timeout
	var m := g.current
	for s: Soldier in m.brains:
		if s != g.player:
			m.brains[s] = Hand.new()
	var sam := m.soldiers[1]
	var foe: Soldier = m.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == 1)[0]
	for row: Array in [[sam, "Sam", 4, [["melee", 1], ["points", 2]]], [foe, "Alex", 22, [["kills", 3], ["run", 2], ["unhurt", 1]]]]:
		row[0].state.name = row[1]
		row[0].state.is_bot = false
		row[0].kit = {"card": {"rank": row[2], "badges": row[3]}}
	Profile.rank_xp = Ranks.xp_at(14) - 120
	m.apply_damage(m.soldiers[-1], sam, 500, false)
	m.apply_damage(m.soldiers[-2], g.player, 500, true)
	m.apply_damage(foe, g.player, 500, false)
	await get_tree().create_timer(.4).timeout
	await shot(folder, "promoted")
	g.hud._levels.clear()
	g.hud.badge_won("run", 2)
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	Input.parse_input_event(tab)
	await get_tree().create_timer(.4).timeout
	await shot(folder, "scores")
	tab = tab.duplicate()
	tab.pressed = false
	Input.parse_input_event(tab)
	m.respawn(foe)
	m.apply_damage(g.player, foe, 500, false)
	await get_tree().create_timer(.4).timeout
	await shot(folder, "killed_by")
	Profile.feats.wins = 99
	m.score[0] = 30
	m.over = true
	m.finished.emit(0)
	await get_tree().create_timer(4.0).timeout
	await shot(folder, "end")


## Every rank and badge, large and as small as they get.
func sheet(folder: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color(.10, .11, .12)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var grid := GridContainer.new()
	grid.columns = 15
	back.add_child(grid)
	for px: float in [96, 25]:
		for step in Ranks.top_step() + 1:
			grid.add_child(Insignia.shown(Insignia.rank(step), px))
	for t in [0, 1, 2, 3]:
		for b: Dictionary in Ranks.table().badges:
			grid.add_child(Insignia.shown(Insignia.badge(b.id, t), 96))
		for i in 3:
			grid.add_child(Control.new())
	await shot(folder, "sheet")
	layer.queue_free()
