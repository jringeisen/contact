extends Node3D
## Strips of pictures of a throw or a death, one every few ticks, on a plain floor.
## Run: godot --path . --fixed-fps 60 --resolution 480x480 res://tests/motion.tscn -- <folder> [russia] [throw run_throw eyes_throw tap shot head run_shot back side air blast butt crouch lie_shot lie_head stairs wall eyes_shot ...]
## Ways of moving: go_walk go_run go_sprint go_left go_right go_back go_aim_left go_crouch go_stop go_turn lie_down crawl lie_throw lie_reload stand aim reload reload_empty go_jump go_slide hit.
## gun=<id> puts another gun in his hands for all that follows.
## A number after a name, as in shot#2, gives another fall of the same kind.

const THROWS := ["throw", "run_throw", "eyes_throw", "tap"]
const ALL := ["throw", "run_throw", "eyes_throw", "tap", "shot", "head", "run_shot", "back", "side", "air", "blast", "butt", "crouch", "lie_shot", "lie_head", "stairs", "wall", "eyes_shot"]
const MOVES := {"go_walk": Vector2(0, .3), "go_run": Vector2(0, 1), "go_sprint": Vector2(0, 1), "go_left": Vector2(-1, 0), "go_right": Vector2(1, 0),
		"go_back": Vector2(0, -1), "go_aim_left": Vector2(-1, 0), "go_crouch": Vector2(0, 1), "go_stop": Vector2(0, 1), "go_turn": Vector2.ZERO,
		"lie_down": Vector2.ZERO, "crawl": Vector2(0, 1), "lie_throw": Vector2.ZERO, "lie_reload": Vector2.ZERO, "stand": Vector2.ZERO, "aim": Vector2.ZERO, "reload": Vector2.ZERO, "reload_empty": Vector2.ZERO,
		"go_jump": Vector2(0, 1), "go_slide": Vector2(0, 1), "hit": Vector2.ZERO}
const CELL := Vector2i(300, 300)

var gun := ""  ## instead of the side's own rifle


## Plays whatever command it is given.
class Puppet:
	var cmd := PlayerCommand.new()
	func command(_delta: float) -> PlayerCommand:
		return cmd


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	env.ambient_light_energy = .6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 215, 0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	add_child(sun)
	for what: String in (args if args else ALL):
		if what.begins_with("gun="):
			gun = what.trim_prefix("gun=")
		else:
			await film(what, out, side)
	get_tree().quit()


