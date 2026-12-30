class_name Materials
extends RefCounted
## Surface looks, by name. Generated textures are made by tools/make_textures.py, photographed
## ones by tools/make_scanned.py. Levels draw all of them photographed, through ScannedArea.

const SCANS := "res://textures/scanned/%s_%s.jpg"
const GENERATED := ["paint", "metal", "fabric"]  ## for guns, soldiers and kit; other sets have only photographs

const PATTERNS := "res://textures/finishes/%s.png"
## How each finish in Shop looks: a pattern and the metres it covers, or a plain coat.
const FINISHES := {
	"tan": {"coat": Color(.62, .52, .37)},
	"woodland": {"pattern": "woodland", "tile": .24},
	"digital": {"pattern": "digital", "tile": .20},
	"tiger": {"pattern": "tiger", "tile": .26},
	"gold": {"coat": Color(1.0, .74, .27), "metal": .72, "rough": .34},
}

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
## Where `light` finds the baked light: that of the level being played.
static var area: ScannedArea
static var _cache := {}
static var _lit_shaders := {}  ## the defines -> a shader


## True with the OpenGL renderer, which Intel Macs use (see README).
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
		var from: String = ScannedArea.LOOKS.get(set_name, {}).get("from", set_name)
		m.albedo_texture = load(SCANS % [from, "colour"])
		m.normal_texture = load(SCANS % [from, "normal"])
		m.roughness_texture = load(SCANS % [from, "arm"])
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
	s.set_meta("plain", m)
	return s


## A gun's own material with a finish over it (see Shop). `mat` may be shared, so it is copied.
static func finished(mat: StandardMaterial3D, finish: String) -> ShaderMaterial:
	var m: StandardMaterial3D = mat.duplicate()
	m.remove_meta("lit_rooms")
	m.remove_meta("lit")  # the copy has the bare gun's stand-in
	m.set_meta("finish", finish)
	var s := _stand_in(m, false, true)
	s.set_meta("plain", m)
	return s


## Draws a soldier, gun or anything held with the baked light of the place it is in, by
## swapping the materials of all meshes under `node`, once they are built. Not for the
## armory, which has lamps of its own.
static func light(node: Node) -> void:
	if area == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override:
			mi.material_override = _lit(mi.material_override)
		elif mi.mesh:
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				if m:
					mi.set_surface_override_material(i, _lit(m))
	for c in node.get_children():
		light(c)


## The stand-in for a material, or the material itself if it glows or is seen through.
static func _lit(mat: Material) -> Material:
	var m := mat.get_meta("plain", mat) as StandardMaterial3D
	if m == null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or m.emission_enabled:
		return mat
	var kept := "lit_rooms" if area.rooms else "lit"  # a level with light for each house has a shader of its own
	var s: ShaderMaterial = m.get_meta(kept) if m.has_meta(kept) else _stand_in(m, mat != m and not m.has_meta("finish"), false, area.rooms != null)
	m.set_meta(kept, s)
	area.light(s)
	return s


## For something that stands in a level for good: drawn with the light baked for that level.
static func placed(m: StandardMaterial3D, where: ScannedArea) -> ShaderMaterial:
	var s := _stand_in(m, false, not where.known() and where.rooms == null, where.rooms != null)
	where.light(s)
	return s


static func _stand_in(m: StandardMaterial3D, file_colours: bool, plain_light := false, rooms := false) -> ShaderMaterial:
	var kind := ""
	var finish: String = m.get_meta("finish", "")
	for d: Array in [["TRIPLANAR", m.uv1_triplanar], ["PAINTED", m.vertex_color_use_as_albedo], ["FILE_COLOURS", file_colours], ["NEAR", m.use_z_clip_scale], ["FINISH", finish != ""], ["PLAIN_LIGHT", plain_light], ["ROOMS", rooms]]:
		if d[1]:
			kind += "#define %s\n" % d[0]
	if not _lit_shaders.has(kind):
		var shader := Shader.new()
		shader.code = "shader_type spatial;\n%s#include \"res://scripts/view/lit.gdshaderinc\"\n" % kind
		_lit_shaders[kind] = shader
	var s := ShaderMaterial.new()
	s.shader = _lit_shaders[kind]
	s.set_shader_parameter("albedo", m.albedo_color)
	s.set_shader_parameter("colour_map", m.albedo_texture)
	s.set_shader_parameter("normal_map", m.normal_texture if m.normal_enabled else null)
	s.set_shader_parameter("bump", m.normal_scale if m.normal_enabled else 0.0)
	s.set_shader_parameter("rough_map", m.roughness_texture)
	var channel := Vector4.ZERO
	channel[m.roughness_texture_channel] = 1.0
	s.set_shader_parameter("rough_channel", channel)
	s.set_shader_parameter("roughness", m.roughness)
	s.set_shader_parameter("metallic", m.metallic)
	s.set_shader_parameter("metal_mapped", 1.0 if m.metallic_texture else 0.0)
	s.set_shader_parameter("shine", m.metallic_specular)
	s.set_shader_parameter("uv_scale", m.uv1_scale)
	if finish:
		var look: Dictionary = FINISHES[finish]
		s.set_shader_parameter("pattern", load(PATTERNS % look.pattern) if look.has("pattern") else null)
		s.set_shader_parameter("coat", look.get("coat", Color.WHITE))
		s.set_shader_parameter("pattern_scale", 1.0 / look.get("tile", .25))
		s.set_shader_parameter("coat_metal", look.get("metal", 0.0))
		s.set_shader_parameter("coat_rough", look.get("rough", .7))
	return s


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
