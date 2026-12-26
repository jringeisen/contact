class_name ScannedArea
extends RefCounted
## Part of a level drawn with photographed surfaces and baked bounced light. LevelBuilder
## asks `swap` for each piece it draws; what is solid stays the same.

const SHADER := preload("res://scripts/view/scanned.gdshader")
## For each generated texture set, the photographed one: metres a repeat covers, bump,
## damp, how dark it is made, and whether the material's own colour is paint laid over it.
const LOOKS := {
	"asphalt": {"tile": 4.0, "bump": 1.0, "damp": 1.0, "tone": .5},
	"concrete": {"tile": 2.0, "bump": 1.0, "tone": .95},
	"brick": {"tile": 1.4, "bump": 1.0},
	"wood": {"tile": 1.6, "bump": 1.0},
	"paint": {"tile": 2.0, "bump": .8, "paint": true},
	"metal": {"from": "paint", "tile": 1.5, "bump": .6, "paint": true},
}

var area: AABB
var _light: Texture3D
var _mine := {}  ## generated material -> photographed one


static func make(id: String, p_area: AABB) -> ScannedArea:
	var s := ScannedArea.new()
	s.area = p_area
	var path := "res://data/light/%s.res" % id
	if ResourceLoader.exists(path):
		s._light = load(path)
	return s


## Whether the ground plan of a piece centred here lies in the area.
func holds(at: Vector3) -> bool:
	return at.x > area.position.x and at.x < area.end.x and at.z > area.position.z and at.z < area.end.z


func swap(mat: Material, at: Vector3) -> Material:
	if not holds(at) or not mat is StandardMaterial3D or mat.albedo_texture == null:
		return mat
	if not _mine.has(mat):
		_mine[mat] = _photographed(mat)
	return _mine[mat]


func _photographed(from: StandardMaterial3D) -> Material:
	var set_name := from.albedo_texture.resource_path.get_file().get_slice("_", 0)
	if not LOOKS.has(set_name):
		return from
	var look: Dictionary = LOOKS[set_name]
	var painted: bool = look.get("paint", false)
	var tint := from.albedo_color
	if not painted:  # keep only how light or dark the level wants it: the photograph has the colour
		var v: float = clampf(tint.get_luminance(), .7, 1.0) * look.get("tone", 1.0)
		tint = Color(v, v, v).linear_to_srgb()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	for map: String in ["colour", "normal", "arm"]:
		m.set_shader_parameter(map + "_map", load("res://textures/scanned/%s_%s.jpg" % [look.get("from", set_name), map]))
	m.set_shader_parameter("wear_map", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("paint", 1.0 if painted else 0.0)
	m.set_shader_parameter("tile", look.tile)
	m.set_shader_parameter("bump", look.bump)
	m.set_shader_parameter("damp", look.get("damp", 0.0))
	if _light:
		m.set_shader_parameter("bounce", _light)
		m.set_shader_parameter("area_from", area.position)
		m.set_shader_parameter("area_size", area.size)
		m.set_shader_parameter("cells", Vector3(_light.get_width() / 6.0, _light.get_height(), _light.get_depth()))
	return m
