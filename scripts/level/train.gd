class_name Train
extends Node3D
## A freight train that runs through a level about once a minute, along z at `x`. Where it is
## follows from the match tick alone, so it is in the same place on every computer and for a shot
## seen a moment ago. It stops shots and people, and `Match` kills whoever `hits` says it met.
##
## Its solid part is moved by `place`, on ticks and sometimes back to where a player elsewhere saw it.
## What is drawn follows `shown`, smoothly in between.

const PERIOD := 3600  ## ticks; one train in each
const EARLIEST := 600  ## ticks into its period at which a train comes in, and up to `SPREAD` later
const SPREAD := 900
const SPEED := 16.0  ## metres a second
const WARNING := 6.0  ## seconds of bells before it comes in
const REACH := 1.62  ## nearer to its middle than this is under it; beside it one stands at 1.8 m
const COUPLED := .8  ## metres between cars
const OUT_OF_SIGHT := 32.0  ## metres past the edge at which a car is gone from the tunnel
const FAR := Vector3(0, -500, 0)
const CARS := [["engine", "orange"], ["box", "ox"], ["tanker", "pale"], ["container", "blue"], ["coal", "grey"], ["box", "green"], ["container", "red"], ["box", "ox"]]

var x := 0.0
var edge := 36.0  ## where it comes in and goes out, in z
var salt := 0  ## of the match, so that the times differ from round to round
var shown := 0.0  ## the tick everyone is shown at
var long := 0.0

var _level: Level
var _body := StaticBody3D.new()
var _cars: Array[Node3D] = []
var _middles := PackedFloat32Array()  ## of the cars, behind the front
var _at := INF  ## the tick the solid part is at
var _away := false
var _lamps: Array[Light3D] = []  ## at the crossings, lit in turn
var _bulbs: Array[MeshInstance3D] = []
var _bells: Array[AudioStreamPlayer3D] = []
var _engine: AudioStreamPlayer3D
var _wheels: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _held := false
var _quiet := true  ## behind the menu
var _blown := -1  ## the train that has sounded its horn
var _headlight := SpotLight3D.new()


func _init(level: Level, p_x := 0.0) -> void:
	_level = level
	x = p_x
	edge = level.half.y
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Builds the cars. `crossings` are where a warning light with a bell stands, each [place, bell].
func build(crossings: Array) -> void:
	var paints := {"orange": Color(.66, .32, .12), "ox": Color(.40, .17, .13), "pale": Color(.55, .56, .54), "blue": Level.BLUE,
		"grey": Color(.30, .31, .32), "green": Level.GREEN, "red": Level.RED}
	_body.collision_layer = Soldier.LAYER_WORLD
	_body.collision_mask = 0
	_body.set_meta("surface", "air")  # sparks, and no mark left hanging where it was
	for c: Array in CARS:
		var size: float = Wagons.ENGINE_LONG if c[0] == "engine" else Wagons.LONG
		var middle := long + size / 2
		var car := Node3D.new()
		add_child(car)
		var b := LevelBuilder.new(car)
		b.scanned = _level.scanned
		for part: Array in Wagons.build(c[0], _level, b, Transform3D.IDENTITY, Materials.get_material("paint", paints[c[1]], 2.4)):
			var s := CollisionShape3D.new()
			s.shape = part[0]
			s.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, middle)) * part[1]
			_body.add_child(s)
		b.finish()
		_cars.append(car)
		_middles.append(middle)
		long += size + COUPLED
	long -= COUPLED
	_body.position = FAR
	add_child(_body)
	_dress()
	for c: Array in crossings:
		_crossing(c[0], c[1])
	_show(-1000.0)
	place(0.0)


func _dress() -> void:
	var engine := _cars[0]
	var front := -Wagons.ENGINE_LONG / 2
	for at: Vector3 in [Vector3(-.3, 3.05, front + 1.9), Vector3(.3, 3.05, front + 1.9), Vector3(-.95, 1.3, front - .02), Vector3(.95, 1.3, front - .02)]:
		_glow(engine, at, Vector3(.24, .24, .08), Color(1, .95, .8), 9.0)
	_glow(_cars[-1], Vector3(.9, 1.5, Wagons.LONG / 2 + .1), Vector3(.18, .22, .08), Color(1, .08, .04), 6.0)
	_headlight.position = Vector3(0, 2.6, front - .3)
	_headlight.spot_range = 48
	_headlight.spot_angle = 21
	_headlight.spot_attenuation = .7
	_headlight.light_energy = 14
	_headlight.light_color = Color(1, .93, .78)
	_headlight.shadow_enabled = true
	_headlight.shadow_blur = .6
	_headlight.rotation.x = -.055
	engine.add_child(_headlight)
	_engine = _voice(engine, "train_engine", 5.0, 60.0, true)
	_horn = _voice(engine, "train_horn", 5.0, 90.0, false)
	_wheels = _voice(self, "train_wheels", 4.0, 50.0, true)


func _glow(to: Node3D, at: Vector3, size: Vector3, color: Color, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = Materials.glow(color, energy)
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)
	return mi


