class_name GrenadeModel
extends Node3D
## Round frag grenade, about 65 mm across, with its lever and pin.

const PIN_OUT := .22  ## seconds into a throw that the pin comes out

var first_person := false
var has_lever := true
var flies: Grenade  ## the live one this shows, once thrown

var _ring := Node3D.new()
var _spin := Vector3.ZERO  ## radians a second


## Seconds into the swing that the grenade leaves the hand.
static func release_at() -> float:
	return Armory.equipment("frag").release_s


## Shows the pin and its ring, or that they have been pulled.
func show_pin(there: bool) -> void:
	_ring.visible = there


## Tumbles on its way, end over end as it leaves the fingers. A bounce changes the turn, and on the ground it rolls.
func fly(g: Grenade) -> void:
	flies = g
	has_lever = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ahead := Vector3(g.velocity.x, 0, g.velocity.z)
	if ahead.length() > 1.0:
		_spin = ahead.normalized().cross(Vector3.UP) * randf_range(9, 13) + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	g.bounced.connect(func(_speed: float) -> void: _spin = _spin.lerp(_rolling(), .7) + Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)))


func _rolling() -> Vector3:
	return Vector3.UP.cross(flies.velocity) / Grenade.RADIUS


func _process(delta: float) -> void:
	if flies == null:
		return
	if flies.rolling:
		_spin = _rolling()
	if _spin.length() > .05:
		basis = (Basis(_spin.normalized(), _spin.length() * delta) * basis).orthonormalized()


func _ready() -> void:
	var paint := Materials.get_material("paint", Color(.20, .24, .13), .3, 0, false)
	var steel := Materials.get_material("metal", Color(.45, .45, .44), .2, .8, false)
	if first_person:
		paint = RifleModel.near(paint)
		steel = RifleModel.near(steel)
	var shadows := not first_person
	Parts.add(self, Parts.ball(.032), paint, Vector3.ZERO, Vector3.ZERO, shadows)
	Parts.add(self, Parts.turned([[-.036, .0315], [-.034, .0325], [.034, .0325], [.036, .0315]].map(func(p: Array) -> Array: return [p[0] * .06, p[1]]), 28), paint, Vector3.ZERO, Vector3(PI / 2, 0, 0), shadows)
	Parts.add(self, Parts.turned([[0, .0125], [.004, .0125], [.005, .0100], [.020, .0095], [.022, .0080]], 20), steel, Vector3(0, .029, 0), Vector3(-PI / 2, 0, 0), shadows)
	add_child(_ring)
	if has_lever:
		Parts.add(self, Parts.block(Vector3(.0090, .0030, .030), .001), steel, Vector3(0, .0500, .010), Vector3(.25, 0, 0), shadows)
		Parts.add(self, Parts.block(Vector3(.0090, .0480, .0026), .001), steel, Vector3(0, .0230, .0335), Vector3(.10, 0, 0), shadows)
		var ring := TorusMesh.new()
		ring.inner_radius = .0100
		ring.outer_radius = .0118
		ring.rings = 20
		ring.ring_segments = 8
		Parts.add(_ring, ring, steel, Vector3(.0190, .0400, 0), Vector3(PI / 2, 0, 0), shadows)
	Parts.merge(self)
