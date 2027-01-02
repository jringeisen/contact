class_name Car
extends RefCounted
## The armoured truck of Closing Ground: one at the wheel, out of reach of bullets, and two standing in the hatch of
## its roof, who can shoot all round and be shot from the chest up. While someone drives, the car is wherever its driver is: their own
## computer moves it at once and can play the drive again, as it does walking. The car itself only
## remembers where it was left and how much it can still take.

const SEATS := [Vector3(-.45, .60, -.25), Vector3(-.29, .94, .66), Vector3(.29, .94, .66)]  ## feet; the driver first
const SHOWS := 1.13  ## how high above their feet someone in the hatch comes out of the roof
const HALF := Vector3(1.08, .84, 2.55)  ## of all of it
const MIDDLE := 1.24  ## its height above the ground
## What is solid and stops bullets, as it is drawn: the hood, the hull up to the windows, and the narrower top. Each is
## [middle, half the size].
const BOXES := [[Vector3(0, .97, -1.725), Vector3(1.04, .53, .775)], [Vector3(0, 1.04, .65), Vector3(1.04, .64, 1.60)], [Vector3(0, 1.875, .75), Vector3(.92, .195, 1.47)]]
const RADIUS := .88  ## of what the driver is moved with
const BASE := 3.05  ## metres between the axles
const TRACK := .86  ## and from the middle to the wheels on each side
const LAYER := 8
const SHELL_LOW := .45  ## height above the ground of what meets walls; lower things are driven over, or stop the wheels
const SHELL_HIGH := 2.0
const GYRE := 2.6  ## how hard it is to turn for its weight, square metres
const SCRAPES := 3.5  ## m/s along something from which it scrapes

var royale: Royale
var id := 0
var at := Vector3.ZERO  ## when nobody drives
var yaw := 0.0
var health := 600.0
var gone := false
var body: StaticBody3D  ## what people walk against
var zones: Array[float] = [0.0, 0.0, 0.0, 0.0]  ## damage from crashes, by Impact.Zone
var lean := Transform3D.IDENTITY  ## how a crash rocks it on its springs. Only for show, set by CarView.
var _shell := AnimatableBody3D.new()  ## what is swept ahead to feel for walls; nothing bumps into it
var _home := Transform3D.IDENTITY
var _was := Transform3D.IDENTITY  ## where it was a tick ago
var _lately := {}  ## what was hit -> [when, how fast]
var _hull := -1.0  ## what is left before it blows up, once the engine is dead
var _idle := 0.0


func _init(p_royale: Royale, p_id: int, p_at: Vector3, p_yaw: float) -> void:
	royale = p_royale
	id = p_id
	at = p_at
	yaw = p_yaw
	health = Tuning.royale().car_health
	body = StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	for box: Array in BOXES:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = box[1] * 2
		c.shape = s
		c.position = box[0]
		body.add_child(c)
	body.set_meta("car", self)
	royale.game.add_child(body)
	_shell.collision_layer = 0
	_shell.collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS | LAYER
	_shell.sync_to_physics = false
	var around := CollisionShape3D.new()
	around.shape = BoxShape3D.new()
	around.shape.size = Vector3(HALF.x * 2, SHELL_HIGH - SHELL_LOW, HALF.z * 2)
	around.position.y = (SHELL_LOW + SHELL_HIGH) / 2
	_shell.add_child(around)
	royale.game.add_child(_shell)
	_home = Transform3D(Basis(Vector3.UP, yaw), at)
	settle()
	_was = place()


func riders() -> Array:
	return royale.game.soldiers.filter(func(s: Soldier) -> bool: return s.state.alive and s.state.car == id + 1)


func driver() -> Soldier:
	for s in royale.game.soldiers:
		if s.state.car == id + 1 and s.state.move == PlayerState.Move.DRIVE and s.state.alive:
			return s
	return null


## The way its body stands on the ground there.
func stance(place: Vector3, heading: float) -> Basis:
	var level := royale.game.level
	var ahead := Basis(Vector3.UP, heading) * Vector3.FORWARD
	var side := ahead.cross(Vector3.UP)
	var h := func(off: Vector3) -> float: return level.floor_at(place + off)
	if absf(level.floor_at(place) - place.y) > .8:  # on something other than the ground
		return Basis(Vector3.UP, heading)
	var forward: Vector3 = (ahead * BASE + Vector3.UP * (h.call(ahead * BASE / 2) - h.call(-ahead * BASE / 2))).normalized()
	var right: Vector3 = (side * TRACK * 2 + Vector3.UP * (h.call(side * TRACK) - h.call(-side * TRACK))).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	return Basis(forward.cross(up).normalized(), up, -forward)


