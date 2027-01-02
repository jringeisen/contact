class_name Match
extends Node3D
## Owns the rules of a round: who is playing, spawning, damage and score.
## Knows nothing about cameras, menus or sound. In a networked version this is
## the part that would run on the host.

signal killed(victim: Soldier, killer: Soldier, headshot: bool, how: String)  ## how: shot, grenade, melee, train and so on
signal assisted(helper: Soldier, victim: Soldier)
signal hit_landed(shooter: Soldier, victim: Soldier, headshot: bool, lethal: bool, amount: float)
signal spawned(soldier: Soldier)
signal finished(winner: int)
signal point_changed(point: ControlPoint, team: int, by: Array)  ## team is -1 when it was only lost; `by` stood on it
signal grenade_thrown(grenade: Grenade)
signal smoke_began(smoke: Smoke)
signal flash_burst(at: Vector3)
signal blinded(soldier: Soldier, seconds: float)
signal exploded(at: Vector3, size: float)  ## size 1 is a frag grenade
signal reward_earned(soldier: Soldier, kind: int)
signal support_called(sup: Support)
signal support_ended(sup: Support, by: Soldier)  ## `by` shot it down, or null
signal support_hit(shooter: Soldier, down: bool)
signal support_hurt(sup: Support)  ## one with a gunner in it has lost health
signal support_fired(sup: Support, from: Vector3, to: Vector3, normal: Vector3, kind: String)
signal incoming(f: Support.Falling)
signal rocket_launched(rocket: Rocket)
signal rocket_ended(rocket: Rocket, how: Rocket.End, normal: Vector3)
signal waded(soldier: Soldier, loud: bool)  ## a stride through water, or a jump into it
signal car_moved(c: Car)  ## left somewhere, or hurt
signal car_wrecked(c: Car)
signal impact(hit: Impact)  ## a car ran into something, or someone
signal car_back(c: Car)  ## whole again, where it stood at first
signal plate_dropped(plate: Array)  ## a row of `plates`
signal plate_taken(plate: Array, by: Soldier)  ## by nobody when its time was up
signal traded(soldier: Soldier, kind: int)  ## two rewards for this one, see trade
signal ticked  ## after everyone has moved

const STRIDE := 1.3  ## metres waded for each splash
const LEAFY := 3.0  ## metres within which leaves hide nobody
const WADE_QUIET := 1.7  ## m/s through water that nobody hears

const PLATES := 2  ## of armor that someone with that tool of an operation has in each life, and can carry
const PLATE_LIES := 25  ## seconds that one from a fallen enemy can be taken
const PLATE_REACH := 1.4

const REMEMBER := 24  ## ticks of past positions kept, so .4 s of delay is made up for

var level: Level
var soldiers: Array[Soldier] = []
var brains := {}  ## Soldier -> object with command(delta) -> PlayerCommand
var grenades: Array[Grenade] = []  ## live ones
var smokes: Array[Smoke] = []
var rockets: Array[Rocket] = []  ## in the air
var steps_heard := 0.0  ## metres at which bots hear someone run, on levels that carry it less far (see Level.step_reach)
var devices := Devices.new(self)  ## what specialties leave about
var supports: Array[Support] = []  ## called in and not over yet
var falling: Array = []  ## Support.Falling
var plates: Array = []  ## of fallen enemies: [where, the tick it is gone, who may take it, whether it is a pack of Supply]
var score := [0, 0]
var points: Array[ControlPoint] = []  ## to capture; none when kills score
var royale: Royale  ## the rules of Closing Ground, in that mode
var sides := ["us", "russia"]  ## which side each team is; keys of Sides.ALL
var score_limit := 30
var practice := false  ## the live range: only fighting, nothing to earn, over after Modes.RANGE_S
var over := false
var last_blast := Vector3.INF  ## where the newest explosion was
var last_ram: Impact  ## the newest time a car hit someone
var tick := 0
var was_now := 0.0  ## what `now` was a tick ago
var salt := randi()  ## makes the scatter of shots differ between rounds
var _support_count := 0
var _until_score := 0.0
var past := {}  ## Soldier -> their last [feet, height, lie, head], newest last
var _strides := {}  ## Soldier -> metres waded since the last splash
var rescues := 0  ## times the out-of-bounds safety net was needed (should stay 0)


