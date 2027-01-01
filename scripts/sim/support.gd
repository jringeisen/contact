class_name Support
extends RefCounted
## A reward for kills in a row, once it has been called in: a recon sweep, an airstrike,
## a helicopter or a barrage. The Match steps it. Where it flies follows from the time
## alone, so every computer in the round shows it in the same place.

enum Kind { RECON, AIRSTRIKE, HELICOPTER, BARRAGE }

const KEYS := ["recon", "airstrike", "helicopter", "barrage"]  ## in the tuning file, and as a cause of death
const NAMES := ["Recon sweep", "Airstrike", "Attack helicopter", "Artillery barrage"]
const INDOOR_NAMES := ["Recon sweep", "Drone strike", "Gun drone", "Bunker busters"]  ## in a level with a roof over all of it
const HOW := ["airstrike", "helicopter", "minigun", "barrage"]  ## deaths these cause
const TICKS := 60.0

# The helicopter, and the shape bullets can hit. Its round is `circle` in the level.
const PACE := 9.0  ## metres a second
const ARRIVE := 4.0  ## seconds to fly in, and to leave
const NOSE := 3.2
const TAIL := 5.6
const GIRTH := 1.25
const GUN_BELOW := 1.5

# The gunner's place at the right-hand door, in the helicopter's own space.
const MOUNT := Vector3(1.35, -.15, -.95)  ## what the minigun turns on
const EYE_BEHIND := Vector3(0, .30, .80)  ## the eye from there, turned with the gun
const SWING := 1.5  ## radians the gun turns to either side of straight out
const DRONE_MOUNT := Vector3(0, -.78, -.2)  ## the same under a gun drone
const DRONE_SEES := 9.0  ## how far from its target an attack drone finds people
const LOWEST := -1.25
const HIGHEST := .20


## A bomb or shell on its way down.
class Falling:
	var at: Vector3  ## where it lands
	var lands: int  ## on this tick
	var by: Soldier
	var kind: Kind


var id := 0
var kind := Kind.RECON
var owner: Soldier
var began := 0  ## tick
var at := Vector3.ZERO  ## the airstrike's target
var along := Vector3.RIGHT  ## and the way its bombs run
var health := 0.0
var crewed := false  ## its owner rides along and fires the minigun

var _next := 0.0  ## seconds after it began at which it does its next thing
var _done := 0  ## sweeps or shells so far
var _target: Soldier
var _look := 0.0
var _wait := 0.0
var _burst := 0


static func name_of(k: int, indoors: bool) -> String:
	return INDOOR_NAMES[k] if indoors else NAMES[k]


## What to call a cause of death, or "" if it is none of these.
static func cause(how: String, indoors: bool) -> String:
	if indoors and how in HOW:
		return {"airstrike": "attack drone", "helicopter": "gun drone", "minigun": "gun drone", "barrage": "bunker buster"}[how]
	return how if how in HOW else ""


## Under a roof a drone does the helicopter's work: smaller, slower, and it comes down from the roof.
func small() -> bool:
	return owner.game.level.indoors


func mount() -> Vector3:
	return DRONE_MOUNT if small() else MOUNT


static func kills_for(k: int) -> int:
	return int(Tuning.streaks()[KEYS[k] + "_kills"])


func start(m: Match) -> void:
	var t := Tuning.streaks()
	health = t.helicopter_health
	_next = t.barrage_delay
	if kind == Kind.AIRSTRIKE:
		var n := int(t.airstrike_bombs)
		var near := []
		if small():
			near = _enemies(m).filter(func(s: Soldier) -> bool: return s.global_position.distance_to(at) < DRONE_SEES and m.clear(at + Vector3.UP * 1.2, s.heart(.7)))
		for i in n:
			var spot := at + along * (i - (n - 1) / 2.0) * float(t.airstrike_spacing) * (.6 if small() else 1.0)
			if i < near.size():  # a drone flies at someone it can see from where it was sent
				spot = near[i].global_position + near[i].velocity * float(t.airstrike_delay) * .35
			m.drop(self, spot, t.airstrike_delay + i * t.airstrike_gap)


