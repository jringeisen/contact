class_name DevicesView
extends Node3D
## Shows what the specialties leave about (see Devices): decoys that flash and bang, and mines.
## Also the sounds of marking an enemy and of a mine being laid.

const LAMP := Color(1.0, .25, .15)

var _shown := {}  ## Decoy or Mine -> its model
var _effects: Effects
var _player: Soldier


func setup(m: Match, player: Soldier, effects: Effects) -> void:
	_effects = effects
	_player = player
	var d := m.devices
	d.spotted.connect(func(_victim: Soldier, by: Soldier) -> void:
		if by == player:
			Sfx.play_ui("radar", -10, 1.4))
	d.decoy_began.connect(func(one: Devices.Decoy) -> void:
		var n := GrenadeModel.new()
		n.kind = "decoy"
		n.has_lever = false
		_put(one, n, one.at)
		n.rotation = Vector3(PI / 2, one.at.x * 7.0, 0)  # on its side
		var muzzle := Node3D.new()
		muzzle.name = "Muzzle"
		muzzle.rotation.x = PI / 2
		muzzle.position.y = .05
		n.add_child(muzzle))
	d.decoy_shot.connect(func(one: Devices.Decoy) -> void:
		var gun := one.by.guns[0]  # loud, also when their own is suppressed
		Sfx.play_at(Sfx.VOICES[gun.id][0], one.at, -6, 45, Sfx.shot_pitch(gun))
		if _shown.has(one):
			_effects.muzzle_flash(_shown[one].get_node("Muzzle"), false, .4, .5))
	d.decoy_ended.connect(_take)
	d.mine_laid.connect(func(one: Devices.Mine) -> void:
		var n := _mine()
		_put(one, n, one.at)
		n.quaternion = Quaternion(Vector3.UP, one.normal)
		if one.by == player:
			Sfx.play_ui("mag_in", -6))
	d.mine_gone.connect(_take)


func _put(one: RefCounted, n: Node3D, at: Vector3) -> void:
	add_child(n)
	Materials.light(n)
	n.global_position = at
	_shown[one] = n


func _take(one: RefCounted) -> void:
	if _shown.has(one):
		_shown[one].queue_free()
		_shown.erase(one)


## A flat can with a pressure plate and a small lamp.
func _mine() -> Node3D:
	var n := Node3D.new()
	var paint := Materials.get_material("paint", Color(.20, .23, .13), .3, 0, false)
	var dark := Materials.get_material("metal", Color(.16, .17, .16), .2, .5, false)
	var up := Vector3(-PI / 2, 0, 0)
	Parts.add(n, Parts.turned([[0, .10], [.004, .125], [.045, .125], [.055, .112]], 32), paint, Vector3.ZERO, up)
	Parts.add(n, Parts.turned([[.054, .070], [.068, .066], [.070, .055]], 28), dark, Vector3.ZERO, up)
	Parts.add(n, Parts.ball(.008), Materials.glow(LAMP, 3.0), Vector3(.09, .056, 0), Vector3.ZERO, false)
	return n