func add_soldier(p_name: String, team: int, bot: bool, weapon: WeaponStats = null, sidearm: WeaponStats = null) -> Soldier:
	var s := Soldier.new()
	s.setup(self, soldiers.size(), p_name, team, bot, weapon if weapon else WeaponStats.from_table("m4"),
			sidearm if sidearm else WeaponStats.from_table("glock"))
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	soldiers.append(s)
	past[s] = []
	s.crashed.connect(car_crash)
	add_child(s)
	return s


## Gives someone what they brought to this round.
func outfit(s: Soldier, kit: Dictionary) -> void:
	kit = fair(kit)
	s.kit = kit
	if s.has_tool("airstrike"):
		s.state.rewards[Support.Kind.AIRSTRIKE] += 1


## What of a kit counts here: on the live range nothing that is paid for each time.
func fair(kit: Dictionary) -> Dictionary:
	if not practice:
		return kit
	kit = kit.duplicate()
	kit["throw"] = "frag"
	return kit


## Until the live range is over.
func seconds_left() -> float:
	return maxf(0.0, Modes.RANGE_S - now() / 60.0)


## One of Modes.ALL. Set before anyone spawns, once there is a level.
func set_mode(mode: String) -> void:
	points.clear()
	royale = null
	practice = mode == "range"
	for one in level.breakables:
		one.mend()
	if mode == "royale":
		royale = Royale.new(self)
		score = []
		score.resize(Royale.SQUADS)
		score.fill(0)
	if mode == "points":
		for p: Array in level.points:
			points.append(ControlPoint.new(points.size(), p[0], p[1]))
	_until_score = Tuning.points().score_every


func respawn(s: Soldier) -> void:
	if royale:
		s.born = tick
		s.spawn(royale.rider_at(s, tick), 0.0)
		s.fly_in()
		spawned.emit(s)
		return
	var spot := _pick_spawn(s)
	s.state.streak = 0
	s.born = tick
	s.spawn(spot.origin, spot.basis.get_euler().y)
	spawned.emit(s)


## Closing Ground: someone whose squad has called for them jumps, with empty hands.
func come_back(s: Soldier, at: Vector3, yaw: float) -> void:
	s.born = tick
	s.spawn(at, yaw)
	s.jump_in()
	royale.came(s)
	spawned.emit(s)


## Where someone's feet were, how tall they stood and how they lay (see Soldier.lie) at a tick, or now if it is -1.
func where(s: Soldier, at: float) -> Array:
	var trail: Array = past.get(s, [])
	if at < 0.0 or trail.is_empty():
		return [s.feet(), s.height(), s.lie(), s.head()]
	var i := clampf(trail.size() - 1 - (tick - 1 - at), 0, trail.size() - 1)
	var a: Array = trail[floori(i)]
	var b: Array = trail[ceili(i)]
	if a[0].distance_to(b[0]) > 3.0:  # a spawn, not a step
		return b
	var lay: Vector3 = b[2] if i - floorf(i) >= .5 else a[2]
	return [a[0].lerp(b[0], i - floorf(i)), lerpf(a[1], b[1], i - floorf(i)), lay, a[3].lerp(b[3], i - floorf(i))]


func _physics_process(delta: float) -> void:
	was_now = now()
	tick += 1
	if level.train:
		level.train.be(now(), salt)
	take_along()
	if not over:
		level.keep_time(tick)
		_step(delta)
		for s: Soldier in past:
			past[s].append([s.feet(), s.height(), s.lie(), s.head()])
			if past[s].size() > REMEMBER:
				past[s].pop_front()
	ticked.emit()


