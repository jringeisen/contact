class_name DevicesView
extends Node3D
## Shows what the specialties leave about (see Devices): decoys that flash and bang, and mines.
## Also the sounds of marking an enemy and of a mine being laid.

const LAMP := Color(1.0, .25, .15)

const BEEP := 2.5  ## seconds between two flashes of a beacon

var _shown := {}  ## Decoy, Mine or Beacon -> its model
var _beep := 0.0
var _was_on := false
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
	d.beacon_set.connect(func(one: Devices.Beacon) -> void:
		var n := _beacon()
		_put(one, n, one.at)
		n.quaternion = Quaternion(Vector3.UP, one.normal)
		Sfx.play_at("radar", one.at, -8, 25))
	d.beacon_gone.connect(func(one: Devices.Beacon, broken: bool) -> void:
		if broken:
			_effects.impact(one.at + Vector3.UP * .3, Vector3.UP, "metal", true)
			Sfx.play_at("impact_metal", one.at, 0, 30)
		_take(one))


func _put(one: RefCounted, n: Node3D, at: Vector3) -> void:
	add_child(n)
	Materials.light(n)
	n.global_position = at
	_shown[one] = n


func _take(one: RefCounted) -> void:
	if _shown.has(one):
		_shown[one].queue_free()
		_shown.erase(one)


func _process(delta: float) -> void:
	_beep += delta
	var on := fmod(_beep, BEEP) < .12
	for one: RefCounted in _shown:
		if one is Devices.Beacon:
			_shown[one].get_node("Lamp").visible = on
			if on and not _was_on:
				Sfx.play_at("radar", one.at, -16, 14, 1.6)
	_was_on = on


## A box on the ground with a mast and a lamp that flashes.
func _beacon() -> Node3D:
	var n := Node3D.new()
	var paint := Materials.get_material("paint", Color(.20, .23, .13), .3, 0, false)
	var dark := Materials.get_material("metal", Color(.16, .17, .16), .2, .5, false)
	Parts.add(n, Parts.block(Vector3(.26, .16, .20), .012), paint, Vector3(0, .09, 0))
	Parts.add(n, Parts.block(Vector3(.20, .012, .14), .004), dark, Vector3(0, .176, 0))
	Parts.add(n, Parts.block(Vector3(.014, .52, .014), .004), dark, Vector3(.09, .42, .06))
	Parts.add(n, Parts.block(Vector3(.16, .010, .010), .003), dark, Vector3(.09, .60, .06))
	Parts.add(n, Parts.block(Vector3(.10, .010, .010), .003), dark, Vector3(.09, .54, .06))
	var lamp := Node3D.new()
	lamp.name = "Lamp"
	n.add_child(lamp)
	Parts.add(lamp, Parts.ball(.018), Materials.glow(LAMP, 4.0), Vector3(.09, .69, .06), Vector3.ZERO, false)
	return n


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
