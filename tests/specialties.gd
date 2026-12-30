extends Node3D
## The specialties of an operation in a round: marking enemies, decoys and mines.
## Run: godot --headless --fixed-fps 60 --path . res://tests/specialties.tscn
## With `-- draw`, or only one of them as in `-- draw mines`, it plays bots with and without decoys and mines and prints what that changes.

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
	if "draw" in OS.get_cmdline_user_args():
		await draw()
	else:
		for part: String in ["none", "spotter", "loud", "decoy", "with_pouch", "both", "sapper", "blasts", "drawn", "quiet", "two_rifles", "beacon"]:
			await call(part)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func fresh() -> void:
	if game:
		game.queue_free()
		await ticks(1)
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	add_child(game)
	level.begin(game)


## Two who stand facing each other, 12 m apart.
func stage(specialties := [], tools := [], throws := "frag") -> Array:
	await fresh()
	var out := [game.add_soldier("A", 0, false), game.add_soldier("E", 1, false)]
	for s: Soldier in out:
		game.brains[s] = Hand.new()
	game.outfit(out[0], {"throw": throws, "gear": {}, "tools": tools, "specialties": specialties})
	out[0].spawn(OPEN, PI)
	out[1].spawn(OPEN + Vector3(0, 0, 12), 0)
	game.brains[out[0]].cmd.yaw = PI
	await ticks(5)
	return out


func counts(s: Soldier) -> Array:
	return [s.state.grenades, s.state.specials, s.state.flashes, s.state.devices.values().reduce(func(a: int, b: int) -> int: return a + b, 0)]


func press(s: Soldier, key: String, down: int, after: int) -> void:
	game.brains[s].cmd.set(key, true)
	await ticks(down)
	game.brains[s].cmd.set(key, false)
	await ticks(after)


func none() -> void:
	var all := await stage()
	game.brains[all[0]].cmd.aim = true
	await press(all[0], "device", 90, 10)
	check(game.devices.mines.is_empty() and game.devices.marks.is_empty() and counts(all[0]) == [2, 0, 0, 0] and not all[0].state.busy(), "without a specialty nothing of it happens")
	check(not Shop.allowed_kit({"specialties": ["sapper"]}).has("specialties"), "another computer cannot bring one along")


func spotter() -> void:
	var all := await stage(["spotter"])
	var cmd: PlayerCommand = game.brains[all[0]].cmd
	var news := []
	game.devices.spotted.connect(func(v: Soldier, by: Soldier) -> void: news.append([v, by]))
	await ticks(100)
	check(news.is_empty(), "looking without aiming marks nobody")
	cmd.aim = true
	await ticks(45)
	check(news.is_empty() and game.devices.spotting(all[0]) > .2, "nor does aiming for less than a second")
	await ticks(50)
	check(news == [[all[1], all[0]]] and game.devices.marked(all[1], 0) and not game.devices.marked(all[1], 1), "after a second the enemy is marked, for their own team only")
	cmd.yaw = PI + .5
	await ticks(60)
	check(game.devices.marked(all[1], 0) and game.devices.spotting(all[0]) == 0.0, "and stays marked when they look away")
	await ticks(8 * 60)
	check(not game.devices.marked(all[1], 0), "for eight seconds")
	game.start_smoke(OPEN + Vector3(0, 1, 6), game.tick)
	await ticks(90)
	cmd.yaw = PI
	await ticks(120)
	check(not game.devices.marked(all[1], 0), "nobody is marked through smoke")
	all = await stage(["spotter"])
	game.brains[all[0]].cmd.aim = true
	await ticks(100)
	game.apply_damage(all[1], all[0], 500, false)
	await ticks(2)
	check(game.devices.marks.is_empty(), "a mark ends with whoever had it")


func loud() -> void:
	var all := await stage(["spotter"])
	check(is_equal_approx(all[0].heard_from(), WeaponStats.HEARD_FROM * 1.6) and all[1].heard_from() == WeaponStats.HEARD_FROM, "a spotter's shots are heard from farther away, nobody else's")


