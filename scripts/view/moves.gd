class_name Moves
extends RefCounted
## How real people walked, ran, stood and shouldered a gun, from data/moves.json (made by
## tools/make_moves.py, which says what the numbers are). An object of this class mixes the
## strides for one soldier; the static functions read the rest.

const STEPS := 32
const LEG := SoldierBody.THIGH + SoldierBody.SHIN
const FLOOR := SoldierBody.ANKLE.y
const FORWARD := ["walk", "jog", "run", "sprint"]  ## each list from slow to fast
const BACK := ["back", "back_fast", "back_run"]
const SLOW_ENOUGH := [1.0, 2.2]  ## between these speeds a sidestep turns into a run with the hips turned
const HIPS := .60  ## how much of the way to the side the hips turn, when running
const TOES := .35  ## how much of the rest of it the feet turn

static var _strides := {}  ## name -> Stride
static var _data := {}

# What was mixed last, in the body's own frame and in metres.
var pelvis := Vector3.ZERO  ## its place, up from the ankles of someone standing
var height := 0.0  ## and how high it is on average
var pelvis_turn := Vector3.ZERO
var chest_turn := Vector3.ZERO
var hips := 0.0  ## how far the lower body is turned to the left
var lean := 0.0  ## forward, along the hips
var ankles := [Vector3.ZERO, Vector3.ZERO]
var foot_turns := [Vector3.ZERO, Vector3.ZERO]  ## toe up, toe to the left, knee to the left
var phase := 0.0  ## 0 to 1: at 0 the left foot is furthest along, and about to land

var _backing := false
var _raw := [Vector3.ZERO, Vector3.ZERO]  ## the feet before what follows was added
var _behind := [Vector3.ZERO, Vector3.ZERO]  ## what is left of a sudden change, made up for bit by bit
var _back := 0.0  ## 1 while the legs run backwards


class Stride:
	var way: float
	var stride: float
	var pace: float
	var lean: float
	var height := 0.0
	var rest: Array[Vector3] = []
	var body: Array[PackedVector3Array] = []  ## pelvis place, pelvis turn, chest turn
	var feet: Array[PackedVector3Array] = []  ## left and right place, left and right turn


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/moves.json"))
		for name: String in _data.strides:
			var d: Dictionary = _data.strides[name]
			var s := Stride.new()
			s.way = deg_to_rad(d.way)
			s.stride = d.stride * LEG
			s.pace = d.pace * LEG
			s.lean = d.lean
			for r: Array in d.rest:
				s.rest.append(vector(r) * LEG)
			for k in 3:
				s.body.append(_column(d.body, k, LEG if k == 0 else 1.0))
			for at in s.body[0]:
				s.height += at.y / STEPS
			for k in 4:
				s.feet.append(_column(d.feet, k, LEG if k < 2 else 1.0))
			_strides[name] = s
		_data.stand.body = [_column(_data.stand.body, 0, LEG), _column(_data.stand.body, 1, 1.0), _column(_data.stand.body, 2, 1.0)]
		for way: String in ["down", "up"]:
			_data.belt[way] = _data.belt[way].map(func(row: Array) -> PackedVector3Array: return PackedVector3Array(row.map(vector)))
	return _data