func _voice(to: Node3D, sound: String, db: float, reach: float, loops: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStreamWAV = load("res://audio/%s.wav" % sound)
	if loops:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.volume_db = db
	p.unit_size = reach / 5
	p.max_distance = reach * 5
	to.add_child(p)
	return p


## A post with two red lamps that flash in turn.
func _crossing(at: Vector3, bell: bool) -> void:
	for s: float in [-.32, .32]:
		var bulb := _glow(self, at + Vector3(0, 2.55, s), Vector3(.34, .3, .3), Color(1, .07, .03), 7.0)
		_bulbs.append(bulb)
	var lamp := OmniLight3D.new()
	lamp.position = at + Vector3(0, 2.6, 0)
	lamp.light_color = Color(1, .10, .05)
	lamp.light_energy = 1.3
	lamp.omni_range = 9
	add_child(lamp)
	_lamps.append(lamp)
	if bell:
		var p := _voice(self, "train_bell", -4.0, 32.0, true)
		p.position = at + Vector3.UP * 3.0
		_bells.append(p)


# --- When and where -----------------------------------------------------------

func _which(tick: float) -> int:
	return maxi(0, floori(tick / PERIOD))


## The tick at which a train's front comes in.
func starts(n: int) -> int:
	return n * PERIOD + EARLIEST + posmod(hash([salt, n]), SPREAD)


## The way a train goes along z: 1 or -1.
func way(n: int) -> int:
	return 1 if posmod(hash([n, salt, 7]), 2) else -1


## The way the train of a tick goes.
func way_at(tick: float) -> Vector3:
	return Vector3.BACK * way(_which(tick))


## Metres that the front has come from the edge, at a tick; less than 0 before it comes in.
func _come(tick: float) -> float:
	return (tick - starts(_which(tick))) / 60.0 * SPEED


## Where the front is, in z.
func front(tick: float) -> float:
	return way(_which(tick)) * (_come(tick) - edge)


## Whether any of it is between the edges, or in the tunnels near them.
func about(tick: float) -> bool:
	var come := _come(tick)
	return come > -OUT_OF_SIGHT and come < edge * 2 + long + OUT_OF_SIGHT


## Whether the bells ring: from a little before it comes in until it has left.
func warns(tick: float) -> bool:
	var come := _come(tick)
	return come > -WARNING * SPEED and come < edge * 2 + long


## Seconds until it is at `z`: 0 while it passes there, INF once it has.
func due(z: float, tick: float) -> float:
	var left := z * way(_which(tick)) + edge - _come(tick)  # metres from the front to there
	return INF if left < -long - .5 else maxf(0.0, left / SPEED)


## Whether someone with their feet there is under it, in front of it or on top.
func hits(feet: Vector3, tick: float) -> bool:
	if absf(feet.x - x) > REACH or feet.y > Wagons.TOP + .3:
		return false
	var ahead := feet.z * way(_which(tick)) + edge - _come(tick)
	return ahead < .45 and ahead > -long - .3


## Whether a place on the ground is where it runs, or too close to stay.
func on_track(at: Vector3, margin := 2.6) -> bool:
	return absf(at.x - x) < margin and at.y < Wagons.TOP + .3


func pose(tick: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI if way(_which(tick)) > 0 else 0.0), Vector3(x, 0, front(tick)))


## Moves the solid part to where it is at a tick. It goes straight to the physics server, as the
## node's own way there would only take effect after the tick.
func place(tick: float) -> void:
	if tick == _at:
		return
	_at = tick
	var away := not about(tick)
	if away and _away:
		return
	_away = away
	PhysicsServer3D.body_set_state(_body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, FAR) if away else pose(tick))


# --- What is seen and heard ----------------------------------------------------

## Now it is this tick, for the match and for the eye.
func be(tick: float, p_salt: int) -> void:
	if salt != p_salt or _quiet:
		salt = p_salt
		_quiet = false
		_blown = -1
		_at = INF
	shown = tick
	place(tick)


func _process(_delta: float) -> void:
	if not (_quiet or _held):
		_show(shown - 1.0 + Engine.get_physics_interpolation_fraction())


## Behind the menu, `time` seconds after that opened: seen but not heard.
func pass_by(time: float) -> void:
	_quiet = true
	_show(EARLIEST + 300 + time * 60.0)


func _show(tick: float) -> void:
	var here := about(tick)
	var where := pose(tick)
	for i in _cars.size():
		var at := where * Transform3D(Basis.IDENTITY, Vector3(0, 0, _middles[i]))
		_cars[i].visible = here and absf(at.origin.z) < edge + OUT_OF_SIGHT
		if _cars[i].visible:
			_cars[i].transform = at
	var ringing := warns(tick)
	for i in _bulbs.size():
		_bulbs[i].visible = ringing and (floori(tick / 28.0) + i) % 2 == 0
	for lamp in _lamps:
		lamp.visible = ringing
	for p in _bells:
		_run(p, ringing and not _quiet)
	_run(_engine, here and not _quiet)
	_run(_wheels, here and not _quiet)
	if not here or _quiet:
		return
	var come := _come(tick)
	if come > -SPEED * 1.4 and come < edge and _blown != _which(tick):
		_blown = _which(tick)
		if _horn.is_inside_tree():
			_horn.play()
	# The wheels are heard from the nearest of them.
	var ear := get_viewport().get_camera_3d() if is_inside_tree() else null
	if ear:
		var ahead := front(tick)
		var tail := ahead - way(_which(tick)) * long
		_wheels.position = Vector3(x, .6, clampf(ear.global_position.z, minf(ahead, tail), maxf(ahead, tail)))


func _run(p: AudioStreamPlayer3D, on: bool) -> void:
	if p.playing != on and p.is_inside_tree():
		if on:
			p.play()
		else:
			p.stop()




## All of it in view at one place, behind the cover at the start of a round, so that nothing has
## to be prepared when it first comes.
func rehearse(at: Vector3) -> void:
	_held = true
	for car in _cars:
		car.transform = Transform3D(Basis.IDENTITY, at)
		car.show()
	for n: Node3D in _bulbs + _lamps:
		n.show()


func rehearsed() -> void:
	_held = false
