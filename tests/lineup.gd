extends Node3D
## Close-up pictures of a soldier in each pose, on a plain background.
## Any pose after pistol_, as in pistol_aim, is held with the second gun, which can be the launcher: rpg7 pistol_sprint.
## The gun takes attachments too, as in m24:bipod. The prone poses are seen from other sides.
## Run: godot --path . res://tests/lineup.tscn -- <folder> [us|russia] [close] [gun] [gear ...] [stand crouch run sprint reload ...], see tests/motion.gd for deaths

const POSES := ["stand", "crouch", "run", "sprint", "reload", "up", "pistol", "pistol_run", "cook", "butt", "slide", "aim", "fetch", "prone", "prone_aim", "prone_crawl", "prone_twist", "prone_reload", "prone_cook"]

func _ready() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var out: String = args.pop_front()
	var side := "russia" if "russia" in args else "us"
	args.erase(side)
	if "card" in args:
		await card(out, side)
		return
	Engine.max_fps = 0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.50, .52, .54)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .8, .9)
	env.ambient_light_energy = .6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 215, 0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(12, 12)
	add_child(ground)
	var floor_body := StaticBody3D.new()  # for a bipod to stand on
	var under := CollisionShape3D.new()
	under.shape = BoxShape3D.new()
	(under.shape as BoxShape3D).size = Vector3(12, 1, 12)
	floor_body.add_child(under)
	floor_body.position.y = -.5
	add_child(floor_body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var game := Match.new()
	game.level = Level.new()  # never built, only asked for its edges and ladders
	game.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(game)
	var effects := Effects.new()
	add_child(effects)
	var main: String = Sides.ALL[side].rifle
	var second := "glock"
	var fitted := {}
	for a: String in args.duplicate():
		if ":" in a:
			for part: String in a.get_slice(":", 1).split(","):
				fitted[Armory.attachment(part).slot] = part
			args[args.find(a)] = a.get_slice(":", 0)
	for a: String in args:
		if a in Armory.for_sale():
			if Armory.sidearm(a):
				second = a
			else:
				main = a
	var gear := {}  # any piece of gear by its id, worn in every picture
	for a: String in args.duplicate():
		if Shop.gear(a):
			gear[Shop.gear(a).kind] = a
			args.erase(a)
	for pose: String in (args if args else POSES):
		if pose in ["close", "low", main, second]:
			continue
		var does := pose.trim_prefix("pistol_")
		var s := Soldier.new()
		s.setup(game, 0, "Voss", 0, true, WeaponStats.from_table(main, {"attachments": fitted}), WeaponStats.from_table(second))
		add_child(s)
		s.set_physics_process(false)
		s.kit = {"gear": gear}
		s.spawn(Vector3.ZERO, 0.0)
		var st := s.state
		var v := SoldierView.new()
		v.setup(s, effects, side)
		add_child(v)
		st.crouch_amount = 1.0 if does in ["crouch", "slide"] else 0.0
		st.sprinting = does == "sprint"
		st.move = PlayerState.Move.SLIDE if does == "slide" else PlayerState.Move.NORMAL
		st.pitch = .5 if does == "up" else 0.0
		s.velocity = {"run": Vector3(0, 0, -4.5), "sprint": Vector3(0, 0, -6.5), "slide": Vector3(0, 0, -8)}.get(does, Vector3.ZERO)
		var lies := does.begins_with("prone")
		if lies:
			does = does.trim_prefix("prone").trim_prefix("_")
			st.crouch_amount = 1.0
			st.prone_amount = 1.0
			st.mount = 1.0 if s.weapon.bipod and does in ["", "aim"] else 0.0
			if does == "twist":
				st.yaw = .9
			if does == "crawl":
				s.velocity = Vector3(0, 0, -1)
		if does == "reload":
			st.reload_total = 2.0
			st.reload_left = 1.0
		if does == "fetch":  # the left hand at the belt
			st.reload_total = 2.1
			st.reload_left = 2.1 * (1 - .61 * .6)
		st.aim_amount = 1.0 if does == "aim" else 0.0
		st.slot = 1 if pose.begins_with("pistol") else 0
		if does in ["cook", "butt"]:
			st.action = PlayerState.Act.COOK if does == "cook" else PlayerState.Act.MELEE
			st.action_total = 4.35 if does == "cook" else .75
			st.action_left = st.action_total - .2
		v.set_process(false)
		for i in 97:
			v._process(1 / 60.0)
		var image := Image.create(1440, 720, false, Image.FORMAT_RGB8)
		var spots: Array = [Vector3(-.65, 1.45, -1.15), Vector3(.85, 1.4, -.85), Vector3(.05, .9, -1.2)] if "close" in args else [Vector3(-1.1, 1.5, -2.3), Vector3(2.4, 1.3, -.5), Vector3(1.0, 1.6, 2.3)]
		var cam := Camera3D.new()
		cam.fov = 48
		if lies:
			spots = [Vector3(-1.9, .75, -2.4), Vector3(3.6, .40, .45), Vector3(1.4, 2.3, 3.2)]
		add_child(cam)
		for i in 3:
			cam.look_at_from_position(spots[i], Vector3(0, 1.32, -.35) if "close" in args else Vector3(0, .15, .45) if lies else Vector3(0, .92, -.1))
			cam.make_current()
			for k in 2:
				await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			if shot.get_height() != 720:  # a screen may draw the window at twice the size
				shot.resize(shot.get_width() * 720 / shot.get_height(), 720)
			shot.convert(Image.FORMAT_RGB8)
			image.blit_rect(shot, Rect2i((shot.get_width() - 480) / 2, 0, 480, 720), Vector2i(i * 480, 0))
		if "low" in args:  # where the body comes nearest the ground, along its length
			var baked := v._body.mesh.bake_mesh_from_current_skeleton_pose()
			var lows := {}
			for k in baked.get_surface_count():
				for q: Vector3 in baked.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
					var w: Vector3 = v._body.mesh.global_transform * q
					var at := snappedf(w.z, .2)
					lows[at] = minf(lows.get(at, 9.0), w.y)
			lows.sort()
			print(pose, " lowest: ", lows)
		image.save_jpg("%s/%s%s.jpg" % [out, side + "_" + (second if st.slot == 1 else main) + "_", pose], .9)
		cam.free()
		v.free()
		s.free()
	get_tree().quit()


## The picture on the "Choose your side" screen, saved to models/ by hand.
func card(out: String, side: String) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(560, 740)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .8, .9)
	env.ambient_light_energy = .9
	var cam := Camera3D.new()
	cam.environment = env
	cam.fov = 30
	view.add_child(cam)
	cam.look_at_from_position(Vector3(-.75, 1.45, -2.1), Vector3(0, 1.33, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 215, 0)
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	view.add_child(sun)
	view.add_child(SoldierBody.new(side))
	for i in 4:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s_card.png" % [out, Sides.ALL[side].model])
	get_tree().quit()
