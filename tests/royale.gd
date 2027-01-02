extends Node3D
## Closing Ground without a picture: the flight and the fall, what lies about, armor, the area, who wins, and cars.
## Run: godot --headless --fixed-fps 60 --path . res://tests/royale.tscn [-- drop loot plates marks told wounded aid odds radio recall power area cars nav mates bots]
## Each part can run by itself, and all but "bots" run when none is named. "bots" plays whole rounds between bots;
## SALTS says which, and tests/rounds.py plays many at once and sums them up. With PEOPLE=1 a bot plays as if it were a person, whom its squad goes along with.

class Hand extends RefCounted:
	var c := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		var now := c
		c = PlayerCommand.new()
		for key: String in ["move", "yaw", "pitch", "slot", "fire", "jump_held"]:
			c.set(key, now.get(key))
		return now
	func reset() -> void:
		pass

## Jumps after some time and steers one way; opens its parachute by itself or leaves that to the rules.
class Jumper extends RefCounted:
	var me: Soldier
	var at := 0.0
	var turn := 0.0
	var opens := INF
	var log := []
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = turn
		c.pitch = -.3
		var st := me.state
		if st.move == PlayerState.Move.RIDE:
			c.jump = me.game.tick >= at
		elif st.flying():
			c.move = Vector2(0, 1)
			c.jump = st.move == PlayerState.Move.FALL and st.move_time > opens
		return c
	func reset() -> void:
		pass

var fails := 0
var level: Level
var game: Match


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Shoots someone until they are dead, whether or not they would only be wounded at first.
func finish(v: Soldier, by: Soldier) -> void:
	game.apply_damage(v, by, 999, false)
	if v.state.wounded:
		game.royale.downs[v].tick -= Royale.GRACE
		game.apply_damage(v, by, 999, false)


func start(p_salt: int, people := 1) -> void:
	if game:
		game.free()
		await get_tree().physics_frame
	game = Match.new()
	game.level = level
	game.salt = p_salt
	game.sides = Royale.uniforms("us")
	game.set_mode("royale")
	add_child(game)
	var rows := []
	for i in people:
		rows.append({"name": "P%d" % i, "team": 0, "bot": false, "guns": [["m4", {"finish": "tiger"}], ["glock", {}], {"gear": {}}]})
	for r: Dictionary in Royale.roster(rows, true, "us"):
		var s := game.add_soldier(r.name, r.team, r.bot, WeaponStats.from_table(""), WeaponStats.from_table(""))
		if r.guns.size() > 2:
			game.outfit(s, r.guns[2])
		game.brains[s] = Hand.new()
	for s in game.soldiers:
		game.respawn(s)


## Puts everyone on the ground: a far away from b, the rest far from both.
func land(places: Array) -> void:
	for i in game.soldiers.size():
		var p: Vector3 = places[i] if i < places.size() else Vector3(-60 + i * 4.0, 0, 90)
		p.y = level.floor_at(p) + .05
		game.soldiers[i].spawn(p, 0)
		game.soldiers[i].state.grenades = 0


func _ready() -> void:
	var parts := Array(OS.get_cmdline_user_args())
	if parts.is_empty():
		parts = ["drop", "loot", "plates", "marks", "told", "wounded", "aid", "odds", "radio", "recall", "power", "area", "cars", "nav", "mates"]
	level = Levels.make("island")
	add_child(level)
	await ticks(3)
	for p: String in parts:
		print("# " + p)
		await call("_" + p)
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)


func _drop() -> void:
	await start(1)
	check(game.soldiers.size() == 24 and range(8).all(func(k: int) -> bool: return game.royale.squad(k).size() == 3), "24 soldiers in 8 squads of three")
	check(game.soldiers.all(func(s: Soldier) -> bool: return s.weapon.unarmed() and s.guns[1].unarmed() and s.state.grenades == 0), "with nothing in their hands")
	check(game.soldiers[0].max_health() == 100.0, "and no boosts")
	var bad := []
	var slowest := 0.0
	var open_far := 0.0
	var glide := 0.0
	for salt in [1, 2, 3, 4, 5, 6]:
		await start(salt)
		var r := game.royale
		var rng := RandomNumberGenerator.new()
		rng.seed = salt
		var left_at := {}
		var fell := {}
		for s in game.soldiers:
			var j := Jumper.new()
			j.me = s
			j.at = lerpf(0.0, r.off_land * 60 * 1.05, rng.randf())
			j.turn = rng.randf() * TAU
			j.opens = rng.randf_range(.5, 9.0)
			game.brains[s] = j
			left_at[s] = [Vector3.INF, 0]
			s.moved.connect(func(how: String) -> void:
				if how == "leap":
					left_at[s] = [s.global_position, game.tick]
				elif how == "chute":
					fell[s] = s.global_position)
		for t in 60 * 95:
			await get_tree().physics_frame
			if game.soldiers.all(func(s: Soldier) -> bool: return not s.state.flying()) and t > 100:
				break
		for s in game.soldiers:
			var p := s.global_position
			if s.state.flying() or not s.state.alive or level.inland(p) < -12.0 or p.y < level.floor_at(p) - .1 or not s.fits(p, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD):
				bad.append([salt, s.state.name, p.snappedf(.1), PlayerState.Move.keys()[s.state.move], snappedf(level.inland(p), .1)])
			if fell.has(s):
				var way: Vector3 = p - fell[s]
				if way.length() > 0:
					glide = maxf(glide, Vector2(way.x, way.z).length())
					open_far = maxf(open_far, fell[s].y)
			slowest = maxf(slowest, (game.tick - left_at[s][1]) / 60.0)
		check(game.rescues == 0, "salt %d: %.0f s over land, all down after %.0f s, nobody lost" % [salt, r.off_land - r.over_land, game.tick / 60.0])
	check(bad.is_empty(), "everyone lands on the island, on their feet, wherever they jump %s" % [bad])
	print("      a parachute opened at %.0f m carries %.0f m" % [open_far, glide])


func _loot() -> void:
	await start(7)
	var r := game.royale
	var kinds := {}
	var guns := {}
	for l: Royale.Loot in r.loot.values():
		kinds[l.kind] = kinds.get(l.kind, 0) + 1
		if l.gun:
			guns[l.gun] = guns.get(l.gun, 0) + 1
	print("      %d things: %s, %d sorts of gun, %d places, %d cars" % [r.loot.size(), kinds, guns.size(), level.loot_spots.size(), r.cars.size()])
	check(kinds.gun >= 80 and guns.size() == Armory.for_sale().size(), "guns of every sort lie about")
	var s := game.soldiers[0]
	var bad := []
	for p: Vector3 in level.loot_spots:
		var ray := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * .3, p + Vector3.DOWN * .3, Soldier.LAYER_WORLD))
		if ray.is_empty() or absf(ray.position.y - p.y) > .16 or not s.fits(p + Vector3.UP * .05, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD):
			bad.append([p.snappedf(.1), ray.get("position", Vector3.INF).y])
	check(bad.is_empty(), "each place has a floor and room to stand (%d of %d do not) %s" % [bad.size(), level.loot_spots.size(), bad.slice(0, 5)])
	land([Vector3(-5, 0, 120), Vector3(-8, 0, 112)])
	await ticks(5)
	var hand: Hand = game.brains[s]
	var here := s.global_position
	var lay := func(kind: String, gun: String, at: Vector3) -> Royale.Loot:
		var l := Royale.Loot.new()
		l.kind = kind
		l.gun = gun
		l.ammo = 7
		l.reserve = 11
		r.put(l, at)
		return l
	var a: Royale.Loot = lay.call("gun", "m4", here + Vector3(0, 0, -1.5))
	hand.c.pitch = -.7
	await ticks(3)
	check(s.weapon.unarmed() and r.in_reach(s) == a, "a gun on the ground is not taken by itself")
	hand.c.use = true
	await ticks(3)
	check(s.weapon.id == "m4" and s.state.ammo == 7 and s.state.reserve == 11 and not r.loot.has(a.id), "F picks it up, with what is in it")
	check(s.weapon.build.get("finish") == "tiger", "it has the finish bought for it")
	lay.call("gun", "shotgun", here + Vector3(0, 0, -1.5))
	await ticks(2)
	hand.c.use = true
	await ticks(3)
	check(s.weapon.id == "m4" and s.guns[1].id == "shotgun" and s.state.stowed_ammo == 7, "a second one goes into the free place")
	lay.call("gun", "ak47", here + Vector3(0, 0, -1.5))
	await ticks(2)
	hand.c.use = true
	await ticks(3)
	var dropped := r.near(here, 3.0)
	check(s.weapon.id == "ak47" and dropped.size() == 1 and dropped[0].gun == "m4" and dropped[0].ammo == 7, "a third one takes the place of that in hand, which is left behind")
	hand.c.slot = 1
	await ticks(60)
	check(s.weapon.id == "shotgun" and s.state.ammo == 7, "and the two can be switched")
	hand.c.slot = 0
	await ticks(60)
	lay.call("ammo", "", here)
	lay.call("armor", "", here)
	lay.call("frag", "", here)
	await ticks(12)
	check(s.state.reserve == 71 and s.state.plates == 0 and s.state.armor == 50.0 and s.state.grenades == 2, "ammo, plates and grenades are taken by walking over them %s" % [[s.state.reserve, s.state.armor, s.state.grenades]])
	s.state.plates = 0
	s.state.armor = 100.0
	var foe := game.soldiers[3]
	game.apply_damage(s, foe, 60, false)
	check(s.state.armor == 40.0 and s.state.health == 100.0, "armor takes damage first")
	game.apply_damage(s, foe, 60, false)
	check(s.state.armor == 0.0 and s.state.health == 80.0, "and health the rest")
	var before := r.loot.size()
	var body := s.global_position
	finish(s, foe)
	await ticks(3)
	check(not s.state.alive and r.loot.size() == before + 5, "the dead leave two guns, grenades, ammo and a tag")
	check(r.near(body, 2.0).size() >= 4, "where they fell")
	check(foe.state.rewards == [0, 0, 0, 0] and foe.state.streak == 0, "kills earn no strikes")
	var other := game.soldiers[1]
	foe.spawn(other.global_position + Vector3(0, .05, 1.2), 0)
	game.brains[foe].c.fire = true
	await ticks(30)
	check(other.state.health == 50.0, "bare hands do half of what a rifle butt does (%s left)" % other.state.health)


