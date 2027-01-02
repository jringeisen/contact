extends Node3D
## Gannet Island: how long it takes to build, whether its places and roads can be walked, houses entered and
## climbed, windows jumped out of, towers climbed, and whether the sea stops people. Run: godot --headless --fixed-fps 60 --path . res://tests/island.tscn
## With `-- climb` it does the windows and towers instead of the roads and stairs, and with `-- plants` whether bushes
## hide people the same for everyone, what the ground is, and whether people and trucks get along its paths.

## Runs from one point to the next, sprinting.
class Walker extends RefCounted:
	var me: Soldier
	var way := PackedVector2Array()
	var i := 0
	var slow := 0  ## ticks without getting anywhere
	var stuck := []
	var up := 0.0  ## highest
	var reach := .9
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		up = maxf(up, me.global_position.y)
		if i >= way.size():
			return c
		var to := way[i] - Vector2(me.global_position.x, me.global_position.z)
		if to.length() < reach:
			i += 1
			slow = 0
			return c
		c.yaw = atan2(-to.x, -to.y)
		c.move = Vector2(0, 1)
		c.sprint = reach > 1.0
		slow = slow + 1 if Vector2(me.velocity.x, me.velocity.z).length() < 1.0 else 0
		if slow == 90:
			stuck.append(me.global_position.snappedf(.1))
		return c
	func reset() -> void:
		pass

class Still extends RefCounted:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass

class Jumper extends Still:
	var me: Soldier
	var sill: Vector3
	var out: Vector3
	var gone := 0.0  ## metres outside the wall
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = atan2(-out.x, -out.z)
		gone = (me.global_position - sill).dot(out)
		if gone < 1.2:
			c.move = Vector2(0, 1)
			c.jump = gone > -.75 and gone < -.2 and me.state.on_floor
		return c

class Climber extends Still:
	var me: Soldier
	var on: Ladder
	var down := false
	func command(_d: float) -> PlayerCommand:
		var c := PlayerCommand.new()
		c.yaw = atan2(on.out.x, on.out.z)
		var here := on.local(me.global_position)
		if not down and (here.z > -.9 or me.global_position.y < on.top - .1):
			c.move = Vector2(0, 1)
		elif down and me.global_position.y > on.at.y + .3:
			c.move = Vector2(0, -1)
		return c

var fails := 0
var level: Level
var game: Match


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += int(not ok)


func walker(way: PackedVector2Array, y := INF, reach := 2.5) -> Walker:
	var w := Walker.new()
	w.me = game.add_soldier("Walker", 0, false)
	w.way = way
	w.reach = reach
	game.brains[w.me] = w
	w.me.collision_layer = 0  # they pass through each other
	w.me.collision_mask &= ~Soldier.LAYER_SOLDIER
	w.me.spawn(level.land.on(way[0]) + Vector3.UP * .1 if y == INF else Vector3(way[0].x, y, way[0].y), 0)
	return w


