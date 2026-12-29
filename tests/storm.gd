extends Node3D
## Checks the weather of the cargo ship: that lightning and thunder come from the round's salt and
## ticks alone, never flicker fast, and change what bots see and hear.
## Run: godot --headless --fixed-fps 60 --path . res://tests/storm.tscn
## With a folder it takes pictures instead, dark and by lightning; views as in tests/look:
##   godot --path . --resolution 960x540 res://tests/storm.tscn -- <folder> "alley=39,1.7,1>20,1.5,0"

var failed := 0
var level: Level


func check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	failed += 0 if ok else 1


func _ready() -> void:
	level = Levels.make("ship")
	add_child(level)
	if OS.get_cmdline_user_args():
		await _pictures()
	else:
		_timing()
		await _bots()
		print("%d failed" % failed)
	get_tree().quit(mini(failed, 1))


func _new(salt: int) -> Storm:
	var s := Storm.new()
	s._salt = salt
	return s


func _timing() -> void:
	var a := _new(77)
	var b := _new(77)
	var c := _new(78)
	var same := true
	var differs := false
	var marks: Array[int] = []  # ticks at which it gets much brighter
	var was := 0.0
	b.flash(30000)  # one that asks late, as someone who joins half-way does
	for t in 36000:
		var f := a.flash(t)
		same = same and f == b.flash(t) and a.thunder(t) == b.thunder(t)
		differs = differs or f != c.flash(t)
		if f > .4 and was <= .4:
			marks.append(t)
		was = f
	var most := 0
	for t in marks:
		most = maxi(most, marks.filter(func(o: int) -> bool: return o >= t and o < t + 60).size())
	check(same, "two computers with the same salt see and hear the same, whenever they ask")
	check(differs, "another round has other weather")
	check(most <= 3, "at most three flashes in any second (%d)" % most)
	check(marks.size() > 40 and marks.size() < 110, "%d flashes in ten minutes" % marks.size())
	var late := true
	for s in a._strikes:
		late = late and s.heard > s.tick
	check(late, "thunder comes after its lightning")
	for s: Storm in [a, b, c]:
		s.free()


func _bots() -> void:
	var m := Match.new()
	m.level = level
	m.salt = 77
	level.begin(m)
	add_child(m)
	m.set_physics_process(false)
	var me := m.add_soldier("bot", 0, true)
	var foe := m.add_soldier("foe", 1, true)
	for i in 5:
		await get_tree().physics_frame
	var storm: Storm = level.storm
	var strike := storm.strike_at(100000)
	var dark := int(strike.tick) - 60
	var lit := int(strike.tick) + 4
	var brain := BotBrain.new(me, m, 1.0)
	# 60 m apart, along the open rail and from up on a wing: nothing between them.
	me.spawn(Vector3(-20.0, 5.3, -5.9), -PI / 2)
	foe.spawn(Vector3(34, 5.3, -5.9), 0)
	await get_tree().physics_frame
	brain.reset()
	var far := me.eye().distance_to(foe.eye())
	check(brain.can_see(foe) and far > storm.dim, "nothing stands between two soldiers %.0f m apart" % far)
	m.tick = dark
	brain._look_for_enemies()
	check(not brain._visible, "a bot does not make the other out in the dark")
	m.tick = lit
	brain._look_for_enemies()
	check(brain._visible, "but does by lightning")
	# Steps: a wall between them.
	m.tick = dark
	me.spawn(Vector3(15.5, .05, -8.5), -PI / 2)
	foe.spawn(Vector3(15.5, .05, 0), 0)
	foe.state.on_floor = true
	foe.state.velocity = Vector3(5, 0, 0)
	foe.state.sprinting = true
	await get_tree().physics_frame
	for loud: bool in [false, true]:
		m.tick = int(strike.heard) + 40 if loud else dark
		brain.reset()
		brain._look_for_enemies()
		check(not brain._visible and (brain._lost_for > 90.0) == loud, "a bot %s someone run past behind the containers%s" % ["does not hear" if loud else "hears", " while it thunders" if loud else ""])
	for loud: bool in [false, true]:
		m.tick = int(strike.heard) + 40 if loud else dark
		brain.reset()
		brain.hear(me.global_position + Vector3(20, 0, 0), 1)
		check((brain._lost_for > 90.0) == loud, "a shot 20 m away is %s" % ("drowned by thunder" if loud else "heard"))
	check(storm.covered(Vector3(0, 1.6, 0)) and storm.covered(Vector3(30, -2, 0)) and not storm.covered(Vector3(30, 1.6, -13)), "it is dry in the deckhouse and below, and rains on deck")


func _pictures() -> void:
	var args := OS.get_cmdline_user_args()
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.make_current()
	RenderingServer.render_loop_enabled = false  # needs --fixed-fps 60
	for i in 8:
		await get_tree().physics_frame
	for a: String in args.slice(1):
		var at := a.get_slice("=", 1).get_slice("@", 0)
		var p := at.get_slice(">", 0).split_floats(",")
		var q := at.get_slice(">", 1).split_floats(",")
		cam.fov = float(a.get_slice("@", 1)) if "@" in a else 70.0
		cam.look_at_from_position(Vector3(p[0], p[1], p[2]), Vector3(q[0], q[1], q[2]))
		for lit: bool in [false, true]:
			if a.begins_with("in_") and lit:
				continue
			level.storm.held = 1.0 if lit else 0.0
			RenderingServer.render_loop_enabled = true
			for i in 3:
				await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			get_viewport().get_texture().get_image().save_jpg("%s/%s%s.jpg" % [args[0], a.get_slice("=", 0), "_lit" if lit else ""], .92)