## Seconds from the call to the end.
func lasts() -> float:
	var t := Tuning.streaks()
	match kind:
		Kind.RECON:
			return t.recon_time
		Kind.AIRSTRIKE:
			return t.airstrike_delay + t.airstrike_bombs * t.airstrike_gap + 3.0
		Kind.HELICOPTER:
			return (t.gunner_time if crewed else t.helicopter_time) + ARRIVE * 2
	return t.barrage_delay + t.barrage_shells * t.barrage_gap + t.barrage_fall


func age(tick: float) -> float:
	return (tick - began) / TICKS


## The helicopter's place at a tick.
func place(tick: float) -> Vector3:
	var a := age(tick)
	var circle: Vector3 = owner.game.level.circle
	var angle := (PI if owner.state.team == 0 else 0.0) + (PACE * .45 if small() else PACE) * a / ((circle.x + circle.z) / 2)
	var away := 1 - smoothstep(0, ARRIVE, a) + smoothstep(lasts() - ARRIVE, lasts(), a)
	if small():
		return Vector3(cos(angle) * circle.x, circle.y + away * 7, sin(angle) * circle.z)
	return Vector3(cos(angle) * circle.x, circle.y + away * 12, sin(angle) * circle.z) * Vector3(1 + away * 2.5, 1, 1 + away * 2.5)


## And the way it points, nose along -z.
func pose(tick: float) -> Transform3D:
	var here := place(tick)
	var go := place(tick + 3) - place(tick - 3)
	var flat := Vector3(go.x, 0, go.z)
	return Transform3D(Basis.looking_at(flat.normalized()) * Basis(Vector3.RIGHT, -.09) if flat.length() > .001 else Basis.IDENTITY, here)


## The way someone looks straight out of the gunner's door.
func door_yaw(tick: float) -> float:
	var out := pose(tick).basis.x
	return atan2(-out.x, -out.z)


## The nearest the gun can turn to a direction, as (yaw, pitch).
func hold_aim(yaw: float, pitch: float, tick: float) -> Vector2:
	var door := door_yaw(tick)
	return Vector2(wrapf(door + clampf(angle_difference(door, yaw), -SWING, SWING), -PI, PI), clampf(pitch, LOWEST, HIGHEST))


## The minigun as it points at a tick. Its line of fire is the gunner's line of sight.
func gun_pose(tick: float, yaw: float, pitch: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), pose(tick) * mount())


func gunner_eye(tick: float, yaw: float, pitch: float) -> Vector3:
	return gun_pose(tick, yaw, pitch) * EYE_BEHIND


## Whether the gunner may fire: from halfway through the way in until it turns for home.
func gun_live(tick: float) -> bool:
	var a := age(tick)
	return a > ARRIVE * .5 and a < lasts() - ARRIVE


## Seconds the gunner has left.
func ride_left(tick: float) -> float:
	return maxf(0.0, lasts() - ARRIVE - age(tick))


## How far along a ray it is hit, or INF.
func meet(from: Vector3, dir: Vector3, tick: float) -> float:
	if kind != Kind.HELICOPTER:
		return INF
	var p := pose(tick)
	var near := Geometry3D.get_closest_points_between_segments(from, from + dir * 1200.0, p * Vector3(0, 0, -.7 if small() else -NOSE), p * Vector3(0, 0, .7 if small() else TAIL))
	return from.distance_to(near[0]) if near[0].distance_to(near[1]) < (.75 if small() else GIRTH) else INF


## Host only. Returns true when it is over.
func step(m: Match, delta: float) -> bool:
	var a := age(m.tick)
	var t := Tuning.streaks()
	match kind:
		Kind.RECON:
			if a >= _done * maxf(.5, t.recon_sweep):
				_done += 1
				_tell_bots(m)
		Kind.HELICOPTER:
			if owner.ride() == self and a >= lasts() - ARRIVE:
				m.put_down(owner)
			elif a > ARRIVE and a < lasts() - ARRIVE and (owner.ride() != self or m.brains.get(owner) is BotBrain):
				_hunt(m, delta)  # nobody at the minigun, or a bot in place of someone who left
		Kind.BARRAGE:
			if a >= _next - t.barrage_fall and _done < int(t.barrage_shells):
				_done += 1
				_next += t.barrage_gap
				m.drop(self, _pick_ground(m), t.barrage_fall)
	return a >= lasts()


