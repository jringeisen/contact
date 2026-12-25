extends Node
## Plays sounds from small pools. Sounds are made by tools/make_audio.py.

var _world: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _next_world := 0
var _next_ui := 0
var _streams := {}


func _ready() -> void:
	for i in 32:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(p)
		_world.append(p)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ui.append(p)
	var wind := AudioStreamPlayer.new()
	var loop: AudioStreamWAV = _stream("ambience").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(loop.get_length() * loop.mix_rate)
	wind.stream = loop
	wind.volume_db = -20
	add_child(wind)
	wind.play()


## The sound of a gun, and how high it is played.
func shot_of(gun: WeaponStats) -> String:
	if gun.heard_from < WeaponStats.HEARD_FROM:
		return "shot_quiet"
	return {"m82": "shot_heavy", "deagle": "shot_heavy", "shotgun": "shot_shotgun", "glock": "shot_pistol", "mp5": "shot_pistol"}.get(gun.id, "shot_%d" % (randi() % 3))


func shot_pitch(gun: WeaponStats) -> float:
	return {"ak47": .86, "m16": 1.08, "m82": .85, "deagle": 1.35, "mp5": .88}.get(gun.id, 1.0)


func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		_streams[sound] = load("res://audio/%s.wav" % sound)
	return _streams[sound]


func play_at(sound: String, at: Vector3, db := 0.0, reach := 60.0, pitch := 1.0) -> void:
	var p := _world[_next_world]
	_next_world = (_next_world + 1) % _world.size()
	p.stream = _stream(sound)
	p.global_position = at
	p.volume_db = db
	p.unit_size = reach / 5.0
	p.max_distance = reach * 2.5
	p.pitch_scale = pitch * randf_range(.94, 1.06)
	p.play()


func play_ui(sound: String, db := 0.0, pitch := 1.0) -> void:
	var p := _ui[_next_ui]
	_next_ui = (_next_ui + 1) % _ui.size()
	p.stream = _stream(sound)
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(.96, 1.04)
	p.play()