static func vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func _column(rows: Array, k: int, size: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r: Array in rows:
		out.append(vector(r[k]) * size)
	return out


## A rotation vector as a turn.
static func turned(v: Vector3) -> Basis:
	var angle := v.length()
	return Basis(v / angle, angle) if angle > .0001 else Basis.IDENTITY


## A row of places at `at`, from 0 to 1 along it.
static func along(row: PackedVector3Array, at: float) -> Vector3:
	var x := clampf(at, 0, 1) * (row.size() - 1)
	var i := mini(int(x), row.size() - 2)
	return row[i].lerp(row[i + 1], x - i)


## [pelvis place, pelvis turn, chest turn] of someone standing, away from their usual.
static func standing(seconds: float) -> Array:
	var d: Dictionary = data().stand
	var x: float = fposmod(seconds / d.seconds, 1.0) * d.body[0].size()
	var i := int(x)
	var j: int = (i + 1) % d.body[0].size()
	return d.body.map(func(row: PackedVector3Array) -> Vector3: return row[i].lerp(row[j], x - i))


## How far back a shot has thrown the chest, as a share of the most it does.
static func kicked(seconds: float) -> float:
	var d: Dictionary = data().shoot
	var x: float = seconds / d.kick_seconds * (d.kick.size() - 1)
	if x < 0 or x >= d.kick.size() - 1:
		return 0.0
	return lerpf(d.kick[int(x)], d.kick[int(x) + 1], x - int(x)) / .58


## Strides on: `way` is where the body goes, to the left of where it faces, and `speed` how fast.
## Mixes the recordings nearest to that, so that a foot on the ground stays where it is.
func step(delta: float, speed: float, way: float, crouch: float) -> void:
	data()
	# Past the side the legs run backwards. A little further one way than the other, so as not to dither.
	_backing = absf(way) > (1.45 if _backing else 1.85)
	_back = move_toward(_back, 1.0 if _backing else 0.0, delta / .16)
	var fast := smoothstep(SLOW_ENOUGH[0], SLOW_ENOUGH[1], speed)
	var side := sin(way) * sin(way) * (1 - fast)
	var low := crouch * (1 - smoothstep(.9, 2.4, speed))
	var on: Array[Stride] = []
	var shares := PackedFloat32Array()
	for behind in 2:
		var share := (1 - side) * (_back if behind else 1 - _back)
		if share < .001:
			continue
		var row: Array = BACK if behind else FORWARD
		var i := 0
		while i < row.size() - 2 and speed > _strides[row[i + 1]].pace:
			i += 1
		var a: Stride = _strides[row[i]]
		var b: Stride = _strides[row[i + 1]]
		var k := clampf((speed - a.pace) / (b.pace - a.pace), 0, 1)
		_add(on, shares, a, share * (1 - k) * (1 - low))
		_add(on, shares, b, share * k * (1 - low))
		_add(on, shares, _strides["crouch_back" if behind else "crouch"], share * low)
	_add(on, shares, _strides["left" if way > 0 else "right"], side * (1 - crouch))
	_add(on, shares, _strides["crouch_left" if way > 0 else "crouch_right"], side * crouch)

	# Faster than anyone was recorded: partly longer strides, partly quicker ones.
	var stride := 0.0
	var pace := 0.0
	for n in on.size():
		stride += on[n].stride * shares[n]
		pace += on[n].pace * shares[n]
	var longer := clampf(pow(speed / pace, .5), .45, 1.32)
	phase = fposmod(phase + speed * delta / (stride * longer), 1.0)

	# Hips turn towards the way, or away from it when going backwards, and the chest does not.
	var ahead := way * (1 - _back) + wrapf(way - PI, -PI, PI) * _back
	hips = lerpf(hips, clampf(ahead * HIPS, -.80, .95) * (1 - side), 1 - exp(-delta * 13))
	var toes := lerpf(hips, ahead * (1 - side), TOES)
	var lower := Basis(Vector3.UP, hips)
	var x := phase * STEPS
	var i := int(x) % STEPS
	var j := (i + 1) % STEPS
	var f := x - int(x)
	pelvis = Vector3.ZERO
	pelvis_turn = Vector3.ZERO
	chest_turn = Vector3.ZERO
	lean = 0.0
	height = 0.0
	ankles = [Vector3.ZERO, Vector3.ZERO]
	foot_turns = [Vector3(0, toes, toes), Vector3(0, toes, toes)]
	for n in on.size():
		var s := on[n]
		var w := shares[n]
		pelvis += s.body[0][i].lerp(s.body[0][j], f) * w
		pelvis_turn += s.body[1][i].lerp(s.body[1][j], f) * w
		chest_turn += s.body[2][i].lerp(s.body[2][j], f) * w
		lean += s.lean * w
		height += s.height * w
		var swing := Basis(Vector3.UP, way - s.way)
		for k in 2:
			ankles[k] += (lower * s.rest[k] + swing * (s.feet[k][i].lerp(s.feet[k][j], f) * Vector3(longer, 1, longer))) * w
			foot_turns[k] += s.feet[2 + k][i].lerp(s.feet[2 + k][j], f) * w
	pelvis = lower * pelvis
	for k in 2:
		_behind[k] = caught_up(_behind[k], _raw[k], ankles[k], delta, speed)
		_raw[k] = ankles[k]
		ankles[k] += _behind[k]


## A place that jumps, as a foot does when someone turns on their heel, gets there over the next
## tenth of a second instead. Returns how far behind it still is.
static func caught_up(behind: Vector3, before: Vector3, now: Vector3, delta: float, speed: float) -> Vector3:
	behind *= exp(-delta * 14)
	return behind + before - now if before.distance_to(now) > .05 + speed * delta * 2.2 else behind


func _add(on: Array[Stride], shares: PackedFloat32Array, s: Stride, share: float) -> void:
	if share > .001:
		on.append(s)
		shares.append(share)


## True in the moment a foot comes down, given where the stride was before.
func landed(before: float) -> bool:
	return (before < .06 and phase >= .06) or (before < .56 and phase >= .56) or (before > .9 and phase >= .06 and phase < .5)
