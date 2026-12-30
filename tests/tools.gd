extends Node3D
## The tools of an operation in a round: a full pouch, plates and an airstrike; and what the enemy does
## differently. With `-- far` and the changes, it plays three minutes between bots and prints how they went;
## with `points` among them, for points.
## Run: godot --headless --fixed-fps 60 --path . res://tests/tools.tscn

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd
	func reset() -> void:
		pass

const OPEN := Vector3(-44, .05, -28)

var level: Level
var game: Match
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await ticks(5)
	if "far" in OS.get_cmdline_user_args():
		await bots(Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a != "far"), 180)
	else:
		for part: String in ["none", "pouch", "plates", "fallen", "airstrike", "trade", "heavies", "air", "orders"]:
			await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


## Two who stand facing each other, 12 m apart.
func stage(tools := []) -> Array:
	if game:
		game.queue_free()
		await ticks(1)
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	add_child(game)
	var out := [game.add_soldier("A", 0, false), game.add_soldier("E", 1, false)]
	for s: Soldier in out:
		game.brains[s] = Hand.new()
	game.outfit(out[0], {"throw": "frag", "gear": {}, "tools": tools})
	place(out)
	await ticks(5)
	return out


func place(all: Array) -> void:
	all[0].spawn(OPEN, PI)
	all[1].spawn(OPEN + Vector3(0, 0, 12), 0)
	game.brains[all[0]].cmd.yaw = PI


func none() -> void:
	var all := await stage()
	var cmd: PlayerCommand = game.brains[all[0]].cmd
	cmd.flash = true
	cmd.plate = true
	await ticks(90)
	var st: PlayerState = all[0].state
	check(st.armor == 0.0 and st.plates == 0 and st.flashes == 0 and not st.busy(), "without the tools, their keys do nothing")
	check(Shop.allowed_kit({"tools": ["plates"]}).get("tools", []) == [], "another computer cannot bring tools along")


func pouch() -> void:
	var all := await stage(["pouch"])
	var st: PlayerState = all[0].state
	var cmd: PlayerCommand = game.brains[all[0]].cmd
	check([st.grenades, st.specials, st.flashes] == [2, 1, 1], "a full pouch: two frags, a smoke and a flash")
	var thrown := []
	game.grenade_thrown.connect(func(g: Grenade) -> void: thrown.append(g.kind))
	for key: String in ["special", "flash", "grenade", "flash", "special", "grenade"]:
		cmd.set(key, true)
		await ticks(40)
		cmd.set(key, false)
		await ticks(60)
	check(thrown == ["smoke", "flash", "frag", "frag"], "each key throws its own, while there are any: %s" % [thrown])
	all[0].carry_next([["m4", {}], ["glock", {}], {"throw": "flash", "gear": {}}])
	all[0].spawn(OPEN, PI)
	check([st.grenades, st.specials, st.flashes, all[0].special_kind()] == [2, 1, 1, "smoke"], "the next life has it again, whatever the armory did meanwhile")


func plates() -> void:
	var all := await stage(["plates"])
	var st: PlayerState = all[0].state
	var cmd: PlayerCommand = game.brains[all[0]].cmd
	check(st.plates == 2 and st.armor == 0.0, "two plates to begin with, and none fitted")
	cmd.plate = true
	cmd.fire = true
	await ticks(2)
	cmd.plate = false
	var shots := st.shots_fired
	await ticks(50)
	check(st.armor == 0.0 and st.shots_fired == shots, "fitting one takes time, without shooting")
	cmd.fire = false
	await ticks(25)
	check(st.armor == 50.0 and st.plates == 1, "then it holds 50 damage")
	cmd.plate = true
	await ticks(200)
	cmd.plate = false
	check(st.armor == 100.0 and st.plates == 0, "and the second another 50")
	game.apply_damage(all[0], all[1], 70, false)
	check(st.health == 100.0 and st.armor == 30.0, "they take the damage first")
	game.apply_damage(all[0], all[1], 200, false)
	await ticks(200)
	check(st.alive and st.armor == 0.0 and st.plates == 2, "the next life starts with two to fit again")