## Bots have no map to look at, so each hears where the nearest enemy is.
func _tell_bots(m: Match) -> void:
	for s in m.soldiers:
		if s.state.team != owner.state.team or not s.state.on_foot() or not m.brains.get(s) is BotBrain:
			continue
		var near: Soldier = null
		for o in m.soldiers:
			if o.state.team != s.state.team and o.state.on_foot() and not o.has_specialty("quiet") and (near == null or o.global_position.distance_to(s.global_position) < near.global_position.distance_to(s.global_position)):
				near = o
		if near:
			m.brains[s].hear(near.global_position, near.state.team, 60.0)


## Enemies who have been back for long enough to be fair game.
func _enemies(m: Match) -> Array:
	return m.soldiers.filter(func(s: Soldier) -> bool:
		return s.state.team != owner.state.team and s.state.on_foot() and m.tick - s.born > Tuning.streaks().spare_after_spawn * TICKS)


## Near an enemy in the open, or anywhere outdoors if there is none.
func _pick_ground(m: Match) -> Vector3:
	var t := Tuning.streaks()
	var open := _enemies(m).filter(func(s: Soldier) -> bool: return _outdoors(m, s.global_position))
	var spot := Vector3.ZERO
	for i in 12:
		if open and i < 6:
			var s: Soldier = open[randi() % open.size()]
			var lead := Vector3(s.velocity.x, 0, s.velocity.z) * float(t.barrage_fall) * .5
			spot = s.global_position + lead + Vector3(randfn(0, 1), 0, randfn(0, 1)) * float(t.barrage_scatter)
		else:
			spot = m.level.patrol_points[randi() % m.level.patrol_points.size()]
		if _outdoors(m, spot):
			break
	return spot


## Open sky for some way round, so that nothing comes in by a skylight.
func _outdoors(m: Match, at: Vector3) -> bool:
	for off: Vector3 in [Vector3.ZERO, Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
		if not m.open_sky(at + off + Vector3.UP * 4.5):
			return false
	return true


## Looks for someone to shoot at, and fires in bursts.
func _hunt(m: Match, delta: float) -> void:
	var t := Tuning.streaks()
	var gun := pose(m.tick) * (DRONE_MOUNT if small() else Vector3(0, -GUN_BELOW, -NOSE + .6))
	_look -= delta
	if _look <= 0.0:
		_look = .2
		var best: Soldier = null
		for s: Soldier in _enemies(m):
			var at := s.heart(.7)
			if m.sees(gun, at):
				if s == _target:
					best = s
					break
				if best == null or gun.distance_to(s.global_position) < gun.distance_to(best.global_position):
					best = s
		if best != _target and best:
			_wait = maxf(_wait, t.helicopter_reaction)
			_burst = 0
		_target = best
	_wait -= delta
	if _target == null or not _target.state.alive or _wait > 0.0:
		return
	_burst += 1
	_wait += 1.0 / maxf(1.0, t.helicopter_rounds_s)
	if _burst >= int(t.helicopter_burst):
		_burst = 0
		_wait = t.helicopter_pause
	var to := _target.heart(.55) - gun
	var loose := deg_to_rad(t.helicopter_spread_deg)
	var dir := (Basis.looking_at(to.normalized()) * Basis.from_euler(Vector3(randfn(0, loose), randfn(0, loose), 0))) * Vector3.FORWARD
	var hit := m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(gun, gun + dir * m.level.eye_reach, Soldier.LAYER_WORLD))
	var reach := gun.distance_to(hit.position) if hit else m.level.eye_reach
	var victim: Soldier = null
	for s in m.soldiers:
		if s.state.team != owner.state.team and s.state.on_foot():
			var d := Soldier._meet_body(gun, dir, s.global_position, s.height(), s.lie(), 0.0, s.head())
			if d < reach:
				reach = d
				victim = s
	m.support_fired.emit(self, gun, gun + dir * reach, hit.normal if hit and not victim else -dir, "body" if victim else (hit.collider.get_meta("surface", "hard") if hit else "none"))
	if victim:
		m.apply_damage(victim, owner, t.helicopter_damage, false, "helicopter", gun)
