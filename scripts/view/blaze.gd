class_name Blaze
extends Node3D
## Something that burns on for the whole round: flames, a tall column of smoke, light and
## sound. All movement is in the shaders, so it costs the processor nothing.

const FLAMES := preload("res://scripts/view/flames.gdshader")
const COLUMN := preload("res://scripts/view/column.gdshader")


var _column: ShaderMaterial


## Takes on the light of the level, once there is any.
func relight() -> void:
	if _column:
		Fire.light(_column, 1.0)


## Flames at places given as [where, height].
func flames(places: Array) -> void:
	var look := Fire.look(FLAMES, "flame", 0.0)
	look.set_shader_parameter("glow", 3.2)
	var q := QuadMesh.new()
	q.center_offset = Vector3(0, .42, 0)  # the picture has a little room under the fire
	for p: Array in places:
		var mi := Parts.add(self, q, look, p[0], Vector3.ZERO, false)
		mi.scale = Vector3(p[1], p[1] * 2.0, p[1])  # twice as tall as wide, and the fire does not fill it
		mi.extra_cull_margin = p[1] * 2


## A column of smoke that leans with the wind.
func smoke(from: Vector3, rise: float, wind: Vector3, count := 36) -> void:
	var look := Fire.look(COLUMN, "puff", 1.0)
	_column = look
	look.set_shader_parameter("tint", Vector3(.045, .042, .040))
	look.set_shader_parameter("top", Vector3(.20, .19, .18))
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