func fallen() -> void:
	var all := await stage(["plates"])
	var st: PlayerState = all[0].state
	game.apply_damage(all[1], all[0], 200, false)
	check(game.plates.size() == 1, "an enemy they drop leaves a plate")
	all[0].global_position = game.plates[0][0] + Vector3.UP * .05
	await ticks(5)
	check(st.plates == 2 and game.plates.size() == 1, "which stays there while they carry two")
	st.plates = 0
	await ticks(3)
	check(st.plates == 1 and game.plates.is_empty(), "and is theirs when they need it")
	all[1].spawn(OPEN + Vector3(0, 0, 12), 0)
	game.apply_damage(all[1], all[0], 200, false)
	all[0].spawn(OPEN, PI)
	await ticks(Match.PLATE_LIES * 60 + 5)
	check(game.plates.filter(func(p: Array) -> bool: return p[1] < game.tick).is_empty(), "after a while it is gone")
	all = await stage()
	game.apply_damage(all[1], all[0], 200, false)
	check(game.plates.is_empty(), "without the tool nothing is left")


func airstrike() -> void:
	var all := await stage(["airstrike"])
	check(all[0].state.rewards == [0, 1, 0, 0], "one airstrike is ready")
	all[0].spawn(OPEN, PI)
	check(all[0].state.rewards == [0, 1, 0, 0], "not one more in each life")


func orders() -> void:
	await bots(["marksmen", "rush"], 40)
	await bots(["heavies", "air_defense"], 20)
	await bots(["smoke", "points"], 60)


func trade() -> void:
	var all := await stage(["trade"])
	var st: PlayerState = all[0].state
	var cmd: PlayerCommand = game.brains[all[0]].cmd
	var news := []
	game.traded.connect(func(_s: Soldier, kind: int) -> void: news.append(kind))
	st.rewards = [1, 1, 0, 0]
	cmd.trade = true
	await ticks(1)
	check(news.is_empty() and st.rewards == [1, 1, 0, 0], "two different rewards cannot be traded")
	st.rewards = [3, 1, 0, 0]
	await ticks(1)
	check(st.rewards == [1, 2, 0, 0], "two recon sweeps make an airstrike")
	await ticks(1)
	check(st.rewards == [1, 0, 1, 0] and news == [1, 2], "two airstrikes a helicopter")
	st.rewards = [0, 0, 0, 2]
	await ticks(2)
	check(st.rewards == [0, 0, 0, 2], "there is nothing above a barrage")
	all = await stage()
	all[0].state.rewards = [2, 0, 0, 0]
	game.brains[all[0]].cmd.trade = true
	await ticks(2)
	check(all[0].state.rewards == [2, 0, 0, 0], "without the tool the key does nothing")


func heavies() -> void:
	var all := await stage()
	game.outfit(all[1], {"throw": "frag", "gear": {}, "fitted": 2})
	place(all)
	await ticks(3)
	check(all[1].state.armor == 100.0 and all[1].state.plates == 0, "a heavy comes with two plates fitted")
	game.apply_damage(all[1], all[0], 150, false)
	check(all[1].state.alive and all[1].state.health == 50.0, "which take damage first")
	game.apply_damage(all[1], all[0], 100, false)
	check(game.plates.map(func(p: Array) -> bool: return p[3]) == [false, true], "and leaves a plate and a pack of Supply")
	var got := []
	game.plate_taken.connect(func(p: Array, by: Soldier) -> void: got.append([p[3], by]))
	all[0].global_position = game.plates[1][0] + Vector3.UP * .05
	await ticks(3)
	check(got.has([true, all[0]]) and got.has([false, all[0]]) and all[0].state.plates == 1, "both are picked up by walking there")
	game.brains[all[0]].cmd.plate = true
	await ticks(75)
	check(all[0].state.armor == 50.0, "and the plate can be fitted without the tool")
	# A bot with that order goes on firing for a while at where someone was.
	var brain := BotBrain.new(all[1], game, .5)
	brain.orders = {"suppress": 2.5}
	game.brains[all[1]] = brain
	all[1].state.is_bot = true
	place(all)
	brain.reset()
	for i in 200:
		all[0].state.health = 100
		await ticks(1)
		if brain._seen_for > .5:
			break
	check(brain._visible, "a machine gunner sees them")
	all[0].global_position = Vector3(0, -50, 0)
	all[0].state.alive = false
	var before: int = all[1].state.shots_fired
	all[0].state.respawn_in = 99
	await ticks(150)
	check(all[1].state.shots_fired - before >= 8, "and goes on firing there once they are gone: %d shots" % (all[1].state.shots_fired - before))


