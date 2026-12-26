class_name RocketModel
extends Node3D
## A rocket in flight: the one from the launcher with its tail and fins out, its flame,
## and the smoke it leaves. A child of the Rocket it shows.

const TAIL_AT := .55  ## metres from the middle to the end of the tail
const PUFF_EVERY := .32  ## metres of flight for each puff of smoke

static var _roar: AudioStreamWAV
static var _pieces := []  ## [mesh, place, a material for each of its surfaces]

var shows: Rocket  ## none in the rehearsal
var effects: Effects
var off := Vector3.ZERO  ## it sets out from the muzzle, but flies the line from the eye
var _last := Vector3.INF
var _light := OmniLight3D.new()


## The charge and stick behind the warhead, down inside the tube until it is fired. Ends `length` behind z = 0.
static func tail(parent: Node3D, near: bool, length: float, fins: bool) -> void:
	var tube := Materials.get_material("metal", Color(.30, .29, .24), .2, .3, false)
	var steel := Materials.get_material("metal", Color(.42, .42, .42), .2, .8, false)
	if near:
		tube = RifleModel.near(tube)
		steel = RifleModel.near(steel)
	Parts.add(parent, Parts.turned([[0, .0190], [length * .55, .0190], [length * .56, .0150]], 20), tube, Vector3.ZERO, Vector3.ZERO, not near)
	Parts.add(parent, Parts.turned([[length * .55, .0090], [length - .02, .0090], [length - .018, .0170], [length, .0170]], 16), steel, Vector3.ZERO, Vector3.ZERO, not near)
	if fins:
		for i in 4:
			var turn := Basis(Vector3.BACK, PI / 4 + PI / 2 * i)
			Parts.add(parent, Parts.block(Vector3(.0020, .110, .030), .0005), steel, turn * Vector3(0, .066, length * .62), Vector3(0, 0, PI / 4 + PI / 2 * i), not near)


func _init(p_effects: Effects, rocket: Rocket = null) -> void:
	effects = p_effects
	shows = rocket
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	if _pieces.is_empty():
		_make()
	for p: Array in _pieces:
		var m := MeshInstance3D.new()
		m.mesh = p[0]
		m.position = p[1]
		for i in p[2].size():
			m.set_surface_override_material(i, p[2][i])
		add_child(m)
	add_child(effects.flame(TAIL_AT))
	_light.light_color = Color(1, .66, .34)
	_light.light_energy = 3
	_light.omni_range = 9
	_light.position.z = TAIL_AT
	add_child(_light)
	if shows == null:
		return
	if absf(shows.way.y) < .99:
		basis = Basis.looking_at(shows.way)
	else:
		basis = Basis.looking_at(shows.way, Vector3.RIGHT)
	position = off
	_last = global_position
	if _roar == null:
		_roar = load("res://audio/rocket.wav").duplicate()
		_roar.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_roar.loop_end = int(_roar.get_length() * _roar.mix_rate)
	var p := AudioStreamPlayer3D.new()
	p.stream = _roar
	p.unit_size = 9
	p.max_distance = 120
	p.volume_db = 2
	add_child(p)
	p.play(randf() * .8)


## Its shape, worked out once and shared by every rocket after.
static func _make() -> void:
	var gun := (load("res://models/guns/rpg7.glb") as PackedScene).instantiate()
	var head: MeshInstance3D = gun.find_child("magazine")
	var paint := []
	for i in head.mesh.get_surface_count():
		paint.append(RifleModel.surface("rpg7", head.mesh.surface_get_material(i).resource_name, false))
	_pieces.append([head.mesh, Vector3(0, head.position.y, 0), paint])  # its own middle is off the axis
	gun.free()
	var behind := Node3D.new()
	tail(behind, false, TAIL_AT - .20, true)
	Parts.merge(behind)
	for m: MeshInstance3D in behind.get_children():
		_pieces.append([m.mesh, m.position + Vector3(0, 0, .20), [m.material_override if m.material_override else m.mesh.surface_get_material(0)]])
	behind.free()


func _process(delta: float) -> void:
	if shows == null:
		return
	if shows.met:  # it is over here, and only the host's word on how is still to come
		hide()
		return
	off *= exp(-delta * 9)
	position = off
	_light.light_energy = randf_range(2.4, 3.4)
	var at := global_position + global_basis.z * TAIL_AT
	while _last.distance_to(at) > PUFF_EVERY:
		_last = _last.move_toward(at, PUFF_EVERY)
		effects.trail(_last)