## Someone who passes through the others.
func _guest() -> Soldier:
	var s := game.add_soldier("Guest", 0, false)
	s.collision_layer = 0
	s.collision_mask &= ~Soldier.LAYER_SOLDIER
	return s


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var from := Time.get_ticks_msec()
	level = Levels.make("island")
	add_child(level)
	print("built in %.1f s, %d nodes" % [(Time.get_ticks_msec() - from) / 1000.0, get_tree().get_node_count()])
	game = Match.new()
	game.level = level
	add_child(game)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var land: IslandGround = level.land
	var area := 0.0
	for i in land.coast.size():
		area += land.coast[i - 1].cross(land.coast[i]) / 2
	print("land %.2f square km, %d houses" % [absf(area) / 1e6, level.houses.size()])
	var space := get_world_3d().direct_space_state

	# The drawn ground, the solid ground and `height` are the same.
	var off := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for k in 400:
		var p := Vector2(rng.randf_range(-330, 330), rng.randf_range(-300, 300))
		if land.shore(p) < 2:
			continue
		var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.y), Vector3(p.x, -5, p.y), Soldier.LAYER_WORLD)
		ray.exclude = []
		var hit := space.intersect_ray(ray)
		while hit and hit.collider.name != "Ground":
			ray.exclude = ray.exclude + [hit.rid]
			hit = space.intersect_ray(ray)
		off = maxf(off, absf(hit.position.y - land.height(p)) if hit else 99.0)
	check(off < .02, "the ground is solid where it is drawn (%.3f m off at most)" % off)

	var place := game.add_soldier("Stops", 0, false)
	var bad := []
	for i in level.STOPS.size():
		var s: Array = level.stop(i)
		place.spawn(s[1], s[2])
		if not place.fits(s[1], Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD):
			bad.append(s[0])
	for t in 2:
		for s: Transform3D in level.spawns[t]:
			if not place.fits(s.origin, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD):
				bad.append(s.origin)
	check(bad.is_empty(), "room to stand at every stop and start %s" % [bad])

	if "climb" in OS.get_cmdline_user_args():
		await _climbing()
	elif "plants" in OS.get_cmdline_user_args():
		await _plants()
	else:
		await _walking()
	check(game.rescues == 0, "nobody fell out of the island (%d)" % game.rescues)
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)


