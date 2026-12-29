class_name Fire
## The simulated explosions, flames and smoke in textures/fire/, and the materials that draw them.

const BURST := preload("res://scripts/view/burst.gdshader")
const PUFFS := preload("res://scripts/view/puffs.gdshader")
const PUFFS_SOFT := preload("res://scripts/view/puffs_soft.gdshader")
const SHEETS := {"blast": preload("res://textures/fire/blast.png"), "dust": preload("res://textures/fire/dust.png"),
		"flame": preload("res://textures/fire/flame.png"), "puff": preload("res://textures/fire/puff.png")}

static var _sun: DirectionalLight3D
static var _area: ScannedArea
static var _made := {}  ## the materials that puffs share, see `puffs`


## The level whose light falls on them from now on.
static func use(level: Level) -> void:
	_sun = level.sun
	_area = level.scanned
	_made.clear()
	for b in level.find_children("*", "Blaze", true, false):  # these were built before the sun was
		(b as Blaze).relight()


static func look(shader: Shader, sheet: String, sunny: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("sheet", SHEETS[sheet])
	light(m, sunny)
	return m


static func light(m: ShaderMaterial, sunny: float) -> void:
	if is_instance_valid(_sun):
		var lit := _sun.light_color.srgb_to_linear() * _sun.light_energy * .34 * sunny
		m.set_shader_parameter("sun_light", Vector3(lit.r, lit.g, lit.b))
		m.set_shader_parameter("sun_way", _sun.global_basis.z.normalized())
	if _area and _area.known():
		_area.light(m)
		m.set_shader_parameter("baked", 1.0)


## For puffs of smoke or dust. There are only four of these, so that puffs are drawn together.
static func puffs(sunny: bool, large: bool) -> ShaderMaterial:
	var kind := int(sunny) + 2 * int(large)
	if not _made.has(kind):
		_made[kind] = look(PUFFS_SOFT if large else PUFFS, "puff", float(sunny))
	return _made[kind]


static func in_sun(world: World3D, at: Vector3) -> bool:
	if not is_instance_valid(_sun):
		return false
	var way := _sun.global_basis.z.normalized()
	return world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + way * .1, at + way * 60.0, Soldier.LAYER_WORLD)).is_empty()
