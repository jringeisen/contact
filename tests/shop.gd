extends Node3D
## What money buys once the guns are owned: buying, saving, what a kit does in a round, and how
## smoke and flash grenades work on people and bots.
## Run: godot --headless --fixed-fps 60 --path . res://tests/shop.tscn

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
	Profile.path = "user://test_shop.json"
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await ticks(5)
	for part: String in ["table", "finishes", "starting_over", "gear", "setups", "saving", "strangers", "throwing", "smoke", "walls", "flash", "bots", "same_again"]:
		await call(part)
	DirAccess.remove_absolute(Profile.path)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func fresh(money: int) -> void:
	Profile.reset()
	Profile.money = money


## Two who stand facing each other, 12 m apart.
func stage(kit := {}) -> Array:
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
	if kit:
		game.outfit(out[0], Shop.allowed_kit(kit))
	face(out)
	game.brains[out[0]].cmd.yaw = PI  # or the first command turns them away again
	await ticks(5)
	return out


func face(all: Array) -> void:
	all[0].spawn(OPEN, PI)
	all[1].spawn(OPEN + Vector3(0, 0, 12), 0)


func table() -> void:
	var ids := {}
	var whole := true
	for group: String in ["finishes", "gear"]:
		for row: Dictionary in Shop.table()[group]:
			whole = whole and not ids.has(row.id) and row.name != "" and int(row.price) > 0
			ids[row.id] = true
	check(whole, "%d things for sale, each with a name, a price and an id of its own" % ids.size())
	check(Shop.table().finishes.all(func(f: Dictionary) -> bool: return Materials.FINISHES.has(f.id)), "every finish can be drawn")
	check(Shop.table().gear.all(func(g: Dictionary) -> bool: return Shop.table().gear_kinds.has(g.kind)), "every piece of gear goes somewhere")


func finishes() -> void:
	fresh(3000)
	check(not Profile.buy_finish("m4", "gold") and Profile.money == 3000, "gold costs more than they have")
	check(not Profile.buy_finish("ak47", "tan"), "a gun has to be owned first")
	check(Profile.buy_finish("m4", "tan") and Profile.money == 2000 and Profile.build("m4").finish == "tan", "tan is paid for and put on")
	check(not Profile.buy_finish("m4", "tan") and Profile.money == 2000, "and not sold twice")
	check(not Profile.paint("glock", "tan"), "it is for that gun only")
	check(Profile.paint("m4", "") and not Profile.build("m4").has("finish") and Profile.paint("m4", "tan"), "it comes off and goes back on for nothing")
	# A gun that has been seen bare has a stand-in for its level's light, which the painted one must not take over.
	var bare := StandardMaterial3D.new()
	bare.set_meta("lit", ShaderMaterial.new())
	var painted: StandardMaterial3D = Materials.finished(bare, "gold").get_meta("plain")
	check(not painted.has_meta("lit") and bare.has_meta("lit"), "it still shows in a round where that gun has been seen bare")
	var plain := WeaponStats.from_table("m4", {"attachments": {}, "marks": {}})
	var gold := WeaponStats.from_table("m4", {"attachments": {}, "marks": {}, "finish": "gold", "stars": 4})
	var same := true
	for p in plain.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "build":
			same = same and plain.get(p.name) == gold.get(p.name)
	check(same, "a gold gun with four stars shoots like any other")


func starting_over() -> void:
	fresh(0)
	Profile.xp["m4"] = 10_000_000
	check(Profile.level("m4") == Armory.max_level() and Profile.can_start_over("m4"), "the highest level is what a star takes")
	Profile.money = 500
	Profile.painted["m4"] = ["tan"]
	Profile.paint("m4", "tan")
	for a: Dictionary in Armory.table().attachments:
		Profile.fit("m4", a.id)
	check(Profile.start_over("m4") and Profile.stars("m4") == 1 and Profile.money == 500 and Profile.setup_count("m4") == 2, "a star costs no money, and opens a setup")
	check(Profile.level("m4") == 1 and Profile.build("m4").attachments.is_empty() and Profile.build("m4").marks.is_empty(), "and the gun is back at level 1, bare")
	check(Profile.build("m4").finish == "tan", "but keeps its paint")
	check(not Profile.start_over("m4"), "a second star needs the levels again")
	Profile.xp["m4"] = 10_000_000
	check(Profile.start_over("m4") and Profile.stars("m4") == 2 and Profile.setup_count("m4") == 3, "and opens the last setup")
	Profile.xp["m4"] = 10_000_000
	check(Profile.start_over("m4") and Profile.setup_count("m4") == 3, "the third is for show")
	Profile.xp["m4"] = 10_000_000
	check(not Profile.can_start_over("m4"), "and there is no fourth")