func _plants() -> void:
	var land: IslandGround = level.land
	var growth: Growth = level.growth
	var space := get_world_3d().direct_space_state
	# Someone crouching behind a bush, looked at from further away and from next to it.
	var hidden := 0
	var near := 0
	var tried := 0
	var done := {}
	for all: Array in growth._bushes.values():
		for b: Array in all:
			if done.has(b[0]) or b[1] < .85 or tried >= 60:
				continue
			done[b[0]] = true
			for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
				var at := land.on(Vector2(b[0].x, b[0].z)) + Vector3.UP * .55
				var eye := at + way * 14.0
				eye.y = land.height(Vector2(eye.x, eye.z)) + 1.2
				var behind: Vector3 = at - way * (b[1] + .1)
				if not game.clear(eye, behind) or not game.clear(eye, at):
					continue
				tried += 1
				hidden += int(not game.sees(eye, behind))
				near += int(game.sees(at + way * 1.2, behind))
				break
	check(tried > 20 and hidden >= tried * .9, "%d of %d people crouching behind a bush are hidden from bots, and no bullet is stopped" % [hidden, tried])
	check(near == tried, "from next to it %d of %d are seen" % [near, tried])
	# With every setting for graphics the same plants stand there, but for grass too low to hide in.
	var drawn := []
	for q in 3:
		growth.scale_to(q)
		await _ticks(2)
		var n := 0
		for m: Node in growth.get_children():
			if m.get_meta("prop", "") == "plant":
				n += m.multimesh.instance_count if m.visible else 0
		drawn.append(n)
	check(drawn[0] > 0 and drawn[0] == drawn[1] and drawn[1] == drawn[2], "as many plants with Low, Medium and High graphics %s" % [drawn])
	var tall := {"grass": Growth.shape("grass_meadow").get_aabb().end.y * 1.2 * .6}  # as in grass.gdshader
	for kind: String in Growth.KINDS:
		if not Growth.KINDS[kind].has("crown") and not Growth.KINDS[kind].get("bare", false):
			tall[kind] = Growth.shape(kind).get_aabb().end.y
	check(tall.values().max() < Soldier.PRONE_EYE * .75, "what bots see through is too low to hide in %s" % [tall])
	check((load(IslandPlants.PATH) as IslandPlants).stamp == IslandPlants.stamp_of(level), "what grows was worked out for the island as it is (or run tools/plant_island.tscn)")
	# What the ground is.
	var found := {}
	for x in range(-330, 330, 5):
		for z in range(-300, 300, 5):
			if land.shore(Vector2(x, z)) < 1.0:
				continue
			var kind: String = Sfx.earth("dirt", land.on(Vector2(x, z)))
			found[kind] = found.get(kind, 0) + 1
	check(found.has_all(["grass", "leaves", "mud", "gravel", "hard"]), "the ground is of many kinds %s" % [found])
	check(Sfx.earth("wood", land.on(Vector2(-37, 92))) == "wood", "wood stays wood")
	# People along every footpath, both ways round the bends, and a truck's width along the track.
	var walkers := {}
	for i in level.cover.lines.size():
		walkers[i] = walker(level.cover.lines[i], INF, 1.2)
	for t in 60 * 60:
		await get_tree().physics_frame
		if walkers.values().all(func(w: Walker) -> bool: return w.i >= w.way.size()):
			break
	var bad := []
	for i: int in walkers:
		if walkers[i].i < walkers[i].way.size() or walkers[i].stuck:
			bad.append([i, walkers[i].me.global_position.snappedf(.1), walkers[i].stuck])
	check(bad.is_empty(), "every footpath and track can be walked %s" % [bad])
	bad = []
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	q.shape.size = Vector3(Car.HALF.x * 2, 1.4, Car.HALF.z * 2)
	q.collision_mask = Soldier.LAYER_WORLD
	for track: PackedVector2Array in level.cover.lines.slice(IslandCover.paths()):
		for i in track.size() - 1:
			var way := (track[i + 1] - track[i]).normalized()
			var ahead := Vector3(way.x, 0, way.y)  # standing on its wheels there, as Car.stance has it
			var side := ahead.cross(Vector3.UP)
			var at := land.on(track[i])
			var rise := func(off: Vector3) -> float: return level.floor_at(at + off) - level.floor_at(at - off)
			var forward: Vector3 = (ahead * Car.BASE + Vector3.UP * rise.call(ahead * Car.BASE / 2)).normalized()
			var up: Vector3 = (side * Car.TRACK * 2 + Vector3.UP * rise.call(side * Car.TRACK)).cross(forward).normalized()
			var met := {}
			for off: float in [0.0, .5, -.5]:  # of the middle: there is something to steer round here and there
				q.transform = Transform3D(Basis(forward.cross(up).normalized(), up, -forward), at + side * off + up * (Car.SHELL_LOW + Car.SHELL_HIGH + .3) / 2)
				var hits := space.intersect_shape(q, 4).filter(func(hit: Dictionary) -> bool: return not hit.collider.has_meta("breakable"))  # fences give way
				if hits.is_empty():
					met = {}
					break
				met = hits[0]
			if met:
				bad.append([track[i], met.collider.name, met.collider.get_meta("surface", "")])
	check(bad.is_empty(), "a truck fits along every track %s" % [bad])


