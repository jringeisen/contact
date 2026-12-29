class_name SmokeView
extends MeshInstance3D
## Draws one Smoke. All in one see-through ball, so it costs a single layer however thick.

const CURL := 32  ## cells of the noise each way

static var _curls: ImageTexture3D
static var _shader := preload("res://scripts/view/smoke.gdshader")

var _smoke: Smoke
var _game: Match
var _look := ShaderMaterial.new()


func _init() -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 24
	ball.rings = 12
	mesh = ball
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _curls == null:
		_curls = _make_curls()
	_look.shader = _shader
	_look.set_shader_parameter("curls", _curls)
	_look.set_shader_parameter("sheet", Fire.SHEETS.puff)
	material_override = _look


static func _make_curls() -> ImageTexture3D:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = .09
	noise.fractal_octaves = 3
	var t := ImageTexture3D.new()
	var slices := noise.get_seamless_image_3d(CURL, CURL, CURL)
	t.create(slices[0].get_format(), CURL, CURL, CURL, false, slices)
	return t


func setup(s: Smoke, game: Match) -> void:
	_smoke = s
	_game = game
	var level := game.level
	if level.sun:
		var way := level.sun.global_basis.z.normalized()
		var lit := level.sun.light_color.srgb_to_linear() * level.sun.light_energy * .34
		_look.set_shader_parameter("sun_way", way)
		# How much of it stands in the sun.
		var share := 0.0
		for off: Vector3 in [Vector3.ZERO, Vector3(1.8, .6, 0), Vector3(-1.8, .6, 0), Vector3(0, .6, 1.8), Vector3(0, .6, -1.8)]:
			if game.clear(s.at + off, s.at + off + way * 60.0):
				share += .2
		_look.set_shader_parameter("sun_light", Vector3(lit.r, lit.g, lit.b) * share)
	if level.scanned and Materials.area == level.scanned:
		level.scanned.light(_look)
		_look.set_shader_parameter("baked", 1.0)
	_look.set_shader_parameter("low", s.low)
	_look.set_shader_parameter("high", s.high)
	_look.set_shader_parameter("middle", s.at)


func rehearse(at: Vector3) -> void:
	_look.set_shader_parameter("low", at - Vector3.ONE)
	_look.set_shader_parameter("high", at + Vector3.ONE)
	_look.set_shader_parameter("middle", at)
	_look.set_shader_parameter("thick", .02)


func _process(_delta: float) -> void:
	if _smoke == null:
		return
	var now := _game.now() + Engine.get_physics_interpolation_fraction()
	if _smoke.over(now):
		queue_free()
		return
	var r := maxf(.05, _smoke.radius(now))
	global_position = _smoke.at
	scale = Vector3.ONE * r * 2.35  # the mesh is 1 m across, and has flat sides
	_look.set_shader_parameter("radius", r)
	_look.set_shader_parameter("thick", _smoke.thick(now))
	_look.set_shader_parameter("age", _smoke.age(now))
