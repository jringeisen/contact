class_name RoomLight
extends Resource
## The light inside the houses of Gannet Island, worked out beforehand (see README, "Light inside the houses"): a small
## volume for each, made by tools/bake_light.py. bounce.gdshaderinc reads it.

const MOST := 48  ## houses, as in bounce.gdshaderinc

@export var volume: ImageTexture3D
@export var cells: Array[Vector3] = []  ## of each house
@export var firsts: PackedInt32Array = []  ## the layer that each starts at

static var _shader: Shader

var _map: ImageTexture
var _waiting: Array[ShaderMaterial] = []
var _places: Array[Vector4] = []
var _sizes: Array[Vector4] = []
var _counts: Array[Vector4] = []


## Finds the houses: `boxes` are [the middle of the ground floor, the size of the inside]. False if the light was
## worked out for others than these.
func use(boxes: Array, half: float) -> bool:
	var known := boxes.size() == cells.size()
	if not known:
		boxes = []
	var n := int(half * 2)
	var image := Image.create_empty(n, n, false, Image.FORMAT_R8)
	for i in MOST:
		if i >= boxes.size():
			for all: Array[Vector4] in [_places, _sizes, _counts]:
				all.append(Vector4.ONE)
			continue
		var at: Transform3D = boxes[i][0]
		var size: Vector3 = boxes[i][1]
		var corner := at.origin * at.basis - Vector3(size.x / 2, 0, size.z / 2)
		_places.append(Vector4(corner.x, corner.y, corner.z, at.basis.get_euler().y))
		_sizes.append(Vector4(size.x, size.y, size.z, firsts[i]))
		_counts.append(Vector4(cells[i].x, cells[i].y, cells[i].z, 0))
		var r := Vector2(size.x, size.z).length() / 2 + 1.5
		for x in range(int(at.origin.x - r + half), int(at.origin.x + r + half) + 1):
			for y in range(int(at.origin.z - r + half), int(at.origin.z + r + half) + 1):
				var p := Vector3(x + .5 - half, at.origin.y, y + .5 - half) * at
				if absf(p.x) < size.x / 2 + 1.0 and absf(p.z) < size.z / 2 + 1.0:
					image.set_pixel(x, y, Color8(i + 1, 0, 0))
	_map = ImageTexture.create_from_image(image)
	for m in _waiting:
		light(m)
	_waiting.clear()
	return known


## Gives a material what it needs to find the light, now or as soon as the houses are known.
func light(m: ShaderMaterial) -> void:
	if _map == null:
		_waiting.append(m)
		return
	m.set_shader_parameter("rooms", volume)
	m.set_shader_parameter("room_map", _map)
	m.set_shader_parameter("rooms_across", float(_map.get_width()))
	m.set_shader_parameter("room_place", _places)
	m.set_shader_parameter("room_size", _sizes)
	m.set_shader_parameter("room_cells", _counts)


## The one for photographed surfaces, with the light of the rooms.
static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ScannedArea.SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n#define ROOMS")
	return _shader