func setups() -> void:
	fresh(9000)
	Profile.xp["m4"] = 10_000_000
	Profile.fit("m4", "dot")
	check(not Profile.buy_setup("ak47") and Profile.setup_count("m4") == 1 and not Profile.use_setup("m4", 1), "a gun begins with one setup")
	check(Profile.buy_setup("m4") and Profile.money == 7000 and Profile.setup_at("m4") == 1 and Profile.build("m4").attachments == {"optic": "dot"}, "the second costs $2,000 and starts as a copy")
	Profile.fit("m4", "x3")
	Profile.choose_mark("m4", 1, "1a")
	check(Profile.use_setup("m4", 0) and Profile.build("m4").attachments == {"optic": "dot"} and Profile.build("m4").marks.is_empty(), "each keeps its own attachments and upgrades")
	Profile.buy_finish("m4", "tan")
	check(Profile.buy_setup("m4") and Profile.money == 0 and Profile.setup_price("m4") == -1, "the third costs $6,000, and there is no fourth")
	Profile.use_setup("m4", 1)
	check(Profile.build("m4").finish == "tan", "paint is on the gun, whatever its setup")
	Profile.reset()
	Profile.load_from_disk()
	check(Profile.setup_count("m4") == 3 and Profile.setup_at("m4") == 1 and Profile.build("m4").attachments == {"optic": "x3"} and Profile.build("m4").marks == {"1": "1a"}, "all of it is there after a restart")
	Profile.use_setup("m4", 0)
	check(Profile.build("m4").attachments == {"optic": "dot"} and Profile.build("m4").finish == "tan", "the others too")
	Profile.start_over("m4")
	check(Profile.setup_count("m4") == 3 and Profile.setup_at("m4") == 0 and Profile.use_setup("m4", 2) and Profile.build("m4").attachments.is_empty(), "starting over empties them all")
	var f := FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": 3, "money": 100, "owned": ["m4"], "boosts": ["armor", "wings"], "builds": {"m4": {"stars": 1}},
			"setups": {"m4": {"at": 7, "bought": "x", "kept": [3, {"attachments": {"optic": "x6"}}]}, "ak47": {}, "glock": 4}}))
	f.close()
	Profile.load_from_disk()
	check(Profile.money == 1600, "a boost that was paid for and not used is paid back")
	check(Profile.setup_count("m4") == 2 and Profile.setups.size() == 1 and Profile.build("m4").attachments.is_empty(), "a star from before opens a setup, and nonsense is left out")


func gear() -> void:
	fresh(10_000)
	check(Profile.buy_gear("mask_black") and Profile.worn == {"face": "mask_black"} and Profile.money == 7500, "a mask is bought and worn")
	check(not Profile.buy_gear("mask_skull") and not Profile.wear("face", "mask_skull"), "one that was not bought is not")
	check(not Profile.wear("helmet", "mask_black"), "nor on the wrong place")
	check(Profile.buy_gear("mask_tan") and Profile.worn == {"face": "mask_tan"}, "another takes its place")
	check(Profile.wear("face", "") and Profile.worn.is_empty() and Profile.wear("face", "mask_black"), "it comes off and goes back on for nothing")


func saving() -> void:
	fresh(200_000)
	Profile.buy_finish("m4", "tiger")
	Profile.xp["glock"] = 10_000_000
	Profile.start_over("glock")
	Profile.buy_gear("gloves_red")
	Profile.choose_throw("flash")
	var left := Profile.money
	Profile.reset()
	Profile.load_from_disk()
	check(Profile.money == left and Profile.build("m4").finish == "tiger" and Profile.stars("glock") == 1 and Profile.worn == {"gloves": "gloves_red"}
			and Profile.throws == "flash", "all of it is there after a restart")
	var f := FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 5, "owned": ["m4"], "painted": {"m4": ["tan", "pink"]}, "builds": {"m4": {"attachments": {}, "marks": {}, "finish": "pink"}},
			"gear": ["crown", "mask_tan"], "worn": {"helmet": "crown", "face": "mask_tan"}, "throws": "nuke"}))
	f.close()
	Profile.load_from_disk()
	check(Profile.painted.m4 == ["tan"] and not Profile.build("m4").has("finish") and Profile.gear == ["mask_tan"] and Profile.worn == {"face": "mask_tan"}
			and Profile.throws == "frag", "what is no longer sold is left out")
	f = FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 700, "owned": ["m4", "ak47"], "xp": {"m4": 900}}))
	f.close()
	Profile.load_from_disk()
	check(Profile.money == 700 and Profile.owns("ak47") and Profile.gear.is_empty() and Profile.throws == "frag", "progress from before there was a shop still opens")