## Two with launchers against a helicopter that nobody rides.
func air() -> void:
	var downed := 0
	var after := []
	for i in 8:
		seed(i)
		if game:
			game.queue_free()
			await ticks(1)
		game = Match.new()
		game.level = level
		game.score_limit = 9999
		add_child(game)
		level.begin(game)
		var owner_ := game.add_soldier("A", 0, true)
		game.brains[owner_] = Hand.new()
		owner_.spawn(level.spawns[0][0].origin, 0)
		for n in 2:
			var s := game.add_soldier("E%d" % n, 1, true, null, WeaponStats.from_table("rpg7"))
			var brain := BotBrain.new(s, game, .5)
			brain.orders = {"downs_air": true}
			game.brains[s] = brain
			s.spawn(level.spawns[1][n].origin, 0)
			brain.reset()
		owner_.state.rewards[Support.Kind.HELICOPTER] = 1
		var ended := []
		game.support_ended.connect(func(_sup: Support, by: Soldier) -> void: ended.append(by))
		game.use_reward(owner_, Support.Kind.HELICOPTER)
		var began := game.tick
		while ended.is_empty() and game.tick - began < 3000:
			await ticks(1)
		if ended and ended[0]:
			downed += 1
			after.append(snappedf((game.tick - began) / 60.0, .1))
	print("      brought down %d of 8 helicopters, after %s s" % [downed, after])
	check(downed >= 2, "bots with launchers bring down helicopters")
	check(after.all(func(s: float) -> bool: return s > 7.0), "but not before it has had some time")


## Six against six, of whom the second team has these changes.
func bots(change: Array, seconds: int) -> void:
	if game:
		game.queue_free()
		await ticks(1)
	seed(3)
	game = Match.new()
	game.level = level
	game.sides = ["us", "russia"]
	game.score_limit = 9999
	add_child(game)
	level.begin(game)
	if "points" in change:
		change.erase("points")
		game.set_mode("points")
	game.steps_heard = Operation.table().steps_heard_m
	var smokes := []
	game.smoke_began.connect(func(c: Smoke) -> void:
		smokes.append(game.points.map(func(p: ControlPoint) -> float: return p.at.distance_to(c.at)).min() if game.points else 99.0))
	var foes := Sides.squad("russia", 1, 6)
	Responses.arm(foes, change)
	for r: Dictionary in Sides.squad("us", 0, 6) + foes:
		var s := game.add_soldier(r.name, r.team, true, WeaponStats.from_table(r.guns[0][0]), WeaponStats.from_table(r.guns[1][0]))
		if r.guns.size() > 2:
			game.outfit(s, r.guns[2])
		var brain := BotBrain.new(s, game, .4)
		brain.orders = r.get("orders", {})
		game.brains[s] = brain
	game.spawned.connect(func(s: Soldier) -> void: game.brains[s].reset())
	var by := {}  # gun -> [kills, metres]
	game.killed.connect(func(victim: Soldier, killer: Soldier, _h: bool, _how: String) -> void:
		if killer.state.team == 1 and victim != killer:
			var row: Array = by.get_or_add(killer.guns[0].id, [0, 0.0])
			row[0] += 1
			row[1] += victim.global_position.distance_to(killer.global_position))
	for s in game.soldiers:
		game.respawn(s)
	var birds := [0, 0]
	game.support_called.connect(func(sup: Support) -> void: birds[0] += int(sup.kind == Support.Kind.HELICOPTER and sup.owner.state.team == 0))
	game.support_ended.connect(func(sup: Support, by: Soldier) -> void: birds[1] += int(by != null and sup.owner.state.team == 0))
	var high := 0
	var looks := 0
	for i in seconds:
		await ticks(60)
		for s in game.soldiers:
			if game.brains[s].orders.has("perched") and s.state.alive:
				looks += 1
				high += int(game.brains[s]._on_perch())
	var text := ", ".join(by.keys().map(func(g: String) -> String: return "%s %d at %.0f m" % [g, by[g][0], by[g][1] / by[g][0]]))
	print("      helicopters of the first team: %d called, %d shot down" % birds)
	print("%s in %d s: %d to %d. Enemy kills: %s. Marksmen in place %d%% of the time. Rescued %d" % [change, seconds, game.score[0], game.score[1], text, 100 * high / maxi(1, looks), game.rescues])
	if smokes:
		print("      %d smokes, %.0f m from the nearest point on average" % [smokes.size(), smokes.reduce(func(a: float, b: float) -> float: return a + b) / smokes.size()])
	if "smoke" in change:
		check(smokes.size() > 0 and smokes.reduce(func(a: float, b: float) -> float: return a + b) / smokes.size() < 14.0, "they throw smoke, mostly near the points")
	if "marksmen" in change:
		check(high > 0, "marksmen get to their places")
