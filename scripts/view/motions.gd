class_name Motions
extends RefCounted
## Whole-body recordings of people with a gun, mixed into one pose for one soldier: standing, eight ways of
## walking, running, sprinting and crouching, turning on the spot, jumping, sliding, lying down, reloading,
## throwing, being hit and dying.
## They are Mixamo's, which may be in a finished game but not passed on. So models/motions.res is not in the
## public repository; without it soldiers move by Moves alone. tools/make_motions.gd says how to make it.

const FILE := "res://models/motions.res"
## What a pose holds: first of the hips and legs, then of the rest, whose places are measured from the hips.
enum {HIPS, THIGH_L, THIGH_R, SHIN_L, SHIN_R, FOOT_L, FOOT_R, ARM_L, ARM_R, FORE_L, FORE_R, HAND_L, HAND_R, PLACES}
enum {HIPS_TURN, FOOT_TURN_L, FOOT_TURN_R, CHEST_TURN, HEAD_TURN, GUN_TURN, TURNS}
const LEGS := [0, ARM_L, 0, CHEST_TURN]  ## these places and turns, from and up to
const UPPER := [ARM_L, PLACES, CHEST_TURN, TURNS]
const ALL := [0, PLACES, 0, TURNS]
const WAYS := ["forward", "forward left", "left", "backward left", "backward", "backward right", "right", "forward right"]
const GAITS := ["walk ", "run ", "sprint ", "walk crouching "]
enum {WALK, RUN, SPRINT, CROUCH}
const BREATH := 2.1  ## seconds that standing takes to come round again
const TURN_AT := .75  ## radians from where the legs point at which someone standing turns them
const TURN_TIME := .62
const HIT_TIME := .43
const AIR_TIME := .20  ## from leaving the ground to hanging in the air
const LAND_TIME := .36
const TUCKED := .7  ## how much of the recorded jump's drawn-up legs is shown
const STEP_TIME := .26  ## for a standing foot
const RELOAD_END := .80  ## of the recording; after that they only stand
const RELOAD_IN := .49  ## when the new magazine is in
## The recorded throw, in seconds into it: the hand leaves the gun, takes the grenade, pulls the pin, and is
## drawn back; then it lets go, and is back at the gun.
const TOSS := [[0.0, .27], [.10, .55], [GrenadeModel.PIN_OUT, .90], [.33, 1.20], [.55, 1.57]]
const TOSS_AWAY := 1.83
const TOSS_END := 2.45
## The same moments, and the last one, in the recordings of throwing while standing, running and lying down.
const TOSSES := {"toss grenade": [.27, .55, .90, 1.20, 1.57, 1.83, 2.45], "run and throw grenade": [.10, .40, .90, 1.13, 1.53, 1.70, 2.50],
		"prone throw grenade": [.27, .60, 1.20, 1.47, 1.70, 2.13, 2.90]}
## The same moments of a reload, as shares of each recording: from the first, as RELOAD_IN counts, to when
## the hand leaves the gun, is away from it, at the belt, leaves that, has the magazine in, and the end.
const RELOADS := {"reloading": [0.0, .17, .25, .32, .38, .49, .80], "prone reloading": [0.0, .08, .125, .167, .24, .345, .96],
		"gun reload walking": [0.0, .11, .22, .40, .49, .69, .98]}
## Seconds into a slide, and into the recording of one, which then gets up again.
const SLIDE := [[0.0, .17], [.12, .37], [.6, .73], [.8, 1.0]]
const SLIDE_LEAN := .5  ## how much of the recorded lean is shown; they had no gun to point
const LYING := [0.0, .25, .80, 1.0]  ## of the way down in the rules, and what the recording of it shows then:
const LIES := [.10, .20, .50, .97]  ## the drop onto the hands gets most of the time, or it looks like a jump
const RISING := [0.0, .5, 1.0]  ## and of the way up
const RISES := [0.0, .56, .92]
const CRAWL := 1.0  ## metres covered in one go of the recorded crawl, which was slower
const BOOTS_DOWN := .07  ## how much lower our soldier's legs lie than recorded, his boots being bigger
const EYE_TO_NECK := Vector3(-.015, 0, .085)  ## for someone lying down, whose eye is over the origin
## The recorded deaths: when they stop staggering and drop, and when they are down far enough to go limp.
const FALLS := {"death from the front": [1.10, 1.65], "death from front headshot": [.93, 1.47], "death from the back": [1.0, 1.47],
		"death from back headshot": [1.0, 1.50], "death from right": [.90, 1.43], "death from left": [.90, 1.43], "death crouching headshot front": [.73, 1.2], "prone death": [.30, 1.1]}