func _step(delta: float) -> void:
	_clear_eyes(delta)
	for s in soldiers:
		if s.state.alive:
			var brain = brains.get(s)
			if brain is RemoteBrain:
				for cmd: PlayerCommand in brain.due(s):
					s.step(cmd, delta)
			elif brain:
				var cmd: PlayerCommand = brain.command(delta)
				if s.state.move == PlayerState.Move.ABOARD and brain is BotBrain:
					cmd = PlayerCommand.new()  # it sits still until it is put down
				s.step(cmd, delta)
			if s.state.move != PlayerState.Move.ABOARD and not s.state.flying() and not level.has_room(s.global_position):
				rescues += 1
				if royale:
					var hurt := s.state.wounded
					s.alight(royale.ground_near(s.global_position), s.state.yaw)
					s.state.wounded = hurt
				else:
					respawn(s)
			elif s.state.on_foot() and level.deadly(s.global_position):
				apply_damage(s, s, PlayerState.MAX_HEALTH * 10, false, "fall")
		else:
			if brains.get(s) is RemoteBrain:
				brains[s].due(s)  # what they press while down counts for nothing
			if royale:
				continue
			s.state.respawn_in -= delta
			if s.state.respawn_in <= 0.0:
				respawn(s)
	if level.train:  # some have just seen it a moment ago
		level.train.place(now())

	_step_water(delta)
	if over:
		return
	if practice and tick >= Modes.RANGE_S * 60:
		over = true
		finished.emit(-1)
		return
	if royale:
		royale.step(delta)
		if over:
			return
	_step_plates()
	devices.step(delta)
	if over:
		return
	if points:
		_step_points(delta)
		if over:
			return
	for sup: Support in supports.duplicate():
		if sup.step(self, delta):
			supports.erase(sup)
			support_ended.emit(sup, null)
	for f: Support.Falling in falling.duplicate():
		if tick >= f.lands:
			falling.erase(f)
			var t := Tuning.streaks()
			var key: String = Support.KEYS[f.kind]
			var rule := {"damage": t[key + "_damage"], "damage_at_edge": t[key + "_edge_damage"], "full_damage_m": t[key + "_full_m"], "radius_m": maxf(1.0, t[key + "_radius_m"])}
			explode(f.at, f.by, rule, key, f.kind == Support.Kind.BARRAGE)
	for r: Rocket in rockets.duplicate():
		var hit := r.step(self, delta)
		if hit or r.flown > Rocket.LEVEL_EDGE:
			_end_rocket(r, hit)
	for g: Grenade in grenades.duplicate():
		_carry(g)
		if g.step(delta):
			grenades.erase(g)
			go_off(g.kind, g.global_position, g.thrower)
			g.queue_free()


## An enemy they drop leaves a plate for someone who fits their own.
func _leave_plate(victim: Soldier, by: Soldier, pack := false) -> void:
	var from := victim.feet() + Vector3.UP * .5
	if pack:
		var beside := from + Basis(Vector3.UP, victim.state.yaw) * Vector3(.6, 0, 0)
		from = beside if clear(from, beside) else from + Vector3(.05, 0, 0)
	var down := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, Soldier.LAYER_WORLD))
	if down:
		plates.append([down.position, tick + PLATE_LIES * 60, by, pack])
		plate_dropped.emit(plates[-1])


func _step_plates() -> void:
	for p: Array in plates.duplicate():
		var by: Soldier = p[2]
		var near: bool = by.state.on_foot() and (p[3] or by.state.plates < PLATES) and by.feet().distance_to(p[0]) < PLATE_REACH
		if near and not p[3]:
			by.state.plates += 1
		if near or tick >= p[1]:
			plates.erase(p)
			plate_taken.emit(p, by if near else null)


func _step_points(delta: float) -> void:
	for p in points:
		p.here = [0, 0]
		var on := []
		for s in soldiers:
			if s.state.on_foot() and p.inside(s.global_position):
				p.here[s.state.team] += 1
				on.append(s)
		if p.step(delta) != ControlPoint.Change.NONE:
			point_changed.emit(p, p.team, on)
	_until_score -= delta
	if _until_score > 0.0:
		return
	_until_score += maxf(.1, Tuning.points().score_every)
	for p in points:
		if p.team >= 0:
			score[p.team] += 1
	if maxi(score[0], score[1]) >= score_limit and score[0] != score[1]:  # level, they play on
		over = true
		finished.emit(0 if score[0] > score[1] else 1)


