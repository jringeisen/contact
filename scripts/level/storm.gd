class_name Storm
extends Node3D
## The weather at sea: rain, waves, the ship's roll, lightning and thunder.
##
## When lightning strikes follows from the round's `salt` and its ticks alone. Everyone has both,
## so it strikes at the same moment for all who play together, with nothing to send, and the
## host's bots see by it too (Level.sight, Level.hush).

const DUSK := 1.0  ## brightness of the sun when there is no lightning
const BRIGHT := 9.0  ## and what a strike adds
const FIRST := [6.0, 11.0]  ## seconds until the first strike, least and most
const APART := [12.0, 24.0]  ## between strikes
const SECOND := .42  ## the second flash of a strike comes this much later: never more than three in a second
const ROLL := 1.7  ## degrees the horizon tilts either way
const CELL := .25  ## metres, of the map of what is overhead

## One stroke. `far` goes from 0, right overhead, to 1.
class Strike:
	var tick := 0.0
	var far := 0.0
	var heard := 0.0  ## the tick at which its thunder arrives

var held := -1.0  ## for pictures: lightning that stays this bright
var dim := 42.0  ## metres at which bots make people out between strikes

var _level: Level
var _match: Match
var _salt := 1
var _strikes: Array[Strike] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _shown := -1.0
var _last := 0.0  ## the tick of the last frame
var _roofs := PackedFloat32Array()  ## height of the highest thing at each place
var _across := Vector2i.ZERO
var _wait := 3
var _drawn: Array[ShaderMaterial] = []  ## rain and splashes
var _water := ShaderMaterial.new()
var _sea := MeshInstance3D.new()
var _rain := AudioStreamPlayer.new()
var _engines := AudioStreamPlayer3D.new()
var _shelter := 0.0


func setup(level: Level) -> void:
	_level = level
	_across = Vector2i((level.half * 2 / CELL).round())


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("lightning", 0.0)  # the next level has no storm


func begin(m: Match) -> void:
	_match = m
	_salt = m.salt
	_strikes.clear()
	_last = 0.0


# --- When it strikes ------------------------------------------------------------------

## The strike that has begun last at a tick, or null.
func strike_at(tick: float) -> Strike:
	while _strikes.is_empty() or _strikes[-1].tick <= tick:
		_rng.seed = hash([_salt, _strikes.size()])
		var s := Strike.new()
		var pause: Array = FIRST if _strikes.is_empty() else APART
		s.tick = (0.0 if _strikes.is_empty() else _strikes[-1].tick) + roundf(_rng.randf_range(pause[0], pause[1]) * 60)
		s.far = _rng.randf()
		s.heard = s.tick + roundf(lerpf(.25, 2.4, s.far) * 60)
		_strikes.append(s)
	for i in range(_strikes.size() - 1, -1, -1):
		if _strikes[i].tick <= tick:
			return _strikes[i]
	return null


## How bright the lightning is, 0 to 1.
func flash(tick: float) -> float:
	var s := strike_at(tick)
	if s == null:
		return 0.0
	var t := (tick - s.tick) / 60.0
	var second := t - SECOND
	return maxf(minf(1.0, t / .03) * exp(-t / .16) * .8, minf(1.0, second / .03) * exp(-second / .34) if second > 0.0 else 0.0)


## How much the thunder drowns, 0 to 1.
func thunder(tick: float) -> float:
	var s := strike_at(tick)
	if s == null:
		return 0.0
	var t := (tick - s.heard) / 60.0
	return smoothstep(0.0, .15, t) * (1.0 - smoothstep(2.2, 4.2, t)) * lerpf(1.0, .7, s.far)


# --- What is seen and heard -------------------------------------------------------------

func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 180
	plane.subdivide_depth = 180
	_water.shader = preload("res://scripts/view/sea.gdshader")
	plane.material = _water
	_sea.mesh = plane
	_sea.position.y = -9.5
	add_child(_sea)
	var drops := _scatter(3200, preload("res://scripts/view/rain.gdshader"))
	var splashes := _scatter(700, preload("res://scripts/view/splash.gdshader"))
	for n: MeshInstance3D in [_sea, drops, splashes]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_to_group("overlay")
	_rain.stream = _loop("rain")
	_rain.volume_db = -80
	add_child(_rain)
	_engines.stream = _loop("engines")
	_engines.position = Vector3(0, _level.low + 1.5, 0)
	_engines.unit_size = 5.0
	_engines.max_distance = 30.0
	_engines.volume_db = -9
	add_child(_engines)


