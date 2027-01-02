extends Node3D
## Headless checks of the game rules and the level.
## Run: godot --headless --fixed-fps 60 --path . res://tests/rules.tscn [-- movement escape ...]

class Script_:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

var level: Level
var game: Match
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func new_match() -> void:
	if game:
		game.queue_free()
		await ticks(1)
	game = Match.new()
	game.level = level
	add_child(game)


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	var deadline := Time.get_ticks_msec() + 15000  # the navigation map is prepared on another thread
	while not level.walkable() and Time.get_ticks_msec() < deadline:
		await ticks(1)
	await ticks(5)
	var parts := OS.get_cmdline_user_args()
	for part: String in (parts if parts else PackedStringArray(["movement", "shooting", "rifles", "sidearm", "grenades", "melee", "bot_kit", "progress", "level_checks", "escape", "bot_round"])):
		await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func movement() -> void:
	await new_match()
	var s := game.add_soldier("A", 0, false)
	var brain := Script_.new()
	game.brains[s] = brain
	s.spawn(Vector3(-44, .05, 5), -PI / 2)
	brain.cmd.yaw = 0.0
	s.spawn(Vector3(-44.5, .05, 25), 0)
	await ticks(20)
	check(s.is_on_floor(), "stands on the ground")
	brain.cmd.move = Vector2(0, 1)
	await ticks(60)
	var walk := s.velocity.length()
	brain.cmd.sprint = true
	await ticks(40)
	var sprint := s.velocity.length()
	brain.cmd.sprint = false
	brain.cmd.crouch = true
	await ticks(40)
	var crouch := s.velocity.length()
	check(absf(walk - 4.8) < .1 and absf(sprint - 7.0) < .1 and crouch < 2.6, "walk %.1f, sprint %.1f, crouch %.1f m/s" % [walk, sprint, crouch])
	check(s.global_position.z < 20, "forward is -z at yaw 0")
	brain.cmd.crouch = false
	brain.cmd.move = Vector2.ZERO
	await ticks(30)
	brain.cmd.jump = true
	var top := 0.0
	var y0 := s.global_position.y
	await ticks(2)
	brain.cmd.jump = false
	for i in 60:
		await ticks(1)
		top = maxf(top, s.global_position.y - y0)
	check(absf(top - 1.0) < .05 and s.is_on_floor(), "jump rises %.2f m and lands" % top)
	# Up the warehouse stairs.
	s.spawn(Vector3(9.2, .05, -3.6), PI / 2)
	brain.cmd.yaw = PI / 2
	brain.cmd.move = Vector2(0, 1)
	await ticks(125)
	check(s.global_position.y > 3.0, "walks up the stairs (y %.2f at x %.1f)" % [s.global_position.y, s.global_position.x])


func shooting() -> void:
	await new_match()
	var a := game.add_soldier("A", 0, false)
	var v := game.add_soldier("B", 1, false)
	var brain := Script_.new()
	game.brains[a] = brain
	a.spawn(Vector3(-44, .05, -28), -PI / 2)
	v.spawn(Vector3(-44, .05, -18), 0)
	brain.cmd.yaw = PI  # face +z
	brain.cmd.pitch = -.06
	brain.cmd.aim = true
	await ticks(30)
	check(a.state.aim_amount == 1.0, "aims down the sight")
	brain.cmd.fire = true
	var shots := 0
	while v.state.alive and shots < 60:
		await ticks(1)
		shots += 1
	check(not v.state.alive and a.state.kills == 1 and game.score == [1, 0], "kills a target: %d rounds, %.2f s" % [30 - a.state.ammo, shots / 60.0])
	await ticks(230)
	check(v.state.alive and v.state.health == 100.0 and v.global_position.x > 40, "victim respawns at their own end")
	check(a.state.reloading() or a.state.reserve < 120, "empty magazine reloads by itself")
	brain.cmd.fire = false
	await ticks(180)
	check(a.state.ammo == 30 and a.state.reserve == 90, "reload gives %d / %d" % [a.state.ammo, a.state.reserve])
	game.brains[v] = Script_.new()
	v.take_damage(50, Vector3.ZERO)
	await ticks(200)
	var early := v.state.health
	await ticks(200)
	check(early == 50.0 and v.state.health == 100.0, "health recovers after a delay")
	var ally := game.add_soldier("C", 0, false)
	ally.spawn(Vector3(-44, .05, -18), 0)
	brain.cmd.fire = true
	await ticks(40)
	check(ally.state.health == 100.0, "no friendly fire")