## Wading is heard: by bots, who then know where it was, and it shows on the minimap of players. Going
## slowly or crouched makes no noise that carries.
func _step_water(delta: float) -> void:
	if level.water == -INF:
		return
	for s in soldiers:
		if not s.state.on_foot() or s.wading() < .25:
			_strides.erase(s)
			continue
		var speed := Vector2(s.velocity.x, s.velocity.z).length()
		var plunged := not _strides.has(s) and s.velocity.y < -2.0
		_strides[s] = _strides.get(s, 0.0) + speed * delta
		if _strides[s] < STRIDE and not plunged:
			continue
		_strides[s] = 0.0
		var loud := not s.has_specialty("quiet") and (plunged or speed > WADE_QUIET and s.state.crouch_amount < .5)
		waded.emit(s, loud)
		if loud:
			for other: Soldier in brains:
				if brains[other] is BotBrain and other.state.alive:
					brains[other].hear(s.global_position, s.state.team, Tuning.rounds().wade_heard_m)


func throw_grenade(by: Soldier, from: Vector3, speed: Vector3, fuse: float, kind := "frag") -> void:
	var g := Grenade.new()
	g.kind = kind
	g.thrower = by
	g.fuse = fuse
	g.velocity = speed
	g.water = level.water
	add_child(g)
	g.global_position = from
	g.reset_physics_interpolation()
	grenades.append(g)
	grenade_thrown.emit(g)


## One that lies or flies about in something that moves goes along, as people do.
func _carry(g: Grenade) -> void:
	if level.carriers.is_empty():
		return
	var on := Carrier.under(level.carriers, g.global_position, was_now)
	if on != g.rides:
		if g.rides:
			g.velocity += level.carriers[g.rides - 1].speed(was_now)
		if on and g.age > 0.0:  # thrown in there, its speed is within it already
			g.velocity -= level.carriers[on - 1].speed(was_now)
		g.rides = on
	if on:
		g.global_position += level.carriers[on - 1].at(now()) - level.carriers[on - 1].at(was_now)
	g.age += 1.0


## What a grenade does when its time is up.
func go_off(kind: String, at: Vector3, by: Soldier) -> void:
	match kind:
		"smoke":
			start_smoke(at + Vector3.UP * .9 if clear(at, at + Vector3.UP * 1.1) else at, tick)
		"flash":
			_flash(at, by)
		"decoy":
			devices.start_decoy(at, by)
		_:
			explode(at, by)


func start_smoke(at: Vector3, began: int) -> void:
	var s := Smoke.new(at, began)
	s.fit(get_world_3d())
	smokes.append(s)
	smoke_began.emit(s)


## Whether smoke hides one place from another.
func smoky(from: Vector3, to: Vector3) -> bool:
	for s in smokes:
		if s.hides(from, to, now()):
			return true
	return false


## Blinds enemies who can see it, and whoever threw it: longer close by and looking at it.
func _flash(at: Vector3, by: Soldier) -> void:
	flash_burst.emit(at)
	var rule := Shop.grenade("flash")
	for s in soldiers:
		if not s.state.on_foot() or (s.state.team == by.state.team and s != by):
			continue
		var to := at - s.eye()
		if to.length() > rule.radius_m or not clear(s.eye(), at + Vector3.UP * .1) or smoky(s.eye(), at):
			continue
		var facing := clampf((-s.view_basis().z).dot(to.normalized()) * 1.4 + .3, rule.from_behind, 1.0)
		var near := 1.0 - .7 * smoothstep(rule.full_m, rule.radius_m, to.length())
		s.state.blind = maxf(s.state.blind, rule.blind_s * facing * near)
		blinded.emit(s, s.state.blind)


## Eyes recover, and old smoke blows away.
func _clear_eyes(delta: float) -> void:
	for s in soldiers:
		s.state.blind = maxf(0.0, s.state.blind - delta)
	smokes = smokes.filter(func(s: Smoke) -> bool: return not s.over(now()))


## Fires what is in the launcher in hand. It leaves from the eye, so that it goes where the sights point.
func launch_rocket(by: Soldier, from: Vector3, way: Vector3) -> void:
	var r := Rocket.new(by, by.weapon, by.state.shots_fired, way)
	r.behind = clampf(tick - by.seen_at, 0, REMEMBER) if by.seen_at >= 0.0 else 0.0
	_add_rocket(r, from)


