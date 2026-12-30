extends Node3D
## The Godot half of tools/bake_light.py, which runs it twice: `dump` writes the level's
## triangles, their colours, the sky and the sun; `pack` turns the result into a texture.


const SKY := 32  ## pixels across each of the six pictures of the sky


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "dump":
		await _dump(args[1])
	elif args[0] == "dump_rooms":
		await _dump_rooms(args[1])
	elif args[0] == "pack_rooms":
		_pack_rooms(args[1], int(args[2]), args[3])
	else:
		_pack(args[1], args[2])
	get_tree().quit()


func _dump(folder: String) -> void:
	var level := Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await get_tree().process_frame
	var found := _triangles(level)
	var points: PackedVector3Array = found[0]
	var colours: PackedColorArray = found[1]
	FileAccess.open(folder + "/points.bin", FileAccess.WRITE).store_buffer(points.to_byte_array())
	FileAccess.open(folder + "/colours.bin", FileAccess.WRITE).store_buffer(colours.to_byte_array())
	FileAccess.open(folder + "/sky.bin", FileAccess.WRITE).store_buffer(await _sky(level))
	var sun := level.sun.light_color.srgb_to_linear() * level.sun.light_energy
	var to := level.sun.global_basis.z
	var area := level.scanned.area
	var lamps := []  # those that never move or flicker are the level's own children
	for node in level.get_children():
		var lamp := node as Light3D
		if (lamp is OmniLight3D or lamp is SpotLight3D) and not lamp.is_in_group("alarm"):  # an alarm is mostly off
			var c := lamp.light_color.srgb_to_linear() * lamp.light_energy
			var at := lamp.position
			var ahead := -lamp.basis.z
			lamps.append({"at": [at.x, at.y, at.z], "colour": [c.r, c.g, c.b],
				"range": lamp.get_param(Light3D.PARAM_RANGE), "ahead": [ahead.x, ahead.y, ahead.z],
				"angle": deg_to_rad(lamp.spot_angle) if lamp is SpotLight3D else 0.0})
	for lamp: Dictionary in level.baked_lamps:
		lamps.append(lamp.merged({"direct": true}))
	for l: Array in level.lamps:  # shine only in the baked light: [place, colour, how far]
		var bright := maxf(1.0, maxf(l[1].r, maxf(l[1].g, l[1].b)))
		var c: Color = (l[1] / bright).srgb_to_linear() * bright
		lamps.append({"at": [l[0].x, l[0].y, l[0].z], "colour": [c.r, c.g, c.b],
			"range": l[2], "ahead": [0, -1, 0], "angle": 0.0, "whole": true})
	FileAccess.open(folder + "/level.json", FileAccess.WRITE).store_string(JSON.stringify({
		"sun": [sun.r, sun.g, sun.b], "to_sun": [to.x, to.y, to.z],
		"from": [area.position.x, area.position.y, area.position.z], "size": [area.size.x, area.size.y, area.size.z],
		"sky": SKY, "lamps": lamps, "fill": level.baked_fill, "sky_energy": level.environment.ambient_light_energy}))


## Everything a level draws: three corners and a colour for each triangle.
func _triangles(level: Level) -> Array:
	var points := PackedVector3Array()
	var colours := PackedColorArray()  # one for each triangle
	for node: Node in level.find_children("*", "GeometryInstance3D", true, false):
		if level.train and level.train.is_ancestor_of(node):
			continue
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or (level is GannetIsland and node.is_in_group("overlay")):
			continue
		var mesh: Mesh
		var places := [Transform3D.IDENTITY]
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh.mesh and node.multimesh.mesh.surface_get_material(0) is ShaderMaterial:  # Props
			mesh = node.multimesh.mesh
			places = range(node.multimesh.instance_count).map(func(i: int) -> Transform3D: return node.multimesh.get_instance_transform(i))
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat: Material = node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i)
			if mat is ShaderMaterial and mat.shader != ScannedArea.SHADER and mat.shader != RoomLight.shader() and not mat.has_meta("average") and not node is MultiMeshInstance3D:
				continue  # fire and smoke
			if mat is BaseMaterial3D and mat.transparency and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue  # soot under a wreck
			if mat is ShaderMaterial and mat.shader == preload("res://scripts/view/plant.gdshader"):
				continue  # leaves are mostly holes
			var colour := _colour(mat)
			var arrays := mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order = arrays[Mesh.ARRAY_INDEX]
			if order == null or order.is_empty():
				order = PackedInt32Array(range(verts.size()))
			for place: Transform3D in places:
				var xf: Transform3D = node.global_transform * place
				for k in order.size():
					points.append(xf * verts[order[k]])
					if k % 3 == 0:
						colours.append(colour)
	return [points, colours]


## The sky as the ambient light sees it, without the sun's own disc: six square pictures,
## towards +x, -x, +y, -y, +z and -z, each with its right and up as in `look`.
func _sky(level: Level) -> PackedByteArray:
	level.hide()
	level.sun.hide()
	var env: Environment = level.environment.duplicate()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.fog_enabled = false
	env.glow_enabled = false
	env.adjustment_enabled = false
	var view := SubViewport.new()
	view.size = Vector2i(SKY, SKY)
	view.use_hdr_2d = true  # keeps the colours linear
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.fov = 90
	cam.environment = env
	view.add_child(cam)
	add_child(view)
	var all := PackedByteArray()
	for look: Array in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.BACK], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]:
		cam.look_at_from_position(Vector3(0, 50, 0), Vector3(0, 50, 0) + look[0], look[1])
		for i in 8 if all.is_empty() else 3:  # the clouds are made in the background
			await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image.convert(Image.FORMAT_RGBF)
		all.append_array(image.get_data())
	return all