func place() -> Transform3D:
	var d := driver()
	if d:
		return Transform3D(stance(d.global_position, d.state.lie_yaw), d.global_position)
	return Transform3D(stance(at, yaw), at)


## The same between two ticks, for drawing.
func shown() -> Transform3D:
	var d := driver()
	if d:
		var p := d.get_global_transform_interpolated().origin
		return Transform3D(stance(p, d.state.lie_yaw), p) * lean
	return place() * lean


func speed() -> float:
	var d := driver()
	return Vector2(d.velocity.x, d.velocity.z).length() if d else 0.0


## Puts the solid body where the car is.
func settle() -> void:
	body.transform = place()


## On a computer that joined: the driver is somewhere, or was last there.
func follow() -> void:
	var d := driver()
	if d:
		at = d.global_position
		yaw = d.state.lie_yaw
	settle()


func beside(from: Vector3) -> bool:
	var p := place().affine_inverse() * from
	return absf(p.x) < HALF.x + 1.3 and absf(p.z) < HALF.z + 1.0 and absf(p.y) < 1.6


## A seat for someone, or -1. Only one squad fits in a car.
func free_seat(s: Soldier) -> int:
	var taken := []
	for o: Soldier in riders():
		if o.state.team != s.state.team:
			return -1
		taken.append(o.state.seat)
	for i in SEATS.size():
		if i not in taken:
			return i
	return -1


func enter(s: Soldier) -> void:
	var seat := free_seat(s)
	if seat < 0 or gone or s.state.busy():
		return
	var here := place()
	s.sit(id + 1, seat, here.origin if seat == 0 else here * SEATS[seat], yaw)
	settle()


## Out beside the car, wherever there is room.
func leave(s: Soldier) -> void:
	var here := place()
	var was_driver := s.state.move == PlayerState.Move.DRIVE
	var side := signf(SEATS[s.state.seat].x)
	if was_driver:
		at = here.origin
		yaw = s.state.lie_yaw
	var flat := Transform3D(Basis(Vector3.UP, here.basis.get_euler().y), here.origin)
	var spot := here.origin + Vector3.UP * (MIDDLE + HALF.y + .1)
	var out := HALF.x + .66
	for off: Vector3 in [Vector3(side * out, .15, .2), Vector3(-side * out, .15, .2), Vector3(side * out, .6, .2), Vector3(-side * out, .6, .2), Vector3(0, .3, HALF.z + .8), Vector3(0, .3, -HALF.z - .8)]:
		var p := flat * off
		p.y = maxf(p.y, royale.game.level.floor_at(p) + .08)
		if s.fits(p, Soldier.STAND_HEIGHT) and royale.game.clear(here.origin + Vector3.UP * MIDDLE, p + Vector3.UP * 1.0):
			spot = p
			break
	s.climb_out(spot)
	settle()
	if was_driver:
		royale.game.car_moved.emit(self)


## Host: hits people, and keeps the body with the driver.
func step(delta: float) -> void:
	_come_back(delta)
	var d := driver()
	if d == null or gone:
		_was = place()
		return
	at = d.global_position
	yaw = d.state.lie_yaw
	settle()
	var now := place()
	if _was.origin.distance_to(now.origin) > 3.0:  # got in just now
		_was = now
	for s in royale.game.soldiers:
		if s.state.on_foot() and not s.state.in_car() and s.global_position.distance_to(now.origin) < 6.0:
			if s.lying():
				_run_over(s, d, now, delta)
			elif s.state.down == 0.0:
				_meet_person(s, d, now, delta)
			if royale.game.over or not d.state.alive:
				break
	_was = now


## Where the car came over someone lying down on this tick, as it sees it, or INF.
func _under(s: Soldier, now: Transform3D, delta: float) -> Vector3:
	var out := Vector2(HALF.x, HALF.z) + Vector2.ONE * Soldier.LIE_RADIUS
	for spot: Vector3 in [s.global_position + Vector3.UP * Soldier.LIE_RADIUS, s.along_body(0.0), s.along_body(.5), s.along_body(1.0)]:
		var p := now.affine_inverse() * spot
		var from := _was.affine_inverse() * (spot - s.velocity * delta)
		if absf(p.y) < MIDDLE + HALF.y and _enter(Vector2(from.x, from.z), Vector2(p.x, p.z), out):
			return Vector3(clampf(p.x, -HALF.x, HALF.x), .3, clampf(p.z, -HALF.z, HALF.z))
	return Vector3.INF