func _add_rocket(r: Rocket, from: Vector3) -> void:
	add_child(r)
	r.global_position = from
	r.reset_physics_interpolation()
	rockets.append(r)
	rocket_launched.emit(r)


func _end_rocket(r: Rocket, hit: Dictionary) -> void:
	rockets.erase(r)
	r.queue_free()
	if hit.is_empty():
		rocket_ended.emit(r, Rocket.End.GONE, Vector3.UP)
		return
	rocket_ended.emit(r, Rocket.End.BLAST if r.live() else Rocket.End.DUD, hit.normal)
	var rule := r.gun.rocket
	var foe: Soldier = hit.soldier
	if foe and foe.state.team != r.by.state.team:  # the thing itself, live or not
		last_blast = hit.at
		apply_damage(foe, r.by, rule.direct_damage, false, "rocket", hit.at)
	if not r.live():
		return
	if hit.support:
		hurt_support(hit.support, rule.air_damage, r.by)
	explode(hit.at + hit.normal * .15, r.by, {"damage": r.gun.damage_at(0), "damage_at_edge": rule.damage_at_edge, "full_damage_m": rule.full_damage_m, "radius_m": rule.radius_m}, "rocket")


## Moves on what carries people, and them with it.
func take_along() -> void:
	if level.carriers.is_empty():
		return
	level.hold(now())
	for s in soldiers:
		if s.state.rides and s.state.on_foot():
			s.global_position = level.carriers[s.state.rides - 1].at(now()) + s.state.ride_at


## The tick to draw what moves by itself at, between the last two.
func on_screen() -> float:
	return lerpf(was_now, now(), Engine.get_physics_interpolation_fraction())


## The tick that things in the air are seen at.
func now() -> float:
	return tick


## The tick that things in the air are at for someone who was looking at tick `seen`, or -1.
func sky_tick(seen: float) -> float:
	return clampf(seen, tick - REMEMBER, tick) if seen >= 0.0 else float(tick)


## Calls in something earned earlier. Nothing happens if there is none, or no place for it.
func use_reward(s: Soldier, kind: int) -> void:
	if over or not s.state.alive or s.state.rewards[kind] <= 0:
		return
	if kind == Support.Kind.HELICOPTER and s.state.move == PlayerState.Move.ABOARD:
		return
	var at := Vector3.ZERO
	var look := s.view_basis() * Vector3.FORWARD
	if kind == Support.Kind.AIRSTRIKE:
		at = strike_spot(s.eye(), look)
		if at == Vector3.INF:
			return
	s.state.rewards[kind] -= 1
	var sup := Support.new()
	_support_count += 1
	sup.id = _support_count
	sup.kind = kind as Support.Kind
	sup.owner = s
	sup.began = tick
	sup.at = at
	sup.along = strike_line(look)
	sup.crewed = kind == Support.Kind.HELICOPTER and not s.state.is_bot
	supports.append(sup)
	support_called.emit(sup)
	sup.start(self)
	if sup.crewed:
		s.board()


## The kind that can be had for two unused rewards of the kind below it, or -1. The lowest first.
static func trade_for(s: Soldier) -> int:
	for kind in Support.KEYS.size() - 1:
		if s.has_tool("trade") and s.state.rewards[kind] >= 2:
			return kind + 1
	return -1


func trade(s: Soldier) -> void:
	var kind := trade_for(s)
	if over or not s.state.alive or kind < 0:
		return
	s.state.rewards[kind - 1] -= 2
	s.state.rewards[kind] += 1
	traded.emit(s, kind)


## The use key; see Royale.
func use(s: Soldier) -> void:
	if royale and not over and s.state.alive:
		royale.use(s)


## The key that points something out to the squad; see Royale.
func mark(s: Soldier, seen: float) -> void:
	if royale and not over:
		royale.mark(s, seen)


## Someone has held the key for long enough; see Soldier._step_action.
func tended(s: Soldier) -> void:
	if royale and not over:
		royale.tended(s)


