extends Node3D
## Checks the marks of bullets and blasts: that they lie on what is drawn, know what it is made
## of, stop at edges, and stay within their number. LEVEL=<id> picks the level.
## With a folder after `--` it takes pictures instead: name=<eye x,y,z>><target x,y,z>[@fov][!],
## with bullets round the target, or a blast in front of it if there is a "!".

var level: Level
var effects: Effects
var failed := 0


func _ready() -> void:
	seed(5)
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	Materials.area = level.scanned
	effects = Effects.new()
	add_child(effects)
	if "marks" in effects:
		effects.marks.use(level)
	for i in 3:
		await get_tree().physics_frame
	if OS.get_cmdline_user_args():
		await pictures(OS.get_cmdline_user_args())
	else:
		await checks()
		print("hits: ", "all good" if failed == 0 else "%d FAILED" % failed)
	get_tree().quit(failed)


func check(good: bool, what: String) -> void:
	print("  ok   " if good else "  FAIL ", what)
	failed += 0 if good else 1


func shoot(from: Vector3, way: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 80, Soldier.LAYER_WORLD))


func checks() -> void:
	var marks := effects.marks
	var hits := 0
	var marked := 0
	var off := 0
	var over := 0
	var kinds := {}
	var spent := 0
	var worst := 0
	for i in 3000:
		var from := Vector3(randf_range(-level.half.x, level.half.x), 1.6, randf_range(-level.half.y, level.half.y))
		var h := shoot(from, Vector3(randf_range(-1, 1), randf_range(-.3, .2), randf_range(-1, 1)).normalized())
		if h.is_empty():
			continue
		hits += 1
		marks.clear()
		var began := Time.get_ticks_usec()
		var what := marks.hole(h.position, h.normal, h.collider.get_meta("surface", "hard"))
		var took := Time.get_ticks_usec() - began
		spent += took
		worst = maxi(worst, took)
		if marks._holes[0] == Vector3.INF:
			continue
		marked += 1
		kinds[what] = kinds.get(what, 0) + 1
		var xf := marks._last
		var n := xf.basis.z.normalized()
		if marks._drawn.meet(xf.origin + n * .01, xf.origin - n * .02).is_empty():
			off += 1
		for c: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
			var p := xf * Vector3(c.x * .3, c.y * .3, 0)
			if marks._drawn.meet(p + n * .02, p - n * .04).is_empty():
				over += 1
				break
	print("%s: %d hits, %d marked, on %s; %.0f us each, %d at worst" % [level.id, hits, marked, kinds, spent / float(hits), worst])
	check(marked > hits * .85, "most hits leave a mark")
	check(off == 0, "marks lie on what is drawn (%d do not)" % off)
	check(over < marked * .06, "marks stop at edges (%d hang over)" % over)
	check(kinds.size() >= (3 if level.id == "ship" else 5), "different surfaces are told apart")
	var wall := {}
	marks.clear()
	while marks._holes[0] == Vector3.INF:
		wall = shoot(Vector3(randf_range(-20, 20), 1.6, randf_range(-20, 20)), Vector3(1, -.4, .3).normalized())
		if wall:
			marks.hole(wall.position, wall.normal, "hard")
	for i in 300:
		marks.hole(wall.position, wall.normal, "hard")
	check(Array(marks._holes).filter(func(p: Vector3) -> bool: return p != Vector3.INF).size() == 1, "holes in one place do not pile up")
	marks.clear()
	for i in HitMarks.HOLES * 2:
		marks._holes[marks._place_for(Vector3(i, 0, 0), .1)] = Vector3(i, 0, 0)
	check(marks._holes[0].x == HitMarks.HOLES, "the oldest hole goes when there are enough")
	marks.clear()
	for i in 40:
		var from := Vector3(randf_range(-level.half.x, level.half.x), 1.0, randf_range(-level.half.y, level.half.y))
		var ground := shoot(from, Vector3.DOWN)
		if ground:
			marks.scorch(ground.position, [1.0, 1.6][i % 2])
	while marks._waiting or marks._burning:
		await get_tree().process_frame
	check(marks._burnt.all(func(b: Variant) -> bool: return b != null), "blasts leave scorches")
	effects.impact(Vector3(0, 25, 0), Vector3.UP, "hard", true, false)  # nothing there: only dust


func pictures(args: PackedStringArray) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for a: String in args.slice(1):
		var at := a.get_slice("=", 1).trim_suffix("!")
		cam.fov = float(at.get_slice("@", 1)) if "@" in at else 60.0
		at = at.get_slice("@", 0)
		var from := _point(at.get_slice(">", 0))
		var to := _point(at.get_slice(">", 1))
		effects.clear()
		cam.look_at_from_position(from, to)
		var way := (to - from).normalized()
		var side := way.cross(Vector3.UP).normalized()
		if a.ends_with("!"):
			var h := shoot(from, way)
			effects.explode(h.position + h.normal * .15)
		else:
			var spread := from.distance_to(to) * .2
			for i in 22:
				var aim := to + side * randf_range(-1.5, 1.5) * spread + side.cross(way) * randf_range(-.8, .8) * spread
				var h := shoot(from, (aim - from).normalized())
				if h:
					effects.impact(h.position, h.normal, h.collider.get_meta("surface", "hard"), true, false)
		# Until the dust is gone. Needs --fixed-fps 60, and effects that are CPU particles, as they are now.
		RenderingServer.render_loop_enabled = false
		for i in 240:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 2:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], a.get_slice("=", 0)])
		print("saved ", a)


func _point(text: String) -> Vector3:
	var v := text.split_floats(",")
	return Vector3(v[0], v[1], v[2])