func decoy() -> void:
	var all := await stage(["decoy"])
	check(counts(all[0]) == [1, 0, 0, 1], "a decoy takes the place of one frag")
	var kinds := []
	var shots := [0]
	var ended := [0]
	game.grenade_thrown.connect(func(g: Grenade) -> void: kinds.append(g.kind))
	game.devices.decoy_shot.connect(func(_d: Devices.Decoy) -> void: shots[0] += 1)
	game.devices.decoy_ended.connect(func(_d: Devices.Decoy) -> void: ended[0] += 1)
	await press(all[0], "device", 40, 110)
	check(kinds == ["decoy"] and game.devices.decoys.size() == 1 and counts(all[0]) == [1, 0, 0, 0], "it is thrown like a grenade, and starts where it comes to lie")
	check(all[1].state.health == 100.0 and all[1].state.blind == 0.0, "and hurts nobody")
	await ticks(9 * 60)
	check(ended[0] == 1 and shots[0] > 25, "for nine seconds it fires bursts: %d shots" % shots[0])
	await press(all[0], "device", 40, 60)
	check(kinds.size() == 1, "there is one in a life")
	all[0].spawn(OPEN, PI)
	check(counts(all[0]) == [1, 0, 0, 1], "and another in the next")
	all = await stage(["decoy"], [], "smoke")
	check(counts(all[0]) == [0, 1, 0, 1], "with a smoke grenade as well no frag is left")


func with_pouch() -> void:
	var all := await stage(["decoy"], ["pouch"])
	check(counts(all[0]) == [1, 1, 1, 1], "with a full pouch there is one of each")
	var kinds := []
	game.grenade_thrown.connect(func(g: Grenade) -> void: kinds.append(g.kind))
	for k: String in ["flash", "device", "special", "grenade"]:
		await press(all[0], k, 40, 60)
	check(kinds == ["flash", "decoy", "smoke", "frag"] and counts(all[0]) == [0, 0, 0, 0], "and each key throws its own: %s" % [kinds])
	all = await stage(["sapper"], ["pouch"])
	check(counts(all[0]) == [0, 1, 1, 2], "a sapper's pouch has no frags")


func both() -> void:
	var all := await stage(["spotter", "decoy"])
	check(all[0].state.devices == {"decoy": 1} and counts(all[0])[0] == 1, "a spotter with a decoy has that on the first key")
	all = await stage(["sapper", "decoy"])
	var st: PlayerState = all[0].state
	check(st.devices == {"sapper": 2, "decoy": 1} and st.grenades == 0, "two specialties give up what both cost")
	var kinds := []
	game.grenade_thrown.connect(func(g: Grenade) -> void: kinds.append(g.kind))
	await press(all[0], "device_2", 40, 60)
	check(kinds == ["decoy"] and st.devices == {"sapper": 2, "decoy": 0}, "the second key throws the decoy")
	await press(all[0], "device", 5, 65)
	check(game.devices.mines.size() == 1 and st.devices == {"sapper": 1, "decoy": 0}, "and the first lays a mine")


func quiet() -> void:
	for own: Array in [[], ["quiet"]]:
		var all := await stage(own)
		game.steps_heard = 9.0
		var bot := BotBrain.new(all[1], game, .5)  # it looks away, and only listens
		game.brains[all[1]] = bot
		all[1].spawn(OPEN + Vector3(0, 0, 9), PI)
		bot.reset()
		var cmd: PlayerCommand = game.brains[all[0]].cmd
		cmd.move = Vector2(0, 1)
		cmd.sprint = true
		await ticks(25)
		bot._visible = false
		bot._lost_for = 99.0
		bot._listen_for_steps()
		check((bot._lost_for == 0.0) == own.is_empty(), "%s step: the enemy %s" % ["a quiet" if own else "a usual", "does not hear it" if own else "hears someone run"])
		bot._lost_for = 99.0
		var sup := Support.new()
		sup.owner = all[1]
		sup._tell_bots(game)
		check((bot._lost_for == 0.0) == own.is_empty(), "and a recon sweep %s them" % ("misses" if own else "finds"))
		for i in 5:
			game._count_streak(all[0], "shot")
		check(all[0].state.rewards == ([0, 1, 0, 0] if own else [1, 1, 0, 0]), "five kills in a row: %s" % [all[0].state.rewards])