## A car hit something. Every collision of every vehicle comes through here, once it is measured.
func car_crash(hit: Impact) -> void:
	if royale == null or over or royale.cars[hit.car].heeded(hit):
		return
	if hit.victim >= 0:
		last_ram = hit
	if hit.broke >= 0:
		level.breakables[hit.broke].smash()
	impact.emit(hit)
	royale.cars[hit.car].struck(hit)


func hurt_car(c: Car, amount: float, by: Soldier) -> void:
	if not over:
		c.hurt(amount, by)


## Sets a gunner down where they got on, or at a safe place if that one is taken or watched.
func put_down(s: Soldier) -> void:
	var spot := Transform3D(Basis(Vector3.UP, s.left_yaw), s.left_at)
	var on_track := level.train != null and level.train.on_track(s.left_at)
	if s.left_at == Vector3.INF or on_track or _watched(s.left_at, s.state.team) or not s.fits(s.left_at, Soldier.STAND_HEIGHT, Soldier.LAYER_WORLD | Soldier.LAYER_SOLDIER):
		spot = _pick_spawn(s)
	s.alight(spot.origin, spot.basis.get_euler().y)


## Where on the ground an airstrike goes when called looking this way, or INF.
func strike_spot(eye: Vector3, look: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + look * 150.0, Soldier.LAYER_WORLD))
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit.position + hit.normal * .4
	at = level.inside(at)
	var down := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 60.0, Soldier.LAYER_WORLD))
	return down.position if down else Vector3.INF


## The bombs fall across the caller's view, so that they do not walk back towards them.
func strike_line(look: Vector3) -> Vector3:
	var side := look.cross(Vector3.UP)
	return side.normalized() if side.length() > .01 else Vector3.RIGHT


## Sends something down on a place. It goes off on whatever is on top there.
func drop(sup: Support, spot: Vector3, seconds: float) -> void:
	var f := Support.Falling.new()
	var top := level.inside(Vector3(spot.x, level.sky, spot.z))
	if level.indoors:  # from under the ceiling, and in the room it was meant for
		var middle := sup.at + Vector3.UP * 1.2
		if sup.kind == Support.Kind.AIRSTRIKE:
			var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(middle, Vector3(spot.x, middle.y, spot.z), Soldier.LAYER_WORLD))
			if wall:
				spot = wall.position.move_toward(middle, .5)
			top = level.inside(Vector3(spot.x, sup.at.y + 2.0, spot.z))
		elif not clear(top, Vector3(top.x, level.walk_top, top.z)):  # a room lower than the hall
			top.y = spot.y + 2.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (level.sky + 15.0), Soldier.LAYER_WORLD))
	f.at = hit.position + Vector3.UP * .1 if hit else Vector3(top.x, .1, top.z)
	f.lands = tick + roundi(seconds * Support.TICKS)
	f.by = sup.owner
	f.kind = sup.kind
	falling.append(f)
	incoming.emit(f)


func hurt_support(sup: Support, amount: float, by: Soldier) -> void:
	if over or sup.health <= 0.0 or sup not in supports:
		return
	sup.health -= amount
	support_hit.emit(by, sup.health <= 0.0)
	if sup.crewed:
		support_hurt.emit(sup)
	if sup.health <= 0.0:
		var gunner := sup.owner if sup.owner.ride() == sup else null
		supports.erase(sup)
		support_ended.emit(sup, by)
		if gunner:  # goes down with it
			apply_damage(gunner, by, PlayerState.MAX_HEALTH * 10, false, "shot_down")


func clear(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Soldier.LAYER_WORLD)).is_empty()


## Whether someone at one place can make out what is at the other: no wall, no smoke, and no leaves thick enough to
## hide a person. Leaves do not count within arm's reach.
func sees(from: Vector3, to: Vector3) -> bool:
	var mask := Soldier.LAYER_WORLD | (Soldier.LAYER_LEAVES if from.distance_to(to) > LEAFY else 0)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask)).is_empty() and not smoky(from, to)


func open_sky(from: Vector3) -> bool:
	return level.indoors or clear(from, Vector3(from.x, level.sky, from.z))


