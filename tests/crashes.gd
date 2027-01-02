extends Node3D
## A truck running into people, trees, walls and crates on Gannet Island, without a picture.
## Run: godot --headless --fixed-fps 60 --path . res://tests/crashes.tscn [-- people solid rest bodies damage handling tune]
## Speeds are set just before the hit, so that each is met at the speed it says.

const MPH := .44704

class Hand extends RefCounted:
	var move := Vector2.ZERO
	var use := false
	var brake := false
	var prone := false
	var yaw := 0.0
	var slot := 0
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.move = move
		c.use = use
		c.jump_held = brake
		c.prone = prone
		c.yaw = yaw
		use = false
		return c
	func reset() -> void:
		pass

var fails := 0
var level: Level
var game: Match
var c: Car
var s: Soldier  ## who drives
var hand: Hand
var hits: Array[Impact] = []
var deaths := []
var trunk := .3  ## how thick the tree is
var field := Vector3.ZERO  ## open, level ground


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func start() -> void:
	if has_node("Wall"):  # from _wall, in the way of whatever comes next
		$Wall.free()
	if game:
		game.free()
		await get_tree().physics_frame
	game = Match.new()
	game.level = level
	game.salt = 10
	game.sides = Royale.uniforms("us")
	game.set_mode("royale")
	add_child(game)
	for r: Dictionary in Royale.roster([{"name": "P", "team": 0, "bot": false, "guns": [["m4", {}], ["glock", {}], {}]}], true, "us"):
		var who := game.add_soldier(r.name, r.team, r.bot, WeaponStats.from_table(""), WeaponStats.from_table(""))
		game.brains[who] = Hand.new()
	for who in game.soldiers:
		game.respawn(who)
		who.spawn(on(Vector3(-60 + who.state.id * 3.0, 0, 90)), 0)
	game.impact.connect(func(h: Impact) -> void: hits.append(h))
	game.killed.connect(func(v: Soldier, k: Soldier, _h: bool, how: String) -> void: deaths.append([v, k, how]))
	c = game.royale.cars[0]
	s = game.soldiers[0]
	hand = game.brains[s]


func on(at: Vector3) -> Vector3:
	at.y = level.floor_at(at) + .05
	return at


## The driver at the wheel there, going that way at a speed.
func drive(at: Vector3, way: Vector3, speed: float) -> void:
	if s.state.move != PlayerState.Move.DRIVE:
		s.spawn(on(at), 0)
		c.at = on(at)
		c.settle()
		s.sit(c.id + 1, 0, on(at), 0)
	s.state.health = 100.0
	s.state.car_speed = speed
	s.state.car_drift = Vector3.ZERO
	s.state.car_spin = 0.0
	s.state.car_stall = 0.0
	s.state.lie_yaw = atan2(-way.x, -way.z)
	s.global_position = on(at)
	s.velocity = way.normalized() * speed
	s.state.on_floor = true
	c.health = Tuning.royale().car_health
	c.zones = [0.0, 0.0, 0.0, 0.0]
	c._hull = -1.0
	c._lately.clear()
	c._was = c.place()
	hand.move = Vector2.ZERO
	hand.brake = false
	hits.clear()
	deaths.clear()


## The pedal that keeps a speed there.
func hold(speed: float) -> void:
	hand.move = Vector2(0, clampf(speed / (23.0 if level.on_road(s.global_position) else 23.0 * float(Tuning.royale().car_rough)), 0, 1))


func _ready() -> void:
	var parts := Array(OS.get_cmdline_user_args())
	if parts.is_empty():
		parts = ["people", "solid", "rest", "bodies", "damage", "handling", "tune"]
	level = Levels.make("island")
	add_child(level)
	await ticks(3)
	field = _open_ground()
	for p: String in parts:
		print("# " + p)
		await start()
		await call("_" + p)
		if has_node("Wall"):  # or the next part drives into it
			get_node("Wall").free()
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)