## The average colour of a surface, linear.
func _colour(mat: Material) -> Color:
	var tex: Texture2D
	var tint := Color.WHITE
	var coated := 0.0
	if mat is ShaderMaterial:
		tex = mat.get_shader_parameter("colour_map")
		if mat.has_meta("average"):
			return mat.get_meta("average")
		if mat.shader == ScannedArea.SHADER or mat.shader == RoomLight.shader():
			tint = mat.get_shader_parameter("tint")
			coated = mat.get_shader_parameter("coated")
	elif mat is StandardMaterial3D:
		tex = mat.albedo_texture
		tint = mat.albedo_color
	tint = tint.srgb_to_linear()
	if tex == null:
		return tint
	var image := tex.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	image.srgb_to_linear()
	image.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	var c := image.get_pixel(0, 0)
	if coated > 0:  # as in scanned.gdshader
		var grey := c.r * .3 + c.g * .55 + c.b * .15
		c = Color(grey, grey, grey) * 2.2
	return c * tint


## For a level with houses that each have a volume of their own: a folder for each, in the house's own axes.
func _dump_rooms(folder: String) -> void:
	var level := Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	await get_tree().process_frame
	var found := _triangles(level)
	var points: PackedVector3Array = found[0]
	var sky := await _sky(level)
	var sun := level.sun.light_color.srgb_to_linear() * level.sun.light_energy
	var boxes: Array = level.rooms()
	for i in boxes.size():
		var at: Transform3D = boxes[i][0]
		var size: Vector3 = boxes[i][1]
		var own := PackedVector3Array()
		var colours := PackedColorArray()
		for k in range(0, points.size(), 3):
			var far := maxf(at.origin.distance_to(points[k]), maxf(at.origin.distance_to(points[k + 1]), at.origin.distance_to(points[k + 2])))
			if far < 60.0:
				for j in 3:
					own.append(points[k + j] * at)
				colours.append(found[1][int(k / 3.0)])
		var into := "%s/%d" % [folder, i]
		DirAccess.make_dir_absolute(into)
		FileAccess.open(into + "/points.bin", FileAccess.WRITE).store_buffer(own.to_byte_array())
		FileAccess.open(into + "/colours.bin", FileAccess.WRITE).store_buffer(colours.to_byte_array())
		FileAccess.open(into + "/sky.bin", FileAccess.WRITE).store_buffer(sky)
		var to := level.sun.global_basis.z * at.basis
		var b := at.basis
		FileAccess.open(into + "/level.json", FileAccess.WRITE).store_string(JSON.stringify({
			"sun": [sun.r, sun.g, sun.b], "to_sun": [to.x, to.y, to.z], "from": [-size.x / 2, 0, -size.z / 2], "size": [size.x, size.y, size.z],
			"sky": SKY, "lamps": [], "fill": level.baked_fill, "sky_energy": level.environment.ambient_light_energy, "gain": 6.0,
			"turn": [[b.x.x, b.x.y, b.x.z], [b.y.x, b.y.y, b.y.z], [b.z.x, b.z.y, b.z.z]]}))


func _pack_rooms(folder: String, count: int, to: String) -> void:
	var made := RoomLight.new()
	var slices: Array[Image] = []
	var wide := 0
	var high := 0
	var all := []
	for i in count:
		var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%d/baked.json" % [folder, i]))
		all.append(about)
		wide = maxi(wide, int(about.width))
		high = maxi(high, int(about.height))
	for i in count:
		var w := int(all[i].width)
		var h := int(all[i].height)
		var d := int(all[i].depth)
		made.cells.append(Vector3(w / 6.0, h, d))
		made.firsts.append(slices.size())
		var data := FileAccess.get_file_as_bytes("%s/%d/baked.bin" % [folder, i])
		for z in d:
			var slice := Image.create_empty(wide, high, false, Image.FORMAT_RGBF)
			slice.blit_rect(Image.create_from_data(w, h, false, Image.FORMAT_RGBF, data.slice(z * w * h * 12, (z + 1) * w * h * 12)), Rect2i(0, 0, w, h), Vector2i.ZERO)
			slice.convert(Image.FORMAT_RGBE9995)
			slices.append(slice)
	made.volume = ImageTexture3D.new()
	made.volume.create(Image.FORMAT_RGBE9995, wide, high, slices.size(), false, slices)
	print("saved ", to, " ", error_string(ResourceSaver.save(made, to, ResourceSaver.FLAG_COMPRESS)))


func _pack(folder: String, to: String) -> void:
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/baked.json"))
	var w := int(about.width)
	var h := int(about.height)
	var d := int(about.depth)
	var data := FileAccess.get_file_as_bytes(folder + "/baked.bin")
	var slices: Array[Image] = []
	for z in d:
		var slice := Image.create_from_data(w, h, false, Image.FORMAT_RGBF, data.slice(z * w * h * 12, (z + 1) * w * h * 12))
		slice.convert(Image.FORMAT_RGBE9995)  # a third of the size
		slices.append(slice)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGBE9995, w, h, d, false, slices)
	print("saved ", to, " ", error_string(ResourceSaver.save(tex, to, ResourceSaver.FLAG_COMPRESS)))