## Hurts enemies and whoever caused it, unless spared; less with distance, and not through walls.
func explode(at: Vector3, by: Soldier, rule := {}, how := "grenade", spare := false) -> void:
	last_blast = at
	var frag := rule if rule else Armory.equipment("frag")
	exploded.emit(at, frag.radius_m / Armory.equipment("frag").radius_m)
	devices.shake(at, frag.radius_m)
	var space := get_world_3d().direct_space_state
	if royale:
		for c in royale.cars:
			var d := c.gap(at)
			if d < frag.radius_m and not c.gone:
				c.hurt(remap(maxf(d, frag.full_damage_m), frag.full_damage_m, frag.radius_m, frag.damage, frag.damage_at_edge) * 2.5, by)
				if over:
					return
	for s in soldiers:
		if not s.state.on_foot() or s.sheltered() or (s.state.team == by.state.team and (s != by or spare)):
			continue
		var feet := s.feet()
		var core := [feet, feet + Vector3.UP * s.height()]
		if s.lying():
			core = [s.along_body(0.0), s.along_body(1.0)]
		elif s.state.in_car():  # the roof covers the rest
			core[0] = feet + Vector3.UP * Car.SHOWS
		var d := at.distance_to(Geometry3D.get_closest_point_to_segment(at, core[0], core[1]))
		if d >= frag.radius_m:
			continue
		for h: float in [.5, .9, .15]:
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .1, core[0].lerp(core[1], h), Soldier.LAYER_WORLD)
			if space.intersect_ray(ray).is_empty():
				apply_damage(s, by, remap(maxf(d, frag.full_damage_m), frag.full_damage_m, frag.radius_m, frag.damage, frag.damage_at_edge), false, how, at)
				break


## `from` is where it came from, if not the attacker's own position.
func apply_damage(victim: Soldier, attacker: Soldier, amount: float, headshot: bool, how := "shot", from := Vector3.INF) -> void:
	if over or not (victim.state.on_foot() or (victim.state.alive and how == "shot_down")):
		return
	var was_down := victim.state.wounded
	if was_down and how != "bled" and royale.just_fell(victim):
		return  # the rest of the same burst
	var hurt_by := victim.state.damaged_by
	var own := attacker == victim
	if not own:
		hurt_by[attacker.state.id] = hurt_by.get(attacker.state.id, 0.0) + amount
	var lethal := victim.take_damage(amount, attacker.eye() if from == Vector3.INF else from, how == "area", royale != null and royale.may_be_wounded(victim, how))
	if victim.state.action == PlayerState.Act.TEND and amount >= float(Tuning.royale().help_stopped_by):
		victim.stop_tending()
	if not own and (lethal or how != "helicopter"):  # it would never stop marking hits
		hit_landed.emit(attacker, victim, headshot, lethal, amount)
	if victim.state.wounded and not was_down:
		royale.note_down(victim, attacker, headshot, how)
	if lethal and was_down:  # it counts for whoever brought them down. Anyone else who finished them has helped.
		var d := royale.downs[victim] as Royale.Down
		royale.downs.erase(victim)
		if d.by != victim:
			attacker = d.by
			headshot = d.head
			how = d.how
		elif how == "bled":
			how = d.how
		own = attacker == victim
	if lethal:
		victim.state.respawn_in = Tuning.rounds().respawn_time
		if not own:  # your own grenade, or the train, costs you a life but gives nobody a point
			attacker.state.kills += 1
			if points.is_empty() and not practice:
				score[attacker.state.team] += 1
		victim.state.streak = 0
		killed.emit(victim, attacker, headshot, how)
		var heavy: bool = victim.kit.get("fitted", 0) > 0 and not attacker.state.is_bot
		if not own and (attacker.has_tool("plates") or heavy):
			_leave_plate(victim, attacker)
		if not own and heavy:
			_leave_plate(victim, attacker, true)
		if not own and royale == null and not practice:
			_count_streak(attacker, how)
		for id: int in hurt_by:
			if id != attacker.state.id:
				assisted.emit(soldiers[id], victim)
		if royale:
			royale.fell(victim)
		elif points.is_empty() and score[attacker.state.team] >= score_limit:
			over = true
			finished.emit(attacker.state.team)