## Some level ground with nothing on it for 36 m to the north and 5 m to the sides.
func _open_ground() -> Vector3:
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(10, 1.2, 60)
	for x in range(-240, 240, 12):
		for z in range(-240, 240, 12):
			var at := on(Vector3(x, 0, z))
			var flat := true
			for i in range(-30, 31, 6):
				flat = flat and absf(level.floor_at(at + Vector3(0, 0, i)) - at.y) < .5 and absf(level.floor_at(at + Vector3(4, 0, i)) - at.y) < .5
			if not flat or level.inland(at) < 45:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = box
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.6)
			q.collision_mask = Soldier.LAYER_WORLD
			if space.intersect_shape(q, 1).is_empty():
				return at
	return Vector3.ZERO


func _people() -> void:
	print("      open ground at ", field.snappedf(1))
	for row: Array in [[5, "shoved"], [15, "knocked down"], [25, "killed"], [50, "killed"]]:
		for off: float in [0.0, .7]:
			var foe := game.soldiers[3]
			drive(field + Vector3(0, 0, 3.7 + Car.HALF.z), Vector3.FORWARD, row[0] * MPH)
			foe.spawn(on(field + Vector3(off, 0, 3)), 0)
			hold(row[0] * MPH)
			var past := false  # whether the car was ever where they stand
			var least := 99.0
			var down := false
			var before := 0.0
			var after := 0.0
			for i in 200:
				hand.brake = hits.size() > 0 and (i > 45 or row[1] == "knocked down")
				before = s.state.car_speed if hits.is_empty() else before
				await get_tree().physics_frame
				if hits and after == 0.0:
					after = s.state.car_speed
					hand.move = Vector2.ZERO
				down = down or foe.state.down > 0.0
				if foe.state.alive:
					least = minf(least, foe.state.health)
					var p := c.place().affine_inverse() * foe.global_position
					past = past or foe.state.down == 0.0 and absf(p.x) < Car.HALF.x + .2 and absf(p.z) < Car.HALF.z + .2
			var h: Impact = hits[0] if hits else null
			var said := "%d mph, %.1f m off the middle: %s, %s, health %.0f, car %.1f to %.1f m/s, car damage %.0f" % [row[0], off, row[1], Impact.Tier.keys()[h.tier] if h else "no hit", least if foe.state.alive else 0.0, before, after, Tuning.royale().car_health - c.health]
			match row[1]:
				"shoved":
					check(h and foe.state.alive and least > 90.0 and not down and not past, said)
				"knocked down":
					check(h and foe.state.alive and down and least < 80.0 and foe.state.down == 0.0, said)
				_:
					check(h and deaths.size() == 1 and deaths[0] == [foe, s, "car"], said)
			check(h and h.zone == Impact.Zone.FRONT and after > before * .85 and after < before and c.health < Tuning.royale().car_health, "      it slows a little, and takes a little damage in front")
	# The way it is played: from a standstill on grass, with the pedal down.
	var grass := _grass()
	for row: Array in [[1.0, "standing right in front"], [6.0, "standing 6 m off"], [6.0, "running away"], [15.0, "standing 15 m off"]]:
		var foe := game.soldiers[3]
		drive(grass, Vector3.FORWARD, 0)
		foe.spawn(on(grass + Vector3(.2, 0, -Car.HALF.z - row[0])), 0)
		hand.move = Vector2(0, 1)
		var took := 0
		while took < 240 and deaths.is_empty():
			if row[1] == "running away" and foe.state.down == 0.0:
				foe.velocity = Vector3.FORWARD * 6.0
			await get_tree().physics_frame
			took += 1
		check(deaths.size() == 1 and deaths[0] == [foe, s, "car"], "pedal down on grass, %s: dead after %.1f s and %.0f m, at %.1f m/s" % [row[1], took / 60.0, grass.distance_to(s.global_position), s.state.car_speed])
	# Lying down, every way round, and with only the legs in the way.
	for row: Array in [[0.0, 0.0, 3.0], [0.0, PI / 2, 5.0], [.3, PI, 12.0], [1.9, PI / 2, 8.0], [0.0, 0.0, 15.0], [0.0, 0.0, 23.0]]:
		var foe := game.soldiers[3]
		drive(field + Vector3(0, 0, 9), Vector3.FORWARD, row[2])
		foe.spawn(on(field + Vector3(row[0] * -1.0, 0, 2)), row[1])
		game.brains[foe].prone = true
		game.brains[foe].yaw = row[1]
		foe.state.prone_amount = 1.0
		foe.state.lie_yaw = row[1]
		hold(row[2])
		var began := foe.global_position
		var pushed := 0.0
		for i in 200:
			await get_tree().physics_frame
			if deaths:
				break
			pushed = began.distance_to(foe.global_position)
		check(deaths.size() == 1 and pushed < .3 and s.state.car_speed > row[2] * .85, "lying down, %.1f m aside, turned %.0f degrees, at %.0f m/s: run over, after being pushed %.2f m; the car goes on at %.1f m/s" % [row[0], rad_to_deg(row[1]), row[2], pushed, s.state.car_speed])
		game.brains[foe].prone = false
		game.brains[foe].yaw = 0.0
	var low := game.soldiers[1]
	drive(field + Vector3(0, 0, 9), Vector3.FORWARD, 10)
	low.spawn(on(field + Vector3(0, 0, 2)), 0)
	game.brains[low].prone = true
	low.state.prone_amount = 1.0
	hold(10)
	await ticks(75)
	print("      health %.0f, car %.1f m/s, moved %.2f m, %s" % [low.state.health, s.state.car_speed, low.global_position.distance_to(on(field + Vector3(0, 0, 2))), c.place().affine_inverse() * low.global_position])
	check(low.state.alive and low.state.health == 100.0 and s.state.car_speed > 9.0 and low.global_position.distance_to(on(field + Vector3(0, 0, 2))) < .3, "one of their own lying down is passed over unhurt")
	game.brains[low].prone = false
	# A car that stopped over someone: they stay down until they crawled out, and nothing throws them about.
	drive(field, Vector3.FORWARD, 0)
	low.spawn(on(field + Vector3(0, 0, .5)), 0)
	game.brains[low].prone = true
	low.state.prone_amount = 1.0
	await ticks(20)
	game.brains[low].prone = false
	await ticks(60)
	var still := low.lying() and low.global_position.distance_to(on(field + Vector3(0, 0, .5))) < .3
	game.brains[low].move = Vector2(0, 1)
	await ticks(400)
	check(still and low.state.alive and not low.lying(), "under a parked car they stay down, crawl out and get up")
	game.brains[low].move = Vector2.ZERO
	low.spawn(on(Vector3(-54, 0, 90)), 0)
	# Several at once, and one of their own.
	drive(field + Vector3(0, 0, 10), Vector3.FORWARD, 20)
	for i in 4:
		game.soldiers[4 + i].spawn(on(field + Vector3(-.6 + i * .4, 0, 4 - i * 1.4)), 0)
	hold(20)
	await ticks(70)
	check(deaths.size() == 4 and s.state.car_speed > 8.0, "four in a row at 45 mph: %d dead, the car goes on at %.1f m/s" % [deaths.size(), s.state.car_speed])
	drive(field + Vector3(0, 0, 10), Vector3.FORWARD, 20)
	var mate := game.soldiers[1]
	mate.spawn(on(field + Vector3(.2, 0, 4)), 0)
	await ticks(60)
	check(mate.state.alive and mate.state.health == 100.0, "one of their own is shoved, not hurt: %.0f" % mate.state.health)
	# Nobody slips through at top speed, wherever they stand across the front.
	var missed := 0
	for i in 12:
		drive(field + Vector3(0, 0, 10.0 + i * .033), Vector3.FORWARD, 23)
		game.soldiers[9].spawn(on(field + Vector3(-1.0 + i * .18, 0, 2)), 0)
		await ticks(40)
		missed += int(deaths.is_empty())
	check(missed == 0, "at top speed none of 12 slip through (%d did)" % missed)