## Carrying and fitting plates, and what is left of them.
func _plates() -> void:
	await start(7)
	var r := game.royale
	land([Vector3(-5, 0, 120), Vector3(-8, 0, 112)])
	await ticks(5)
	var s := game.soldiers[0]
	var hand: Hand = game.brains[s]
	var here := s.global_position
	s.hold(0, WeaponStats.from_table("m4"), 30, 60)
	var lay := func() -> void:
		var l := Royale.Loot.new()
		l.kind = "armor"
		r.put(l, here)
	var lying := func() -> int: return r.near(s.global_position, 2.5).filter(func(l: Royale.Loot) -> bool: return l.kind == "armor").size()
	for i in 5:
		lay.call()
	await ticks(40)
	check(s.state.armor == 100.0 and s.state.plates == 2 and lying.call() == 1, "two go straight on, two are carried, and the fifth stays (%s, %d, %d)" % [s.state.armor, s.state.plates, lying.call()])
	r.take(r.near(s.global_position, 2.5).filter(func(l: Royale.Loot) -> bool: return l.kind == "armor")[0], s)
	game.apply_damage(s, game.soldiers[3], 50, false)
	await ticks(60 * 2)
	check(s.state.armor == 50.0 and s.state.plates == 2, "no spare goes on in the middle of a fight (%s)" % s.state.armor)
	game.apply_damage(s, game.soldiers[3], 10, false)
	await ticks(60 * 2)
	check(s.state.armor == 40.0 and s.state.plates == 2, "and each hit starts the wait again (%s)" % s.state.armor)
	hand.c.plate = true
	await ticks(3)
	check(s.state.action == PlayerState.Act.NONE, "T does nothing here")
	s.state.ammo = 30
	for i in 75:
		hand.c.fire = i > 30
		await ticks(1)
	check(s.state.armor == 90.0 and s.state.plates == 1 and s.state.ammo < 30, "then one goes on by itself, while firing (%s, %d, %d)" % [s.state.armor, s.state.plates, s.state.ammo])
	await ticks(30)
	check(s.state.plates == 1, "the other waits until there is room for it")
	finish(s, game.soldiers[3])
	await ticks(3)
	check(lying.call() == 1, "whoever falls leaves the one still carried; those fitted are shot through (%d)" % lying.call())
	# A bot, left alone and then with an enemy in sight.
	var bot := game.soldiers[1]
	bot.hold(0, WeaponStats.from_table("m4"), 30, 60)
	bot.state.plates = 2
	bot.state.armor = 0.0
	for o in game.soldiers:
		if o.state.team != 0:
			o.spawn(Vector3(140 + o.state.id * 2, level.floor_at(Vector3(140 + o.state.id * 2, 0, 90)) + .05, 90), 0)
	game.brains[bot] = RoyaleBrain.new(bot, game, .5)
	await ticks(60)
	check(bot.state.armor == 100.0 and bot.state.plates == 0, "a bot's go on too (%s, %d left)" % [bot.state.armor, bot.state.plates])


## What people point out, and who hears of it.
func _marks() -> void:
	await start(7)
	var r := game.royale
	check(game.soldiers.all(func(o: Soldier) -> bool: return o.state.plates == 0), "nobody brings plates along")
	var flown := []
	r.marked.connect(func(m: Royale.Mark) -> void: flown.append(m))
	var flyer := game.soldiers[0]
	var down := func() -> void:
		await ticks(70)
		game.brains[flyer].c.pitch = -.9
		game.brains[flyer].c.mark = true
		await ticks(3)
	game.tick = int(lerpf(r.over_land, r.off_land, .5) * 60.0)
	await down.call()
	check(flown.size() == 1 and flown[0].kind == "place" and flyer.state.move == PlayerState.Move.RIDE, "a place can be marked from the helicopter")
	game.brains[flyer].c.jump = true
	await down.call()
	check(flown.size() == 2 and flyer.state.move == PlayerState.Move.FALL, "and while falling")
	game.brains[flyer].c.jump = true
	await down.call()
	check(flown.size() == 3 and flyer.state.move == PlayerState.Move.CHUTE, "and under the parachute")
	land([r.cars[0].place() * Vector3(-1.9, 0, 0)])
	r.cars[0].enter(flyer)
	await down.call()
	check(flown.size() == 4 and flyer.state.in_car(), "and from a car")
	await start(7)
	r = game.royale
	var s := game.soldiers[0]
	var hand: Hand = game.brains[s]
	var foe := game.soldiers[3]
	land([Vector3(-60.3, 0, 26.4), Vector3(-64, 0, 30), Vector3(-66, 0, 32), Vector3(-60.3, 0, 6)])  # off the seams of the ground, which a ray right along one slips through
	await ticks(5)
	var heard := []
	r.marked.connect(func(m: Royale.Mark) -> void: heard.append(m))
	var press := func(at: Vector3) -> void:
		var to := at - s.eye()
		hand.c.yaw = atan2(-to.x, -to.z)
		hand.c.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		hand.c.mark = true
		await ticks(3)
	await press.call(foe.heart(.6))
	check(heard.size() == 1 and heard[0].kind == "enemy" and heard[0].by == s, "an enemy looked at is marked as one")
	var at: Vector3 = heard[0].at if heard else Vector3.ZERO
	await press.call(s.global_position + Vector3(6, 0, 0))
	check(heard.size() == 1, "not twice within a second")
	foe.spawn(foe.global_position + Vector3(12, 0, 0), 0)
	await ticks(65)
	check(r.marks_of(0).size() == 1 and r.marks_of(0)[0].at == at, "the mark stays where they were")
	check(r.marks_of(1).is_empty(), "another squad has none of it")
	await press.call(s.global_position + Vector3(6, 0, 0))
	check(heard.size() == 2 and heard[1].kind == "place" and r.marks_of(0).size() == 1, "the ground is a place, and takes over from the mark before %s" % [heard.map(func(m: Royale.Mark) -> Array: return m.pack())])
	await ticks(65)
	await press.call(s.eye() + Vector3(0, 50, -3))
	check(heard.size() == 2, "the sky is nothing")
	var l := Royale.Loot.new()
	l.kind = "ammo"
	r.put(l, s.global_position + Vector3(0, 0, 7))
	await press.call(l.at + Vector3.UP * .1)
	check(heard.size() == 3 and heard[2].kind == "thing" and heard[2].loot == l.id, "a thing on the ground is one")
	r.take(l, s)
	check(r.marks_of(0).is_empty(), "until someone takes it")
	await press.call(s.global_position + Vector3(-6, 0, 0))
	await ticks(65)
	await press.call(s.global_position + Vector3(-6, 0, 0))
	check(r.marks_of(0).size() == 1, "one mark for each person")
	await ticks(60 * 9)
	check(r.marks_of(0).is_empty(), "it goes after a while")
	# Behind a wall: the house between them is marked, not the enemy.
	var wall := StaticBody3D.new()
	wall.collision_layer = Soldier.LAYER_WORLD
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(6, 6, .3)
	wall.add_child(box)
	game.add_child(wall)
	wall.global_position = s.global_position + Vector3(0, 1, -5)
	foe.spawn(s.global_position + Vector3(0, .05, -12), 0)
	await ticks(5)
	var n := heard.size()
	await press.call(foe.heart(.6))
	check(heard.size() == n + 1 and heard[-1].kind == "place", "an enemy behind a wall is not given away")
	var cmd := PlayerCommand.new()
	cmd.mark = true
	check(Wire.as_sent(cmd).mark and not Wire.as_sent(cmd).trade and not Wire.as_sent(PlayerCommand.new()).mark, "the key gets to the host")