## Puts a shooter and a still target on the empty west strip.
func _range(weapon: WeaponStats, distance: float) -> Array:
	await new_match()
	var a := game.add_soldier("A", 0, false, weapon)
	var v := game.add_soldier("B", 1, false)
	var brain := Script_.new()
	game.brains[a] = brain
	a.spawn(Vector3(-44, .05, -28), 0)
	v.spawn(Vector3(-44, .05, -28 + distance), 0)
	brain.cmd.yaw = PI
	brain.cmd.pitch = atan2(1.15 - 1.66, distance)
	brain.cmd.aim = true
	await ticks(40)
	return [a, v, brain]


func rifles() -> void:
	# Every rifle for sale kills in the number of body hits the shop promises.
	check(Armory.for_sale().all(func(id: String) -> bool: return ArmoryScreen.KINDS.has(Armory.weapon(id).class)), "every gun for sale has a heading in the armory")
	for id: String in Armory.for_sale():
		if Armory.launcher(id):  # see tests/rockets
			continue
		var w := WeaponStats.from_table(id)
		var r: Array = await _range(w, 10.0)
		var a: Soldier = r[0]
		var t := 0
		while r[1].state.alive and t < 400:
			r[2].cmd.fire = w.fire_mode == "auto" or t % 8 < 4
			await ticks(1)
			t += 1
		var want := ceili(100.0 / w.damage_at(10) / w.pellets)
		check(not r[1].state.alive and a.state.shots_fired == want, "%s kills in %d hits, %.2f s" % [id, a.state.shots_fired, t / 60.0])
	# Holding the trigger only repeats on automatic rifles.
	for id: String in ["m16", "m82", "shotgun", "glock", "scar", "svd", "m24", "m1014"]:
		var r: Array = await _range(WeaponStats.from_table(id), 10.0)
		r[1].spawn(Vector3(40, .05, 20), 0)
		r[2].cmd.fire = true
		await ticks(150)
		var once := 3 if id == "m16" else 1
		check(r[0].state.shots_fired == once, "%s fires %d per click" % [id, once])
	# The pump limits how fast clicks count.
	var b: Array = await _range(WeaponStats.from_table("shotgun"), 10.0)
	b[1].spawn(Vector3(40, .05, 20), 0)
	for i in 144:
		b[2].cmd.fire = i % 6 < 3
		await ticks(1)
	check(b[0].state.shots_fired == 3, "pump: %d shots in 2.4 s of fast clicking" % b[0].state.shots_fired)
	# Shells go in one at a time, and a click stops loading to fire.
	b[2].cmd.fire = false
	b[2].cmd.reload = true
	await ticks(2)
	b[2].cmd.reload = false
	await ticks(75)
	check(b[0].state.ammo == 5 and b[0].state.reserve == 28 and b[0].state.reloading(), "two shells loaded, still going (%d)" % b[0].state.ammo)
	b[2].cmd.fire = true
	await ticks(2)
	check(b[0].state.shots_fired == 4 and not b[0].state.reloading(), "a click fires in the middle of loading")
	b[2].cmd.fire = false
	# An empty gun loads itself full.
	b[0].state.ammo = 0
	await ticks(320)
	check(b[0].state.ammo == 6 and b[0].state.reserve == 22 and not b[0].state.reloading(), "loads until full (%d, %d left)" % [b[0].state.ammo, b[0].state.reserve])
	# Working the bolt limits clicks as the pump does.
	var c: Array = await _range(WeaponStats.from_table("m24"), 10.0)
	c[1].spawn(Vector3(40, .05, 20), 0)
	for i in 144:
		c[2].cmd.fire = i % 6 < 3
		await ticks(1)
	check(c[0].state.shots_fired == 2, "bolt: %d shots in 2.4 s of fast clicking" % c[0].state.shots_fired)
	# Stat maths, from the design's own formula.
	var base := WeaponStats.from_table("m4")
	var built := WeaponStats.from_table("m4", {"attachments": {"magazine": "ext", "muzzle": "supp", "barrel": "long"}, "marks": {"1": "1a"}})
	check(built.magazine == 40 and is_equal_approx(built.reload_time, 2.1 * 1.04) and is_equal_approx(built.damage_steps[0].to_m, 28 * 1.1),
			"attachments add up: %d rounds, %.2f s, %.1f m" % [built.magazine, built.reload_time, built.damage_steps[0].to_m])
	check(base.damage_at(0) == built.damage_at(0) and base.rounds_per_minute == built.rounds_per_minute, "attachments never add damage or fire rate")
	check(built.heard_from == 10.0 and not built.shows_flash and base.shows_flash, "suppressor is quiet and hides the flash")
	check(WeaponStats.from_table("m4", {"attachments": {"magazine": "drum"}}).magazine == 50, "drum holds 50")
	for a: Dictionary in Armory.table().attachments + Armory.table().marks:
		var up := 0
		var down := 0
		for key: String in a.mods:
			var gain: bool = a.mods[key] > 0
			if key in ["range", "mag", "move_mps", "ads_move_mps", "bullet_velocity_mps"]:
				gain = not gain
			up += 1 if not gain else 0
			down += 1 if gain else 0
		if down == 0:
			check(false, "%s has no cost" % a.name)
	check(Armory.for_sale().all(func(id: String) -> bool: return WeaponStats.from_table(id).aim_spread == 0.0), "aimed shots do not scatter")
	# Assists go to whoever else did damage.
	await new_match()
	var one := game.add_soldier("A", 0, false)
	var two := game.add_soldier("B", 0, false)
	var foe := game.add_soldier("C", 1, false)
	one.spawn(Vector3(-44, .05, -28), 0)
	two.spawn(Vector3(-42, .05, -28), 0)
	foe.spawn(Vector3(-44, .05, -18), 0)
	var helped := []
	game.assisted.connect(func(h: Soldier, _v: Soldier) -> void: helped.append(h))
	game.apply_damage(foe, one, 40, false)
	game.apply_damage(foe, two, 80, false)
	check(helped == [one] and two.state.kills == 1, "assist goes to the helper, not the killer")


