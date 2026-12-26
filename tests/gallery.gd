extends Node3D
## Close-up pictures of rifles on a plain background.
## GALLERY_VIEWS=side,three picks the views; GALLERY_HANDS=right,hold puts hands on the gun,
## the right one's hold and then the left one's (- for none).
## Run: godot --path . res://tests/gallery.tscn -- <folder> [gun[:attachment,attachment,finish...]] ...

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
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
	for l: Array in [[Vector3(-45, 60, 0), 2.4], [Vector3(-20, -120, 0), 1.0], [Vector3(-60, 180, 0), .8]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		add_child(d)
	var cam := Camera3D.new()
	cam.near = .01
	add_child(cam)
	var builds := args.slice(1)
	if builds.is_empty():
		builds = PackedStringArray(Armory.for_sale())
	for b: String in builds:
		var fitted := {}
		var finish := ""
		for a: String in b.get_slice(":", 1).split(",") if ":" in b else []:
			if Shop.finish(a):
				finish = a
			else:
				fitted[Armory.attachment(a).slot] = a
		var gun := RifleModel.new(true, b.get_slice(":", 0), {"attachments": fitted, "finish": finish})
		add_child(gun)
		var holds := OS.get_environment("GALLERY_HANDS").split(",", false)
		for i in holds.size():
			if holds[i] != "-":
				var hand := HandModel.new(i == 1, "us", true)
				gun.add_child(hand)
				hand.take(HandModel.on(gun.id, holds[i]))
		var views := {
			"side": [Vector3(1.7, .05, gun.muzzle_z / 2 + .13), Vector3(0, -.03, gun.muzzle_z / 2 + .13), 12.0 if gun.pistol else (48.0 if gun.launcher else 34.0 if gun.muzzle_z < -.65 else 23.0)],
			"three": [Vector3(.50, .24, .42), Vector3(0, -.02, -.12), 46],
			"left": [Vector3(-.62, .20, -.80), Vector3(0, -.03, -.16), 40],
			"grip_l": [Vector3(-.40, .03, -.22), Vector3(0, -.06, .05), 26],
			"grip_r": [Vector3(.42, .03, -.18), Vector3(0, -.06, .05), 26],
			"grip_b": [Vector3(-.22, .16, .38), Vector3(0, -.05, .04), 26],
			"fore_l": [Vector3(-.40, .05, -.45), Vector3(0, -.04, gun.fore), 40],
			"fore_r": [Vector3(.40, .05, -.45), Vector3(0, -.04, gun.fore), 40],
			"fore_u": [Vector3(-.12, -.38, -.40), Vector3(0, -.04, gun.fore), 40],
			"aim": [Vector3(gun.sight_x, gun.sight_y, .165 + gun.ahead), Vector3(gun.sight_x, gun.sight_y, -1), 52],
			"sights": [Vector3(gun.sight_x, gun.sight_y, .30 + gun.ahead * .8), Vector3(gun.sight_x, gun.sight_y, -1), 11],
		}
		var wanted := OS.get_environment("GALLERY_VIEWS")
		for v: String in views if wanted == "" else wanted.split(","):
			cam.look_at_from_position(views[v][0], views[v][1])
			cam.fov = views[v][2]
			gun.rotation.x = -gun.sight_tilt if v in ["aim", "sights"] else 0.0
			gun.aim_dot(cam.global_position)
			for i in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [args[0], b.replace(":", "-").replace(",", "-"), v], .9)
		gun.free()
	get_tree().quit()