## Someone lying down goes under the wheels, which kills unless the car only creeps. Its own squad it passes over.
func _run_over(s: Soldier, d: Soldier, now: Transform3D, delta: float) -> void:
	var t := Tuning.crash()
	var spot := _under(s, now, delta)
	if spot == Vector3.INF or s.state.team == d.state.team:
		return
	var there := (Basis(Vector3.UP, yaw) * Vector3.FORWARD) * d.state.car_speed + d.state.car_drift + (Vector3.UP * d.state.car_spin).cross(now.basis * spot)
	if there.length() < t.run_over:
		return
	var h := Impact.new()
	h.car = id
	h.tier = Impact.Tier.HEAVY
	h.into = there.length()
	h.at = now * spot
	h.normal = Vector3.UP  # which is how the views know
	h.velocity = there
	h.surface = "body"
	h.zone = Impact.Zone.FRONT if d.state.car_speed >= 0.0 else Impact.Zone.REAR
	h.local = spot
	h.victim = s.state.id
	h.key = "under %d" % s.state.id
	d.state.car_speed *= 1.0 - t.person_slows
	d.state.car_drift *= 1.0 - t.person_slows
	royale.game.car_crash(h)
	royale.game.apply_damage(s, d, 1000.0, false, "car", h.at)


## Whether the car reached someone on this tick, anywhere on its way since the last one, and what comes of it.
func _meet_person(s: Soldier, d: Soldier, now: Transform3D, delta: float) -> void:
	var t := Tuning.crash()
	var out := Vector2(HALF.x, HALF.z) + Vector2.ONE * Soldier.RADIUS
	var p := now.affine_inverse() * s.global_position
	if p.y > MIDDLE + HALF.y or p.y + s.height() < MIDDLE - HALF.y:
		return
	var from := _was.affine_inverse() * (s.global_position - s.velocity * delta)
	var hit := _enter(Vector2(from.x, from.z), Vector2(p.x, p.z), out)
	if hit.is_empty():
		return
	var way := Vector3(hit[1].x, 0, hit[1].y)  # out of the car, on the side they met
	var spot := Vector3(clampf(hit[0].x, -HALF.x, HALF.x), .8, clampf(hit[0].y, -HALF.z, HALF.z))
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var there := ahead * d.state.car_speed + d.state.car_drift + (Vector3.UP * d.state.car_spin).cross(now.basis * spot)
	var out_way := (now.basis * way * Vector3(1, 0, 1)).normalized()
	var h := Impact.new()
	h.car = id
	# How fast the car goes, whatever they do: someone it already pushes along must not count as barely touched.
	h.into = maxf(0.0, there.dot(out_way))
	h.along = (there - out_way * there.dot(out_way)).length()
	h.at = now * spot
	h.normal = -out_way
	h.velocity = there
	h.surface = "body"
	h.zone = Impact.zone_of(spot, way)
	h.local = spot
	h.victim = s.state.id
	h.key = s
	h.tier = Impact.tier_of(h.into, true)
	var friend := s.state.team == d.state.team
	if friend:  # shoved aside, never hurt
		h.tier = mini(h.tier, Impact.Tier.LIGHT) as Impact.Tier
	if h.tier >= Impact.Tier.MEDIUM:
		d.state.car_speed *= 1.0 - t.person_slows
		d.state.car_drift *= 1.0 - t.person_slows
		royale.game.car_crash(h)
		var off := clampf(spot.x / HALF.x, -1, 1) if h.zone in [Impact.Zone.FRONT, Impact.Zone.REAR] else 0.0
		var amount := 1000.0
		if h.tier == Impact.Tier.MEDIUM:
			amount = remap(h.into, t.person_medium, t.person_heavy, t.knock_damage_least, t.knock_damage_most)
			s.knock_down(there * t.knock_push + out_way * 1.5 + now.basis.x * off * 2.5 + Vector3.UP * 2.4, t.knock_time)
		royale.game.apply_damage(s, d, amount, false, "car", h.at)
		return
	# Shoved: out of the way of the car, and on with its speed.
	var to := Vector3(p.x, p.y, p.z)
	if way.x != 0.0:
		to.x = way.x * out.x
	else:
		to.z = way.z * out.y
	var want := (now * to - s.global_position) * Vector3(1, 0, 1)
	s.add_collision_exception_with(body)
	s.move_and_collide(want)
	s.remove_collision_exception_with(body)
	var short := (now * to - s.global_position).dot(out_way)
	if short > .12:  # there is something behind them, so the car is what has to stop
		d.state.car_speed = 0.0
		d.state.car_drift = Vector3.ZERO
		d.state.car_spin = 0.0
		d.global_position -= out_way * minf(short, .5)
		at = d.global_position
		settle()
	var push := out_way * h.into * 1.15
	if h.into > .1 and s.velocity.dot(out_way) < push.length():
		s.velocity += push - out_way * minf(push.length(), maxf(0.0, s.velocity.dot(out_way)))
	if h.tier == Impact.Tier.LIGHT and not heeded(h, false):
		d.state.car_speed *= 1.0 - t.person_slows * .4
		royale.game.car_crash(h)
		if friend:
			s.flinched.emit()
		else:
			royale.game.apply_damage(s, d, remap(h.into, t.least, t.person_medium, 0.0, t.shove_damage), false, "car", h.at)


