class_name Materials
extends RefCounted
## Surface looks, by name. Textures are made by tools/make_textures.py.

static var _cache := {}


## Texture set tinted by a colour. `tile` is how many metres one texture repeat covers.
static func get_material(set_name: String, tint := Color.WHITE, tile := 2.5, metal := 0.0, world := true) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [set_name, tint, tile, metal, world]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load("res://textures/%s_albedo.png" % set_name)
	m.normal_enabled = true
	m.normal_texture = load("res://textures/%s_normal.png" % set_name)
	m.roughness_texture = load("res://textures/%s_rough.png" % set_name)
	m.metallic = metal
	m.metallic_specular = 0.4
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