## Another computer may send anything.
func strangers() -> void:
	var nothing := Shop.allowed_kit(null)
	var safe := true
	for bad: Variant in [7, "x", [], {"throw": 3, "gear": 4}, {"throw": "nuke", "gear": {"face": ["mask_tan"], 3: null}}]:
		safe = safe and Shop.allowed_kit(bad) == nothing
	check(safe, "nonsense for a kit is a plain kit")
	var twice := Shop.allowed_kit({"throw": "smoke", "gear": {"helmet": "mask_tan"}, "boosts": ["armor"]})
	check(twice == {"throw": "smoke", "gear": {"face": "mask_tan"}}, "boosts no longer count, and gear goes where it belongs")
	var b := Armory.allowed("m4", {"attachments": {}, "marks": {}, "finish": "pink", "stars": "many"})
	check(not b.has("finish") and int(b.get("stars", 0)) == 0, "nor can a gun be painted or starred with nonsense")


func throwing() -> void:
	fresh(200)
	Profile.choose_throw("smoke")
	check(Profile.kit().throw == "smoke", "smoke is carried while there is money for it")
	var all := await stage(Profile.kit())
	var a: Soldier = all[0]
	check(a.state.specials == 1 and a.state.grenades == 1, "in place of one of the frags")
	check(Profile.pay_throw("smoke") == 150 and Profile.money == 50 and Profile.kit().throw == "frag", "it is paid for as it is thrown, and then the money is gone")
	var thrown := []
	var blasts := [0]
	game.grenade_thrown.connect(func(g: Grenade) -> void: thrown.append(g.kind))
	game.exploded.connect(func(_at: Vector3, _size: float) -> void: blasts[0] += 1)
	var c: PlayerCommand = game.brains[a].cmd
	c.yaw = PI
	c.special = true
	await ticks(40)
	c.special = false
	await ticks(60 * 4)
	check(thrown == ["smoke"] and a.state.specials == 0 and a.state.grenades == 1, "F throws it")
	check(game.smokes.size() == 1 and blasts[0] == 0, "and it smokes instead of blowing up")
	c.special = true
	await ticks(60)
	c.special = false
	await ticks(60)
	check(thrown.size() == 1, "there is only one")
	c.grenade = true
	await ticks(40)
	c.grenade = false
	await ticks(60 * 5)
	check(thrown == ["smoke", "frag"] and blasts[0] == 1, "G still throws a frag")


func smoke() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	var bot := BotBrain.new(a, game, 1.0)
	check(bot.can_see(e), "a bot sees 12 m across open ground")
	game.go_off("smoke", OPEN + Vector3(0, .05, 6), a)
	check(bot.can_see(e), "smoke that has just begun hides nobody")
	await ticks(90)
	check(not bot.can_see(e) and game.smoky(e.eye(), a.eye()), "a moment later it hides both from each other")
	e.spawn(OPEN + Vector3(0, 0, 3), 0)
	check(bot.can_see(e), "but not someone in front of it")
	e.spawn(OPEN + Vector3(0, 0, 12), 0)
	var before := e.state.health
	var c: PlayerCommand = game.brains[a].cmd
	c.yaw = PI
	c.pitch = -.04
	c.aim = true
	await ticks(30)
	c.fire = true
	await ticks(20)
	c.fire = false
	check(e.state.health < before, "bullets go through it (%.0f damage)" % (before - e.state.health))
	face(all)
	await ticks(60 * 15)
	check(game.smokes.is_empty() and bot.can_see(e), "and it blows away")


## A wall holds it in: it must not come out on the other side.
func walls() -> void:
	await stage()
	var space := get_world_3d().direct_space_state
	var found := false
	for x in range(-44, 44, 2):
		for z in range(-28, 28, 2):
			var at := Vector3(x, 1.0, z)
			var way := Vector3(1, 0, 0)
			var solid := true
			var d := INF
			for off: Vector3 in [Vector3.ZERO, Vector3(0, .95, 0), Vector3(0, -.8, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var clear_there := off == Vector3.ZERO or game.clear(at, at + off)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + off, at + off + way * 3.0, Soldier.LAYER_WORLD))
				solid = solid and clear_there and not hit.is_empty() and absf(hit.normal.x) > .99
				if solid:
					d = minf(d, hit.position.x - x) if d != INF else hit.position.x - x
					solid = absf(hit.position.x - x - d) < .02
			if not solid or d < 1.0:
				continue
			var s := Smoke.new(at, 0)
			s.fit(get_world_3d())
			found = true
			check(absf(s.high.x - x - d) < .05, "a wall %.1f m away stops it there (%.1f)" % [d, s.high.x - x])
			check(s.through(at + Vector3(d + .1, 0, -4), at + Vector3(d + .1, 0, 4), 300) == 0.0, "and the other side stays clear")
			return
	check(found, "found a wall to try it on")


