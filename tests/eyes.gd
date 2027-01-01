extends Node3D
## Pictures of the player's own hands and gun on a plain background; much quicker than tests/shots.
## Run: godot --path . res://tests/eyes.tscn -- <folder> [russia] <gun[:attachment,...]>/<pose> ...
## Poses: hip aim run cook throw pump bolt, r0 to r9 for tenths of a reload, e0 to e9 for one on an empty magazine.

func _ready() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var out: String = args.pop_front()
	var side := "russia" if "russia" in args else "us"
	args.erase(side)
	Engine.max_fps = 0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.50, .52, .54)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .8, .9)
	env.ambient_light_energy = .7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 2.0
	add_child(sun)
	var game := Match.new()
	game.level = Level.new()  # never built, only asked for its edges and ladders
	game.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(game)
	var effects := Effects.new()
	add_child(effects)
	for shot: String in args:
		var gun := shot.get_slice("/", 0)
		var pose := shot.get_slice("/", 1)
		var fitted := {}
		for a: String in gun.get_slice(":", 1).split(",") if ":" in gun else []:
			fitted[Armory.attachment(a).slot] = a
		var held := WeaponStats.from_table(gun.get_slice(":", 0), {"attachments": fitted})
		var pistol := Armory.sidearm(held.id)
		var s := Soldier.new()
		s.setup(game, 0, "Voss", 0, false, WeaponStats.from_table("m4") if pistol else held, held if pistol else WeaponStats.from_table("glock"))
		add_child(s)
		s.set_physics_process(false)
		s.spawn(Vector3.ZERO, 0.0)
		var st := s.state
		st.slot = 1 if pistol else 0
		s.weapon = s.guns[st.slot]
		var v := FirstPersonView.new()
		v.setup(s, LocalInput.new(), effects, side)
		add_child(v)
		v.set_process(false)
		v.camera.make_current()
		st.on_floor = true
		match pose:
			"aim":
				st.aim_amount = 1.0
			"run":
				st.sprinting = true
				s.velocity = Vector3(0, 0, -6)
			"cook", "throw":
				st.action = PlayerState.Act.COOK if pose == "cook" else PlayerState.Act.THROW
				st.action_total = 4.0
				st.action_left = 3.2 if pose == "cook" else 3.88
			"pump":
				st.fire_cooldown = 60.0 / held.rounds_per_minute - .33
			"bolt":
				st.fire_cooldown = 60.0 / held.rounds_per_minute - .55
			_:
				if pose[0] in ["r", "e"]:
					st.reload_total = held.reload_empty_time if pose[0] == "e" else held.reload_time
					st.reload_left = st.reload_total * (1.0 - int(pose[1]) / 10.0)
					st.ammo = 0 if pose[0] == "e" else 5
		for i in 60:
			v._process(1 / 60.0)
		for i in 2:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, shot.replace("/", "_").replace(":", "-").replace(",", "-")], .9)
		v.free()
		s.free()
	get_tree().quit()