const DOWN := [.34, .87]  ## of a stride: when the left foot comes down, and the right

static var _all := {}  ## name -> Motion
static var _gaits: Array[Array] = []  ## gait -> way -> Motion
static var _missing := false

# The pose, in the space of someone who stands at the origin and whose body is turned as SoldierView's is.
var pelvis := Transform3D.IDENTITY
var chest := Basis.IDENTITY
var head := Basis.IDENTITY
var ankles := [Vector3.ZERO, Vector3.ZERO]
var feet := [Basis.IDENTITY, Basis.IDENTITY]
var knees := [Vector3.FORWARD, Vector3.FORWARD]  ## which way they point
var gun := Basis.IDENTITY
var wrists := [Vector3.ZERO, Vector3.ZERO]  ## from their shoulders
var elbows := [Vector3.DOWN, Vector3.DOWN]
var thrown := Basis.IDENTITY  ## how a gun would be turned in the hand that throws
var phase := 0.0  ## of the stride, 0 to 1

var _pose := Pose.new()
var _other := Pose.new()
var _flat := Pose.new()
var _crawl := 0.0  ## of the crawl, 0 to 1
var _was_down := 0.0
var _rising := 0.0  ## 1 while getting up, 0 while getting down
var _slide := 9.0  ## seconds since a slide began
var _was_sliding := false
var _fresh := true
var _legs_yaw := 0.0  ## where the legs point, in the world
var _ways := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])  ## shares of WAYS, which follow a moment late
var _turn := -1.0  ## how far a turn on the spot has got, or -1
var _turn_from := 0.0
var _turn_shown := 0.0
var _turning: Motion
var _left := false
var _stands := []  ## where each foot is, in the world: [place, turn, share of a step or -1, from, from turn]
var _late := [Vector3.ZERO, Vector3.ZERO]  ## how far each foot still is behind when it lets go of the ground
var _still := false
var _hit := 9.0  ## seconds since
var _jolt := Pose.new()  ## what being hit adds, which comes a moment late
var _aloft := 0.0
var _landed := 9.0
var _shock := 0.0  ## how hard the landing was, 0 to 1
var _sidearm := 0.0
var _loading := 0.0
var _tossing := 0.0
var _loading_at := 0.0


class Motion:
	var seconds: float
	var stride: float  ## metres covered in one go
	var phase: float  ## where in it the left foot is highest above the right
	var last: int
	var places: Array[PackedVector3Array] = []
	var turns: Array[Array] = []


class Pose:
	var at := PackedVector3Array()
	var turns: Array[Quaternion] = []

	func _init() -> void:
		at.resize(PLACES)
		turns.resize(TURNS)

	## Goes `share` of the way to a moment of a recording, 0 to 1 along it.
	func mix(m: Motion, along: float, share := 1.0, part := ALL) -> void:
		var x := clampf(along, 0, 1) * m.last
		var i := mini(int(x), m.last - 1)
		var f := x - i
		if share >= 1.0:
			for k in range(part[0], part[1]):
				at[k] = m.places[k][i].lerp(m.places[k][i + 1], f)
			for k in range(part[2], part[3]):
				turns[k] = (m.turns[k][i] as Quaternion).slerp(m.turns[k][i + 1], f)
		elif share > .001:
			for k in range(part[0], part[1]):
				at[k] = at[k].lerp(m.places[k][i].lerp(m.places[k][i + 1], f), share)
			for k in range(part[2], part[3]):
				turns[k] = turns[k].slerp((m.turns[k][i] as Quaternion).slerp(m.turns[k][i + 1], f), share)

	func blend(o: Pose, share: float, part := ALL) -> void:
		if share <= .001:
			return
		for k in range(part[0], part[1]):
			at[k] = at[k].lerp(o.at[k], share)
		for k in range(part[2], part[3]):
			turns[k] = turns[k].slerp(o.turns[k], share)