func _count_streak(s: Soldier, how: String) -> void:
	var t := Tuning.streaks()
	if not s.state.alive or (how in Support.HOW and not t.support_kills_count) or (s.state.is_bot and not t.bots_earn):
		return
	s.state.streak += 1
	for kind in Support.KEYS.size():
		if s.state.streak == Support.kills_for(kind) and s.earns(kind):
			s.state.rewards[kind] += 1
			reward_earned.emit(s, kind)


## At the start, a free spawn at the team's own end. Later, a place no enemy can see, some
## way from all of them, near friends if possible.
func _pick_spawn(s: Soldier) -> Transform3D:
	var team := s.state.team
	var survey := LevelSurvey.of(level) if s.life > 0 else null
	var choices := []
	var side := 1.0 if randf() < .5 else -1.0  # which outer lane, so that a round does not settle in one
	for spot: Transform3D in level.spawns[team]:
		choices.append([_spawn_value(spot.origin, s) + 4.0 + (8.0 if spot.origin.z * side > 0 else 0.0), spot])
	if survey:
		for spot: LevelSurvey.Spot in survey.spawn_spots:
			choices.append([_spawn_value(spot.at, s) + (8.0 if spot.at.z * side > 0 else 0.0), Transform3D(Basis(Vector3.UP, spot.yaw), spot.at)])
	for c: Array in devices.returns(s):
		choices.append([_spawn_value(c[0].origin, s) + 150.0, c[0], c[1]])
	choices.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for c: Array in choices:
		if not _watched(c[1].origin, team):
			if c.size() > 2:
				devices.used(c[2])
			return c[1]
	return choices[0][1]


func _spawn_value(at: Vector3, s: Soldier) -> float:
	var t := Tuning.rounds()
	var nearest := 60.0
	var friend := 60.0
	var value := randf() * 6.0
	for other in soldiers:
		if other == s or not other.state.on_foot():
			continue
		var d := other.global_position.distance_to(at)
		if d < 1.8:
			value -= 1000.0
		if other.state.team == s.state.team:
			friend = minf(friend, d)
		else:
			nearest = minf(nearest, d)
	if nearest < t.spawn_far_from_enemy:
		value -= 200.0 + (t.spawn_far_from_enemy - nearest) * 10.0
	value -= absf(nearest - t.spawn_best_from_enemy) * .5
	value += 5.0 if friend < 20.0 else 0.0
	# Rather towards their own end, but less so when the points they hold say where they are.
	value += at.x * (-1 if s.state.team == 0 else 1) * (.35 if points.is_empty() else Tuning.points().spawn_own_end)
	value -= 7.0 if absf(at.z) < level.lane else 0.0  # and in an outer lane; the middle fills by itself
	value += _point_value(at, s.state.team)
	if devices.mined(at, s.state.team):
		value -= 300.0
	for g in grenades:
		if g.global_position.distance_to(at) < 9.0:
			value -= 300.0
	for f: Support.Falling in falling:
		if f.at.distance_to(at) < 12.0:
			value -= 300.0
	return value


## Rather near a point of their own, never on one, and away from the enemy's.
func _point_value(at: Vector3, team: int) -> float:
	var value := 0.0
	for p in points:
		var d := p.at.distance_to(at)
		if d < p.reach + 3.0:
			value -= 40.0
		elif p.team == team and d < 30.0:
			value = maxf(value, Tuning.points().spawn_near_own)
		elif p.team == 1 - team and d < 18.0:
			value -= 10.0
	return value


## Whether an enemy could see someone standing there, now or in a moment.
func _watched(at: Vector3, team: int) -> bool:
	var space := get_world_3d().direct_space_state
	for other in soldiers:
		if other.state.team == team or not other.state.on_foot():
			continue
		var beside := (at - other.global_position).cross(Vector3.UP).normalized() * .3
		for eye: Vector3 in [other.eye(), other.eye() + beside, other.eye() - beside, other.eye() + other.velocity * .3, other.eye() + other.velocity * .8]:
			for h: float in [.4, .7, .99, 1.3, 1.65]:
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * h, Soldier.LAYER_WORLD)).is_empty():
					return true
	return false
