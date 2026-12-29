class_name PlatesView
extends Node3D
## The armor plates and packs of Supply that fallen enemies leave for a player (see Match.plates).

const RIM := Color(.35, .65, 1.0)
const GOLD := Color(1.0, .75, .3)

var _shown := {}  ## what lies there, by where it is


func setup(m: Match, player: Soldier) -> void:
	m.plate_dropped.connect(func(p: Array) -> void:
		var n := FieldModels.thing("ammo" if p[3] else "armor")
		var lamp := OmniLight3D.new()  # so that it is found in the dark, and among bodies
		lamp.light_color = GOLD if p[3] else RIM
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