## Bots do what a person in their squad points out.
func _told() -> void:
	while not level.walkable():
		await ticks(5)
	await start(7)
	var r := game.royale
	var s := game.soldiers[0]
	var mates := game.soldiers.slice(1, 3)
	land([Vector3(-5, 0, 120), Vector3(-8, 0, 116), Vector3(-2, 0, 116)])
	for o in game.soldiers:
		if o.state.team != 0:
			o.state.alive = false  # nobody to fight with
			o.global_position = Vector3(0, -50, 0)
	for m: Soldier in mates:
		m.hold(0, WeaponStats.from_table("m4"), 30, 180)
		m.hold(1, WeaponStats.from_table("glock"), 17, 100)
		m.state.armor = 100.0
		m.state.plates = 2
		m.state.grenades = 4
		game.brains[m] = RoyaleBrain.new(m, game, .5)
	await ticks(30)
	var point := func(kind: String, at: Vector3, id := -1) -> void:
		var m := Royale.Mark.new()
		m.by = s
		m.kind = kind
		m.at = at
		m.loot = id
		m.ends = game.tick + 480
		r.point_out(m)
	var goal: Vector3 = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, s.global_position + Vector3(0, 0, -45))
	point.call("place", goal)
	var near := INF
	for i in 20:
		await ticks(60)
		near = minf(near, mates.map(func(m: Soldier) -> float: return m.global_position.distance_to(goal)).max())
	check(near < 9.0, "both go to a marked place 45 m off (%.0f m from it)" % near)
	await ticks(60 * 12)
	var far: float = mates.map(func(m: Soldier) -> float: return m.global_position.distance_to(s.global_position)).max()
	check(far < 30.0, "and come back afterwards (%.0f m)" % far)
	var l := Royale.Loot.new()
	l.kind = "ammo"
	mates[0].state.reserve = 0
	r.put(l, mates[0].global_position + Vector3(5, 0, 0))
	point.call("thing", l.at, l.id)
	await ticks(60 * 6)
	check(r.loot.has(l.id) or mates[0].state.reserve == 0, "they leave a marked thing to the person")
	point.call("enemy", s.global_position + Vector3(30, 1, 0))
	await ticks(90)
	check(mates.all(func(m: Soldier) -> bool: return game.brains[m]._last_known.distance_to(s.global_position + Vector3(30, 1, 0)) < 1.0), "and look for a marked enemy")


## Falling wounded, bleeding, being helped up, and everything that ends it.
func _wounded() -> void:
	await start(7)
	var r := game.royale
	var s := game.soldiers[0]
	var mate := game.soldiers[1]
	var third := game.soldiers[2]
	var foe := game.soldiers[3]
	var other := game.soldiers[6]
	var hand: Hand = game.brains[s]
	var help: Hand = game.brains[mate]
	var deaths := []
	var downs := []
	var assists := []
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, how: String) -> void: deaths.append([v, k, how]))
	game.assisted.connect(func(h: Soldier, v: Soldier) -> void: assists.append([h, v]))
	r.went_down.connect(func(v: Soldier, by: Soldier, _how: String) -> void: downs.append([v, by]))
	var again := func() -> void:
		for o in game.soldiers:
			if o.state.team == 0:
				o.state.alive = true
		land([Vector3(-60.3, 0, 26.4), Vector3(-60.3, 0, 23), Vector3(-75, 0, 40), Vector3(-40, 0, 26)])
		s.hold(0, WeaponStats.from_table("m4"), 30, 60)
		s.state.grenades = 2
		r.downs.clear()
		deaths.clear()
		downs.clear()
		assists.clear()
		await ticks(5)
	await again.call()
	s.state.armor = 50.0
	game.apply_damage(s, foe, 149, false)
	check(not s.state.wounded and s.state.health == 1.0, "one health left is not wounded")
	game.apply_damage(s, foe, 40, true)
	check(s.state.alive and s.state.wounded and deaths.is_empty() and downs == [[s, foe]], "with the squad up, they are wounded and not dead")
	check(foe.state.kills == 0 and s.state.deaths == 0, "nobody has a kill yet")
	game.apply_damage(s, foe, 60, false)
	check(s.state.health == 100.0, "the rest of the burst does nothing")
	await ticks(50)
	check(s.lying(), "they lie down")
	var at := s.global_position
	for i in 60:
		hand.c.move = Vector2(1, 0)
		hand.c.fire = true
		hand.c.grenade = i < 30
		hand.c.sprint = true
		hand.c.jump = i % 10 == 0
		hand.c.use = true
		await ticks(1)
	hand.c.move = Vector2.ZERO
	hand.c.fire = false
	var went := s.global_position.distance_to(at)
	check(went > .3 and went < 2.0 and s.lying(), "they crawl (%.2f m in a second)" % went)
	check(s.state.ammo == 30 and s.state.grenades == 2 and s.state.action == PlayerState.Act.NONE, "without shooting or throwing")
	var was := s.state.health
	hand.c.move = Vector2.ZERO
	await ticks(60 * 6)
	check(absf(was - s.state.health - 20.0) < 1.0, "and bleed, not heal (%.1f in 6 s)" % (was - s.state.health))
	# Helped up.
	mate.spawn(s.global_position + Vector3(0, .05, 1.4), 0)
	var bled := s.state.health
	for i in 120:
		help.c.help = true
		await ticks(1)
	check(mate.state.action == PlayerState.Act.TEND and s.state.health > bled - 1.0 and s.state.wounded, "someone holding F beside them stops the bleeding")
	await ticks(3)
	check(mate.state.action == PlayerState.Act.NONE and s.state.wounded, "letting go stops it")
	for i in 120:
		help.c.help = true
		help.c.move = Vector2(0, 1)
		await ticks(1)
	check(mate.global_position.distance_to(s.global_position) < 2.0, "they stay where they kneel")
	help.c.move = Vector2.ZERO
	game.apply_damage(mate, foe, 25, false)
	help.c.help = false
	await ticks(2)
	check(mate.state.action == PlayerState.Act.NONE, "a hard hit stops it")
	for i in 250:
		help.c.help = true
		await ticks(1)
	check(not s.state.wounded and s.state.health == 30.0 and s.state.armor == 0.0 and r.downs.is_empty(), "after 4 s they are up with 30 health (%.0f)" % s.state.health)
	await ticks(60)
	check(not s.lying() and deaths.is_empty() and s.weapon.id == "m4", "and stand, with what they had")
	# Nobody comes.
	await again.call()
	game.apply_damage(s, foe, 200, false)
	await ticks(60 * 29)
	check(s.state.alive, "29 s later they still live")
	await ticks(60 * 2)
	check(not s.state.alive and deaths == [[s, foe, "shot"]] and foe.state.kills == 1, "after 30 s they die of it, and it counts for whoever shot them")
	# Finished off by someone else.
	await again.call()
	foe.state.kills = 0
	game.apply_damage(s, foe, 200, false)
	await ticks(40)
	game.apply_damage(s, other, 150, false)
	check(deaths == [[s, foe, "shot"]] and foe.state.kills == 1 and other.state.kills == 0 and assists == [[other, s]], "finished by another: the kill stays with the first, the other has helped")
	# The area, and nobody else to blame.
	await again.call()
	game.apply_damage(s, s, 200, false, "area", s.eye())
	check(s.state.wounded, "the area wounds too")
	await ticks(40)
	game.apply_damage(s, s, 150, false, "area", s.eye())
	check(not s.state.alive and deaths == [[s, s, "area"]], "and finishes them")
	# The last one up.
	await again.call()
	var outs := []
	r.squad_out.connect(func(k: int, place: int) -> void: outs.append([k, place]))
	game.apply_damage(s, foe, 200, false)
	game.apply_damage(mate, other, 200, false)
	check(s.state.wounded and mate.state.wounded and outs.is_empty() and r.squads_left() == 8, "two can lie there while the third is up")
	game.apply_damage(third, foe, 200, false)
	check(deaths.size() == 3 and outs == [[0, 8]] and not s.state.alive and not mate.state.alive, "when the last one falls the whole squad is out, once (%d deaths, %s)" % [deaths.size(), outs])
	# Where nobody could help.
	check(game.over, "and with the only person in it, the round")
	game.over = false
	r.places.clear()
	await again.call()
	s.state.move = PlayerState.Move.CHUTE
	game.apply_damage(s, foe, 200, false)
	check(not s.state.alive, "shot in the air is death at once")
	await again.call()
	var car := r.cars[0]
	s.spawn(car.place() * Vector3(-1.9, 0, 0), 0)
	car.enter(s)
	game.apply_damage(s, foe, 200, false)
	check(s.state.wounded and not s.state.in_car() and car.driver() == null, "a wounded driver is put out of the car")
	await again.call()
	hand.c.grenade = true
	await ticks(1)
	for i in 60:
		hand.c.grenade = true
		await ticks(1)
	game.apply_damage(s, foe, 200, false)
	check(s.state.wounded and game.grenades.size() == 1, "a live grenade falls from the hand")
	var cmd := PlayerCommand.new()
	cmd.help = true
	check(Wire.as_sent(cmd).help and not Wire.as_sent(cmd).mark and Wire.as_sent(cmd).reward == 0, "the held key gets to the host")
	var news := Wire.unpack_match(Wire.pack_match(1, game, mate, 0), 1, 24)
	check(news.soldiers[0].wounded and not news.soldiers[1].wounded and news.soldiers[0].move == PlayerState.Move.NORMAL, "and everyone is told who is wounded")


