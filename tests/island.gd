extends Node3D
## Gannet Island: how long it takes to build, whether its places and roads can be walked, houses entered and
## climbed, and whether the sea stops people. Run: godot --headless --fixed-fps 60 --path . res://tests/island.tscn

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
	check(game.rescues == 0, "nobody fell out of the island (%d)" % game.rescues)
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)
