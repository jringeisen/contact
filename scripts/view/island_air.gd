class_name IslandAir
extends Node3D
## What the air sounds like on Gannet Island: surf from the side of the sea, wind over open ground, wind in the
## trees, and birds now and then (see README, "The sounds of Gannet Island"). Under a roof it is all muffled.

const OUTSIDE := "Outside"  ## the bus it is all played on
const LOOPS := {"open": -20.0, "woods": -14.0, "surf": -12.0, "breakers": -14.0}  ## and how loud each gets at most
const DEAF := -70.0
const OPEN_HZ := 18000.0
const ROOFED_HZ := 700.0
const SCARED := 14.0  ## seconds that birds keep quiet after a blast near by
## [sound, how loud, how far it carries, seconds between two]. Eagles and birds from an aviary stand in for gulls
## and small birds, until better recordings can be had.
const GULLS := ["gull_stand_in", -13.0, 60.0, Vector2(5, 16)]
const RAVENS := ["raven", -12.0, 45.0, Vector2(25, 60)]
const SMALL := ["bird_stand_in", -17.0, 22.0, Vector2(4, 13)]

var land: IslandGround
var woods: IslandWoods
var growth: Growth
var roofed := 0.0  ## 0 under the sky, 1 deep inside
var _loops := {}
var _birds: Array[AudioStreamPlayer3D] = []
var _wait := [3.0, 20.0, 5.0]
var _look := 0.0
var _under := 0.0  ## what `roofed` is on its way to
var _rng := RandomNumberGenerator.new()  ## only for what is heard, so it may differ from one computer to the next


func _init(level: GannetIsland, p_woods: IslandWoods) -> void:
	name = "Air"
	land = level.land
	growth = level.growth
	woods = p_woods


func _ready() -> void:
	for key: String in LOOPS:
		var p: Node
		if key in ["surf", "breakers"]:
			p = AudioStreamPlayer3D.new()  # heard from where the sea is, and by `_mix` as loud as it is far
			p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			p.panning_strength = 1.1
		else:
			p = AudioStreamPlayer.new()
		var loop: AudioStreamWAV = load("res://audio/air_%s.wav" % key).duplicate()
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		p.stream = loop
		p.bus = OUTSIDE
		p.volume_db = DEAF
		add_child(p)
		p.play(_rng.randf() * loop.get_length())
		_loops[key] = p
	for i in 4:
		var p := AudioStreamPlayer3D.new()
		p.bus = OUTSIDE
		p.panning_strength = 1.6
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(p)
		_birds.append(p)


## Birds fall silent after a blast.
func scare(at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(at) < 120.0:
		for i in _wait.size():
			_wait[i] = maxf(_wait[i], SCARED + _rng.randf() * 8.0)


## How loud each part is at a place, 0 to 1.
func mix(at: Vector3) -> Dictionary:
	var p := Vector2(at.x, at.z)
	var high := maxf(0.0, at.y - land.height(p))
	var low := 1.0 - smoothstep(12.0, 50.0, high)  # what stands or breaks on the ground is lost from the air
	var trees := woods.around(p)
	var blows := growth.gust(p)
	var inland := land.shore(p)
	return {
		"open": blows * lerpf(1.0, .45, trees) * lerpf(.75, 1.5, smoothstep(10.0, 60.0, high)),
		"woods": trees * blows * low,
		"surf": (1.0 - smoothstep(-10.0, 230.0, inland)) * lerpf(.4, 1.0, low),
		"breakers": pow(1.0 - smoothstep(0.0, 55.0, absf(inland)), 1.5) * low,
	}


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	_look -= delta
	if _look <= 0.0:
		_look = .2
		_under = _shut_in(cam)
	roofed = lerpf(roofed, _under, 1.0 - exp(-delta * 5.0))
	var bus := AudioServer.get_bus_index(OUTSIDE)
	(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = OPEN_HZ * pow(ROOFED_HZ / OPEN_HZ, roofed)
	AudioServer.set_bus_volume_db(bus, -7.0 * roofed)
	var now := mix(at)
	for key: String in LOOPS:
		var goal: float = LOOPS[key] + linear_to_db(maxf(now[key], .0005))
		_loops[key].volume_db = lerpf(_loops[key].volume_db, goal, 1.0 - exp(-delta * 2.5))
	var p := Vector2(at.x, at.z)
	var out := Vector2(land.shore(p + Vector2(6, 0)) - land.shore(p - Vector2(6, 0)), land.shore(p + Vector2(0, 6)) - land.shore(p - Vector2(0, 6)))
	if out.length() > .01:
		var sea := -out.normalized() * 20.0
		for key: String in ["surf", "breakers"]:
			_loops[key].global_position = at + Vector3(sea.x, 0, sea.y)
	_call(delta, at, now)


## How far a place is shut in: rays up and to the sides that meet something close by.
func _shut_in(cam: Camera3D) -> float:
	var space := cam.get_world_3d().direct_space_state
	var from := cam.global_position
	var met := 0.0
	for way: Vector3 in [Vector3(0, 7, 0), Vector3(2.5, 6, 0), Vector3(-2.5, 6, 0), Vector3(0, 6, 2.5), Vector3(0, 6, -2.5)]:
		met += float(not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, Soldier.LAYER_WORLD)).is_empty())
	return smoothstep(.35, 1.0, met / 5.0)


func _call(delta: float, at: Vector3, now: Dictionary) -> void:
	for i in 3:
		var about: Array = [GULLS, RAVENS, SMALL][i]
		_wait[i] -= delta
		if _wait[i] > 0.0:
			continue
		_wait[i] = _rng.randf_range(about[3].x, about[3].y)
		var here := [now.surf * 1.3, .7, now.woods * 1.6][i] as float  # how likely one is here at all
		if _rng.randf() > here:
			continue
		var bird: AudioStreamPlayer3D = null
		for p in _birds:
			if not p.playing:
				bird = p
		if bird == null:
			return
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var from := at + Vector3(way.x, 0, way.y) * _rng.randf_range(8, 22) + Vector3.UP * _rng.randf_range(3, 7)
		if i < 2:
			from = at + Vector3(way.x, 0, way.y) * _rng.randf_range(25, 70) + Vector3.UP * _rng.randf_range(12, 30)
		bird.stream = load("res://audio/%s.wav" % Sfx.take(about[0]))
		bird.global_position = from
		bird.volume_db = about[1]
		bird.unit_size = about[2] / 5.0
		bird.max_distance = about[2] * 3.0
		bird.pitch_scale = _rng.randf_range(.93, 1.08)
		bird.play()
