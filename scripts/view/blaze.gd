class_name Blaze
extends Node3D
## Something that burns on for the whole round: flames, a tall column of smoke, light and
## sound. All movement is in the shaders, so it costs the processor nothing.

const FLAME := "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float power;
void vertex() {
	// Turns about the upright axis to face the viewer.
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz + side * VERTEX.x * wide + vec3(0.0, VERTEX.y * tall, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
	COLOR.r = fract(MODEL_MATRIX[3].x * 3.7 + MODEL_MATRIX[3].z * 1.9);
}
void fragment() {
	float up = 1.0 - UV.y;
	float n = texture(noise, vec2(UV.x * .55 + COLOR.r, UV.y * .5 + TIME * .55 + COLOR.r)).r;
	float m = texture(noise, vec2(UV.x * 1.1 - COLOR.r, UV.y * .9 + TIME * .95)).r;
	float x = (UV.x - .5) * 2.0 + (m - .5) * up * 1.1;
	float body = 1.0 - smoothstep(.15, .85, abs(x) / max(.08, 1.0 - up * .8));
	float a = clamp(body * (n * 1.7 + .35 - up * 1.25), 0.0, 1.0);
	a *= smoothstep(0.0, .1, up);
	ALBEDO = mix(vec3(1.0, .20, .03), vec3(1.0, .72, .28), smoothstep(.25, .8, a)) * power;
	ALPHA = smoothstep(.04, .5, a);
}"

const SMOKE := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color;
uniform vec4 top : source_color;
uniform float count;
uniform float rise;
uniform vec3 wind;
varying float age;
varying float seed;
void vertex() {
	seed = fract(float(INSTANCE_ID) * .618);
	age = fract(TIME / 15.0 + float(INSTANCE_ID) / count);
	float high = rise * (1.0 - pow(1.0 - age, 1.35));
	vec3 at = MODEL_MATRIX[3].xyz + vec3(0.0, high, 0.0) + wind * age * age;
	at.x += sin(seed * 40.0 + age * 5.0) * (.25 + age * 1.6);
	at.z += cos(seed * 55.0 + age * 4.0) * (.25 + age * 1.6);
	float size = mix(1.5, 8.5, pow(age, .7)) * (.8 + seed * .4);
	float turn = seed * 6.3 + age * (seed - .5) * 3.0;
	vec2 p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	VERTEX = at + INV_VIEW_MATRIX[0].xyz * p.x + INV_VIEW_MATRIX[1].xyz * p.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	vec2 d = UV - .5;
	float n = texture(noise, UV * .6 + vec2(seed * 7.0, seed * 3.0 + age * .4)).r;
	float a = smoothstep(.5, .12, length(d) + (n - .5) * .42);
	ALBEDO = mix(tint.rgb, top.rgb, smoothstep(.1, 1.0, age)) * (.75 + n * .5);
	ALPHA = a * smoothstep(0.0, .06, age) * (1.0 - smoothstep(.45, 1.0, age)) * .62;
}"

static var _noise: NoiseTexture2D
static var _shaders := {}


static func _look(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 5
		n.frequency = .018
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.noise = n
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	m.set_shader_parameter("noise", _noise)
	return m


## Flames at places given as [where, height].
func flames(places: Array) -> void:
	var look := _look(FLAME)
	look.set_shader_parameter("power", 1.7)
	var q := QuadMesh.new()
	q.center_offset = Vector3(0, .5, 0)
	for p: Array in places:
		var mi := Parts.add(self, q, look, p[0], Vector3.ZERO, false)
		mi.scale = Vector3(p[1] * .8, p[1], p[1])
		mi.extra_cull_margin = p[1]


## A column of smoke that leans with the wind.
func smoke(from: Vector3, rise: float, wind: Vector3, count := 36) -> void:
	var look := _look(SMOKE)
	look.set_shader_parameter("tint", Color(.035, .033, .032))
	look.set_shader_parameter("top", Color(.27, .25, .23))
	look.set_shader_parameter("count", float(count))
	look.set_shader_parameter("rise", rise)
	look.set_shader_parameter("wind", wind)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = many
	mi.material_override = look
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = from
	mi.custom_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, rise + 8, 12)).merge(AABB(wind - Vector3.ONE * 5, Vector3(10, rise + 8, 10)))
	add_child(mi)


func glow(at: Vector3, reach: float, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = Color(1, .50, .18)
	l.omni_range = reach
	l.light_energy = energy
	add_child(l)


func crackle(at: Vector3, db: float, reach: float) -> void:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStreamWAV = load("res://audio/fire.wav").duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.position = at
	p.volume_db = db
	p.unit_size = reach / 6
	p.max_distance = reach
	p.autoplay = true
	add_child(p)
