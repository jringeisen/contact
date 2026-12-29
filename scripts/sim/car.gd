class_name Car
extends RefCounted
## An open four-seat car in Closing Ground. While someone drives, the car is wherever its driver is: their own
## computer moves it at once and can play the drive again, as it does walking. The car itself only
## remembers where it was left and how much it can still take.

const SEATS := [Vector3(-.40, .49, .22), Vector3(.41, .49, .24), Vector3(-.25, .49, 1.44), Vector3(.25, .49, 1.44)]  ## feet; the driver first
const HALF := Vector3(.84, .50, 1.9)  ## of the body, which is solid
const MIDDLE := .78  ## its height above the ground
const RADIUS := .88  ## of what the driver is moved with
const TALL := 1.9
const BASE := 2.23  ## metres between the axles
const LAYER := 8

var royale: Royale
var id := 0
var at := Vector3.ZERO  ## when nobody drives
var yaw := 0.0
var health := 600.0
var gone := false
var body: StaticBody3D  ## what people walk against
var _hit_wait := {}  ## Soldier -> tick until which they are not run over again


func _init(p_royale: Royale, p_id: int, p_at: Vector3, p_yaw: float) -> void:
	royale = p_royale
	id = p_id
	at = p_at
	yaw = p_yaw
	health = Tuning.royale().car_health
	body = StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = HALF * 2
	c.shape = s
	c.position.y = MIDDLE
	body.add_child(c)
	royale.game.add_child(body)
	settle()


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
	var right: Vector3 = (side * 1.6 + Vector3.UP * (h.call(side * .8) - h.call(-side * .8))).normalized()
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
		return Transform3D(stance(p, d.state.lie_yaw), p)
	return place()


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
	var spot := here.origin + Vector3.UP * 1.5
	for off: Vector3 in [Vector3(side * 1.5, .15, .2), Vector3(-side * 1.5, .15, .2), Vector3(side * 1.5, .6, .2), Vector3(-side * 1.5, .6, .2), Vector3(0, .3, 2.7), Vector3(0, .3, -2.7)]:
		var p := flat * off
		p.y = maxf(p.y, royale.game.level.floor_at(p) + .08)
		if s.fits(p, Soldier.STAND_HEIGHT) and royale.game.clear(here.origin + Vector3.UP * 1.2, p + Vector3.UP * 1.0):
			spot = p
			break
	s.climb_out(spot)
	settle()
	if was_driver:
		royale.game.car_moved.emit(self)


## Host: runs people over, and keeps the body with the driver.
func step(_delta: float) -> void:
	var d := driver()
	if d == null or gone:
		return
	at = d.global_position
	yaw = d.state.lie_yaw
	settle()
	if speed() < 5.0:
		return
	var into := place().affine_inverse()
	for s in royale.game.soldiers:
		if s.state.team == d.state.team or not s.state.on_foot() or s.state.in_car() or _hit_wait.get(s, 0) > royale.game.tick:
			continue
		var p := into * s.global_position
		if absf(p.x) < HALF.x + .45 and absf(p.z) < HALF.z + .6 and absf(p.y) < 1.4:
			_hit_wait[s] = royale.game.tick + 40
			royale.game.apply_damage(s, d, speed() * float(Tuning.royale().car_ram), false, "car", place().origin)


## How far along a ray the body is, or INF.
func meet(from: Vector3, dir: Vector3) -> float:
	if gone:
		return INF
	var into := place().affine_inverse()
	var a := into * from - Vector3(0, MIDDLE - .12, 0)
	var way := into.basis * dir
	var near := 0.0
	var far := INF
	for i in 3:
		var h := HALF[i]
		if absf(way[i]) < 1e-6:
			if absf(a[i]) > h:
				return INF
			continue
		var p := (-h - a[i]) / way[i]
		var q := (h - a[i]) / way[i]
		near = maxf(near, minf(p, q))
		far = minf(far, maxf(p, q))
	return near if near <= far and near > 0.0 else INF


## Host.
func hurt(amount: float, by: Soldier) -> void:
	if gone:
		return
	health -= amount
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

## One tick at the wheel. The driver's own body, made wider, is what moves.
static func drive(s: Soldier, cmd: PlayerCommand, delta: float) -> void:
	var t := Tuning.royale()
	var st := s.state
	var move := cmd.move.limit_length(1.0)
	var here := s.global_position
	var top: float = t.car_top_mps * (1.0 if s.game.level.on_road(here) else t.car_rough)
	var speed := st.car_speed
	if cmd.jump_held:
		speed = move_toward(speed, 0.0, 16.0 * delta)
	elif move.y > 0.0:
		speed = move_toward(speed, top * move.y, (t.car_accel if speed >= 0.0 else t.car_brake) * delta) if speed < top else move_toward(speed, top, 6.0 * delta)
	elif move.y < 0.0:
		speed = move_toward(speed, -6.0, (t.car_brake if speed > 0.0 else t.car_accel) * delta)
	else:
		speed = move_toward(speed, 0.0, 3.5 * delta)
	# The faster, the less the wheels turn.
	var turn: float = move.x * lerpf(.60, .10, clampf(absf(speed) / float(t.car_top_mps), 0, 1))
	st.lie_yaw = wrapf(st.lie_yaw - tan(turn) * speed / BASE * delta, -PI, PI)
	var ahead := Basis(Vector3.UP, st.lie_yaw) * Vector3.FORWARD
	if absf(speed) > .1:
		speed = _bump(s, ahead * signf(speed), speed)
	var fall := s.velocity.y
	s.velocity = ahead * speed
	s.velocity.y = 0.0 if st.on_floor else fall - Tuning.movement().gravity * delta
	s.move_and_slide()
	st.on_floor = s.is_on_floor()
	st.air_time = 0.0 if st.on_floor else st.air_time + delta
	# What it ran into takes the speed away.
	var real := Vector3(s.velocity.x, 0, s.velocity.z).dot(ahead)
	if absf(real) < absf(speed) - .3:
		speed = real
	st.car_speed = speed


## Feels ahead with both corners of the bumper.
static func _bump(s: Soldier, way: Vector3, speed: float) -> float:
	var side := way.cross(Vector3.UP)
	var space := s.get_world_3d().direct_space_state
	for x: float in [-.75, .75]:
		var from := s.global_position + Vector3.UP * .75 + side * x
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * (HALF.z + .15 + absf(speed) / 60.0), Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS))
		if hit and hit.normal.y < .6:
			return 0.0
	return speed