## Level ground off the road, with room to speed up to the north.
func _grass() -> Vector3:
	for x in range(-300, 300, 10):
		for z in range(-300, 300, 10):
			var a := on(Vector3(x, 0, z))
			var ok := level.inland(a) > 45
			for i in 6:
				var b := a - Vector3(0, 0, i * 7)
				ok = ok and not level.on_road(b) and absf(level.floor_at(b) - a.y) < 1.0
			if ok and _clear_way(a, a - Vector3(0, 0, 38)):
				return a
	return field


## [a tree with room round it, a house wall seen from outside, the way it faces]
func _solid() -> void:
	var tree := _tree()
	var wall := _wall()
	await ticks(2)
	print("      tree at %s, wall at %s facing %s" % [tree.snappedf(.1), wall[0].snappedf(.1), wall[1].snappedf(.01)])
	for row: Array in [["tree", tree, Vector3.BACK], ["wall", wall[0], wall[1]]]:
		var out: Vector3 = row[2]
		var side := Vector3.UP.cross(out)
		for speed: float in [4.0, 20.0]:
			for how: String in ["head-on", "off-center", "glancing"]:
				var way := -out
				var shift := 0.0
				if how == "off-center":
					shift = .6
					if row[0] == "wall":
						way = -out.rotated(Vector3.UP, .6)
				elif how == "glancing":
					shift = Car.HALF.x + trunk * .9
					way = -out.rotated(Vector3.UP, 1.36) if row[0] == "wall" else way
				var across := Vector3.UP.cross(-way)
				var from: Vector3 = row[1] - way * (10.0 if how == "glancing" and row[0] == "wall" else 4.1 + Car.HALF.z) + (across * shift if row[0] == "tree" else Vector3.ZERO)
				drive(from, way, speed)
				hold(speed)
				var top := 0.0
				var least := INF
				var yaw := s.state.lie_yaw
				var turned := 0.0
				var spin := 0.0
				var since := 0
				var stall := 0.0
				var deep := 0.0
				for i in 110:
					await get_tree().physics_frame
					if hits:
						hand.move = Vector2.ZERO
						since += 1
						least = minf(least, s.state.car_speed) if since < 25 else least
						spin = maxf(spin, absf(s.state.car_spin))
						turned = maxf(turned, absf(angle_difference(yaw, s.state.lie_yaw)))
						stall = maxf(stall, s.state.car_stall)
					deep = maxf(deep, _inside())
				for h in hits:
					top = maxf(top, h.into)
				var kinds := hits.map(func(h: Impact) -> String: return Impact.Tier.keys()[h.tier])
				var said := "%s, %s at %.0f m/s: into it %.1f, %s, least speed %.1f, turned %.0f deg, power off %.2f s, car -%.0f, driver %.0f" % [row[0], how, speed, top, kinds, least, rad_to_deg(turned), stall, Tuning.royale().car_health - c.health, s.state.health]
				var ok := hits.size() > 0 and hits.size() < 14 and deep < .12
				match how:
					"head-on":
						ok = ok and top > speed * .8 and least < 0.0 and least > -4.5 and turned < .25 and (s.state.health < 90.0) == (speed > 10) and (stall > .5) == (speed > 10)
					"off-center":
						ok = ok and turned > (.2 if speed > 10 else .01)
					"glancing":
						ok = ok and top < speed * .6 and least > speed * .35 and s.state.alive
				check(ok, said + ("" if deep < .12 else ", %.2f m inside it" % deep))