## Bots help each other up, leave it with an enemy in sight, and shoot those who stand first.
func _aid() -> void:
	while not level.walkable():
		await ticks(5)
	await start(7)
	var r := game.royale
	var s := game.soldiers[0]
	var mates := game.soldiers.slice(1, 3)
	land([Vector3(-5, 0, 120), Vector3(-8, 0, 96), Vector3(6, 0, 98)])
	for o in game.soldiers:
		if o.state.team != 0:
			o.state.alive = false
			o.global_position = Vector3(0, -50, 0)
	for m: Soldier in mates:
		m.hold(0, WeaponStats.from_table("m4"), 30, 180)
		game.brains[m] = RoyaleBrain.new(m, game, .5)
	await ticks(30)
	game.apply_damage(s, s, 200, false, "area", s.eye())
	var t := 0
	while s.state.wounded and s.state.alive and t < 60 * 30:
		await ticks(1)
		t += 1
	check(s.state.alive and not s.state.wounded, "a bot comes and helps a person up (after %.0f s)" % (t / 60.0))
	# One of the bots lies there, and crawls.
	await ticks(30)
	game.apply_damage(mates[0], s, 1, false)
	game.apply_damage(mates[0], mates[0], 200, false, "area", mates[0].eye())
	t = 0
	while mates[0].state.wounded and mates[0].state.alive and t < 60 * 30:
		await ticks(1)
		t += 1
	check(mates[0].state.alive and not mates[0].state.wounded, "and another bot (after %.0f s)" % (t / 60.0))
	# Enemies: one lies, one stands further off.
	var low := game.soldiers[3]
	var up := game.soldiers[4]
	for o: Soldier in [low, up]:
		o.state.alive = true
		game.brains[o] = Hand.new()
	var from: Vector3 = mates[1].global_position
	land([from + Vector3(40, 0, 40)])
	mates[1].spawn(Vector3(-60.3, level.floor_at(Vector3(-60.3, 0, 26.4)) + .05, 26.4), 0)
	low.spawn(Vector3(-62, level.floor_at(Vector3(-62, 0, 18)) + .05, 18), 0)
	up.spawn(Vector3(-58, level.floor_at(Vector3(-58, 0, 10)) + .05, 10), 0)
	low.go_down()
	var brain: RoyaleBrain = game.brains[mates[1]]
	brain.reset()
	brain._waits = false
	brain._yaw = 0.0
	brain._look_for_enemies()
	check(brain._target == up, "whoever stands is shot at before whoever lies nearer")
	up.state.alive = false
	brain._look_for_enemies()
	check(brain._visible and brain._target == low, "then the one who lies there")


## Tags, calling by radio, and who comes back.
func _radio() -> void:
	while not level.walkable():
		await ticks(5)
	await start(7)
	var r := game.royale
	var s := game.soldiers[0]
	var mate := game.soldiers[1]
	var foe := game.soldiers[3]
	var hand: Hand = game.brains[s]
	check(r.radios.filter(func(o: Royale.Radio) -> bool: return o.kind == "back").size() == 4, "four radios can call people back")
	var other := Match.new()
	other.level = level
	other.salt = 7
	other.set_mode("royale")
	check(other.royale.radios.map(func(o: Royale.Radio) -> Vector3: return o.at) == r.radios.map(func(o: Royale.Radio) -> Vector3: return o.at), "the same four for everyone")
	other.free()
	var news := []
	r.called.connect(func(c: Royale.Call) -> void: news.append(c))
	land([Vector3(-60.3, 0, 26.4), Vector3(-60.3, 0, 20), Vector3(-70, 0, 40), Vector3(-40, 0, 26)])
	game.tick = int(r.off_land * 60) + 600
	await ticks(5)
	finish(mate, foe)
	await ticks(3)
	var lying := func() -> Array: return r.loot.values().filter(func(l: Royale.Loot) -> bool: return l.kind == "tag")
	check(lying.call().size() == 1 and lying.call()[0].ammo == 1, "who is out leaves a tag")
	var tag: Royale.Loot = lying.call()[0]
	check(not r.wants(foe, tag) and r.wants(s, tag), "only of use to their own squad")
	foe.spawn(tag.at, 0)
	await ticks(8)
	check(lying.call().size() == 1, "another squad walks over it")
	foe.spawn(Vector3(-20, level.floor_at(Vector3(-20, 0, 60)), 60), 0)
	s.spawn(tag.at + Vector3.UP * .1, 0)
	await ticks(8)
	check(lying.call().is_empty() and r.tags == {1: s}, "their own takes it")
	# Whoever carries it falls in turn.
	finish(s, foe)
	await ticks(3)
	check(r.tags.is_empty() and lying.call().size() == 2, "whoever carried it leaves both")
	var third := game.soldiers[2]
	game.brains[third].c = PlayerCommand.new()
	for l: Royale.Loot in lying.call():
		third.spawn(l.at + Vector3.UP * .1, 0)
		await ticks(8)
	check(r.to_call(0).size() == 2, "the third takes both")
	var radio := r.radios[0]
	check(radio.kind == "back" and not radio.used, "goes to the radio at the %s" % radio.place)
	third.spawn(radio.at + Vector3(0, .1, 1.2), 0)
	hand = game.brains[third]
	await ticks(5)
	var held := 0
	for i in 200:
		hand.c.help = true
		await ticks(1)
	check(news.is_empty() and third.state.action == PlayerState.Act.TEND, "holds the key for a while")
	await ticks(3)
	check(third.state.action == PlayerState.Act.NONE, "letting go stops it")
	while news.is_empty() and held < 600:
		hand.c.help = true
		await ticks(1)
		held += 1
	check(absi(held - 361) < 5 and news[0].back.size() == 2 and news[0].by == third and radio.used, "after 6 s it is called, for both (%.1f s)" % (held / 60.0))
	for i in 400:
		hand.c.help = true
		await ticks(1)
	check(news.size() == 1, "and cannot be again")
	check(Royale.Radio and r.coming.size() == 2 and r.tags.is_empty(), "the tags are used up")
	await ticks(60 * 12)
	check(not s.state.alive, "they are not there at once")
	await ticks(60 * 3)
	check(s.state.alive and mate.state.alive and s.state.move in [PlayerState.Move.FALL, PlayerState.Move.CHUTE], "20 s after the call both are in the air")
	check(s.weapon.unarmed() and s.state.grenades == 0 and s.state.armor == 0.0 and s.state.plates == 0 and s.state.health == 100.0, "with empty hands")
	check(r.coming.is_empty(), "nobody is waited for any more")
	for i in 60 * 30:
		await ticks(1)
		if s.state.move == PlayerState.Move.NORMAL and mate.state.move == PlayerState.Move.NORMAL:
			break
	check(s.state.on_floor and s.global_position.distance_to(radio.at) < 90.0 and s.state.health == 100.0, "and land %.0f m from the radio" % s.global_position.distance_to(radio.at))
	# A squad that is all out stays out, also when someone was on the way.
	var second := r.radios[1]
	finish(mate, foe)
	r.tags[1] = third
	r._call(second, third)
	r.places.erase(0)
	for o: Soldier in [s, third]:
		finish(o, foe)
	game.over = false
	await ticks(60 * 22)
	check(not mate.state.alive and not s.state.alive, "a squad that is all out stays out")
	# And in time.
	game.over = false
	s.state.alive = true
	s.spawn(r.radios[2].at + Vector3(0, .1, 1.2), 0)
	r.coming.clear()
	r.tags[1] = s
	check(r.task(s) == r.radios[2], "it would work")
	game.tick = int(r.areas[2][0]) + 1
	check(r.task(s) == null, "until the third area begins to close")
	# What a joiner makes of it.
	var c: Royale.Call = news[0]
	check(c.pack()[0] == "called" and bytes_to_var(var_to_bytes(c.pack())) == c.pack(), "a call can be sent")