func sidearm() -> void:
	var r: Array = await _range(WeaponStats.from_table("m4"), 10.0)
	var a: Soldier = r[0]
	var cmd: PlayerCommand = r[2].cmd
	cmd.aim = false
	a.state.ammo = 7
	cmd.reload = true
	await ticks(5)
	cmd.reload = false
	check(a.state.reloading(), "reload under way")
	cmd.slot = 1
	cmd.fire = true
	await ticks(10)
	check(a.state.busy() and not a.state.reloading() and a.state.shots_fired == 0, "switching drops the reload and holds fire")
	cmd.fire = false
	await ticks(25)
	check(a.weapon.id == "glock" and a.state.ammo == 15 and a.state.stowed_ammo == 7 and not a.state.busy(), "pistol comes up in half a second with its own rounds")
	cmd.fire = true
	await ticks(40)
	check(a.state.ammo == 14, "pistol fires once per click")
	cmd.fire = false
	cmd.slot = 0
	await ticks(50)
	check(a.weapon.id == "m4" and a.state.ammo == 7 and a.state.stowed_ammo == 14, "each gun keeps its own rounds")
	cmd.slot = 1
	await ticks(40)
	game.apply_damage(a, r[1], 500, false)
	cmd.slot = 0
	await ticks(230)
	check(a.state.alive and a.weapon.id == "m4" and a.state.ammo == 30 and a.state.stowed_ammo == 15 and a.state.grenades == 2, "respawns with the rifle, full guns and two grenades")
	check(WeaponStats.from_table("m4").ping_radius == 40 and WeaponStats.from_table("m4", {"attachments": {"muzzle": "supp"}}).ping_radius == 0
			and WeaponStats.from_table("m4", {"attachments": {"muzzle": "brake"}}).ping_radius == 50, "suppressor stays off the minimap, brake shows further")