## How far the car's box is into anything solid.
func _inside() -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Car.HALF.x * 2, .6, Car.HALF.z * 2)
	q.shape = box
	q.transform = c.place() * Transform3D(Basis.IDENTITY, Vector3.UP * .9)
	q.collision_mask = Soldier.LAYER_WORLD
	var deep := 0.0
	var pairs := get_world_3d().direct_space_state.collide_shape(q, 8)
	for i in range(0, pairs.size(), 2):
		if absf(pairs[i].y - pairs[i + 1].y) < .05:
			deep = maxf(deep, pairs[i].distance_to(pairs[i + 1]))
	return deep


func _clear_way(from: Vector3, to: Vector3, wide := 1.5) -> bool:
	var side := (to - from).cross(Vector3.UP).normalized() * wide
	for off: Vector3 in [Vector3.ZERO, side, -side]:
		for h: float in [.6, 1.1]:
			if not game.clear(from + off + Vector3.UP * h, to + off + Vector3.UP * h):
				return false
	return absf(level.floor_at(from) - level.floor_at(to)) < .5


func _tree() -> Vector3:
	for body in level.find_children("*", "StaticBody3D", true, false):
		for one in body.get_children():
			if one is CollisionShape3D and one.shape is CylinderShape3D and one.shape.height == 4.0 and one.shape.radius > .2:
				var at := on(one.global_position)
				if _clear_way(at + Vector3(0, 0, 8), at + Vector3(0, 0, .6)) and _clear_way(at + Vector3(2.2, 0, 8), at + Vector3(2.2, 0, -7), .4) and _clear_way(at + Vector3(0, 0, -.6), at + Vector3(0, 0, -8)):
					trunk = one.shape.radius
					return at
	return Vector3.ZERO