## Bots: fetch a tag, go to a radio, and call.
func _recall() -> void:
	while not level.walkable():
		await ticks(5)
	await start(7)
	var r := game.royale
	land([Vector3(-20, 0, 52), Vector3(-24, 0, 50), Vector3(-26, 0, 56)])
	for o in game.soldiers:
		if o.state.team != 0:
			o.state.alive = false
			o.global_position = Vector3(0, -50, 0)
		else:
			o.state.is_bot = true
			o.hold(0, WeaponStats.from_table("m4"), 30, 180)
			game.brains[o] = RoyaleBrain.new(o, game, .5)
	game.tick = int(r.off_land * 60) + 300
	await ticks(10)
	finish(game.soldiers[0], game.soldiers[3])
	var t := 0
	while not game.soldiers[0].state.alive and t < 60 * 150:
		await ticks(1)
		t += 1
	check(game.soldiers[0].state.alive, "bots take the tag to a radio and call, %.0f s in all" % (t / 60.0))
	while game.soldiers[0].state.flying() and t < 60 * 200:
		await ticks(1)
		t += 1
	var near := game.soldiers[0].global_position.distance_to(game.soldiers[1].global_position)
	check(near < 90.0, "whoever comes back lands near them (%.0f m)" % near)


## A bot that sees more enemies than there are of its own pulls back; against one it stays and fights.
func _odds() -> void:
	while not level.walkable():
		await ticks(5)
	for foes: int in [3, 1]:
		await start(9)
		var r := game.royale
		game.tick = int(r.off_land * 60) + 300
		var bot := game.soldiers[3]
		for o in game.soldiers:
			o.state.move = PlayerState.Move.NORMAL
			if o != bot and (o.state.team != 2 or o.state.id >= 6 + foes):
				o.state.alive = false
				o.global_position = Vector3(0, -50, 0)
		var at := Vector3(-60.3, level.floor_at(Vector3(-60.3, 0, 26.4)) + .1, 26.4)
		bot.spawn(at, 0)
		bot.hold(0, WeaponStats.from_table("m4"), 30, 180)
		var enemies := []
		for k in foes:
			var e := game.soldiers[6 + k]
			var p := Vector3(-62.0 + k * 2.5, 0, -2.0)
			p.y = level.floor_at(p) + .1
			e.spawn(p, PI)
			enemies.append(e)
			game.brains[e] = Hand.new()
		var brain := RoyaleBrain.new(bot, game, .5)
		game.brains[bot] = brain
		var went := false
		for i in 60 * 6:
			await ticks(1)
			bot.state.health = 100.0
			for e: Soldier in enemies:
				e.state.health = 100.0
			went = went or brain._back_to != Vector3.INF
		var near: float = bot.global_position.distance_to(enemies[0].global_position)
		check(went == (foes > 1), "against %d in sight it %s (now %.0f m off)" % [foes, "pulls back" if went else "fights on", near])


## The sweep, the supplies and the lamp.
func _power() -> void:
	while not level.walkable():
		await ticks(5)
	await start(7)
	var r := game.royale
	var s := game.soldiers[0]
	var hand: Hand = game.brains[s]
	land([Vector3(-60.3, 0, 26.4)])
	game.tick = int(r.off_land * 60) + 300
	var news := []
	r.called.connect(func(c: Royale.Call) -> void: news.append(c))
	var at := func(kind: String) -> Royale.Radio: return r.radios.filter(func(o: Royale.Radio) -> bool: return o.kind == kind)[0]
	var hold_at := func(kind: String) -> void:
		s.spawn(at.call(kind).at + Vector3(0, .1, 1.3), 0)
		await ticks(4)
		for i in 375:
			hand.c.help = true
			await ticks(1)
	await hold_at.call("sweep")
	check(news.size() == 1 and news[0].radio.kind == "sweep", "the radar is switched on")
	check(r.sweeping(0, game.tick) == at.call("sweep").at and r.sweeping(1, game.tick) == Vector3.INF, "for their squad and no other")
	check(r.sweeping(0, news[0].tick + 60 * 21) == Vector3.INF, "for 20 s")
	await hold_at.call("lamp")
	var i := r._area_index(game.tick)
	check(news.size() == 2 and r.foreseen(0, game.tick) == [r.areas[i + 1][3], r.areas[i + 1][5]] and r.foreseen(1, game.tick).is_empty(), "the lamp shows them the area after the next")
	check(r.foreseen(0, r.areas[i][1] + 5).is_empty(), "until that is the next one")
	await hold_at.call("supply")
	check(news.size() == 3, "supplies are called for")
	var c: Royale.Call = news[-1]
	var far := c.over.distance_to(c.radio.at)
	check(far > 55.0 and far < 125.0, "they come down %.0f m away" % far)
	check(r.supply_at(c, c.tick + 1).y > c.over.y + 100.0 and r.supply_at(c, r.supply_down(c)).distance_to(c.over) < .1, "slowly, from high up")
	var count := r.loot.size()
	await ticks(60 * 15)
	check(r.loot.size() == count, "nothing lies there yet")
	await ticks(60 * 17)
	var about := r.near(c.over, 4.0)
	check(r.loot.size() == count + 7 and about.size() >= 7, "then seven things do (%d)" % about.size())
	var gun: Royale.Loot = about.filter(func(l: Royale.Loot) -> bool: return l.kind == "gun")[0]
	check(gun.gun in ["m82", "m249"] and gun.build.attachments.size() >= 2, "one a rare gun, fitted out: %s %s" % [gun.gun, gun.build.attachments])
	var path := Ways.path(get_world_3d().navigation_map, level.names()[0][1], c.over)
	check(path and path[-1].distance_to(c.over) < 2.0, "where one can walk to")
	# Many places for supplies, all sound.
	var bad := 0
	for k in 40:
		game.tick += 7
		var p := r._supply_place(c.radio.at)
		if level.inland(p) < 10.0 or not game.open_sky(p + Vector3.UP) or p.distance_to(c.radio.at) < 50.0:
			bad += 1
	check(bad == 0, "none of 40 more comes down in the sea or on a roof (%d)" % bad)
	# Bots use them.
	await start(8)
	r = game.royale
	game.tick = int(r.off_land * 60) + 300
	var bot := game.soldiers[3]
	for o in game.soldiers:
		o.state.move = PlayerState.Move.NORMAL
		if o != bot:
			o.state.alive = false
			o.global_position = Vector3(0, -50, 0)
	bot.spawn(r.radios.filter(func(o: Royale.Radio) -> bool: return o.kind == "sweep")[0].at + Vector3(8, 1.0, 6), 0)
	bot.hold(0, WeaponStats.from_table("m4"), 30, 180)
	bot.state.plates = 2
	bot.state.armor = 100.0
	bot.state.grenades = 4
	game.brains[bot] = RoyaleBrain.new(bot, game, .5)
	var t := 0
	while r.on_air.is_empty() and t < 60 * 60:
		await ticks(1)
		t += 1
	check(not r.on_air.is_empty() and r.on_air[0].by == bot, "a bot close by switches the radar on (after %.0f s)" % (t / 60.0))