## Where and through which side a point that moved from a to b came into a box round the origin: [where, the way out
## of that side], or nothing.
static func _enter(a: Vector2, b: Vector2, half: Vector2) -> Array:
	var go := b - a
	var first := -INF
	var last := INF
	var side := Vector2.ZERO
	for i in 2:
		if absf(go[i]) < 1e-6:
			if absf(a[i]) > half[i]:
				return []
			continue
		var p := (-half[i] - a[i]) / go[i]
		var q := (half[i] - a[i]) / go[i]
		if minf(p, q) > first:
			first = minf(p, q)
			side = Vector2.ZERO
			side[i] = -signf(go[i])
		last = minf(last, maxf(p, q))
	if first > last or first > 1.0 or last < 0.0:
		return []
	if first >= 0.0:
		return [a + go * first, side]
	# In it already: out through the nearest side.
	var room := half - b.abs()
	if room.x < 0.0 or room.y < 0.0:
		return []
	side = Vector2(signf(b.x) if b.x else 1.0, 0) if room.x < room.y else Vector2(0, signf(b.y) if b.y else 1.0)
	return [b, side]


# --- Crashes and damage -----------------------------------------------------

## Whether this is the same crash as one a moment ago, such as leaning on a wall. Notes it if not.
func heeded(h: Impact, note := true) -> bool:
	var tick: int = royale.game.tick
	var t := Tuning.crash()
	var key: Variant = "scrape" if h.tier == Impact.Tier.SCRAPE else h.key
	var last: Array = _lately.get(key, [-10000, 0.0])
	var wait := .25 if h.tier == Impact.Tier.SCRAPE else t.cooldown
	if tick - last[0] < wait * 60.0 and h.into < last[1] * 1.5 + 1.0:
		return true
	if note:
		if _lately.size() > 40:
			_lately.clear()
		_lately[key] = [tick, h.into]
	return false


## Host: what a crash does to the car and to the people in it.
func struck(h: Impact) -> void:
	var t := Tuning.crash()
	var game := royale.game
	var amount := 0.0
	if h.victim >= 0:
		amount = h.into * t.person_dents
	elif h.tier == Impact.Tier.SCRAPE:
		amount = t.scrape_damage
	else:
		amount = (h.into - t.least) * t.wall_damage + maxf(0.0, h.into - t.heavy) * t.heavy_damage
		if h.broke >= 0:
			amount *= .25
	var d := driver()
	dent(h.zone, amount)
	if h.other >= 0:
		var o := royale.cars[h.other]
		if not o.gone:
			var into := o.place().affine_inverse()
			o.dent(Impact.zone_of(into * h.at, into.basis * h.normal), amount)
			var od := o.driver()
			if od:  # thrown the other way
				var shove := -h.push
				var ahead := Basis(Vector3.UP, od.state.lie_yaw) * Vector3.FORWARD
				od.state.car_speed += shove.dot(ahead)
				od.state.car_drift += shove - ahead * shove.dot(ahead)
	if h.victim >= 0 or h.broke >= 0 or h.into <= t.medium:
		return
	for s: Soldier in riders():
		if game.over:
			return
		game.apply_damage(s, s, (h.into - t.medium) * t.occupant_damage, false, "crash", h.at)
	if d and not d.state.alive:
		at = d.global_position


