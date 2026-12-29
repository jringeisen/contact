extends Node3D
## Photographs the firs of Poly Haven's "fir_sapling_medium" (CC0, 2.3 million triangles) from the side, with
## snow on them, for the woods round Highline: textures/firs.png, one tree in each quarter of its width.
## Run with a screen: godot --path . --rendering-method forward_plus res://tools/make_firs.tscn -- <the .gltf file>

const WIDE := 512
const TALL := 1024
const SNOWY := "shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D colour : source_color, repeat_enable;
varying vec3 way;
varying vec3 at;
void vertex() { way = MODEL_NORMAL_MATRIX * NORMAL; at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 c = texture(colour, UV);
	if (max(c.r, c.g) < 0.012) { discard; } // the photograph has no transparency, but black round the twigs
	vec3 n = normalize(way) * (FRONT_FACING ? 1.0 : -1.0);
	float clump = 0.5 + 0.5 * sin(at.x * 9.0 + sin(at.y * 7.0) * 2.0) * sin(at.z * 8.0 + at.y * 5.0);
	float lies = smoothstep(0.62, 0.85, abs(n.y) * 0.6 + clump * 0.5);
	float deep = 0.35 + 0.65 * smoothstep(0.0, 1.1, length(at.xz) + 0.15);
	ALBEDO = mix(c.rgb * 1.1, vec3(0.80, 0.84, 0.90), lies * 0.85) * deep * (0.8 + 0.2 * n.y);
}"


func _ready() -> void:
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	assert(doc.append_from_file(OS.get_cmdline_user_args()[0], state) == OK)
	var trees := doc.generate_scene(state)
	var all := trees.find_children("*", "MeshInstance3D", true, false)
	var view := SubViewport.new()
	view.size = Vector2i(WIDE, TALL) * 2
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(cam)
	var sheet := Image.create_empty(WIDE * 4, TALL, false, Image.FORMAT_RGBA8)
	var shader := Shader.new()
	shader.code = SNOWY
	print(all.size(), " trees")
	for i in 4:
		var from: MeshInstance3D = all[i % all.size()]
		var mi := MeshInstance3D.new()
		mi.mesh = from.mesh
		for k in mi.mesh.get_surface_count():
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter("colour", (mi.mesh.surface_get_material(k) as BaseMaterial3D).albedo_texture)
			mi.set_surface_override_material(k, m)
		view.add_child(mi)
		var box := mi.mesh.get_aabb()
		mi.rotation.y = i * 1.3 if i >= all.size() else 0.0
		print(from.name, " ", box.size)
		var tall := maxf(box.size.y, box.size.x * 2) * 1.02
		cam.size = tall
		cam.position = Vector3(box.get_center().x if mi.rotation.y == 0 else 0.0, tall / 2, 30)
		for f in 4:
			await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(WIDE, TALL, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, WIDE, TALL), Vector2i(i * WIDE, 0))
		mi.free()
	sheet.fix_alpha_edges()
	sheet.save_png("res://textures/firs.png")
	get_tree().quit()