func _area() -> void:
	var bad := []
	var ends := []
	for salt in 200:
		var m := Match.new()
		m.level = level
		m.salt = salt
		m.set_mode("royale")
		var last := [Vector3.ZERO, Royale.FIRST_RADIUS]
		for a: Array in m.royale.areas:
			if a[2].distance_to(a[3]) + a[5] > a[4] + .01 or level.inland(a[3]) < 25.0:
				bad.append([salt, a])
			last = [a[3], a[5]]
		if last[1] != 0.0:
			bad.append([salt, "stays open"])
		ends.append(last[0])
		m.free()
	check(bad.is_empty(), "every area lies inside the one before, on land, and the last closes to nothing %s" % [bad.slice(0, 3)])
	var spread := 0.0
	for e: Vector3 in ends:
		spread += Vector2(e.x, e.z).length() / ends.size()
	print("      rounds end %.0f m from the middle on average" % spread)
	await start(8)
	var r := game.royale
	print("      flight %.0f s, areas closed at %s s" % [r.off_land, r.areas.map(func(a: Array) -> int: return roundi(a[1] / 60))])
	land([])
	var s := game.soldiers[0]
	s.state.armor = 100.0
	game.tick = int(r.areas[1][1]) + 60
	var news := []
	r.area_news.connect(func(w: String) -> void: news.append(w))
	var mid: Array = r.area(game.tick)
	var out: Vector3 = r.ground_near(mid[0] + Vector3(mid[1] + 15, 0, 0))
	if r.safe_by(out, game.tick) > 0:
		out = r.ground_near(mid[0] - Vector3(mid[1] + 15, 0, 0))
	for i in game.soldiers.size():
		game.soldiers[i].spawn(r.ground_near(mid[0] + Vector3(i * 1.5 - 18, 0, 0)), 0)
	s.spawn(out, 0)
	s.state.armor = 100.0
	await ticks(181)
	check(s.state.health == 100.0 - 3 * 7.0 and s.state.armor == 100.0, "three seconds outside cost %.0f, armor or not" % (100 - s.state.health))
	check(game.soldiers[4].state.health == 100.0, "and nothing inside")
	game.tick = int(r.areas[2][0]) - 5
	await ticks(10)
	check("closing" in news, "it is said when it begins to close")
	# The last squad wins.
	var outs := []
	var won := []
	r.squad_out.connect(func(k: int, place: int) -> void: outs.append([k, place]))
	game.finished.connect(func(k: int) -> void: won.append(k))
	for k in [3, 5, 1, 2, 4, 7]:
		for o: Soldier in r.squad(k):
			game.apply_damage(o, game.soldiers[0], 999, false)
	check(outs.map(func(o: Array) -> int: return o[1]) == [8, 7, 6, 5, 4, 3] and won.is_empty(), "squads are placed as they go out")
	var own: Array = r.squad(0)
	finish(own[0], r.squad(6)[0])
	check(won.is_empty() and not own[0].state.alive, "a squad lives on without one of them")
	await ticks(400)
	check(not own[0].state.alive, "who does not come back")
	for o: Soldier in r.squad(6):
		game.apply_damage(o, own[1], 999, false)
	check(won == [0] and game.over and r.places[0] == 1 and r.places[6] == 2, "the last squad wins")
	await start(9)
	land([])
	won.clear()
	game.finished.connect(func(k: int) -> void: won.append(k))
	for o: Soldier in game.royale.squad(0):
		game.apply_damage(o, game.soldiers[5], 999, false)
	check(won == [-1] and game.royale.places[0] == 8, "with nobody left who is not a bot, the round ends")


func _cars() -> void:
	await start(10)
	var r := game.royale
	check(r.cars.size() >= 6, "%d cars stand by the roads" % r.cars.size())
	land([])
	var s := game.soldiers[0]
	var mate := game.soldiers[1]
	var hand: Hand = game.brains[s]
	var best := 0.0
	var stuck := []
	for c in r.cars:
		var p := c.place()
		s.spawn(p * Vector3(-2.0, .3, 0), 0)
		mate.spawn(p * Vector3(2.0, .3, 0), 0)
		if not s.fits(c.at + Vector3.UP * .4, Soldier.STAND_HEIGHT):
			stuck.append([c.id, "in something", c.at])
		await ticks(8)
		hand.c.use = true
		await ticks(2)
		game.brains[mate].c.use = true
		await ticks(2)
		if s.state.move != PlayerState.Move.DRIVE or mate.state.move != PlayerState.Move.SEAT:
			stuck.append([c.id, "nobody in it", PlayerState.Move.keys()[s.state.move], PlayerState.Move.keys()[mate.state.move]])
			continue
		var from := c.at
		hand.c.move = Vector2(0, 1)
		var top := 0.0
		for t in 60 * 5:
			# Along the road: steer to where its middle is a little further on.
			var ahead := s.global_position + Basis(Vector3.UP, s.state.lie_yaw) * Vector3.FORWARD * 9.0
			var least := INF
			var aim := ahead
			for road: Array in level.roads:
				for q: Vector2 in road[1]:
					var d := Vector2(ahead.x, ahead.z).distance_to(q)
					if d < least:
						least = d
						aim = Vector3(q.x, 0, q.y)
			var to := aim - s.global_position
			hand.c.move = Vector2(clampf(-angle_difference(s.state.lie_yaw, atan2(-to.x, -to.z)) * 3, -1, 1), 1)
			await get_tree().physics_frame
			top = maxf(top, c.speed())
		best = maxf(best, top)
		if s.global_position.distance_to(from) < 25.0 or absf(s.global_position.y - level.floor_at(s.global_position)) > 1.0:
			stuck.append([c.id, from.snappedf(1), s.global_position.snappedf(.1), top])
		if mate.global_position.distance_to(s.global_position) > 2.0:
			stuck.append([c.id, "lost its guest"])
		hand.c.move = Vector2.ZERO
		hand.c.jump_held = true
		await ticks(100)
		hand.c.jump_held = false
		hand.c.use = true
		game.brains[mate].c.use = true
		await ticks(3)
		if s.state.in_car() or mate.state.in_car() or not s.fits(s.global_position, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD) or absf(c.at.distance_to(c.body.position)) > .01:
			stuck.append([c.id, "not out of it"])
	check(stuck.is_empty(), "every car can be driven off, with a guest, and left again %s" % [stuck])
	check(best > 20.0, "%.0f m/s at best" % best)
	# Running someone over, and shooting one to pieces.
	var c := r.cars[0]
	var foe := game.soldiers[3]
	c.at = Vector3(-140, level.floor_at(Vector3(-140, 0, 2)), 2)
	c.at = Vector3(-125, level.floor_at(Vector3(-125, 0, 4)), 4)
	c.yaw = -PI / 2
	c.settle()
	s.spawn(c.place() * Vector3(-2.0, .3, 0), 0)
	await ticks(8)
	hand.c.use = true
	await ticks(2)
	foe.spawn(Vector3(-95, level.floor_at(Vector3(-95, 0, 4)) + .05, 4), 0)
	var deaths := []
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, how: String) -> void: deaths.append([v, k, how]))
	hand.c.move = Vector2(0, 1)
	for t in 240:
		var road := Vector3(s.global_position.x + 10, 0, 4.0)
		var to := road - s.global_position
		hand.c.move = Vector2(clampf(-angle_difference(s.state.lie_yaw, atan2(-to.x, -to.z)) * 3, -1, 1), 1)
		await get_tree().physics_frame
		if deaths:
			break
	check(deaths == [[foe, s, "car"]], "a car at speed kills who stands in its way %s" % [deaths.map(func(d: Array) -> String: return d[2])])
	hand.c.move = Vector2.ZERO
	hand.c.jump_held = true
	await ticks(90)
	hand.c.jump_held = false
	var gunner := game.soldiers[6]
	gunner.spawn(c.place() * Vector3(9, .5, 0), 0)
	gunner.global_position.y = level.floor_at(gunner.global_position) + .05
	gunner.hold(0, WeaponStats.from_table("m249"), 100, 100)
	await ticks(5)
	var aim := func(at: Vector3) -> void:
		var to := at - gunner.eye()
		game.brains[gunner].c.yaw = atan2(-to.x, -to.z)
		game.brains[gunner].c.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	var full := c.health
	aim.call(c.place().origin + Vector3.UP * .9)
	game.brains[gunner].c.fire = true
	await ticks(40)
	check(c.health < full and s.state.health == 100.0, "bullets into its side hurt the car, not the driver %s" % [[full, c.health, s.state.health, gunner.state.ammo, gunner.global_position, c.place().origin]])
	game.brains[gunner].c.fire = false
	await ticks(60)  # until it is steady again
	aim.call(s.heart(.8))
	await ticks(5)
	var was := s.state.health
	game.brains[gunner].c.fire = true
	await ticks(40)
	check(s.state.health == was, "nor do those at the driver's head")
	game.brains[gunner].c.fire = false
	c.health = full
	mate.spawn(c.place() * Vector3(2.0, .3, 0), 0)
	await ticks(60)
	game.brains[mate].c.use = true
	await ticks(3)
	check(mate.state.move == PlayerState.Move.SEAT and mate.eye().y > c.place().origin.y + Car.MIDDLE + Car.HALF.y + .3, "a guest looks out over the roof")
	was = mate.state.health
	game.explode(c.place() * Vector3(-Car.HALF.x - 1.0, .3, 0), gunner)
	check(s.state.health == 100.0 and c.health < full, "a grenade beside it hurts the car, not the driver")
	c.health = full
	var aboard := func() -> void:
		if not mate.state.in_car():
			if mate.state.alive:
				finish(mate, gunner)
			mate.spawn(c.place() * Vector3(2.0, .3, 0), 0)
			await ticks(8)
			game.brains[mate].c.use = true
			await ticks(3)
	await aboard.call()
	was = mate.state.health
	aim.call(mate.heart(.35))
	game.brains[gunner].c.fire = true
	await ticks(30)
	check(mate.state.in_car() and mate.state.health == was, "nor does a shot at a guest's legs, behind the armour")
	game.brains[gunner].c.fire = false
	await ticks(60)
	aim.call(mate.heart(.85))
	await ticks(5)
	game.brains[gunner].c.fire = true
	await ticks(40)
	check(mate.state.health < was or mate.state.wounded or not mate.state.alive, "but the chest over the roof can be hit %s" % [[was, mate.state.health]])
	game.brains[gunner].c.fire = false
	c.health = full
	await aboard.call()
	# Bots must not see through it, as people cannot.
	var behind := foe if foe.state.alive else game.soldiers[4]
	var level_at := func(at: Vector3) -> Vector3: return Vector3(at.x, level.floor_at(at) + .05, at.z)
	behind.spawn(level_at.call(c.place() * Vector3(-Car.HALF.x - .8, .3, .6)), 0)
	gunner.spawn(level_at.call(c.place() * Vector3(7, .3, .6)), 0)
	await ticks(3)
	var eyes := RoyaleBrain.new(gunner, game, .5)
	check(game.sees(gunner.eye(), behind.eye()) and not eyes.can_see(behind), "a bot does not see someone behind a truck")
	var told := []
	r.marked.connect(func(m: Royale.Mark) -> void: told.append(m.kind))
	aim.call(behind.heart(.6))
	game.brains[gunner].c.mark = true
	await ticks(3)
	check(told.is_empty(), "nor can it point them out there %s" % [told])
	check(mate.state.in_car() and eyes.can_see(mate), "but sees who stands in its hatch")
	behind.spawn(level_at.call(c.place() * Vector3(7, .3, -4)), 0)
	await ticks(3)
	check(eyes.can_see(behind), "and who stands beside it")
	aim.call(behind.heart(.6))
	await ticks(65)
	game.brains[gunner].c.mark = true
	await ticks(3)
	check(told == ["enemy"], "whom it can point out %s" % [told])
	# Down at the own hood, which is in the way.
	mate.hold(0, WeaponStats.from_table("m249"), 100, 100)
	var low := foe if foe.state.alive else game.soldiers[4]
	low.spawn(c.place() * Vector3(0, .1, -Car.HALF.z - .6), 0)
	await ticks(60)
	var to := low.heart(.3) - mate.eye()
	game.brains[mate].c.yaw = atan2(-to.x, -to.z)
	game.brains[mate].c.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	game.brains[mate].c.fire = true
	await ticks(40)
	check(mate.state.ammo < 100 and low.state.health == 100.0 and c.health == full, "a guest cannot shoot through the own truck, nor hurt it %s" % [[mate.state.ammo, low.state.health, c.health]])
	game.brains[mate].c.fire = false
	deaths.clear()
	game.hurt_car(c, 5000, gunner)
	check(c.gone and deaths.size() >= 1 and deaths[0][2] == "car_blast" and deaths[0][1] == gunner, "one shot to pieces takes its people with it")