## Host: damage from a crash to one side. It can kill the engine, but does not blow the car up.
func dent(zone: Impact.Zone, amount: float) -> void:
	if gone or amount <= 0.0:
		return
	zones[zone] += amount
	health = maxf(0.0, health - amount)
	if health == 0.0 and _hull < 0.0:
		_hull = Tuning.crash().dead_hull
	royale.game.car_moved.emit(self)


## The engine will not start again.
func dead() -> bool:
	return gone or health <= 0.0


func share() -> float:
	return clampf(health / float(Tuning.royale().car_health), 0, 1)


## How much of its power the engine has left.
func power() -> float:
	var t := Tuning.crash()
	if dead():
		return 0.0
	return t.failing_power if share() < t.failing_below else t.weak_power if share() < t.weak_below else 1.0


## Which way it pulls when badly damaged: to the worse side, -1 for left, as a share of full steering.
func pulls() -> float:
	var t := Tuning.crash()
	if share() >= t.failing_below:
		return 0.0
	return t.pull * (1.0 if zones[Impact.Zone.RIGHT] > zones[Impact.Zone.LEFT] else -1.0)


## 0 whole to 1 as bad as it can look.
func ruin(zone: Impact.Zone) -> float:
	return clampf(zones[zone] / Tuning.crash().zone_ruined, 0, 1)


## Host: after some time a car that is of no more use to anyone stands whole where it began, if that is switched on.
func _come_back(delta: float) -> void:
	var wait: float = Tuning.crash().back_after
	if wait <= 0.0 or not dead() or riders():
		_idle = 0.0
		return
	_idle += delta
	if _idle >= wait and not royale.game.soldiers.any(func(s: Soldier) -> bool: return s.state.on_foot() and (s.global_position.distance_to(_home.origin) < 6.0 or s.global_position.distance_to(place().origin) < 25.0)):
		renew()
		royale.game.car_back.emit(self)


## Whole again, where it stood at first.
func renew() -> void:
	at = _home.origin
	yaw = _home.basis.get_euler().y
	health = Tuning.royale().car_health
	zones = [0.0, 0.0, 0.0, 0.0]
	gone = false
	_hull = -1.0
	_idle = 0.0
	_lately.clear()
	settle()


## How far along a ray the body is, or INF.
func meet(from: Vector3, dir: Vector3) -> float:
	if gone:
		return INF
	var into := place().affine_inverse()
	var way := into.basis * dir
	var least := INF
	for box: Array in BOXES:
		least = minf(least, _meet_box(into * from - box[0], way, box[1]))
	return least


static func _meet_box(a: Vector3, way: Vector3, half: Vector3) -> float:
	var near := 0.0
	var far := INF
	for i in 3:
		var h := half[i]
		if absf(way[i]) < 1e-6:
			if absf(a[i]) > h:
				return INF
			continue
		var p := (-h - a[i]) / way[i]
		var q := (h - a[i]) / way[i]
		near = maxf(near, minf(p, q))
		far = minf(far, maxf(p, q))
	return near if near <= far and near > 0.0 else INF


## Metres from a place to the nearest part of it.
func gap(from: Vector3) -> float:
	var at_ := place().affine_inverse() * from
	var least := INF
	for box: Array in BOXES:
		least = minf(least, ((at_ - box[0]).abs() - box[1]).max(Vector3.ZERO).length())
	return least


## Host.
func hurt(amount: float, by: Soldier) -> void:
	if gone:
		return
	if _hull >= 0.0:  # the engine is dead already
		_hull -= amount
		if _hull > 0.0:
			return
	health = maxf(0.0, health - amount)
	royale.game.car_moved.emit(self)
	if health <= 0.0:
		var here := place().origin
		at = here
		var inside := riders()
		for s: Soldier in inside:
			leave(s)
		wreck()
		royale.game.car_wrecked.emit(self)
		for s: Soldier in inside:
			royale.game.apply_damage(s, by, 500.0, false, "car_blast", here)
			if royale.game.over:
				return
		royale.game.explode(here + Vector3.UP * .8, by)


func wreck() -> void:
	gone = true
	health = 0.0
	settle()


# --- Driving ----------------------------------------------------------------