func grenades() -> void:
	# Thrown at a target in the open, it lands near and kills.
	var r: Array = await _range(WeaponStats.from_table("m4"), 18.0)
	var a: Soldier = r[0]
	var cmd: PlayerCommand = r[2].cmd
	var booms := []
	var deaths := []
	game.exploded.connect(func(at: Vector3, _size: float) -> void: booms.append(at))
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, how: String) -> void: deaths.append([v, k, how]))
	cmd.aim = false
	cmd.pitch = .0
	cmd.grenade = true
	await ticks(1)
	cmd.grenade = false
	await ticks(24)
	check(a.state.action == PlayerState.Act.THROW and game.grenades.is_empty(), "the arm swings before the grenade leaves the hand")
	await ticks(16)
	check(game.grenades.size() == 1 and a.state.grenades == 1, "a tap throws one grenade")
	await ticks(225)
	check(booms.size() == 1 and booms[0].distance_to(a.global_position) > 10, "goes off after its fuse, %.1f m away" % (booms[0].distance_to(a.global_position) if booms else 0.0))
	# Damage by distance, and cover.
	var v: Soldier = r[1]
	var ally := game.add_soldier("Ally", 0, false)
	for row: Array in [[1.0, 0.0, 0.0], [5.5, 30.0, 90.0], [8.0, 100.0, 100.0]]:
		v.spawn(Vector3(-44, .05, -10), 0)
		ally.spawn(Vector3(-43, .05, -10 + row[0]), 0)
		await ticks(2)
		game.explode(v.global_position + Vector3(0, .1, row[0]), a)
		check(v.state.health >= row[1] and v.state.health <= row[2] and ally.state.health == 100, "blast at %.1f m leaves %d health, teammate unhurt" % [row[0], v.state.health])
	check(deaths.size() >= 1 and deaths[-1][2] == "grenade" and deaths[-1][1] == a, "grenade kill is credited to the thrower")
	v.spawn(Vector3(-15, .05, 0), 0)  # brick wall of the warehouse at x = -13
	v.spawn(Vector3(-14.5, .05, 6), 0)
	await ticks(2)
	game.explode(Vector3(-11.5, .1, 6), a)
	check(v.state.health == 100, "a wall stops the blast")
	# Holding on too long.
	var score: Array = game.score.duplicate()
	a.spawn(Vector3(-44, .05, -28), 0)
	cmd.grenade = true
	await ticks(200)
	check(a.state.alive and a.state.fuse < 1.1, "holding shortens the fuse (%.1f s left)" % a.state.fuse)
	await ticks(70)
	check(not a.state.alive and game.score == score and deaths[-1][0] == a, "held too long it kills you, and nobody scores")
	cmd.grenade = false
	await ticks(230)
	# Killed with the pin out.
	cmd.grenade = true
	await ticks(40)
	game.apply_damage(a, v, 500, false)
	check(game.grenades.size() == 1, "dying with the pin out drops the grenade")
	cmd.grenade = false
	await ticks(200)
	game.grenades.map(func(g: Grenade) -> void: g.free())
	game.grenades.clear()
	cmd.grenade = true
	await ticks(40)
	cmd.grenade = false
	await ticks(4)
	check(a.state.action == PlayerState.Act.THROW and game.grenades.is_empty(), "letting go begins the swing")
	game.apply_damage(a, v, 500, false)
	check(game.grenades.size() == 1 and game.grenades[0].velocity.length() < 1.0, "dying in the middle of the swing drops it too")
	# Thrown hard at every wall, none leaves the level.
	game.grenades.map(func(g: Grenade) -> void: g.free())
	game.grenades.clear()
	var worst := Vector3.ZERO
	for i in 80:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 80.0)
		game.throw_grenade(a, Vector3(dir.x * 45, 1.5 + i % 4, dir.z * 29), dir * 17 + Vector3.UP * (i % 7), 60)
	for i in 240:
		await ticks(1)
		for g in game.grenades:
			worst = worst.max(g.global_position.abs())
	var still := game.grenades.filter(func(g: Grenade) -> bool: return g.velocity.length() < .3).size()
	check(worst.x < 48.5 and worst.z < 32.5 and still > 70, "80 grenades stay inside (x %.1f, z %.1f), %d at rest" % [worst.x, worst.z, still])


