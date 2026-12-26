class_name Materials
extends RefCounted
## Surface looks, by name. Generated textures are made by tools/make_textures.py, photographed
## ones by tools/make_scanned.py. Levels draw all of them photographed, through ScannedArea.

const SCANS := "res://textures/scanned/%s_%s.jpg"
const GENERATED := ["paint", "metal", "fabric"]  ## for guns, soldiers and kit; other sets have only photographs

const SRGB_CODE := "shader_type spatial;
uniform vec4 tint : source_color;
uniform float rough;
uniform float shine;
uniform sampler2D normals : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
void vertex() {
	COLOR.rgb = mix(COLOR.rgb * 12.92, 1.055 * pow(COLOR.rgb, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, COLOR.rgb));
}
void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL_MAP = texture(normals, UV).rgb;
}"

static var _srgb_shader: Shader
static var _cache := {}


## True with the OpenGL renderer, which Intel Macs use (see README). It has no decals.
static func simple() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## A colour to put on a corner of a mesh or on a particle. OpenGL takes those as sRGB and
## the other renderers as linear, so without this they come out much darker with OpenGL.
static func vertex(color: Color) -> Color:
	return color.linear_to_srgb() if simple() else color


## Texture set tinted by a colour. `tile` is how many metres one texture repeat covers.
static func get_material(set_name: String, tint := Color.WHITE, tile := 2.5, metal := 0.0, world := true) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [set_name, tint, tile, metal, world]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.normal_enabled = true
	if set_name in GENERATED:
		m.albedo_texture = load("res://textures/%s_albedo.png" % set_name)
		m.normal_texture = load("res://textures/%s_normal.png" % set_name)
		m.roughness_texture = load("res://textures/%s_rough.png" % set_name)
	else:
		m.albedo_texture = load(SCANS % [set_name, "colour"])
		m.normal_texture = load(SCANS % [set_name, "normal"])
		m.roughness_texture = load(SCANS % [set_name, "arm"])
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.set_meta("set", set_name)
	m.metallic = metal
	m.metallic_specular = 0.4
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


## The same material for a mesh whose file carries linear vertex colours, corrected for
## OpenGL (see `vertex`). Keeps only what the soldiers use.
static func file_colours(m: StandardMaterial3D) -> Material:
	if not simple():
		return m
	if _srgb_shader == null:
		_srgb_shader = Shader.new()
		_srgb_shader.code = SRGB_CODE
	var s := ShaderMaterial.new()
	s.shader = _srgb_shader
	s.set_shader_parameter("tint", m.albedo_color)
	s.set_shader_parameter("rough", m.roughness)
	s.set_shader_parameter("shine", m.metallic_specular)
	if m.normal_enabled:
		s.set_shader_parameter("normals", m.normal_texture)
	return s


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
