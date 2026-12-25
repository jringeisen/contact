class_name GrenadeModel
extends Node3D
## Round frag grenade, about 65 mm across, with its lever and pin.

var has_pin := true
var first_person := false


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
	if has_pin:
		Parts.add(self, Parts.block(Vector3(.0090, .0030, .030), .001), steel, Vector3(0, .0500, .010), Vector3(.25, 0, 0), shadows)
		Parts.add(self, Parts.block(Vector3(.0090, .0480, .0026), .001), steel, Vector3(0, .0230, .0335), Vector3(.10, 0, 0), shadows)
		var ring := TorusMesh.new()
		ring.inner_radius = .0100
		ring.outer_radius = .0118
		ring.rings = 20
		ring.ring_segments = 8
		Parts.add(self, ring, steel, Vector3(.0190, .0400, 0), Vector3(PI / 2, 0, 0), shadows)
	Parts.merge(self)