## Whether there are recordings, and they are wanted. Reads them the first time.
static func on() -> bool:
	if not Tuning.feedback().recorded_soldiers or _missing:
		return false
	if _all.is_empty():
		if not ResourceLoader.exists(FILE):
			_missing = true
			return false
		var raw: Dictionary = load(FILE).get_meta("motions")
		if not raw.has_all(FALLS.keys() + TOSSES.keys() + RELOADS.keys() + ["running slide", "prone idle", "prone forward"]):
			push_error("models/motions.res is an older one; tools/make_motions.gd says how to make it again")
			_missing = true
			return false
		for name: String in raw:
			var d: Dictionary = raw[name]
			var m := Motion.new()
			m.seconds = d.seconds
			m.stride = d.stride
			m.phase = d.phase
			m.places.assign(d.places)
			m.last = m.places[0].size() - 1
			for row: PackedVector4Array in d.turns:
				var turns: Array[Quaternion] = []
				for v in row:
					turns.append(Quaternion(v.x, v.y, v.z, v.w))
				m.turns.append(turns)
			_all[name] = m
		for gait: String in GAITS:
			_gaits.append(WAYS.map(func(way: String) -> Motion: return _all[gait + way]))
	return true


## They were doing something else, or not shown. What comes next starts afresh.
func leave() -> void:
	_fresh = true


## Shot again before that is over, they are thrown back again from where they are.
func flinch() -> void:
	_hit = 0.0 if _hit > HIT_TIME else minf(_hit, .05)


func land(speed: float) -> void:
	_landed = 0.0
	_shock = clampf(speed / 7.0, .25, 1.0)


## True in the moment a foot comes down, given where the stride was before.
func stepped(before: float) -> bool:
	for at: float in DOWN:
		if fposmod(at - before, 1.0) < fposmod(phase - before, 1.0):
			return true
	return false


## Works the pose out anew. `v` is the soldier it is for, `pace` how fast they go over the ground to
## the right and back, `reload` how far along the recorded reload is, or -1, and `toss` how many seconds into
## the recorded throw, shown by `tossing`.
func step(delta: float, v: SoldierView, pace: Vector2, reload: float, toss := 0.0, tossing := 0.0) -> void:
	var st := v.soldier.state
	var here := v.global_position
	var going := v._going
	var crouch := st.crouch_amount
	var aim := _smooth(v._aim)
	if _fresh:
		_legs_yaw = st.yaw
		_turn = -1.0
		_turn_shown = 0.0
		_still = false
		_late = [Vector3.ZERO, Vector3.ZERO]
		_stands = []
		_hit = 9.0
		_landed = 9.0
		_loading = 0.0
		_sidearm = 1.0 if v.rifle.pistol else 0.0
	_hit += delta
	_landed += delta
	_sidearm = move_toward(_sidearm, 1.0 if v.rifle.pistol else 0.0, delta / .15)
	_loading = move_toward(_loading, 1.0 if reload >= 0.0 and (st.reload_left > .22 or v.rifle.by_shell) else 0.0, delta / .22)
	if reload >= 0.0:
		_loading_at = reload
	_aloft = _aloft + delta if v._air > 0.0 else 0.0
	# Someone lying down turns on their belly after a while, and a slide goes where it goes.
	var towards := lerp_angle(st.yaw, v._body_yaw, v._prone)
	if v._slid > .05 and st.velocity.length() > 1.0:
		towards = st.yaw + clampf(angle_difference(st.yaw, atan2(-st.velocity.x, -st.velocity.z)), -.9, .9) * v._slid
	var turning := _turn_legs(delta, going > .5 or v._prone > 0.0 or v._slid > .05, crouch, towards)

	# Standing, then what moves on top of that.
	var breath := fposmod(v._age / BREATH, 1.0)
	if going < 1.0:
		_pose.mix(_all["idle"], breath, 1.0)
		_pose.mix(_all["idle aiming"], breath, aim)
		if crouch > .01:
			_other.mix(_all["idle crouching"], breath)
			_other.mix(_all["idle crouching aiming"], breath, aim)
			_pose.blend(_other, crouch)
		if turning > 0.0:
			_pose.blend(_turned(), turning)
	if going > 0.0:
		_stride(delta, pace, crouch)
		if going < 1.0:
			_pose.blend(_other, _smooth(going))
		else:
			var spare := _pose
			_pose = _other
			_other = spare
		_pose.mix(_all["idle aiming"], breath, aim * going * .7 * (1 - crouch), UPPER)
		_pose.mix(_all["idle crouching aiming"], breath, aim * going * .7 * crouch, UPPER)
	if _sidearm > 0.0:
		_other.mix(_all["pistol idle"], fposmod(v._age / 1.33, 1.0), 1.0, UPPER)
		var run: Motion = _all["pistol run"]
		_other.mix(run, fposmod(phase + run.phase, 1.0), going * (1 - aim) * clampf(pace.length() / 4.0, 0, 1), UPPER)
		_pose.blend(_other, _smooth(_sidearm), UPPER)
	if v._air > 0.0:
		var rising := clampf(_aloft / AIR_TIME, 0, 1)
		if rising < 1.0:
			_other.mix(_all["jump up"], lerpf(.62, 1, rising))
		else:
			_other.mix(_all["jump loop"], fposmod(_aloft, 1.0))
		_pose.blend(_other, _smooth(v._air) * TUCKED, LEGS)
		_pose.blend(_other, _smooth(v._air) * .5 * (1 - aim) * (1 - _sidearm), UPPER)
	elif _landed < LAND_TIME:
		var u := _landed / LAND_TIME
		var give: float = _shock * (1 - .75 * going) * (1 - .6 * crouch) * smoothstep(0, .12, u) * (1 - smoothstep(.8, 1, u))
		_other.mix(_all["jump down"], lerpf(.5, 1, u), 1.0, LEGS)
		_pose.blend(_other, give, LEGS)
	if _loading > 0.0:
		var how := "gun reload walking" if v.rifle.pistol or v.rifle.by_shell else "reloading"
		_pose.mix(_all[how], _same(_loading_at, RELOADS["reloading"], RELOADS[how]), _smooth(_loading), UPPER)
	_slide = _slide + delta if _was_sliding or st.move != PlayerState.Move.SLIDE else 0.0
	_was_sliding = st.move == PlayerState.Move.SLIDE
	if v._slid > .01:
		_slip(v._slid)
	_tossing = tossing
	if tossing > 0.0:
		_throw(toss, going, crouch, v._air, pace.length())
	if st.prone_amount > 0.0:
		_lie(delta, v, toss)
	_was_down = st.prone_amount
	if _hit < HIT_TIME * 1.5:
		_recoil_from_hit(delta)
	_lay_out(v, st, aim)
	_plant(delta, here, going < .5 and turning <= 0.0 and v._air <= 0.0 and v._prone <= 0.0 and v._slid < .05)
	# From where the legs point to where the body is turned.
	var across := Basis(Vector3.UP, angle_difference(v._body_yaw, _legs_yaw))
	pelvis = Transform3D(across, Vector3.ZERO) * pelvis
	chest = across * chest
	head = across * head
	gun = across * gun
	thrown = across * thrown
	for i in 2:
		ankles[i] = across * ankles[i]
		feet[i] = across * feet[i]
		knees[i] = across * knees[i]
		wrists[i] = across * wrists[i]
		elbows[i] = across * elbows[i]
	_fresh = false