func _box(into: Node, at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = size
	b.add_child(c)
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = size
	b.add_child(m)
	b.position = at
	into.add_child(b)


func film(what: String, out: String, side: String) -> void:
	var called := what
	seed(hash(called))
	what = what.get_slice("#", 0)
	var stage := Node3D.new()
	add_child(stage)
	_box(stage, Vector3(0, -.5, 0), Vector3(40, 1, 40))
	if what in MOVES:  # marks on the floor, to see whether a boot slides
		for i in range(-19, 20):
			for k in range(-19, 20):
				if (i + k) % 2:
					var tile := MeshInstance3D.new()
					tile.mesh = PlaneMesh.new()
					(tile.mesh as PlaneMesh).size = Vector2(.5, .5)
					tile.material_override = StandardMaterial3D.new()
					(tile.material_override as StandardMaterial3D).albedo_color = Color(.45, .45, .45)
					tile.position = Vector3(i * .5, .002, k * .5)
					stage.add_child(tile)
	if what == "wall":
		_box(stage, Vector3(0, 1.5, .75), Vector3(4, 3, .5))
	if what == "stairs":
		for i in 5:
			_box(stage, Vector3(0, .1 * (i + 1), 1.0 + i * .3), Vector3(3, .2 * (i + 1), .3))
	var m := Match.new()
	m.level = Level.new()  # never built, only asked for its edges and ladders
	stage.add_child(m)
	var effects := Effects.new()
	stage.add_child(effects)
	var a := m.add_soldier("Voss", 0, false, WeaponStats.from_table(Sides.ALL[side].rifle))
	var b := m.add_soldier("Foe", 1, false)
	b.spawn({"back": Vector3(0, 0, 15), "side": Vector3(15, 0, 0)}.get(what, Vector3(0, 0, -15)), PI)
	if gun:
		var other := WeaponStats.from_table(gun)
		if Armory.sidearm(gun):
			a.next_sidearm = other
		else:
			a.next_weapon = other
	a.spawn(Vector3(0, 2.2 if what == "air" else 0.0, 0), 0.0)
	var p := Puppet.new()
	m.brains[a] = p
	m.grenade_thrown.connect(effects.show_grenade)
	var own := what.begins_with("eyes")
	var v: Node3D
	if own:
		v = FirstPersonView.new()
		var input := LocalInput.new()
		stage.add_child(input)
		input.attach(a)
		v.setup(a, input, effects, side)
	else:
		v = SoldierView.new()
		v.setup(a, effects, side)
	stage.add_child(v)
	m.killed.connect(v.on_killed)
	var running := what.begins_with("run")
	p.cmd.move = Vector2(0, 1) if running else Vector2.ZERO
	if what in MOVES:
		p.cmd.move = MOVES[what]
	p.cmd.slot = int(gun != "" and Armory.sidearm(gun))
	p.cmd.sprint = what in ["run_shot", "go_sprint", "go_slide"]
	p.cmd.crouch = what in ["crouch", "go_crouch"]
	p.cmd.aim = what in ["aim", "go_aim_left"]
	p.cmd.prone = what in ["crawl", "lie_throw", "lie_reload", "lie_shot", "lie_head"]
	var throwing := what in THROWS
	var cam := Camera3D.new()
	cam.fov = 45
	stage.add_child(cam)
	if own:
		v.camera.make_current()
	else:
		cam.make_current()
	RenderingServer.render_loop_enabled = false  # only the pictures kept are drawn
	for i in 40:
		await get_tree().physics_frame
	var shots: Array[Image] = []
	var count := 20
	var every := 3 if throwing or what in MOVES and not "reload" in what and what != "stand" else 6
	if "reload" in what:
		a.state.ammo = 0 if what == "reload_empty" else 2
	for tick in count * every:
		if throwing:
			p.cmd.grenade = tick < (2 if what == "tap" else 36)
		elif what in MOVES:
			if what == "lie_down":
				p.cmd.prone = tick < 34
			if what == "lie_throw":
				p.cmd.grenade = tick < 26
			if what == "go_turn":
				p.cmd.yaw = clampf(tick / 40.0, 0, 1) * 2.4
			if what == "go_stop" and tick > 12:
				p.cmd.move = Vector2.ZERO
			p.cmd.reload = "reload" in what and tick == 3
			p.cmd.jump = what == "go_jump" and tick == 6
			p.cmd.slide = what == "go_slide" and tick == 6
			if what == "hit" and tick == 6:
				m.apply_damage(a, b, 20, false, "shot")
			p.cmd.fire = what == "aim" and tick in [9, 10]
		elif tick == 3:
			var from := a.global_position + Vector3(0, .1, -1.6)
			if what == "blast":
				m.last_blast = from
			m.apply_damage(a, b, 500, what == "head", {"blast": "grenade", "butt": "melee"}.get(what, "shot"), from if what == "blast" else Vector3.INF)
			a.state.respawn_in = 99
		var focus := a.global_position
		if not own and v._fallen:
			focus = Vector3(v._fallen.at("pelvis").origin.x, focus.y, v._fallen.at("pelvis").origin.z)
		cam.look_at_from_position(focus + (Vector3(-2.6, 1.5, -2.2) if throwing else Vector3(2.9, 1.5, -1.9)), focus + Vector3(0, .8, 0))
		if tick % every == 0:
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			var shot := get_viewport().get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			var side_px := mini(shot.get_width(), shot.get_height())
			if not own:
				shot = shot.get_region(Rect2i((shot.get_width() - side_px) / 2, (shot.get_height() - side_px) / 2, side_px, side_px))
			shot.resize(CELL.x if not own else CELL.y * 16 / 9, CELL.y, Image.INTERPOLATE_BILINEAR)
			shots.append(shot)
		await get_tree().physics_frame
	var w := shots[0].get_width()
	var per_row := 5
	var sheet := Image.create(w * per_row, CELL.y * ceili(shots.size() / float(per_row)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, CELL.y), Vector2i(i % per_row * w, i / per_row * CELL.y))
	sheet.save_jpg("%s/%s_%s.jpg" % [out, side, (gun + "_" if gun else "") + called.replace("#", "")], .85)
	RenderingServer.render_loop_enabled = true
	m.level.free()
	stage.free()