func two_rifles() -> void:
	Profile.path = "user://test_specialties.json"
	Profile.reset()
	Profile.specialty = "two_rifles"
	check(Profile.brought().rifle == [], "without another gun there is no second one")
	Profile.owned = ["m4", "glock", "ak47", "mp5"]
	check(Profile.brought().rifle[0] == "ak47", "with one there is")
	Profile.next_rifle_two()
	check(Profile.brought().rifle[0] == "mp5", "and it can be chosen")
	var guns := Profile.loadout()
	RoundPlan.equip(guns, Profile.brought())
	check(guns[0][0] == "m4" and guns[1][0] == "mp5", "it takes the pistol's place")
	var sent := Operation.allowed_brought(Profile.brought())
	check(sent.rifle[0] == "mp5", "another computer takes it")
	sent = Operation.allowed_brought({"specialties": ["sapper"], "rifle": ["mp5", {}]})
	check(sent.rifle == [], "but not without the specialty")
	check(Operation.allowed_brought({"specialties": ["two_rifles"], "rifle": ["rpg7", {}]}).rifle == [], "nor a launcher")
	var took := []
	for own: Array in [[], ["two_rifles"]]:
		var all := await stage(own)
		all[0].hold(1, WeaponStats.from_table("mp5"), 30, 60)
		game.brains[all[0]].cmd.slot = 1
		var n := 0
		while all[0].state.slot == 0 or all[0].state.busy():
			await ticks(1)
			n += 1
		took.append(n)
	check(took[1] > took[0] * 1.5, "swapping takes longer (%d and %d ticks)" % took)


func beacon() -> void:
	var all := await stage(["beacon"])
	var st: PlayerState = all[0].state
	var d := game.devices
	await press(all[0], "device", 60, 60)
	check(d.beacons.size() == 1 and st.devices.beacon == 0, "a beacon is set up")
	if d.beacons.is_empty():
		return
	var b: Devices.Beacon = d.beacons[0]
	all[1].spawn(OPEN + Vector3(60, 0, 40), 0)
	await ticks(2)
	check(d.returns(all[0]).size() >= 3 and d.returns(all[1]).is_empty(), "with room for their own side beside it (%d places)" % d.returns(all[0]).size())
	var back := game._pick_spawn(all[0])
	check(back.origin.distance_to(b.at) < 2.0, "that is where they come back")
	check(d.returns(all[0]).is_empty(), "the next one has to wait")
	await ticks(245)
	check(d.returns(all[0]).size() >= 3, "a few seconds")
	all[1].spawn(b.at + Vector3(0, .05, 7), 0)
	await ticks(2)
	check(d.returns(all[0]).is_empty() and d.beacons.size() == 1, "nobody comes back beside an enemy")
	var news := []
	d.beacon_gone.connect(func(_b: Devices.Beacon, broken: bool) -> void: news.append(broken))
	var bot := BotBrain.new(all[1], game, .5)
	bot._lost_for = 99.0
	game.brains[all[1]] = bot
	b.beep = game.tick
	await ticks(1)
	check(bot._last_known.distance_to(b.at) < 1.0, "the enemy hears it")
	all[1].global_position = b.at + Vector3(0, .05, 2.0)
	await ticks(2)
	check(d.beacons.is_empty() and news == [true], "one who reaches it breaks it")
	all[1].spawn(OPEN + Vector3(60, 0, 40), 0)
	for i in 2:
		all[0].spawn(OPEN + Vector3(0, 0, i * 4), PI)
		await press(all[0], "device", 60, 60)
	check(d.beacons.size() == 1 and news == [true, false], "a new one takes the place of the old")
	game.explode(d.beacons[0].at + Vector3(0, .3, 1.0), all[0], {}, "grenade", true)
	await ticks(2)
	check(d.beacons.is_empty(), "a blast breaks it too")
	check(not Operation.goes_with("beacon", "two_rifles") and Operation.goes_with("beacon", "sapper"), "only one specialty can take the place of the pistol")


func sapper() -> void:
	var all := await stage(["sapper"])
	var st: PlayerState = all[0].state
	check(counts(all[0]) == [0, 0, 0, 2], "two mines take the place of both frags")
	await press(all[0], "device", 20, 5)
	check(game.devices.mines.is_empty() and st.action == PlayerState.Act.MINE, "laying one takes time")
	await ticks(45)
	check(game.devices.mines.size() == 1 and st.devices.sapper == 1, "then it lies there")
	var m: Devices.Mine = game.devices.mines[0]
	check(m.at.distance_to(all[0].feet() + Vector3(0, 0, .8)) < .15, "just in front of them")
	all[0].global_position = m.at + Vector3.UP * .05
	await ticks(80)
	check(game.devices.mines.size() == 1, "their own side can walk over it")
	all[0].global_position = OPEN + Vector3(0, 0, -8)
	await ticks(3)
	var how := []
	game.killed.connect(func(v: Soldier, by: Soldier, _h: bool, what: String) -> void: how.append([v, by, what]))
	all[1].global_position = m.at + Vector3(0, .05, 2.5)
	await ticks(5)
	check(game.devices.mines.size() == 1, "an enemy two steps away does not set it off")
	all[1].global_position = m.at + Vector3(0, .05, 1.0)
	await ticks(3)
	check(game.devices.mines.is_empty() and how == [[all[1], all[0], "mine"]], "one who comes near does, and it kills them")
	check(st.health == 100.0, "and not the one who laid it, who is far enough away")
	for i in 3:
		all[0].spawn(OPEN + Vector3(0, 0, i * 3), PI)
		await press(all[0], "device", 5, 65)
	check(game.devices.mines.size() == 2 and game.devices.mines[0].at.z > OPEN.z + 3, "no more than two lie about; the oldest goes")
	check(game.devices.mined(game.devices.mines[0].at, 1) and not game.devices.mined(game.devices.mines[0].at, 0), "enemies do not come back beside one")
	game.brains[all[0]].cmd.jump = true
	all[0].spawn(OPEN, PI)
	await ticks(12)
	var before: int = st.devices.sapper
	await press(all[0], "device", 3, 3)
	check(st.action != PlayerState.Act.MINE and st.devices.sapper == before, "none can be laid in the air")