## Which way the legs point: where they look when going, and otherwise after them in turns on the spot.
## Returns how much of such a turn to show.
func _turn_legs(delta: float, going: bool, crouch: float, yaw: float) -> float:
	if _turn >= 0.0:
		_turn += delta / TURN_TIME
	if going:  # a turn begun fades out
		_legs_yaw = lerp_angle(_legs_yaw, yaw, 1 - exp(-delta * 14))
		_turn_shown = move_toward(_turn_shown, 0.0, delta / .12)
	else:
		var off := angle_difference(_legs_yaw, yaw)
		if _turn < 0.0 and absf(off) > TURN_AT:
			_turn = 0.0
			_turn_from = _legs_yaw
			_left = off > 0
			_turning = _all[("crouching " if crouch > .5 else "") + "turn 90 " + ("left" if _left else "right")]
		if _turn >= 0.0:
			_legs_yaw = lerp_angle(_legs_yaw, _turn_from + angle_difference(_turn_from, yaw) * _turn_done(), 1 - exp(-delta * 40))
			_turn_shown = move_toward(_turn_shown, 0.0 if _turn > .85 else 1.0, delta / .10)
	if _turn >= 1.0 or _turn_shown <= 0.0:
		_turn = -1.0
		_turn_shown = 0.0
	return _smooth(_turn_shown)


## How much of its quarter turn the recording has made.
func _turn_done() -> float:
	var x := clampf(_turn, 0, 1) * _turning.last
	var i := mini(int(x), _turning.last - 1)
	var hips: Array = _turning.turns[HIPS_TURN]
	var now := lerp_angle(Basis(hips[i]).get_euler().y, Basis(hips[i + 1]).get_euler().y, x - i)
	return clampf(absf(angle_difference(Basis(hips[0]).get_euler().y, now)) / (PI / 2), 0, 1)


