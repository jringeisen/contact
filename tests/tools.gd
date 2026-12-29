extends Node3D
## The tools of an operation in a round: a full pouch, plates and an airstrike; and what the enemy does
## differently. With `-- far` and the changes, it plays three minutes between bots and prints how they went.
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
		for part: String in ["none", "pouch", "plates", "fallen", "airstrike", "orders"]:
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
	game.outfit(out[0], {"throw": "frag", "gear": {}, "boosts": [], "tools": tools})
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
	all[0].carry_next([["m4", {}], ["glock", {}], {"throw": "flash", "gear": {}, "boosts": []}])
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
	var foes := Sides.squad("russia", 1, 6)
	Responses.arm(foes, change)
	for r: Dictionary in Sides.squad("us", 0, 6) + foes:
		var s := game.add_soldier(r.name, r.team, true, WeaponStats.from_table(r.guns[0][0]), WeaponStats.from_table("glock"))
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
	var high := 0
	var looks := 0
	for i in seconds:
		await ticks(60)
		for s in game.soldiers:
			if game.brains[s].orders.has("perched") and s.state.alive:
				looks += 1
				high += int(game.brains[s]._on_perch())
	var text := ", ".join(by.keys().map(func(g: String) -> String: return "%s %d at %.0f m" % [g, by[g][0], by[g][1] / by[g][0]]))
	print("%s in %d s: %d to %d. Enemy kills: %s. Marksmen in place %d%% of the time. Rescued %d" % [change, seconds, game.score[0], game.score[1], text, 100 * high / maxi(1, looks), game.rescues])
	if "marksmen" in change:
		check(high > 0, "marksmen get to their places")