## One tick at the wheel. The driver's own body, made wider, is what moves over the ground; a box as large as
## the car is swept ahead of it and meets everything that stands up.
static func drive(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.royale()
	var k := Tuning.crash()
	var st := s.state
	var c: Car = s.game.royale.cars[st.car - 1]
	var move := cmd.move.limit_length(1.0)
	var here := s.global_position
	var power := c.power() if st.car_stall == 0.0 else 0.0
	st.car_stall = Mover.down(st.car_stall, delta)
	var top: float = t.car_top_mps * (1.0 if s.game.level.on_road(here) else t.car_rough)
	if power > 0.0 and power < 1.0:
		top *= lerpf(.4, 1.0, power)
	var speed := st.car_speed
	if cmd.jump_held:
		speed = move_toward(speed, 0.0, 16.0 * delta)
	elif move.y > 0.0 and power > 0.0:
		speed = move_toward(speed, top * move.y, (t.car_accel * power if speed >= 0.0 else t.car_brake) * delta) if speed < top else move_toward(speed, top, 6.0 * delta)
	elif move.y < 0.0 and (power > 0.0 or speed > 0.0):
		speed = move_toward(speed, -6.0 if power > 0.0 else 0.0, (t.car_brake if speed > 0.0 else t.car_accel * power) * delta)
	else:
		speed = move_toward(speed, 0.0, (3.5 if st.car_stall == 0.0 or speed > 0.0 else 9.0) * delta)
	# The faster, the less the wheels turn. So far, for so long a truck, that it gets round as tight a bend as a small car.
	var turn: float = clampf(move.x + c.pulls(), -1, 1) * lerpf(.75, .136, clampf(absf(speed) / float(t.car_top_mps), 0, 1))
	st.lie_yaw = wrapf(st.lie_yaw - tan(turn) * speed / BASE * delta, -PI, PI)
	var ahead := Basis(Vector3.UP, st.lie_yaw) * Vector3.FORWARD
	var going := ahead * speed + st.car_drift
	if st.car_spin != 0.0:  # turning on the spot does not change which way it goes
		st.lie_yaw = wrapf(st.lie_yaw + st.car_spin * delta, -PI, PI)
		st.car_spin = move_toward(st.car_spin, 0.0, k.spin_fades * delta)
		ahead = Basis(Vector3.UP, st.lie_yaw) * Vector3.FORWARD
	var left := going - ahead * going.dot(ahead)
	going -= left - left.move_toward(Vector3.ZERO, k.tyre_grip * delta)
	var way := c._meet_walls(s, going, delta)
	going = way[1]
	# Over the ground.
	var fall := s.velocity.y
	var flat: Vector3 = way[0] / delta
	s.velocity = flat
	s.velocity.y = 0.0 if st.on_floor else fall - Tuning.movement().gravity * delta
	s.move_and_slide()
	st.on_floor = s.is_on_floor()
	st.air_time = 0.0 if st.on_floor else st.air_time + delta
	# What the wheels ran into takes speed away too.
	var real := Vector3(s.velocity.x, 0, s.velocity.z)
	var lost := flat - real
	if lost.length() > .3 and flat.dot(lost) > 0.0:
		for i in s.get_slide_collision_count():
			var hit := s.get_slide_collision(i)
			var n: Vector3 = hit.get_normal()
			if n.y < .6:
				going = c._bounce(s, going, (n * Vector3(1, 0, 1)).normalized(), hit.get_position(), hit.get_collider(), hit.get_collider_shape_index(), true)[0]
				break
	st.car_speed = going.dot(ahead)
	st.car_drift = going - ahead * st.car_speed
	if st.car_drift.length() < .02:
		st.car_drift = Vector3.ZERO
	s.velocity = Vector3(going.x, s.velocity.y, going.z)


## Moves the car's box along and works out what it runs into: [how far it gets, the speed it goes on with].
func _meet_walls(s: Soldier, going: Vector3, delta: float) -> Array:
	var gone_ := Vector3.ZERO
	var left := delta
	var skip: Array[RID] = [body.get_rid(), s.get_rid()]
	var ask := PhysicsTestMotionParameters3D.new()
	ask.recovery_as_collision = true
	ask.max_collisions = 6
	ask.margin = .02
	var got := PhysicsTestMotionResult3D.new()
	var turned := stance(s.global_position, s.state.lie_yaw)
	var lift := 0.0
	for i in 5:
		var step_ := going * left
		if step_.length() < .0001 and s.state.car_spin == 0.0:
			break
		ask.from = Transform3D(turned, s.global_position + gone_ + Vector3.UP * lift)
		ask.motion = step_
		ask.exclude_bodies = skip
		if not PhysicsServer3D.body_test_motion(_shell.get_rid(), ask, got):
			gone_ += step_
			break
		# Of all it touches, what it goes into the fastest; along a flat wall, the middle of where they meet.
		var best := -1
		var most := -INF
		for j in got.get_collision_count():
			var n := got.get_collision_normal(j)
			if n.y > .6:
				continue
			var v := going + (Vector3.UP * s.state.car_spin).cross(got.get_collision_point(j) - s.global_position)
			var into := -v.dot((n * Vector3(1, 0, 1)).normalized())
			if into > most:
				most = into
				best = j
		if best < 0:  # only the ground, which the wheels see to
			if lift > 0.0:
				gone_ += step_
				break
			lift = .3
			continue
		var n := got.get_collision_normal(best)
		var spot := Vector3.ZERO
		var count := 0
		for j in got.get_collision_count():
			if got.get_collision_normal(j).dot(n) > .98:
				spot += got.get_collision_point(j)
				count += 1
		spot /= count
		n = (n * Vector3(1, 0, 1)).normalized()
		var what := got.get_collider(best)
		var travel := got.get_travel() * Vector3(1, 0, 1)
		var after := _bounce(s, going, n, spot, what, got.get_collider_shape(best))
		going = after[0]
		if after[1]:  # it gave way
			skip.append(got.get_collider_rid(best))
			continue
		gone_ += travel
		left *= clampf(1.0 - got.get_collision_safe_fraction(), 0, 1)
	return [gone_, going]


## What meeting something solid does to the car's speed and turning: [the speed it goes on with, whether that gave way].
## `n` points from it to the car, level with the ground. Tells the match how hard it was. The wheels do not spin the car.
func _bounce(s: Soldier, going: Vector3, n: Vector3, spot: Vector3, what: Object, shape: int, wheels := false) -> Array:
	var t := Tuning.crash()
	var st := s.state
	var arm := (spot - s.global_position) * Vector3(1, 0, 1)
	var there := going + (Vector3.UP * st.car_spin).cross(arm)
	var other: Car = what.get_meta("car") if what and what.has_meta("car") else null
	var od := other.driver() if other else null
	if od:
		there -= od.velocity * Vector3(1, 0, 1)
	var into := -there.dot(n)
	if into <= 0.0:
		return [going, false]
	var slip := there + n * into
	var h := Impact.new()
	h.car = id
	h.into = into
	h.along = slip.length()
	h.tier = Impact.tier_of(into)
	h.at = spot
	h.normal = n
	h.velocity = there
	h.surface = "car" if other else what.get_meta("surface", "hard") if what else "hard"
	var turn := Basis(Vector3.UP, st.lie_yaw).inverse()
	h.local = turn * (spot - s.global_position)
	h.zone = Impact.zone_of(h.local, turn * n)
	h.key = [what.get_instance_id() if what else 0, shape]
	var thing: Breakable = what.get_meta("breakable") if what and what.has_meta("breakable") else null
	if thing and into >= t.break_speed and not thing.broken:
		h.broke = s.game.level.breakables.find(thing)
		s.crashed.emit(h)
		return [going * (1.0 - t.break_slows), true]
	# A blow at the point of contact, and what friction there adds: both slow the car, and turn it if off its middle.
	var lever := 0.0 if wheels else arm.cross(n).y
	var ease := 1.0 + lever * lever / GYRE * t.spin
	var blow := (1.0 + (t.bounce if h.tier > Impact.Tier.SCRAPE else 0.0)) * into / ease
	if od:
		blow *= .5
	var push := n * blow
	if slip.length() > .05:
		push -= slip.normalized() * minf(blow * t.scrape_grip, slip.length())
	if not wheels:
		st.car_spin = clampf(st.car_spin + arm.cross(push).y / GYRE * t.spin, -t.most_spin, t.most_spin)
	h.push = push
	if h.tier >= Impact.Tier.MEDIUM:
		st.car_stall = maxf(st.car_stall, remap(minf(into, 23.0), t.medium, 23.0, t.stall_medium, t.stall_heavy))
	if h.tier > Impact.Tier.SCRAPE or h.along > SCRAPES:
		if other:
			h.other = other.id
		s.crashed.emit(h)
	return [going + push, false]