## The turn on the spot, with the turning itself taken out: _legs_yaw does that.
func _turned() -> Pose:
	_other.mix(_turning, _turn)
	var back := Basis(Vector3.UP, _turn_done() * (PI / 2) * (-1 if _left else 1))
	var q := back.get_rotation_quaternion()
	for k in PLACES:
		_other.at[k] = back * _other.at[k]
	for k in TURNS:
		_other.turns[k] = q * _other.turns[k]
	return _other


## Leaves the stride in _other.
func _stride(delta: float, pace: Vector2, crouch: float) -> void:
	var speed := pace.length()
	var x := fposmod(atan2(-pace.x, -pace.y) / (PI / 4), 8.0)
	var a := int(x) % 8
	var f := smoothstep(0, 1, x - int(x))
	var starts := _fresh or _ways[0] + _ways[1] + _ways[2] + _ways[3] + _ways[4] + _ways[5] + _ways[6] + _ways[7] < .1
	for i in 8:
		var want := 1 - f if i == a else f if i == (a + 1) % 8 else 0.0
		_ways[i] = want if starts else move_toward(lerpf(_ways[i], want, 1 - exp(-delta * 13)), want, delta * .5)
	var walk: float = _gaits[WALK][0].stride / _gaits[WALK][0].seconds
	var run: float = _gaits[RUN][0].stride / _gaits[RUN][0].seconds
	var sprint: float = _gaits[SPRINT][0].stride / _gaits[SPRINT][0].seconds
	var jog := clampf((speed - walk) / (run - walk), 0, 1)
	var fast := clampf((speed - run) / (sprint - run), 0, 1)
	var gaits := [(1 - jog) * (1 - crouch), jog * (1 - fast) * (1 - crouch), fast * (1 - crouch), crouch]
	var use: Array[Motion] = []
	var shares := PackedFloat32Array()
	var stride := 0.0
	var sum := 0.0
	for g in 4:
		for i in 8:
			var share: float = gaits[g] * _ways[i]
			if share > .02:
				use.append(_gaits[g][i])
				shares.append(share)
				stride += _gaits[g][i].stride * share
				sum += share
	phase = fposmod(phase + speed * delta / maxf(stride / sum, .4), 1.0)
	var total := 0.0
	for n in use.size():
		total += shares[n]
		_other.mix(use[n], fposmod(phase + use[n].phase, 1.0), shares[n] / total)


## The throw. Someone standing steps into it; on the move the chest cannot turn as far away from the legs.
func _throw(at: float, going: float, crouch: float, air: float, speed: float) -> void:
	var m: Motion = _all["toss grenade"]
	_other.mix(m, at / m.seconds)
	var hand := _throwing_hand(m, at)
	var stands := (1 - going) * (1 - crouch) * (1 - air)
	var back := Basis(Vector3.UP, -Basis(_other.turns[HIPS_TURN]).get_euler().y * .6 * (1 - stands))
	var q := back.get_rotation_quaternion()
	for k in range(ARM_L, PLACES):
		_other.at[k] = back * _other.at[k]
	for k in range(CHEST_TURN, TURNS):
		_other.turns[k] = q * _other.turns[k]
	thrown = back * Basis(hand)
	var runs := going * (1 - crouch) * smoothstep(2.0, 4.0, speed)
	if runs > .001:
		m = _all["run and throw grenade"]
		at = _same(at, TOSSES["toss grenade"], TOSSES["run and throw grenade"])
		_other.mix(m, at / m.seconds, runs, UPPER)
		thrown = thrown.slerp(Basis(_throwing_hand(m, at)), runs)
	_pose.blend(_other, _tossing * stands, LEGS)
	_pose.blend(_other, _tossing, UPPER)


static func _throwing_hand(m: Motion, at: float) -> Quaternion:
	var x := clampf(at / m.seconds, 0, 1) * m.last
	var i := mini(int(x), m.last - 1)
	return (m.turns[TURNS][i] as Quaternion).slerp(m.turns[TURNS][i + 1], x - i)


## The moment in one recording that is the same as `at` in another, given the moments they share.
static func _same(at: float, here: Array, there: Array) -> float:
	for i in range(1, here.size()):
		if at < here[i] or i == here.size() - 1:
			return remap(at, here[i - 1], here[i], there[i - 1], there[i])
	return at