## Whether bots can get everywhere: from the town to each named place, and to everything lying about.
func _nav() -> void:
	await start(4)
	var waited := Time.get_ticks_msec()
	while not level.walkable() and Time.get_ticks_msec() - waited < 20000:
		await ticks(5)
	print("#     ready after %d ms" % (Time.get_ticks_msec() - waited))
	var map := get_world_3d().navigation_map
	check((load(level.get("WAYS") if level.get("WAYS") else "res://models/island_ways.res") as Ways).stamp == Ways.stamp_of(level), "the ways were worked out for the island as it is; if not, run tools/bake_ways.tscn")
	check(level.walkable(), "from the town to the harbor")
	var names := level.names()
	var from: Vector3 = names[0][1]
	var slowest := 0.0
	var all := 0.0
	var lost := []
	for n: Array in names.slice(1):
		var began := Time.get_ticks_usec()
		var path := Ways.path(map, from, n[1])
		var took := (Time.get_ticks_usec() - began) / 1000.0
		slowest = maxf(slowest, took)
		all += took
		var end: Vector3 = path[-1] if path else Vector3.INF
		if Vector2(end.x - n[1].x, end.z - n[1].z).length() > 6.0:
			lost.append([n[0], end.snappedf(.1), n[1]])
	check(lost.is_empty(), "every place can be walked to from the town; a way takes %.1f ms, %.1f at most %s" % [all / (names.size() - 1), slowest, lost])
	lost = []
	for r: Array in level.radio_spots:
		var path := Ways.path(map, from, r[2])
		var end: Vector3 = path[-1] if path else Vector3.INF
		var s := game.soldiers[0]
		var open := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(r[2] + Vector3.UP * 40, r[2] + Vector3.DOWN * .5, Soldier.LAYER_WORLD))
		if end.distance_to(r[2]) > 1.2 or not s.fits(r[2] + Vector3.UP * .1, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD) or open.is_empty() or absf(open.position.y - r[2].y) > .25:
			lost.append([r, end, open.get("position")])
	check(lost.is_empty(), "every radio stands in the open and can be walked to %s" % [lost])
	lost = []
	for p: Vector3 in level.loot_spots:
		if p.y > level.floor_at(p) + 6:
			continue  # up a ladder, which is for people
		var path := Ways.path(map, from, p)
		if path.is_empty() or path[-1].distance_to(p) > 1.6:
			lost.append([p.snappedf(.1), path[-1].snappedf(.1) if path else Vector3.INF])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var other := 0
	for i in 400:
		var p := Vector3(rng.randf_range(-level.half.x, level.half.x), 0, rng.randf_range(-level.half.y, level.half.y))
		p.y = level.floor_at(p) + rng.randf_range(-2, 9)
		if absf(level.walk_near(p).distance_to(p) - NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p).distance_to(p)) > .01:
			other += 1
	check(other == 0, "the nearest place to walk is the same as the whole map gives (%d of 400 are not)" % other)
	check(lost.size() < level.loot_spots.size() * .04, "%d of %d places where things lie cannot be walked to %s" % [lost.size(), level.loot_spots.size(), lost.slice(0, 80)])