func melee() -> void:
	var r: Array = await _range(WeaponStats.from_table("m4"), 1.5)
	var a: Soldier = r[0]
	var v: Soldier = r[1]
	var cmd: PlayerCommand = r[2].cmd
	var swing := func() -> void:
		cmd.melee = true
		await ticks(1)
		cmd.melee = false
		await ticks(50)
	cmd.aim = false
	cmd.pitch = 0.0
	await swing.call()
	check(not v.state.alive and a.state.kills == 1 and a.state.shots_fired == 0, "one blow kills at 1.5 m")
	for row: Array in [[Vector3(-44, .05, -25.0), "3 m away"], [Vector3(-44, .05, -29.4), "behind"]]:
		v.spawn(row[0], 0)
		await ticks(2)
		await swing.call()
		check(v.state.health == 100, "misses someone " + row[1])
	var ally := game.add_soldier("Ally", 0, false)
	v.spawn(Vector3(40, .05, 20), 0)
	ally.spawn(Vector3(-44, .05, -26.6), 0)
	await ticks(2)
	await swing.call()
	check(ally.state.health == 100, "does not hurt a teammate")


## Bots draw the pistol, throw where they last saw someone, and run from grenades.
func bot_kit() -> void:
	await new_match()
	var bot := game.add_soldier("Bot", 0, true)
	var foe := game.add_soldier("Foe", 1, false)
	var brain := BotBrain.new(bot, game, 1.0)
	game.brains[bot] = brain
	bot.spawn(Vector3(-44, .05, -28), PI)
	foe.spawn(Vector3(-44, .05, -18), 0)
	brain.reset()
	bot.state.ammo = 4
	var pistol_shots := [0]
	bot.fired.connect(func(_f: Vector3, _h: Array) -> void: pistol_shots[0] += bot.state.slot)
	for i in 240:
		foe.state.health = 100
		await ticks(1)
	check(pistol_shots[0] > 3, "a bot low on rifle rounds uses its pistol (%d shots)" % pistol_shots[0])
	var off := []
	for d: float in [12.0, 18.0, 23.0]:
		foe.spawn(Vector3(44, .05, 25), 0)
		bot.spawn(Vector3(-44, .05, -28), PI)
		brain.reset()
		await ticks(2)
		brain._last_known = Vector3(-44, 0, -28 + d)
		brain._throw_at = brain._last_known
		brain._lost_for = 1.0
		brain._throwing = .7
		var landed := []
		game.exploded.connect(func(at: Vector3, _size: float) -> void: landed.append(at), CONNECT_ONE_SHOT)
		for i in 330:
			if landed.is_empty():
				await ticks(1)
		off.append(landed[0].distance_to(Vector3(-44, 0, -28 + d)) if landed else 99.0)
	check(off.max() < 7.0, "bot grenades end up near the target (off by %s m)" % [off.map(func(x: float) -> String: return "%.1f" % x)])
	bot.spawn(Vector3(-44, .05, 0), 0)
	brain.reset()
	game.throw_grenade(foe, Vector3(-43, .1, 1), Vector3.ZERO, 3.0)
	await ticks(175)
	var gap := bot.global_position.distance_to(Vector3(-43, .1, 1))
	check(gap > 5.0, "a bot runs from a grenade (%.1f m clear)" % gap)


