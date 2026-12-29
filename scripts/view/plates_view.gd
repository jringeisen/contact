class_name PlatesView
extends Node3D
## The armor plates that fallen enemies leave for someone who fits their own (see Match.plates).

const RIM := Color(.35, .65, 1.0)

var _shown := {}  ## what lies there, by where it is


func setup(m: Match, player: Soldier) -> void:
	m.plate_dropped.connect(func(p: Array) -> void:
		var n := FieldModels.thing("armor")
		var lamp := OmniLight3D.new()  # so that it is found in the dark, and among bodies
		lamp.light_color = RIM
		lamp.light_energy = .8
		lamp.omni_range = 1.1
		lamp.position.y = .5
		n.add_child(lamp)
		add_child(n)
		n.scale = Vector3.ONE * 1.3
		n.global_position = p[0]
		n.rotation.y = p[0].x * 7.0
		_shown[p[0]] = n)
	m.plate_taken.connect(func(p: Array, by: Soldier) -> void:
		if _shown.has(p[0]):
			_shown[p[0]].queue_free()
			_shown.erase(p[0])
		if by == player:
			Sfx.play_ui("mag_in", -8))
