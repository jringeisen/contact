class_name PointsView
extends Node3D
## The edge of each point to capture: a low band of light on the ground, in the colour of
## whoever holds it. Only for show, nothing collides with it.

const TALL := .55
const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
varying float up;
void vertex() {
	up = VERTEX.y / 0.55 + 0.5;
}
void fragment() {
	ALBEDO = tint;
	ALPHA = 0.75 * pow(1.0 - up, 2.0) + 0.5 * step(up, 0.09);
}"

var game: Match
var _team := 0
var _bands := []  ## MeshInstance3D for each point
var _sample: MeshInstance3D
static var _shader: Shader


func setup(p_match: Match, team: int) -> void:
	game = p_match
	_team = team


func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	for p in game.points:
		var band := _band(p.reach)
		band.position = Vector3(p.at.x, maxf(p.at.y, game.level.water) + TALL / 2 + .02, p.at.z)
		add_child(band)
		_bands.append(band)


func _band(reach: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = reach
	mesh.bottom_radius = reach
	mesh.height = TALL
	mesh.radial_segments = 72
	mesh.rings = 0
	mesh.cap_top = false
	mesh.cap_bottom = false
	var paint := ShaderMaterial.new()
	paint.shader = _shader
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = paint
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## One in view, so that nothing is prepared in a fight.
func rehearse(at: Vector3) -> void:
	if game.points and _sample == null:
		_sample = _band(1.0)
		add_child(_sample)
		_sample.global_position = at


func rehearsed() -> void:
	if _sample:
		_sample.queue_free()
	_sample = null


func _process(_delta: float) -> void:
	for i in _bands.size():
		_bands[i].material_override.set_shader_parameter("tint", PointsHud.color_of(game.points[i].team, _team))