func progress() -> void:
	Profile.path = "user://test_profile.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	check(Profile.owned == ["m4", "glock"] and Profile.money == 0 and Profile.level("m4") == 2, "new player has a level 2 M4, a pistol and no money")
	check(not Profile.buy("ak47"), "cannot buy without the money")
	check(not Profile.fit("m4", "comp") and not Profile.fit("ak47", "dot"), "cannot fit locked parts or parts for a rifle not owned")
	var gained: Array = Profile.earn("m4", 2500, 1800)
	check(gained == [3, 4, 5], "2,200 XP is level 5 (gained %s)" % [gained])
	check(Profile.buy("ak47") and Profile.money == 500 and Profile.equipped == "ak47" and not Profile.buy("ak47"), "buys the AK-47 once for $2,000")
	check(Profile.fit("m4", "comp") and Profile.fit("m4", "vert") and Profile.fit("m4", "holo"), "fits unlocked parts")
	check(Profile.build("m4").attachments.optic == "holo", "a new sight replaces the old one")
	check(Profile.choose_mark("m4", 1, "1a") and Profile.choose_mark("m4", 1, "1b") and Profile.build("m4").marks == {"1": "1b"}, "one upgrade per pair")
	Profile.money += 1500
	check(Profile.buy("deagle") and Profile.sidearm == "deagle" and Profile.equipped == "ak47", "a new pistol replaces the pistol, not the rifle")
	check(not Profile.fit("deagle", "vert") and Profile.carried("glock") == "deagle", "rifle parts do not fit a pistol")
	check(not Profile.choose_mark("m4", 2, "2a"), "level 12 upgrade is locked")
	Profile.earn("m4", 0, 30000)
	check(Profile.level("m4") == 20, "levels stop at 20")
	for a: String in ["long", "ext"]:
		Profile.fit("m4", a)
	check(Profile.fit("m4", "light") and Profile.build("m4").attachments.size() == 6, "every spot on a rifle can be filled")
	for id: String in Armory.for_sale():
		var full := {}
		for slot: String in Armory.slots(id):
			full[slot] = Armory.fitting(id, slot)[0].id
		check(Armory.allowed(id, {"attachments": full}).attachments == full, "%s keeps all %d parts when playing together" % [id, full.size()])
	check(Profile.fit("m4", "short"), "swapping within a full build is allowed")
	var before := JSON.stringify([Profile.money, Profile.owned, Profile.equipped, Profile.sidearm, Profile.builds])
	Profile.reset()
	Profile.load_from_disk()
	check(JSON.stringify([Profile.money, Profile.owned, Profile.equipped, Profile.sidearm, Profile.builds]) == before, "progress survives a restart")
	var f := FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 70, "owned": ["harrow", "pike", "longmere", "corbel"], "equipped": "longmere", "sidearm": "corbel",
			"xp": {"harrow": 2300, "longmere": 500}, "builds": {"harrow": {"attachments": {"optic": "holo", "grip": "vert"}, "marks": {"1": "1a"}}}}))
	f.close()
	Profile.load_from_disk()
	check(Profile.owned == ["m4", "glock", "m82", "deagle"] and Profile.equipped == "m82" and Profile.sidearm == "deagle" and Profile.level("m4") == 5
			and Profile.build("m4") == {"attachments": {"optic": "holo", "grip": "vert"}, "marks": {"1": "1a"}}, "old saves carry over to the new guns")
	f = FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	Profile.load_from_disk()
	check(Profile.owned == ["m4", "glock"] and FileAccess.file_exists(Profile.path + ".unreadable"), "a damaged save is set aside, not fatal")


func level_checks() -> void:
	await new_match()
	var space := get_world_3d().direct_space_state
	var clear := true
	var seen := 0
	for team in 2:
		for t: Transform3D in level.spawns[team]:
			var q := PhysicsShapeQueryParameters3D.new()
			var c := CapsuleShape3D.new()
			c.radius = .4
			c.height = 1.7
			q.shape = c
			q.transform.origin = t.origin + Vector3.UP * .95
			q.collision_mask = 1
			if not space.intersect_shape(q, 1).is_empty():
				clear = false
				print("      blocked spawn ", t.origin)
	for p: Transform3D in level.spawns[0]:
		for r: Transform3D in level.spawns[1]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.origin + Vector3.UP * 1.6, r.origin + Vector3.UP * 1.6, 1))
			if hit.is_empty():
				seen += 1
				print("      sees ", p.origin, " -> ", r.origin)
	check(clear, "all %d spawn points are clear" % (level.spawns[0].size() + level.spawns[1].size()))
	check(seen == 0, "no sight line between the two spawn ends (%d)" % seen)
	var map := get_world_3d().navigation_map
	var bad := 0
	for team in 2:
		for g in level.patrol_points:
			var path := NavigationServer3D.map_get_path(map, level.spawns[team][2].origin, g, true)
			if path.is_empty() or Vector2(path[-1].x - g.x, path[-1].z - g.z).length() > 1.6 or absf(path[-1].y - g.y) > .6:
				bad += 1
				if team == 0:
					print("      unreachable ", g, " ends ", path[-1] if path.size() else "none")
	check(bad == 0, "every patrol point can be reached from both ends (%d bad)" % bad)