## One leg out in front and the other under them. The hands stay with the gun.
func _slip(share: float) -> void:
	var m: Motion = _all["running slide"]
	var at: float = SLIDE[-1][1]
	for i in range(1, SLIDE.size()):
		if _slide < SLIDE[i][0]:
			at = remap(_slide, SLIDE[i - 1][0], SLIDE[i][0], SLIDE[i - 1][1], SLIDE[i][1])
			break
	_other.mix(m, at / m.seconds)
	var middle := _other.at[HIPS] * Vector3(1, 0, 1)  # they covered ground, which is ours to do
	for k in ARM_L:
		_other.at[k] -= middle
	_pose.blend(_other, share, LEGS)
	for i in 2:
		var by := (_other.at[ARM_L + i] - _pose.at[ARM_L + i]) * share * SLIDE_LEAN
		for k: int in [ARM_L + i, FORE_L + i, HAND_L + i]:
			_pose.at[k] += by
	_pose.turns[CHEST_TURN] = _pose.turns[CHEST_TURN].slerp(_other.turns[CHEST_TURN], share * SLIDE_LEAN)


## Getting down, lying, crawling, and getting up again, and what the arms do meanwhile.
func _lie(delta: float, v: SoldierView, toss: float) -> void:
	var down := v.soldier.state.prone_amount
	if down != _was_down:  # someone may think better of it halfway
		var to := 1.0 if down < _was_down else 0.0
		_rising = to if _was_down in [0.0, 1.0] else move_toward(_rising, to, delta / .15)
	_flat.mix(_all["prone idle"], fposmod(v._age / 4.93, 1.0))
	if v._crawling > .01:
		_crawl = fposmod(_crawl + v._crawl_speed * delta / CRAWL, 1.0)
		_flat.mix(_all["prone forward"], _crawl, _smooth(v._crawling))
	if _loading > 0.0:
		_flat.mix(_all["prone reloading"], _same(_loading_at, RELOADS["reloading"], RELOADS["prone reloading"]), _smooth(_loading), UPPER)
	if _tossing > 0.0:
		var m: Motion = _all["prone throw grenade"]
		var at := _same(toss, TOSSES["toss grenade"], TOSSES["prone throw grenade"])
		_flat.mix(m, at / m.seconds, _tossing, UPPER)
		thrown = thrown.orthonormalized().slerp(Basis(_throwing_hand(m, at)), smoothstep(.3, .8, down))
	if down < 1.0:
		var shown := _smooth(clampf((1 - down) / .3, 0, 1))
		_flat.mix(_all["rifle kneel to prone"], _same(down, LYING, LIES), shown)
		_flat.mix(_all["rifle prone to kneel"], _same(1 - down, RISING, RISES), shown * _rising)
	_pose.blend(_flat, smoothstep(0, .6, down))


## Where in the recorded throw someone is `t` seconds after taking the grenade.
static func drawn(t: float) -> float:
	for i in range(1, TOSS.size()):
		if t < TOSS[i][0]:
			return remap(t, TOSS[i - 1][0], TOSS[i][0], TOSS[i - 1][1], TOSS[i][1])
	return TOSS[-1][1] + .03 * sin((t - TOSS[-1][0]) * 2.5)


## The recording of a death that suits a push, given in the space of the one who dies.
static func death(push: Vector3, headshot: bool, crouched: bool, lying: bool) -> String:
	if lying:
		return "prone death"
	if absf(push.x) > absf(push.z) * 1.2:
		return "" if crouched else "death from right" if push.x < 0 else "death from left"
	if crouched:
		return "death crouching headshot front" if push.z > 0 else ""
	if push.z > 0:
		return "death from front headshot" if headshot else "death from the front"
	return "death from back headshot" if headshot else "death from the back"


