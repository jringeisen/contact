extends Node3D
## What each kind of thing in a view costs: frame time with all of it, then with one kind hidden at a time.
## After `--`: quality, then places as x,z,yaw. Set-up is not drawn, to save time.
## ONLY_ALL=1 hides nothing. EACH=1 goes through the props one kind at a time.

class Still:
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()
	func reset() -> void:
		pass

var game: Game


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Profile.path = "user://test_parts.json"
	Profile.reset()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.quality = int(args[0])
	Settings.steady = false  # or it draws smaller when slow
	RenderingServer.render_loop_enabled = false
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	game.apply_quality()
	game.start_round()
	while is_instance_valid(game._cover):
		await get_tree().process_frame
	var i := 0
	for s in game.current.soldiers:
		if s != game.player:
			game.current.brains[s] = Still.new()
			s.spawn(Vector3(-16 + i * 1.5, .05, 12 + (i % 3)), 1.0)
			i += 1
	Engine.max_fps = 0
	var kinds := {}
	for n: GeometryInstance3D in game.find_children("*", "GeometryInstance3D", true, false):
		if n.is_visible_in_tree():
			var k := kind(n)
			if not kinds.has(k):
				kinds[k] = []
			kinds[k].append(n)
	for k: String in kinds:
		var tris := 0
		for n: GeometryInstance3D in kinds[k]:
			if n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh is ArrayMesh:
				for f in n.multimesh.mesh.get_surface_count():
					tris += n.multimesh.mesh.surface_get_array_index_len(f) / 3 * n.multimesh.instance_count
		print("PART %s: %d nodes, %d triangles" % [k, kinds[k].size(), tris])
	for a in args.slice(1):
		var p := a.split_floats(",")
		game.player.spawn(Vector3(p[0], .05, p[1]), p[2])
		game.input.yaw = p[2]
		game.input.pitch = 0.0
		for k in 8:
			await get_tree().physics_frame
		RenderingServer.render_loop_enabled = true
		await cost()
		for share: float in [.35, 1.0]:  # what is the same at both sizes is not paid for each pixel
			get_viewport().scaling_3d_scale = share
			var label := "%s at %d%%" % [a, share * 100]
			print("PART %s all %.1f ms" % [label, await cost()], ", triangles ", get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			for k: String in (kinds if not OS.has_environment("ONLY_ALL") else {}):
				if k in ["level", "people and gun"]:
					continue
				var was := []
				for n: Node3D in kinds[k]:
					if is_instance_valid(n):
						was.append([n, n.visible])
						n.visible = false
				var c := await cost()
				for w in was:
					w[0].visible = w[1]
				print("PART %s   without %s %.1f ms" % [label, k, c])
			print("PART %s all again %.1f ms" % [label, await cost()])
		RenderingServer.render_loop_enabled = false
	get_tree().quit()


func kind(n: GeometryInstance3D) -> String:
	if n.is_in_group("overlay"):
		return "wear"
	if n.get_parent() is HitMarks or n is HitMarks:
		return "marks"
	var at: Node = n
	while at and at != game:
		if at is Level:
			return ("prop " + n.get_meta("prop") if OS.has_environment("EACH") else "props") if n is MultiMeshInstance3D else "level"
		if at is Effects:
			return "effects"
		at = at.get_parent()
	return "people and gun"


## The middle of some frames, in milliseconds.
func cost() -> float:
	Engine.max_fps = 0  # the game sets its own limit again as the round goes on
	var took := []
	for i in 6:  # whatever was just hidden or shown settles first
		await RenderingServer.frame_post_draw
	for i in (9 if OS.has_environment("EACH") else 31):
		var from := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		took.append((Time.get_ticks_usec() - from) / 1000.0)
	took.sort()
	return took[took.size() / 2]