## Whole rounds between bots, as fast as the computer can: SALTS=1,2 names the rounds.
func _bots() -> void:
	while not level.walkable():
		await ticks(5)
	for salt: String in (OS.get_environment("SALTS") if OS.has_environment("SALTS") else "1").split(","):
		await start(int(salt), int(OS.get_environment("PEOPLE")))
		var r := game.royale
		var causes := {}
		var wins := []
		var ours := []
		game.killed.connect(func(v: Soldier, by: Soldier, _head: bool, how: String) -> void:
			if v.state.team == 0:
				ours.append("%s %d s %s by %s %s %d m" % [v.state.name, game.tick / 60, v.weapon.id, how, by.weapon.id, v.global_position.distance_to(by.global_position)]))
		game.killed.connect(func(_v: Soldier, _k: Soldier, _h: bool, how: String) -> void:
			causes[how] = causes.get(how, 0) + 1)
		game.finished.connect(func(w: int) -> void: wins.append(w))
		for s in game.soldiers:
			var brain := RoyaleBrain.new(s, game, .5)
			game.brains[s] = brain
			s.damaged.connect(func(_a: float, from: Vector3) -> void: brain.hurt_from(from))
		var armed_at := {}
		var landed := {}
		var still := {}  # bot -> [place, ticks there]
		var idle := []
		var spent := 0
		var worst := 0
		var slow := []
		var last_out := ""
		var tale := _listen()
		var called := {}
		r.marked.connect(func(m: Royale.Mark) -> void:
			if m.by.state.is_bot:
				called[m.kind] = called.get(m.kind, 0) + 1)
		while not game.over and game.tick < 60 * 600:
			var began := Time.get_ticks_usec()
			await get_tree().physics_frame
			var took := Time.get_ticks_usec() - began
			spent += took
			worst = maxi(worst, took)
			if took > 12000:
				slow.append([game.tick, took / 1000])
			for s in game.soldiers:
				if not s.state.alive or s.state.flying():
					continue
				if not landed.has(s):
					landed[s] = game.tick
					if tale.landed < 0.0:
						tale.landed = game.tick / 60.0
					var near := INF  # the closest enemy, on the ground or still on the way down
					for o in game.soldiers:
						if o.state.alive and o.state.team != s.state.team and o.state.move != PlayerState.Move.RIDE:
							near = minf(near, Vector2(o.global_position.x - s.global_position.x, o.global_position.z - s.global_position.z).length())
					if near < INF:
						tale.apart.append(near)
					still[s] = [s.global_position, 0]
				if not armed_at.has(s) and not s.weapon.unarmed():
					armed_at[s] = game.tick - landed[s]
				if s.global_position.distance_to(still[s][0]) > 2.0 or s.state.wounded:  # who may lie and wait for help
					still[s] = [s.global_position, 0]
				still[s][1] += 1
				if still[s][1] == 60 * 25:
					idle.append([s.state.name, s.global_position.snappedf(.1), s.weapon.id, game.tick / 60, game.brains[s]._fleeing, game.brains[s].want != null, game.brains[s]._visible])
			if tale.left.size() < r.areas.size() and game.tick >= r.areas[tale.left.size()][1]:
				tale.left.append([r.squads_left(), r.people_left()])
			if game.tick % 120 == 0:
				for s in game.soldiers:
					tale.packet = maxi(tale.packet, Wire.pack_match(0, game, s, 0).size())
			if game.tick % 1800 == 0:
				last_out += " %d:%d" % [game.tick / 60, r.people_left()]
		var waits := armed_at.values()
		waits.sort()
		check(wins.size() == 1 and (wins[0] >= 0 or r.places.has(0)), "round %s: squad %s won after %d s; alive at each second:%s" % [salt, wins, game.tick / 60, last_out])
		if called:
			print("      bots pointed out %s" % called)
		check(armed_at.size() >= 20 or wins == [-1], "%d of 24 found a gun, half of them within %.0f s of landing" % [armed_at.size(), waits[waits.size() / 2] / 60.0 if waits else 0.0])
		check(causes.get("area", 0) <= 6, "how they died: %s" % causes)
		check(idle.size() <= 2, "stood still for 25 s: %s" % [idle])
		print("#     the first squad came in at %s: %s" % [r.places.get(0), ours])
		_tell(tale, int(salt), causes, waits)
		print("#     %.2f ms a tick, %.0f at most; over 12 ms: %s" % [spent / 1000.0 / game.tick, worst / 1000.0, slow.slice(0, 40)])


## Writes down how the fighting in a round goes. All times are in seconds from the start of the round.
func _listen() -> Dictionary:
	var tale := {"landed": -1.0, "hits": [], "left": [], "deaths": [], "bare": 0, "near": 0, "mated": 0, "alone": [], "last": "", "apart": [], "reach": [], "packet": 0, "downs": 0, "helped": 0, "calls": [], "back": 0}
	game.royale.called.connect(func(c: Royale.Call) -> void:
		tale.calls.append(c.radio.kind)
		tale.back += c.back.size())
	game.royale.went_down.connect(func(_s: Soldier, _by: Soldier, _how: String) -> void: tale.downs += 1)
	game.royale.helped_up.connect(func(_s: Soldier, _by: Soldier) -> void: tale.helped += 1)
	var fell := {}  # squad -> when the first of them died
	game.hit_landed.connect(func(by: Soldier, v: Soldier, _head: bool, _lethal: bool, _amount: float) -> void:
		if by.state.team != v.state.team:
			tale.hits.append(game.tick / 60.0))
	game.killed.connect(func(v: Soldier, by: Soldier, _head: bool, how: String) -> void:
		var now := game.tick / 60.0
		tale.deaths.append(now)
		tale.last = how
		if how == "shot":
			tale.reach.append(v.global_position.distance_to(by.global_position))
		tale.bare += int(v.guns.all(func(g: WeaponStats) -> bool: return g.unarmed()))
		# Whether someone could have come to help them up.
		var mates := game.royale.squad(v.state.team).filter(func(s: Soldier) -> bool: return s != v and s.state.alive and not s.state.wounded)
		tale.mated += int(not mates.is_empty())
		tale.near += int(mates.any(func(s: Soldier) -> bool: return s.global_position.distance_to(v.global_position) < 30.0))
		if mates.is_empty():
			tale.alone.append(now - fell.get(v.state.team, now))
		elif not fell.has(v.state.team):
			fell[v.state.team] = now)
	return tale


## One line of numbers about a finished round, which tests/rounds.py reads.
func _tell(tale: Dictionary, salt: int, causes: Dictionary, waits: Array) -> void:
	var ends := game.tick / 60.0
	# The longest time in which no squad hit another, from the first landing to the end.
	var quiet := [0.0, 0.0]  # how long, and when it began
	var before: float = tale.landed
	for at: float in tale.hits + [ends]:
		if at - before > quiet[0]:
			quiet = [at - before, before]
		before = maxf(before, at)
	print("NUMBERS " + JSON.stringify({"salt": salt, "ends": ends, "landed": tale.landed, "armed": waits[waits.size() / 2] / 60.0 if waits else -1.0,
		"armed_all": waits.size(), "first_hit": tale.hits[0] if tale.hits else -1.0, "first_death": tale.deaths[0] if tale.deaths else -1.0,
		"quiet": quiet[0], "quiet_from": quiet[1], "closed": game.royale.areas.map(func(a: Array) -> float: return a[1] / 60.0), "left": tale.left,
		"causes": causes, "bare": tale.bare, "mated": tale.mated, "near": tale.near, "alone": tale.alone, "deaths": tale.deaths, "last": tale.last, "apart": tale.apart, "reach": tale.reach, "packet": tale.packet, "downs": tale.downs, "helped": tale.helped, "calls": tale.calls, "back": tale.back}))


## Two bots in a squad with a person: they jump and land with them, keep close, and ride along.
func _mates() -> void:
	while not level.walkable():
		await ticks(5)
	await start(12)
	var r := game.royale
	var s := game.soldiers[0]
	var mates := game.soldiers.slice(1, 3)
	for o in game.soldiers:
		if o != s and o.state.team != s.state.team:
			o.state.move = PlayerState.Move.NORMAL
			o.state.alive = false  # nobody to fight with
			o.global_position = Vector3(0, -50, 0)
	for m: Soldier in mates:
		game.brains[m] = RoyaleBrain.new(m, game, .5)
	var jumper := Jumper.new()
	jumper.me = s
	jumper.at = (r.over_land + 4.0) * 60
	game.brains[s] = jumper
	while s.state.flying() and game.tick < 6000:
		await ticks(1)
	var waited := 0
	while mates.any(func(m: Soldier) -> bool: return m.state.flying()) and waited < 1200:
		await ticks(1)
		waited += 1
	var far := mates.map(func(m: Soldier) -> int: return roundi(m.global_position.distance_to(s.global_position)))
	check(waited < 900 and far.max() < 45, "they land %s m from the person, %.0f s after" % [far, waited / 60.0])
	var hand := Hand.new()
	game.brains[s] = hand
	await ticks(60 * 25)
	far = mates.map(func(m: Soldier) -> int: return roundi(m.global_position.distance_to(s.global_position)))
	check(far.max() < 60, "25 s later they are %s m away, with %s" % [far, mates.map(func(m: Soldier) -> String: return m.weapon.id)])
	# To a car somewhere else, which they should come to.
	var c: Car = r.cars[0]
	for m: Soldier in mates:
		m.spawn(NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, c.at + Vector3(12, 0, 4 + mates.find(m) * 3)), 0)
	s.spawn(c.place() * Vector3(-2, .3, 0), 0)
	await ticks(8)
	hand.c.use = true
	await ticks(60 * 9)
	check(c.riders().size() == 3 and c.driver() == s, "both get in beside whoever drives: %d in the car" % c.riders().size())
	hand.c.move = Vector2(0, 1)
	await ticks(90)
	hand.c.move = Vector2.ZERO
	await ticks(90)
	check(c.riders().size() == 3, "and stay in on the way")
	hand.c.use = true
	await ticks(90)
	check(c.riders().is_empty(), "and get out when the person does")