## Throw soldiers at every edge, from the ground and from the tops of things.
func escape() -> void:
	await new_match()
	var brains := []
	var starts: Array[Vector3] = []
	for i in 60:
		var a := TAU * i / 60.0
		starts.append(Vector3(cos(a) * (level.half.x - 1.5), .1, sin(a) * (level.half.y - 1.5)))
	for x: float in [-38, -30, -12, 0, 12, 30, 38]:
		starts.append(Vector3(x, 5.6, 28.5))
		starts.append(Vector3(x, 4.4, -25.5))
		starts.append(Vector3(x, 12, 0))
		starts.append(Vector3(x, 25, -31))
	for i in starts.size():
		var s := game.add_soldier("R%d" % i, 0, false)
		s.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
		var b := Script_.new()
		game.brains[s] = b
		brains.append(b)
		s.spawn(starts[i], 0)
	var worst := Vector3.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for round_i in 40:
		for i in brains.size():
			var c: PlayerCommand = brains[i].cmd
			var p: Vector3 = game.soldiers[i].global_position
			# Mostly straight out through the nearest edge, sometimes sideways along it.
			var out := Vector3(signf(p.x), 0, 0) if level.half.x - absf(p.x) < level.half.y - absf(p.z) else Vector3(0, 0, signf(p.z))
			c.yaw = atan2(-out.x, -out.z) + rng.randf_range(-1.3, 1.3)
			c.move = Vector2(rng.randf_range(-.4, .4), 1)
			c.sprint = true
			c.jump = true
			c.jump_held = rng.randf() < .7
			c.slide = rng.randf() < .3
		for k in 30:
			await ticks(1)
			for s in game.soldiers:
				worst = worst.max(s.global_position.abs())
	check(game.rescues == 0 and worst.x < level.half.x and worst.z < level.half.y, "%d runners never got out: furthest x %.2f, z %.2f, height %.1f" % [brains.size(), worst.x, worst.z, worst.y])


func bot_round() -> void:
	await new_match()
	var total := [0]
	var ways := {}
	game.killed.connect(func(_v: Soldier, _k: Soldier, _h: bool, how: String) -> void: ways[how] = ways.get(how, 0) + 1)
	var drawn := [0]
	var blasts := [0]
	game.exploded.connect(func(_at: Vector3, _size: float) -> void: blasts[0] += 1)
	for i in 10:
		var s := game.add_soldier("Bot%d" % i, i % 2, true)
		var b := BotBrain.new(s, game, .4)
		game.brains[s] = b
		s.damaged.connect(func(_a: float, from: Vector3) -> void: b.hurt_from(from))
		s.fired.connect(func(from: Vector3, _h: Array) -> void:
			total[0] += 1
			drawn[0] += s.state.slot
			for other: Soldier in game.brains:
				game.brains[other].hear(from, s.state.team))
	game.spawned.connect(func(s: Soldier) -> void: game.brains[s].reset())
	for s in game.soldiers:
		game.respawn(s)
	var still := {}
	var stuck := 0
	var t := 0
	while not game.over and t < 60 * 240:
		await ticks(1)
		t += 1
		if t % 300 == 0:
			for s in game.soldiers:
				var brain: BotBrain = game.brains[s]
				if s.state.alive and brain._cover == null and brain._watch <= 0.0 and still.has(s) and still[s].distance_to(s.global_position) < .4:
					stuck += 1
					print("      idle 5 s at ", s.global_position)
				still[s] = s.global_position
	check(game.over, "5 v 5 bots finish a round: %s in %d s, %d shots (%d by pistol), %d grenades, kills %s" % [game.score, t / 60, total[0], drawn[0], blasts[0], ways])
	check(stuck <= 3 and game.rescues == 0, "bots keep moving (%d idle spells)" % stuck)
