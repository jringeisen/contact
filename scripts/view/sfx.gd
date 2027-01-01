extends Node
## Plays sounds from small pools. tools/make_recordings.py cuts most of them out of real
## recordings, and tools/make_audio.py makes the rest.

const WALLED := "Behind walls"

## For each gun: the recorded shot that suits its cartridge, how high to play it, and whose
## recording to use for its magazine and bolt ("" is the AR-15's).
const VOICES := {
	"m4": ["shot_556", 1.0, ""], "m16": ["shot_556", .94, ""], "famas": ["shot_556", 1.09, ""], "m249": ["shot_556", .88, "_ak"],
	"ak47": ["shot_ak", 1.0, "_ak"], "scar": ["shot_308", .97, ""], "svd": ["shot_54r", 1.0, "_ak"],
	"m24": ["shot_308", 1.04, ""], "m82": ["shot_50", 1.0, ""],
	"shotgun": ["shot_12", 1.0, ""], "m1014": ["shot_benelli", 1.0, ""],
	"mp5": ["shot_smg", 1.0, "_smg"], "scorpion": ["shot_smg", 1.13, "_smg"],
	"glock": ["shot_9mm", 1.0, "_pistol"], "glock18": ["shot_9mm", 1.05, "_pistol"], "deagle": ["shot_mag", 1.0, "_pistol"],
	"rpg7": ["launch", 1.0, ""],
}

var water := -INF  ## height of the water in the level, set by it
var ground := Callable()  ## set by a level whose bare ground differs from place to place: what it is there, or ""
var _world: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _next_world := 0
var _next_ui := 0
var _streams := {}
var _takes := {}  ## sound -> the files that are takes of it: step_0, step_1 and so on
var _last := {}  ## sound -> the take played last


func _ready() -> void:
	# Sounds from behind a wall lose their top end. A limiter keeps many at once from crackling.
	AudioServer.add_bus()
	AudioServer.set_bus_name(1, WALLED)
	var dull := AudioEffectLowPassFilter.new()
	dull.cutoff_hz = 1300
	AudioServer.add_bus_effect(1, dull)
	AudioServer.add_bus()
	AudioServer.set_bus_name(2, IslandAir.OUTSIDE)
	AudioServer.add_bus_effect(2, AudioEffectLowPassFilter.new())
	AudioServer.set_bus_effect_enabled(2, 0, true)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for i in 48:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 1.8  # times the project setting of .5
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(p)
		_world.append(p)
	for i in 40:  # enough for the tail of a shot to ring out in a long burst
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ui.append(p)
	# Loaded now, so that no sound is late the first time.
	for file in ResourceLoader.list_directory("res://audio"):
		if file.ends_with(".wav"):
			var file_name := file.get_basename()
			_stream(file_name)
			var cut := file_name.rfind("_")
			if cut > 0 and file_name.substr(cut + 1).is_valid_int():
				_takes.get_or_add(file_name.left(cut), []).append(file_name)
	var wind := AudioStreamPlayer.new()
	var loop: AudioStreamWAV = _stream("ambience").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(loop.get_length() * loop.mix_rate)
	wind.stream = loop
	wind.volume_db = -20
	add_child(wind)
	wind.play()


## The sound of a gun's shot, and how high it is played.
func shot_of(gun: WeaponStats) -> String:
	return "shot_quiet" if gun.heard_from < WeaponStats.HEARD_FROM else VOICES[gun.id][0]


func shot_pitch(gun: WeaponStats) -> float:
	return VOICES[gun.id][1]


## Working a gun: mag_out, mag_in, rack, or close for one that only has to go forward again.
func handling(what: String, gun: WeaponStats) -> String:
	var own: String = what + VOICES[gun.id][2]
	return own if _streams.has(own) else what


## One of the takes of a sound, never the same one twice running. Two shots or steps that
## are exactly alike are what gives a recording away.
func take(sound: String) -> String:
	var all: Array = _takes.get(sound, [])
	if all.is_empty():
		return sound
	var pick := randi() % all.size()
	if all.size() > 1 and all[pick] == _last.get(sound):
		pick = (pick + 1 + randi() % (all.size() - 1)) % all.size()
	_last[sound] = all[pick]
	return all[pick]


func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		_streams[sound] = load("res://audio/%s.wav" % sound)
	return _streams[sound]


## Whether something solid stands between the listener and a place.
func behind_wall(at: Vector3) -> bool:
	var ear := BigScreen.view_of(self).get_camera_3d()
	if ear == null or ear.global_position.distance_to(at) < 1.0:
		return false
	var to := ear.global_position
	var from := at.move_toward(to, .25) + Vector3.UP * .15  # clear of the surface it is on
	return not ear.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Soldier.LAYER_WORLD)).is_empty()


## What the ground here is made of: hard, metal, wood or dirt, or what `earth` says. Or water, if there is some on it.
func underfoot(feet: Vector3, world: World3D) -> String:
	if feet.y < water - .15:
		return "water"
	var hit := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .3, feet + Vector3.DOWN * .5, Soldier.LAYER_WORLD))
	return earth(hit.collider.get_meta("surface", "hard"), hit.position) if hit else "hard"


## Dirt can be more than that where the level knows better: grass, leaves, gravel, mud, sand, shallows, or a road, which is hard.
func earth(kind: String, at: Vector3) -> String:
	if kind != "dirt" or not ground.is_valid():
		return kind
	var known: String = ground.call(at)
	return known if known else kind


func step_on(kind: String) -> String:
	return "step" if kind == "hard" else "step_water" if kind == "shallows" else "step_" + kind


## The player's own gun, in layers: the shot, the action, a thump and the echo, which is as `Level.echo` says.
func own_shot(gun: WeaponStats, back: Array) -> void:
	var t := Tuning.feedback()
	var quiet := gun.heard_from < WeaponStats.HEARD_FROM
	var heavy := gun.recoil_up > 1.5
	var small := gun.id in ["glock", "mp5", "scorpion", "glock18"]
	play_ui(shot_of(gun), t.shot_db, shot_pitch(gun))
	if gun.rocket:  # nothing in it moves
		play_ui("thump", t.thump_db + 4, .7)
		play_ui(back[0], t.echo_db + 4 + back[1], .8 * back[2])
		return
	play_ui("action_heavy" if heavy else "action", t.action_db + (4 if quiet else 0), 1.15 if small else 1.0)
	if quiet:
		return
	play_ui("thump", t.thump_db + (4 if heavy else (-5 if small else 0)), .8 if heavy else (1.25 if small else 1.0))
	play_ui(back[0], t.echo_db + (4 if heavy else 0) + back[1], (.85 if heavy else 1.0) * back[2])


func play_at(sound: String, at: Vector3, db := 0.0, reach := 60.0, pitch := 1.0) -> void:
	var p := _world[_next_world]
	_next_world = (_next_world + 1) % _world.size()
	p.stream = _stream(take(sound))
	p.global_position = at
	var walled := behind_wall(at)
	p.bus = WALLED if walled else "Master"
	p.volume_db = db + (Tuning.feedback().wall_db if walled else 0.0)
	p.unit_size = reach / 5.0
	p.max_distance = reach * 2.5
	p.pitch_scale = pitch * randf_range(.94, 1.06)
	p.play()


func play_ui(sound: String, db := 0.0, pitch := 1.0) -> void:
	var p := _ui[_next_ui]
	_next_ui = (_next_ui + 1) % _ui.size()
	p.stream = _stream(take(sound))
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(.96, 1.04)
	p.play()
