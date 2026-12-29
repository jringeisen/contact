extends Node3D
## Measures the level: how far one sees, distance to cover, ways between the lanes, and
## walls long enough to run along. Writes a plan as JSON for drawing if given a file name.
## Run: godot --headless --path . res://tests/map.tscn -- [plan.json]

const EYE := 1.6

var space: PhysicsDirectSpaceState3D
var level: Level


func ray(from: Vector3, to: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Soldier.LAYER_WORLD))
	return from.distance_to(hit.position) if hit else from.distance_to(to)


func solid(at: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = at
	q.collision_mask = Soldier.LAYER_WORLD
	return not space.intersect_point(q, 1).is_empty()


func ground(x: float, z: float) -> float:
	return level.floor_at(Vector3(x, 0, z))


func lane(z: float) -> int:
	return 0 if z < -level.lane else (2 if z > level.lane else 1)


func _ready() -> void:
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	var map := get_world_3d().navigation_map
	while not level.walkable():
		await get_tree().physics_frame
	while LevelSurvey.of(level) == null:
		await get_tree().physics_frame
	space = get_world_3d().direct_space_state
	var missing := 0
	for body in level.find_children("*", "StaticBody3D", true, false):
		var kind: String = body.get_meta("surface", "hard")
		if kind != "air" and not ResourceLoader.exists("res://audio/step_%s0.wav" % ("" if kind == "hard" else kind + "_")):
			print("FAIL  no footstep sound for ", kind)
			missing += 1
	var survey := LevelSurvey.of(level)
	var w := int(level.half.x)
	var d := int(level.half.y)
	var names := ["north", "middle", "south"]
	var views := [[], [], []]
	var gaps := [[], [], []]
	var open := []
	var longest := [[0.0], [0.0], [0.0]]
	for i in range(2 - w, w - 1, 2):
		for j in range(2 - d, d - 1, 2):
			var at := NavigationServer3D.map_get_closest_point(map, Vector3(i, ground(i, j) + .1, j))
			if Vector2(at.x - i, at.z - j).length() > .4 or absf(at.y - ground(i, j)) > .5:
				continue
			var l := lane(j)
			var eye := Vector3(i, ground(i, j) + EYE, j)
			for k in 32:
				var by := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 32) * 110
				var far := ray(eye, eye + by)
				views[l].append(far)
				if far > longest[l][0]:
					longest[l] = [far, [i, j], [i + by.normalized().x * far, j + by.normalized().z * far]]
			var near := 99.0
			for s in survey.spots:
				near = minf(near, s.at.distance_to(Vector3(i, ground(i, j) + .05, j)))
			gaps[l].append(near)
			open.append([i, j, near])
	for l in 3:
		var n: float = views[l].size()
		var share := func(a: float, b: float) -> int: return roundi(100.0 * views[l].filter(func(d: float) -> bool: return d >= a and d < b).size() / n)
		gaps[l].sort()
		print("%s: sees under 10 m %d%%, 10-25 m %d%%, 25-45 m %d%%, over 45 m %d%%; longest %.0f m %s to %s; to cover usually %.1f m, worst %.1f m, %d%% over 4 m" % [names[l], share.call(0, 10), share.call(10, 25), share.call(25, 45), share.call(45, 200), longest[l][0], longest[l][1], longest[l][2], gaps[l][gaps[l].size() / 2], gaps[l][-1], roundi(100.0 * gaps[l].filter(func(g: float) -> bool: return g > 4).size() / gaps[l].size())])
	var unreached := Array(level.patrol_points).filter(func(p: Vector3) -> bool:
		var way := NavigationServer3D.map_get_path(map, level.spawns[0][0].origin, p, true)
		return way.is_empty() or way[-1].distance_to(p) > 1.2)
	print("places for bots to go: %d, out of reach: %s" % [level.patrol_points.size(), unreached])
	var cross := []
	for z: float in [-level.lane, level.lane]:
		var gap := []
		var x := 1.0 - w
		while x < w - 1:
			var p := NavigationServer3D.map_get_path(map, Vector3(x, ground(x, z - 2) + .1, z - 2), Vector3(x, ground(x, z + 2) + .1, z + 2), true)
			var length := 0.0
			for i in range(1, p.size()):
				length += p[i].distance_to(p[i - 1])
			if p.size() and p[0].distance_to(Vector3(x, ground(x, z - 2), z - 2)) < 1 and p[-1].distance_to(Vector3(x, ground(x, z + 2), z + 2)) < 1 and length < 6:
				if gap and x - gap[-1][1] < 1.1:
					gap[-1][1] = x
				else:
					gap.append([x, x])
			x += .5
		cross.append(gap)
		print("ways across at z %d: %s" % [z, gap])
	var walls := []
	for along: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var side := along.cross(Vector3.UP)
		for sign_: float in [-1.0, 1.0]:
			var a := 1.0 - w
			while a < w - 1:
				var run := 0.0
				var b := 1.0 - w
				while b <= w - 1:
					var at := along * b + side * a
					var good := absf(at.x) < w - .3 and absf(at.z) < d - .3
					at.y = ground(at.x, at.z)
					if good:
						for h: float in [1.0, 1.6, 2.2]:
							var foot := at + Vector3.UP * h
							good = good and not solid(foot) and ray(foot, foot + side * sign_ * .55) < .5
						for h: float in [.4, 1.2]:
							good = good and not solid(at - side * sign_ * .4 + Vector3.UP * h) and ray(at - side * sign_ * .2 + Vector3.UP * h, at - side * sign_ * .2 + along * .5 + Vector3.UP * h) >= .49
					if good:
						run += .5
					if not good or b + .5 > w - 1:
						if run >= 5:
							var end := at - along * .5
							var start := end - along * run
							walls.append([snappedf(run, .5), [start.x, start.z], [end.x, end.z]])
						run = 0.0
					b += .5
				a += .5
	walls.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var kept := []
	for one: Array in walls:
		if not kept.any(func(o: Array) -> bool: return Vector2(o[1][0] - one[1][0], o[1][1] - one[1][1]).length() < 1.2 and absf(o[0] - one[0]) < 2.5):
			kept.append(one)
	print("%d clear walls of 5 m or more, %d of 8 m or more, %d of 12 m or more" % [kept.size(), kept.filter(func(one: Array) -> bool: return one[0] >= 8).size(), kept.filter(func(one: Array) -> bool: return one[0] >= 12).size()])
	for one: Array in kept.slice(0, 24):
		print("      ", one)
	var args := OS.get_cmdline_user_args()
	if args:
		var rows := []
		for j in range(-4 * d, 4 * d):
			var row := ""
			for i in range(-4 * w, 4 * w):
				var at := Vector3(i * .25 + .125, 0, j * .25 + .125)
				at.y = ground(at.x, at.z)
				row += "3" if solid(at + Vector3.UP * 2.3) else ("2" if solid(at + Vector3.UP * 1.3) else ("1" if solid(at + Vector3.UP * .6) else "0"))
			rows.append(row)
		FileAccess.open(args[0], FileAccess.WRITE).store_string(JSON.stringify({"plan": rows, "open": open, "walls": kept, "cross": cross, "longest": longest}))
	get_tree().quit(mini(missing, 1))