func blasts() -> void:
	var all := await stage(["sapper"])
	await press(all[0], "device", 5, 65)
	all[0].global_position = OPEN + Vector3(0, 0, -9)
	await ticks(70)
	game.explode(game.devices.mines[0].at + Vector3(0, .2, 1.5), all[1])
	await ticks(3)
	check(game.devices.mines.is_empty(), "a blast close by sets a mine off")


## A bot that sees nobody goes to look at a decoy.
func drawn() -> void:
	await fresh()
	var a := game.add_soldier("A", 0, false)
	var e := game.add_soldier("E", 1, true)
	game.brains[a] = Hand.new()
	var brain := BotBrain.new(e, game, .4)
	game.brains[e] = brain
	a.spawn(level.spawns[0][0].origin, 0)
	e.spawn(level.spawns[1][0].origin, 0)
	brain.reset()
	await ticks(60)
	var goal := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, e.global_position + Vector3(-22, 0, 0))
	var before := e.global_position.distance_to(goal)
	brain._visible = false
	game.devices.start_decoy(goal, a)
	await ticks(2)
	check(brain._last_known.distance_to(goal) < .1, "a bot takes it for an enemy")
	var nearest := before
	for i in 500:
		await ticks(1)
		nearest = minf(nearest, e.global_position.distance_to(goal))
	check(nearest < before * .5, "and goes to look: from %.0f to %.0f m" % [before, nearest])


## Bots against bots. A decoy, or a mine, is put where the first team's bots are, as often as a person's
## lives would allow. Prints how many of the enemy go to decoys, and what mines do.
func draw() -> void:
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a != "draw")
	for what: String in only if only else ["nothing", "decoys", "mines"]:
		await fresh()
		seed(5)
		for team in 2:
			for r: Dictionary in Sides.squad(["us", "russia"][team], team, 6):
				var s := game.add_soldier(r.name, team, true, WeaponStats.from_table(r.guns[0][0]), WeaponStats.from_table("glock"))
				game.brains[s] = BotBrain.new(s, game, .4)
		game.spawned.connect(func(s: Soldier) -> void: game.brains[s].reset())
		var by := {}
		game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, how: String) -> void:
			if v != k:
				by[how] = by.get(how, 0) + 1)
		for s in game.soldiers:
			game.respawn(s)
		var one := game.soldiers[0]
		one.kit = {"specialties": ["sapper"] if what == "mines" else []}
		var came := 0  # enemies who were 12 to 35 m from a place, and those of them who then came within 10 m
		var asked := 0
		for i in 18:  # every 10 s
			await ticks(30)
			var at := level.patrol_points[i * 7 % level.patrol_points.size()]
			if what == "decoys":
				game.devices.start_decoy(at, one)
			elif what == "mines" and one.state.on_foot():
				game.devices.lay(one)
			var near := func(s: Soldier, far: float) -> bool: return s.state.on_foot() and s.global_position.distance_to(at) < far
			var foes := game.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == 1 and near.call(s, 35.0) and not near.call(s, 12.0))
			asked += foes.size()
			for j in 57:
				await ticks(10)
				var there := foes.filter(near.bind(10.0))
				came += there.size()
				foes = foes.filter(func(s: Soldier) -> bool: return s.state.alive and s not in there)
		print("%s: %d to %d in 3 minutes; %d of %d enemies went to the place; kills by %s" % [what, game.score[0], game.score[1], came, asked, by])