## Where the parts of the body are `at` seconds into a recording, as Ragdoll wants them, for someone who
## stands at the origin.
static func body(name: String, at: float) -> Dictionary:
	var m: Motion = _all[name]
	var p := Pose.new()
	p.mix(m, at / m.seconds)
	var hips := Basis(p.turns[HIPS_TURN])
	var pelvis := Transform3D(hips, (p.at[THIGH_L] + p.at[THIGH_R]) / 2 - hips * (SoldierBody.HIP * Vector3(0, 1, 1)))
	var torso := Transform3D(_chest(p), pelvis * Vector3(0, .08, 0))
	var out := {"pelvis": pelvis, "torso": torso, "head": Transform3D(Basis(p.turns[HEAD_TURN]), torso * SoldierBody.NECK)}
	var by := Vector3.ZERO
	if name == "prone death":
		by = _under_eye(pelvis, torso.basis, 0.0)
	for i in 2:
		var s: String = "_l" if i == 0 else "_r"
		var side := Vector3(-1 if i == 0 else 1, 1, 1)
		var leg := SoldierBody.reach(pelvis * (SoldierBody.HIP * side), _ankle(p, i), _knee(p, i), SoldierBody.THIGH, SoldierBody.SHIN)
		var foot := Basis(p.turns[FOOT_TURN_L + i])
		var shoulder: Vector3 = torso * (SoldierBody.SHOULDER * side)
		var arm := SoldierBody.reach(shoulder, shoulder + p.at[HAND_L + i] - p.at[ARM_L + i], _elbow(p, i), SoldierBody.UPPER_ARM, SoldierBody.FOREARM)
		out["thigh" + s] = leg[0]
		out["shin" + s] = leg[1]
		out["foot" + s] = Transform3D(foot, leg[1] * Vector3(0, -SoldierBody.SHIN, 0) - foot * SoldierBody.ANKLE)
		out["upper_arm" + s] = arm[0]
		out["forearm" + s] = arm[1]
	for part: String in out:
		out[part].origin += by
	return out


## What brings the neck of someone lying down under their eye, which is over the origin.
static func _under_eye(hips: Transform3D, ribs: Basis, look: float) -> Vector3:
	var neck := hips * Vector3(0, .08, 0) + ribs * SoldierBody.NECK
	return (Basis(Vector3.UP, look) * EYE_TO_NECK - neck) * Vector3(1, 0, 1)


## The chest leans as the line from the hips to the shoulders does, and turns as the ribs do.
static func _chest(p: Pose) -> Basis:
	var turned := Basis(p.turns[CHEST_TURN])
	var line := ((p.at[ARM_L] + p.at[ARM_R]) / 2).normalized()
	return Basis(Quaternion(turned * Vector3(0, .3979, .071).normalized(), line)) * turned


static func _ankle(p: Pose, i: int) -> Vector3:
	return p.at[FOOT_L + i] + Basis(p.turns[HIPS_TURN]).x * (.013 if i else -.013)


static func _knee(p: Pose, i: int) -> Vector3:
	var ahead := Basis(p.turns[FOOT_TURN_L + i]) * Vector3.FORWARD + Basis(p.turns[HIPS_TURN]) * Vector3.FORWARD
	return p.at[SHIN_L + i] - (p.at[THIGH_L + i] + p.at[FOOT_L + i]) / 2 + ahead * .04


static func _elbow(p: Pose, i: int) -> Vector3:
	return p.at[FORE_L + i] - (p.at[ARM_L + i] + p.at[HAND_L + i]) / 2


## Being hit throws the chest and arms about, on top of whatever they do.
func _recoil_from_hit(delta: float) -> void:
	var m: Motion = _all["hit reaction"]
	var soon := 1 - exp(-delta * 35)
	_other.mix(m, _hit / HIT_TIME, 1.0, UPPER)
	for k in range(ARM_L, PLACES):
		_jolt.at[k] = _jolt.at[k].lerp((_other.at[k] - m.places[k][0]) * 1.6, soon)
		_pose.at[k] += _jolt.at[k]
	for k in range(CHEST_TURN, TURNS):
		_jolt.turns[k] = _jolt.turns[k].slerp(_other.turns[k] * (m.turns[k][0] as Quaternion).inverse(), soon)
		_pose.turns[k] = _jolt.turns[k] * _pose.turns[k]


