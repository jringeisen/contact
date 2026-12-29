class_name Firs
extends RefCounted
## The woods out of reach round Highline: firs drawn as two pictures that cross. Pictures: tools/make_firs.gd.

const CODE := "shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler2D trees : source_color, filter_linear_mipmap, repeat_disable;
void vertex() {
	UV.x = (UV.x + INSTANCE_CUSTOM.x * 4.0) / 4.0;
	NORMAL = normalize(vec3(VERTEX.x * 0.8, 1.0, VERTEX.z * 0.8));
}
void fragment() {
	vec4 c = texture(trees, UV);
	ALBEDO = c.rgb * 0.9;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}"


static func around(level: Level) -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn: float in [0.0, PI / 2]:
		var way := Vector3(cos(turn), 0, sin(turn)) * .25
		var c := [[-way, 0.0, 1.0], [way, 1.0, 1.0], [way + Vector3.UP, 1.0, 0.0], [-way + Vector3.UP, 0.0, 0.0]]
		for i: int in [0, 2, 1, 0, 3, 2]:
			st.set_uv(Vector2(c[i][1], c[i][2]))
			st.set_normal(Vector3.UP)
			st.add_vertex(c[i][0])
	var shader := Shader.new()
	shader.code = CODE
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("trees", load("res://textures/firs.png"))
	st.set_material(m)
	var ridges := FastNoiseLite.new()
	ridges.seed = 12
	ridges.frequency = .0042
	ridges.fractal_octaves = 4
	var bumps := FastNoiseLite.new()
	bumps.seed = 4
	bumps.frequency = .02
	var woods := FastNoiseLite.new()
	woods.seed = 9
	woods.frequency = .012
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var places := []
	for i in 9000:
		var out := pow(rng.randf(), 1.6) * 330.0 + 6.0
		var a := rng.randf() * TAU
		var way := Vector2(cos(a), sin(a))
		var edge := minf(level.half.x / maxf(.001, absf(way.x)), level.half.y / maxf(.001, absf(way.y)))
		var at := way * (edge + out)
		if woods.get_noise_2d(at.x, at.y) < -.05:
			continue
		var y: float = level._land(at.x, at.y, ridges, bumps)
		if y > 95.0 or absf(level._land(at.x + 3, at.y, ridges, bumps) - y) > 3.6 or out < 13.0 and at.y < level.half.y:
			continue
		if at.y > level.half.y and y > -4.0 and out < 40:
			continue  # the view over the valley stays open
		places.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(8.0, 17.0)), Vector3(at.x, y - .4, at.y)), rng.randi() % 4])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i][0])
		mm.set_instance_custom_data(i, Color(places[i][1] / 4.0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return mi