func _walking() -> void:
	var land: IslandGround = level.land
	var bad := []
	# Along every road, both halves of the longest one at a time.
	var walkers := {}
	for r in IslandGround.ROADS.size():
		var line := IslandGround._curve(IslandGround.ROADS[r][1], 8)
		var parts := ceili(line.size() / 14.0)
		for k in parts:
			var piece := line.slice(k * 14, mini(line.size(), k * 14 + 16))
			if piece.size() > 1:
				walkers["road %d.%d" % [r, k]] = walker(piece)
	# Straight out to sea from the middle of the coast's parts.
	var swimmers := []
	for k in range(0, land.coast.size(), 8):
		var c := land.coast[k]
		var out := c.normalized()
		var at := c - out * 6
		swimmers.append(walker(PackedVector2Array([at, c + out * 60])))
	# In at the front door, up the stairs and to the far end of the floor above.
	var climbers := {}
	for h in level.houses.size():
		var house: Array = level.houses[h]
		if house[3] < 2:
			continue
		var at: Transform3D = house[0]
		var way := PackedVector2Array()
		for p: Vector2 in [Vector2(0, house[2] / 2 + 2.5), Vector2(0, house[2] / 2 - 1.2), Vector2(-house[1] / 2 + .8, -house[2] / 2 + 5.7), Vector2(-house[1] / 2 + .8, -house[2] / 2 + .6), Vector2(-house[1] / 2 + 2.4, -house[2] / 2 + .6), Vector2(0, 0)]:
			var q := at * Vector3(p.x, 0, p.y)
			way.append(Vector2(q.x, q.z))
		var w := walker(way, INF, .35)
		climbers[h] = [w, at.origin.y]
	for t in 60 * 45:
		await get_tree().physics_frame
		if walkers.values().all(func(w: Walker) -> bool: return w.i >= w.way.size()) and climbers.values().all(func(c: Array) -> bool: return c[0].i >= c[0].way.size()) and t > 60 * 15:
			break
	bad = []
	for name: String in walkers:
		var w: Walker = walkers[name]
		if w.i < w.way.size():
			bad.append([name, "%d of %d" % [w.i, w.way.size()], w.me.global_position.snappedf(.1)])
	check(bad.is_empty(), "every road can be run along %s" % [bad])
	bad = []
	var deepest := 0.0
	for w: Walker in swimmers:
		var p := w.me.global_position
		deepest = minf(deepest, p.y)
		if w.i > 1 or land.shore(Vector2(p.x, p.z)) < -level.WADE - 4 or p.y < -1.6:
			bad.append(p.snappedf(.1))
	check(bad.is_empty() and deepest < -.3, "the sea stops people, %.1f m deep %s" % [-deepest, bad])
	bad = []
	for h: int in climbers:
		var w: Walker = climbers[h][0]
		if w.i < w.way.size() or w.me.global_position.y < climbers[h][1] + 2.5:
			bad.append([h, w.i, w.me.global_position.snappedf(.1), climbers[h][1]])
	check(bad.is_empty(), "%d houses can be entered and climbed %s" % [climbers.size(), bad])


func _climbing() -> void:
	var bad := []
	# Out of every window: a run up of a metre and a half, Space at the wall.
	var jumpers := []
	for w: Array in level.windows:
		var j := Jumper.new()
		j.me = _guest()
		j.sill = w[0]
		j.out = w[1]
		game.brains[j.me] = j
		j.me.spawn(w[0] - w[1] * 1.0 + Vector3.UP * .1, atan2(-w[1].x, -w[1].z))
		jumpers.append(j)
	await _ticks(60 * 4)
	bad = []
	for j: Jumper in jumpers:
		if j.gone < 1.0 or not j.me.state.on_floor:
			bad.append([(j.sill as Vector3).snappedf(.1), snappedf(j.gone, .1), j.me.global_position.snappedf(.1)])
	check(bad.is_empty(), "one can jump out of all %d windows %s" % [jumpers.size(), bad])
	for j: Jumper in jumpers:
		game.brains[j.me] = Still.new()

	# Up every ladder, then back down it.
	var up := []
	for l in level.ladders:
		var c := Climber.new()
		c.me = _guest()
		c.on = l
		game.brains[c.me] = c
		c.me.spawn(l.at + l.out * .6 + Vector3.UP * .3, atan2(l.out.x, l.out.z))
		up.append(c)
	await _ticks(60 * 12)
	bad = []
	for c: Climber in up:
		var p := c.me.global_position
		if absf(p.y - c.on.top) > .1 or not c.me.state.on_floor or not c.me.fits(p, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD):
			bad.append([c.on.at.snappedf(.1), snappedf(c.on.top, .1), p.snappedf(.1)])
		c.down = true
	check(bad.is_empty(), "all %d ladders lead to where one can stand %s" % [up.size(), bad])
	await _ticks(60 * 10)
	bad = []
	for c: Climber in up:
		if absf(c.me.global_position.y - c.on.at.y) > 1.0:
			bad.append([c.on.at.snappedf(.1), c.me.global_position.snappedf(.1)])
	check(bad.is_empty(), "and back down %s" % [bad])