func _loop(sound: String) -> AudioStream:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % sound).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s


## Many small squares, each with a place of its own; the shader moves them round the camera.
func _scatter(count: int, shader: Shader) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in count:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(c)
			st.add_vertex(p)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 150, 400))
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("half", _level.half)
	node.material_override = m
	node.visible = false  # until it is known what is overhead
	_drawn.append(m)
	add_child(node)
	return node


func _physics_process(_delta: float) -> void:
	_wait -= 1
	if _wait == 0:
		_look_up()
		set_physics_process(false)


## Measures from above how high the highest thing is everywhere, so that it stays dry under roofs.
func _look_up() -> void:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Soldier.LAYER_WORLD
	_roofs.resize(_across.x * _across.y)
	for j in _across.y:
		for i in _across.x:
			var x := (i + .5) * CELL - _level.half.x
			var z := (j + .5) * CELL - _level.half.y
			ray.from = Vector3(x, _level.lid, z)
			ray.to = Vector3(x, _level.low - 1.0, z)
			var hit := space.intersect_ray(ray)
			_roofs[j * _across.x + i] = hit.position.y if hit else _level.low
	var map := ImageTexture.create_from_image(Image.create_from_data(_across.x, _across.y, false, Image.FORMAT_RF, _roofs.to_byte_array()))
	for m in _drawn:
		m.set_shader_parameter("roofs", map)
	for n in get_children():
		if n is MeshInstance3D:
			n.visible = true


## Whether something is over a place.
func covered(at: Vector3) -> bool:
	if _roofs.is_empty():
		return false
	var i := clampi(int((at.x + _level.half.x) / CELL), 0, _across.x - 1)
	var j := clampi(int((at.z + _level.half.y) / CELL), 0, _across.y - 1)
	return _roofs[j * _across.x + i] > at.y


func _process(delta: float) -> void:
	_time += delta
	var on := is_instance_valid(_match)
	var tick: float = _match.now() if on else _time * 60.0
	if not on and _salt != 1:  # the round is over; go on by our own clock
		_salt = 1
		_strikes.clear()
	var bright := flash(tick) if held < 0.0 else held
	if absf(bright - _shown) > .002:
		_shown = bright
		_level.sun.light_energy = DUSK + BRIGHT * bright
		_level.environment.background_energy_multiplier = 1.0 + 2.2 * bright
		_level.environment.fog_light_energy = 1.0 + 1.3 * bright
		RenderingServer.global_shader_parameter_set("lightning", bright)
		_water.set_shader_parameter("flash", bright)
		for m in _drawn:
			m.set_shader_parameter("flash", bright)
	# The deck stays level, as everything on it does; the sea and the sky tilt instead.
	var roll := deg_to_rad(ROLL) * (sin(_time * .57) + .35 * sin(_time * .83 + 1.0))
	var pitch := deg_to_rad(ROLL * .35) * sin(_time * .41)
	_sea.basis = Basis.from_euler(Vector3(roll, 0, pitch))
	_sea.position.y = -9.5 + sin(_time * .49) * .7
	_level.environment.sky_rotation = Vector3(roll, 0, pitch)
	_sound(on, tick, delta)
	_last = tick


func _sound(on: bool, tick: float, delta: float) -> void:
	if _rain.playing != on:
		if on:
			_rain.play()
			_engines.play()
		else:
			_rain.stop()
			_engines.stop()
	if not on:
		return
	var ear := get_viewport().get_camera_3d()
	var under := 1.0 if ear and covered(ear.global_position) else 0.0
	_shelter = move_toward(_shelter, under, delta * 3.0)
	_rain.bus = Sfx.WALLED if _shelter > .6 else "Master"
	_rain.volume_db = lerpf(-15.0, -17.0 if ear and ear.global_position.y > 0.0 else -24.0, _shelter)
	var s := strike_at(tick)
	if s and _last < s.heard and tick >= s.heard and tick - s.heard < 30.0:
		Sfx.play_ui("thunder", lerpf(-1.0, -7.0, s.far) - 5.0 * _shelter, lerpf(1.05, .85, s.far))