func flash() -> void:
	var all := await stage()
	var a: Soldier = all[0]
	var e: Soldier = all[1]
	var mate := game.add_soldier("M", 0, false)
	game.brains[mate] = Hand.new()
	mate.spawn(OPEN + Vector3(2, 0, 0), PI)
	e.spawn(OPEN + Vector3(0, 0, 12), 0)
	await ticks(3)
	var spot := e.global_position + Vector3(0, .5, -4)
	game.go_off("flash", spot, a)
	var full: float = Shop.grenade("flash").blind_s
	check(e.state.blind > full * .95, "blinds an enemy who looks at it (%.1f s)" % e.state.blind)
	check(a.state.blind > .5 and mate.state.blind == 0, "and whoever threw it (%.1f s), but not their team" % a.state.blind)
	await ticks(60)
	check(absf(e.state.blind - full + 1.0) < .15, "it wears off")
	e.spawn(OPEN + Vector3(0, 0, 12), PI)
	await ticks(2)
	check(e.state.blind == 0, "and is gone after coming back")
	game.brains[e].cmd.yaw = PI
	await ticks(2)
	game.go_off("flash", spot, a)
	check(e.state.blind > 0 and e.state.blind < full * .3, "much less from behind (%.1f s)" % e.state.blind)
	e.state.blind = 0
	game.go_off("flash", e.global_position + Vector3(0, -3, -4), a)
	check(e.state.blind == 0, "nothing through the ground")
	game.brains[e].cmd.yaw = 0.0
	await ticks(2)
	game.start_smoke(OPEN + Vector3(0, 1, 5), game.tick)
	await ticks(90)
	e.state.blind = 0
	game.go_off("flash", OPEN + Vector3(0, 1, 0), a)
	check(e.state.blind == 0, "nor through smoke")


## What bots do to someone in the open in 3 s: with nothing, blinded, and with smoke between.
## Bots roll dice, so it is the sum over many duels that counts.
func bots() -> void:
	const DUELS := 12
	var got := {}
	for how: String in ["plain", "blind", "smoke"]:
		var hurt := [0.0]
		var shots := [0]
		var each := []
		for n in DUELS:
			var all := await stage()
			var a: Soldier = all[0]
			var e: Soldier = all[1]
			if how == "smoke":
				game.start_smoke(OPEN + Vector3(0, 1, 6), game.tick)
				await ticks(60)
			game.brains[a] = BotBrain.new(a, game, 1.0)
			game.brains[a].reset()  # as after a spawn, so that it looks where it stands
			e.damaged.connect(func(amount: float, _from: Vector3) -> void:
				hurt[0] += amount
				e.state.health = 100.0)
			a.fired.connect(func(_f: Vector3, _h: Array) -> void: shots[0] += 1)
			var before: float = hurt[0]
			for i in 60 * 3:
				if how == "blind":
					a.state.blind = 2.0
				await ticks(1)
			each.append(roundi(hurt[0] - before))
		got[how] = [hurt[0] / DUELS, shots[0]]
		print("      %s: %s" % [how, each])
	check(got.plain[0] > 100, "a bot kills someone in the open (%.0f damage in 3 s)" % got.plain[0])
	check(got.blind == [0.0, 0], "a blinded one does not fire")
	check(got.smoke[0] < got.plain[0] * .4, "smoke protects from most of it (%.0f damage)" % got.smoke[0])


## The player's own computer replays what it did; the new parts must come out the same.
func same_again() -> void:
	var all := await stage({"throw": "flash", "gear": {}})
	var a: Soldier = all[0]
	var c: PlayerCommand = game.brains[a].cmd
	c.special = true
	await ticks(30)
	var kept := a.save()
	check(a.state.special_held and a.holds_grenade(), "a flash grenade is in the hand")
	c.special = false
	await ticks(60)
	var after := [a.state.specials, a.state.grenades, a.state.special_held]
	a.load_save(kept)
	check(a.state.specials == 1 and a.state.special_held, "going back in time puts it back")
	await ticks(60)
	check([a.state.specials, a.state.grenades, a.state.special_held] == after and after[0] == 0, "and playing on gives the same again")
