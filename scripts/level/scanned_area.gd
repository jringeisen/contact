class_name ScannedArea
extends RefCounted
## Draws a level with photographed surfaces and light that was worked out beforehand (see
## README, "Realistic surfaces"). LevelBuilder asks `swap` for the material of all it draws;
## what is solid stays the same.

const SHADER := preload("res://scripts/view/scanned.gdshader")
const TOP := 9.0  ## the light is known up to this height; above it, that of the highest layer counts. `Level.light_top` can change it
## For each set of textures: metres a repeat covers, bump, how far damp patches show, how dark
## it is made, a hue, and whether the material's own colour is a coat laid over it.
const LOOKS := {
	"asphalt": {"tile": 4.0, "bump": 1.0, "damp": 1.0, "tone": .5},
	"concrete": {"tile": 2.0, "bump": 1.0, "tone": 1.15},
	"floor": {"tile": 3.0, "bump": 1.0, "damp": .5, "tone": 1.9},  # concrete seen from above, without the marks of its mould
	"brick": {"tile": 1.4, "bump": 1.0, "tone": .75},
	"wood": {"tile": 1.6, "bump": 1.0},
	"gravel": {"tile": 2.0, "bump": 1.0, "damp": .6, "tone": .40},
	"rock": {"tile": 7.0, "bump": 1.0},
	"sand": {"tile": 2.6, "bump": 1.0, "hue": Color(1.0, .87, .68)},
	"snow": {"tile": 3.4, "bump": 1.0, "tone": 1.9, "hue": Color(.95, .98, 1.0)},
	"slush": {"tile": 2.6, "bump": 1.0, "tone": 1.35, "hue": Color(.97, .98, 1.0)},  # trodden and driven on
	"plaster": {"tile": 3.2, "bump": 1.0, "coat": true, "hue": Color(.90, .84, .73)},
	"paint": {"tile": 2.0, "bump": .8, "coat": true},
	"metal": {"from": "paint", "tile": 1.5, "bump": .6, "coat": true},
	"harl": {"tile": 3.6, "bump": .8, "tone": 1.25},  # rough plaster that decades of rain have stained
	"paper": {"tile": 2.6, "bump": .7, "coat": true},  # on the walls of rooms, faded and torn
	"slate": {"tile": 2.5, "bump": 1.0, "tone": .62, "hue": Color(.95, .97, 1.0)},
	"boards": {"tile": 1.5, "bump": 1.0, "tone": 2.1, "hue": Color(1.0, .86, .70)},
	"peeling": {"tile": 1.1, "bump": 1.0, "coat": true},
	"stones": {"tile": 1.7, "bump": 1.0, "tone": 3.2, "hue": Color(.92, .97, 1.02)},
	"sheet": {"tile": 7.0, "bump": .7, "coat": true},  # corrugated iron, painted once
	"container": {"from": "sheet", "tile": 7.0, "bump": 1.2, "coat": true},
	"siding": {"tile": 2.2, "bump": 1.0, "coat": true},
	"tiles": {"tile": 1.7, "bump": .6, "tone": .8},
	"fabric": {"tile": .45, "bump": 1.0, "coat": true, "hue": Color(.88, .88, .86)},
}

var area: AABB
var lowest := 0.0  ## the height of the lowest floor, where walls get dirty at their foot too
var damp := 1.0  ## 0 in a dry place
var _light: Texture3D
var rooms: RoomLight  ## the light inside the houses of a level too large to have it all worked out
var _mine := {}  ## plain material -> the one drawn
var _from_above := {}  ## the same for floors


static func make(id: String, half: Vector2, low := 0.0, top := TOP) -> ScannedArea:
	var s := ScannedArea.new()
	s.area = AABB(Vector3(-half.x - 1, low, -half.y - 1), Vector3(half.x * 2 + 2, top - low, half.y * 2 + 2))
	var path := "res://data/light/%s.res" % id
	if ResourceLoader.exists(path):
		s._light = load(path)
	return s


func swap(mat: Material, from_above := false) -> Material:
	if not mat.has_meta("set") or (mat as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED:
		return mat
	from_above = from_above and mat.get_meta("set") == "concrete"
	var mine := _from_above if from_above else _mine
	if not mine.has(mat):
		mine[mat] = _photographed(mat, "floor" if from_above else mat.get_meta("set"))
	return mine[mat]


func _photographed(from: StandardMaterial3D, set_name: String) -> Material:
	var look: Dictionary = LOOKS[set_name]
	var coat: bool = look.get("coat", false)
	var tint := from.albedo_color
	if coat:
		tint = tint * (look.get("hue", Color.WHITE) as Color)
	else:  # the photograph has the colour, so the level's own only shades it
		tint = tint * (look.get("tone", 1.0) / maxf(1.0, maxf(tint.r, maxf(tint.g, tint.b)))) * (look.get("hue", Color.WHITE) as Color)
		tint = Color(tint.r, tint.g, tint.b).linear_to_srgb()
	var m := ShaderMaterial.new()
	m.shader = RoomLight.shader() if rooms else SHADER
	m.set_meta("made_of", set_name)
	for map: String in ["colour", "normal", "arm"]:
		m.set_shader_parameter(map + "_map", load(Materials.SCANS % [look.get("from", set_name), map]))
	m.set_shader_parameter("wear_map", load("res://textures/scanned/wear.png"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("coated", 1.0 if coat else 0.0)
	m.set_shader_parameter("tile", look.tile)
	m.set_shader_parameter("bump", look.bump)
	m.set_shader_parameter("damp", look.get("damp", 0.0) * damp)
	m.set_shader_parameter("lowest", lowest)
	m.set_shader_parameter("wet_through", from.get_meta("wet", 0.0))
	light(m)
	return m


## Whether the light was worked out for this level.
func known() -> bool:
	return _light != null


## Tells a material that draws with the baked light where to find it.
func light(m: ShaderMaterial) -> void:
	if rooms:
		rooms.light(m)
	if _light == null:
		return
	m.set_shader_parameter("bounce", _light)
	m.set_shader_parameter("area_from", area.position)
	m.set_shader_parameter("area_size", area.size)
	m.set_shader_parameter("cells", Vector3(_light.get_width() / 6.0, _light.get_height(), _light.get_depth()))