## A thin concrete wall across the open ground: [its foot, the way it faces].
func _wall() -> Array:
	if not has_node("Wall"):
		var body := StaticBody3D.new()
		body.name = "Wall"
		body.collision_layer = Soldier.LAYER_WORLD
		body.set_meta("surface", "concrete")
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(60, 5, .15)
		body.add_child(shape)
		add_child(body)
		body.global_position = on(field + Vector3(0, 0, -8)) + Vector3.BACK * -.075
	return [on(field + Vector3(0, 0, -8)), Vector3.BACK]


func _rest() -> void:
	var wall := _wall()
	await ticks(2)
	drive(wall[0] + wall[1] * 3.2, -wall[1], 0.0)
	hand.move = Vector2(0, 1)
	await ticks(60)
	var first := hits.size()
	var health := c.health
	await ticks(300)
	check(hits.size() == first and c.health == health and s.state.car_speed < .3, "five seconds against a wall with the pedal down: %d hits on getting there, %d more, no damage" % [first, hits.size() - first])
	hand.move = Vector2(.7, 1)
	await ticks(180)
	check(hits.size() - first <= 2 or absf(s.state.car_speed) > 3.0, "nor when steering against it: %d more" % (hits.size() - first))


func _bodies() -> void:
	# Someone knocked down, by a driver who does not brake.
	var push := Tuning.crash().knock_push
	Tuning.crash().knock_push = .4  # so that they lie in its way
	var foe := game.soldiers[3]
	drive(field + Vector3(0, 0, 9), Vector3.FORWARD, 8)
	foe.spawn(on(field + Vector3(0, 0, 3)), 0)
	hold(8)
	await ticks(200)
	check(not foe.state.alive and deaths == [[foe, s, "car"]] and hits.size() == 2, "someone knocked down in its way is run over if it goes on: %d hits" % hits.size())
	Tuning.crash().knock_push = push
	foe.spawn(on(Vector3(-40, 0, 90)), 0)
	# A body on the ground, in the way of a slow car.
	var doll := Ragdoll.new()
	add_child(doll)
	doll.start(Ragdoll.standing(on(field + Vector3(0, 0, 0)), 0, 0), Vector3.ZERO)
	await ticks(120)
	drive(field + Vector3(0, 0, 6), Vector3.FORWARD, 5)
	hold(5)
	var least := INF
	var up := 0.0
	for i in 150:
		await get_tree().physics_frame
		least = minf(least, s.state.car_speed)
		up = maxf(up, absf(s.global_position.y - level.floor_at(s.global_position)))
	check(least > 4.2 and up < .3 and hits.is_empty(), "a body on the ground does not hold it up: never below %.1f m/s, %.2f m off the ground" % [least, up])
	doll.free()