## From the recorded person to our soldier, who looks up, down and aside, leans and fires.
func _lay_out(v: SoldierView, st: PlayerState, aim: float) -> void:
	var twist := angle_difference(_legs_yaw, st.yaw)
	var turned := Basis(Vector3.UP, twist)
	var hips := Basis(_pose.turns[HIPS_TURN])
	pelvis.basis = Basis(Vector3.UP, twist * .25) * hips
	pelvis.origin = (_pose.at[THIGH_L] + _pose.at[THIGH_R]) / 2 - pelvis.basis * (SoldierBody.HIP * Vector3(0, 1, 1))
	chest = _chest(_pose)
	chest = Moves.turned(Vector3(v._tilt.y, 0, -v._tilt.x)) * chest
	chest = turned * Basis(Vector3.RIGHT, st.pitch * .45 * (1 - .6 * v._prone) + v._recoil * .03) * chest
	var ahead := turned * Basis(Vector3.RIGHT, st.pitch)
	head = turned * Basis(Vector3.RIGHT, st.pitch * .8) * Basis(_pose.turns[HEAD_TURN])
	head = head.orthonormalized().slerp(ahead * Basis(Vector3.BACK, -.12 * aim), (.5 + .3 * aim) * (1 - .6 * maxf(_loading, _tossing)))
	var arms := turned * Basis(Vector3.RIGHT, st.pitch * .9)
	gun = (arms * Basis(_pose.turns[GUN_TURN])).orthonormalized()
	thrown = (arms * thrown).orthonormalized()
	for i in 2:
		wrists[i] = arms * (_pose.at[HAND_L + i] - _pose.at[ARM_L + i])
		elbows[i] = arms * _elbow(_pose, i) + Vector3(0, -.03, 0)
		ankles[i] = _ankle(_pose, i)
		feet[i] = Basis(_pose.turns[FOOT_TURN_L + i])
		knees[i] = _knee(_pose, i)
	if v._prone > 0.0:
		var slope := Basis(Vector3.RIGHT, -atan2(v._rise_back, Soldier.LIE_LENGTH) * v._prone)
		pelvis = Transform3D(slope, Vector3.ZERO) * pelvis
		chest = Basis(Vector3.RIGHT, slope.get_euler().x * .5) * chest
		for i in 2:
			ankles[i] = slope * (ankles[i] - Vector3(0, BOOTS_DOWN * v._prone, 0))
			feet[i] = slope * feet[i]
			knees[i] = slope * knees[i]
		var by := _under_eye(pelvis, chest, twist) * v._prone
		pelvis.origin += by
		for i in 2:
			ankles[i] += by


## A standing foot stays where it is until it is too far from where it should be, and then steps there.
func _plant(delta: float, here: Vector3, still: bool) -> void:
	var turned := Basis(Vector3.UP, _legs_yaw)
	var gone := _stands.is_empty() or here.distance_to(_stands[0][0]) > 1.6
	for i in 2:
		_late[i] = _stands[i][0] - here - turned * ankles[i] if _still and not still and not gone else _late[i] * exp(-delta * 16)
	_still = still
	if gone or not still:
		if not still:
			for i in 2:
				ankles[i] += turned.inverse() * _late[i]
		_stands = [0, 1].map(func(i: int) -> Array: return [here + turned * ankles[i], turned * feet[i], -1.0, null, null])
	else:
		var off := [0, 1].map(func(i: int) -> float: return (_stands[i][0] - here - turned * ankles[i]).length() + maxf(0, _stands[i][0].y - here.y - ankles[i].y) * 4)
		var worse := 0 if off[0] > off[1] else 1
		if off[worse] > .07 and _stands[0][2] < 0 and _stands[1][2] < 0:
			_stands[worse] = [_stands[worse][0], _stands[worse][1], 0.0, _stands[worse][0], _stands[worse][1]]
		for i in 2:
			var f: Array = _stands[i]
			var to: Vector3 = here + turned * ankles[i]
			if f[2] >= 0:
				f[2] += delta / STEP_TIME
				var u := _smooth(minf(1, f[2]))
				f[0] = f[3].lerp(to, u) + Vector3.UP * sin(u * PI) * .06
				f[1] = (f[4] as Basis).orthonormalized().slerp((turned * feet[i]).orthonormalized(), u)
				if f[2] >= 1:
					f[2] = -1.0
			else:  # the heel comes down where it is
				f[0].y = lerpf(f[0].y, to.y, 1 - exp(-delta * 20))
				f[1] = (f[1] as Basis).orthonormalized().slerp(Basis(Vector3.UP, (f[1] as Basis).get_euler().y), 1 - exp(-delta * 20))
			ankles[i] = turned.inverse() * (f[0] - here)
			feet[i] = turned.inverse() * f[1]
	for i in 2:
		feet[i] = feet[i].orthonormalized()
		var low := minf((feet[i] * Vector3(0, -.14, .06)).y, (feet[i] * Vector3(0, -.14, -.17)).y)  # heel or toe
		ankles[i].y = maxf(ankles[i].y, -low)


func _smooth(x: float) -> float:
	return x * x * (3 - 2 * x)
