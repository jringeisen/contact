extends Node3D
## Stills of a level with nobody in it, from any place.
## Run: LEVEL=crash godot --path . --resolution 960x540 res://tests/look.tscn -- <folder> [name=x,y,z>x,y,z[@fov] ...]
## Each view goes from the first point towards the second. `plan` looks straight down on everything.
## A height that starts with + is above the ground there. QUALITY is the setting for graphics, 0 to 2.
## PEOPLE="x,z,prone;x,z,crouch;x,z,stand" puts enemies there, to see how well each is hidden.
## TICK shows the level as it is at that tick of a round. In a level with a train, TRAIN=<z> puts its front there.

var _level: Level
var _game: Match


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var level := Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	if OS.has_environment("TICK"):
		level.keep_time(float(OS.get_environment("TICK")))
	level.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	_level = level
	if "growth" in level:
		level.growth.scale_to(int(OS.get_environment("QUALITY")) if OS.has_environment("QUALITY") else 2)
		level.ground_for(int(OS.get_environment("QUALITY")) if OS.has_environment("QUALITY") else 2)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for i in 3:
		await get_tree().process_frame
	if level.train and OS.get_environment("TRAIN"):
		var to := float(OS.get_environment("TRAIN"))
		var way := level.train.way(0)
		level.train.be(level.train.starts(0) + (to * way + level.train.edge) / Train.SPEED * 60.0, 0)
	for one: String in OS.get_environment("PEOPLE").split(";", false):
		_person(float(one.get_slice(",", 0)), float(one.get_slice(",", 1)), one.get_slice(",", 2))
	RenderingServer.render_loop_enabled = true
	for i in 12:  # reflections are drawn one side a frame
		await RenderingServer.frame_post_draw
	for a: String in args.slice(1):
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		if a == "plan":
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = level.half.y * 2 + 4
			cam.far = 200
			cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 90, 0))
			level.environment.fog_enabled = false
		else:
			var at := a.get_slice("=", 1).get_slice("@", 0)
			var from := _point(at.get_slice(">", 0))
			cam.fov = float(a.get_slice("@", 1)) if "@" in a else 60.0
			cam.look_at_from_position(from, _point(at.get_slice(">", 1)))
			level.environment.fog_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [args[0], a.get_slice("=", 0)], .9)
		print("saved ", a)
	get_tree().quit()


func _point(text: String) -> Vector3:
	var v := text.split_floats(",")
	return Vector3(v[0], v[1] + (_level.floor_at(Vector3(v[0], 0, v[2])) if text.get_slice(",", 1).begins_with("+") else 0.0), v[2])


func _person(x: float, z: float, how: String) -> void:
	var effects := Effects.new()
	add_child(effects)
	if _game == null:
		_game = Match.new()
		_game.level = _level
		add_child(_game)
		_game.process_mode = Node.PROCESS_MODE_DISABLED
	var s := _game.add_soldier("Voss", 1, false)
	s.spawn(Vector3(x, _level.floor_at(Vector3(x, 0, z)), z), 0.0)
	s.state.crouch_amount = float(how != "stand")
	s.state.prone_amount = float(how == "prone")
	var v := SoldierView.new()
	v.setup(s, effects, "russia")
	add_child(v)
	v.set_process(false)
	for i in 97:
		v._process(1 / 60.0)