func _damage() -> void:
	var t := Tuning.crash()
	var full: float = Tuning.royale().car_health
	check(c.power() == 1.0 and c.pulls() == 0.0, "a whole car has all its power")
	drive(field, Vector3.FORWARD, 0)
	c.dent(Impact.Zone.LEFT, full * (1 - t.weak_below) + 1)
	check(c.power() == t.weak_power and c.pulls() == 0.0, "below %.0f%% it is weaker" % (t.weak_below * 100))
	c.dent(Impact.Zone.LEFT, full * (t.weak_below - t.failing_below))
	check(c.power() == t.failing_power and c.pulls() < 0.0, "below %.0f%% it pulls to the side that was hit" % (t.failing_below * 100))
	var yaw := s.state.lie_yaw
	hand.move = Vector2(0, 1)
	await ticks(150)
	check(angle_difference(yaw, s.state.lie_yaw) > .1 and s.state.car_speed > 3.0, "driving straight on it turns left by itself, %.0f degrees" % rad_to_deg(angle_difference(yaw, s.state.lie_yaw)))
	# Out and in again.
	hand.move = Vector2.ZERO
	hand.brake = true
	await ticks(60)
	hand.brake = false
	var kept := [c.health, c.zones.duplicate()]
	hand.use = true
	await ticks(3)
	check(not s.state.in_car(), "the driver gets out")
	await ticks(30)
	hand.use = true
	await ticks(3)
	check(s.state.move == PlayerState.Move.DRIVE and [c.health, c.zones] == kept, "and in again, and the damage is as it was")
	c.dent(Impact.Zone.FRONT, full)
	check(c.health == 0.0 and not c.gone and c.dead() and s.state.alive, "at nothing left the engine is dead, but it does not blow up")
	hand.move = Vector2(0, 1)
	s.state.car_speed = 0.0
	await ticks(60)
	check(absf(s.state.car_speed) < .1, "and it does not move")
	c.hurt(t.dead_hull * .5, game.soldiers[4])
	check(not c.gone, "a few bullets do not set it off")
	hand.move = Vector2.ZERO
	hand.use = true
	await ticks(3)
	Tuning.crash().back_after = 1.0
	s.spawn(on(Vector3(-60, 0, 90)), 0)
	await ticks(90)
	check(c.health == full and c.zones == [0.0, 0.0, 0.0, 0.0] and c.place().origin.distance_to(c._home.origin) < .1, "switched on, it comes back whole where it began")
	Tuning.crash().back_after = 0.0
	c.dent(Impact.Zone.FRONT, 50)
	# Crates give way, and stand again in the next round.
	var crate := level.breakables[0]
	var at := on(crate.middle)
	var found := false
	for one in level.breakables:
		for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			if not found and one.size.x < 2 and _clear_way(on(one.middle) - way * 9, on(one.middle) - way * 1.2, 1.2):
				crate = one
				at = on(one.middle)
				drive(at - way * 7.0, way, 12)
				found = true
	await ticks(60)
	check(crate.broken and hits.any(func(h: Impact) -> bool: return h.broke >= 0), "a crate gives way at 12 m/s, and the car keeps %.1f" % hits[0].velocity.length() if hits else "no crate was hit")
	var full_speed := s.state.car_speed
	check(full_speed > 3.0, "it goes on at %.1f m/s" % full_speed)
	await start()
	check(level.breakables.all(func(b: Breakable) -> bool: return not b.broken) and game.royale.cars.all(func(o: Car) -> bool: return o.health == full), "in a new round every crate stands and every truck is whole")


## The numbers of a drive without a crash, to compare with those before this work.
func _handling() -> void:
	drive(field + Vector3(0, 0, 25), Vector3.FORWARD, 0)
	var line := []
	for i in 150:
		hand.move = Vector2(0 if i < 60 else .5 if i < 100 else -.5, 1)
		hand.brake = i > 130
		await get_tree().physics_frame
		if i % 30 == 29:
			line.append([s.global_position.snappedf(.001), snappedf(s.state.car_speed, .001), snappedf(s.state.lie_yaw, .0001)])
	print("      ", line)


func _tune() -> void:
	var all := Tuning.crash().to_dict()
	check(all.size() > 40 and load(Tuning.CRASH) is CrashTuning, "%d numbers can be changed in the inspector" % all.size())
	var shared := Tuning.shared()
	shared = shared.duplicate(true)
	shared.crash["bounce"] = .5
	shared.crash["shake"] = 1e9
	shared.crash["cooldown"] = "no"
	Tuning.adopt(shared)
	check(Tuning.crash().bounce == .5 and Tuning.crash().shake == .5 and Tuning.crash().cooldown == all.cooldown, "the host's count for everyone, within their range")
	Tuning.reload()
	check(Tuning.crash().bounce == all.bounce, "and are gone after")
