class_name Match
extends Node3D
## Owns the rules of a round: who is playing, spawning, damage and score.
## Knows nothing about cameras, menus or sound. In a networked version this is
## the part that would run on the host.

signal killed(victim: Soldier, killer: Soldier, headshot: bool, how: String)  ## how: shot, grenade or melee
signal assisted(helper: Soldier, victim: Soldier)
signal hit_landed(shooter: Soldier, victim: Soldier, headshot: bool, lethal: bool, amount: float)
signal spawned(soldier: Soldier)
signal finished(winner: int)
signal grenade_thrown(grenade: Grenade)
signal exploded(at: Vector3)
signal ticked  ## after everyone has moved

const RESPAWN_TIME := 3.5
const REMEMBER := 24  ## ticks of past positions kept, so .4 s of delay is made up for

var level: Level
var soldiers: Array[Soldier] = []
var brains := {}  ## Soldier -> object with command(delta) -> PlayerCommand
var grenades: Array[Grenade] = []  ## live ones
var score := [0, 0]
var sides := ["us", "russia"]  ## which side each team is; keys of Sides.ALL
var score_limit := 30
var over := false
var tick := 0
var salt := randi()  ## makes the scatter of shots differ between rounds
var past := {}  ## Soldier -> their last [feet, height], newest last; kept only when someone plays from elsewhere
var rescues := 0  ## times the out-of-bounds safety net was needed (should stay 0)


func add_soldier(p_name: String, team: int, bot: bool, weapon: WeaponStats = null, sidearm: WeaponStats = null) -> Soldier:
	var s := Soldier.new()
	s.setup(self, soldiers.size(), p_name, team, bot, weapon if weapon else WeaponStats.from_table("m4"),
			sidearm if sidearm else WeaponStats.from_table("glock"))
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	soldiers.append(s)
	add_child(s)
	return s


func respawn(s: Soldier) -> void:
	var spot := _pick_spawn(s.state.team)
	s.spawn(spot.origin, spot.basis.get_euler().y)
	spawned.emit(s)


## Where someone's feet were and how tall they stood at a tick, or now if it is -1.
func where(s: Soldier, at: float) -> Array:
	var trail: Array = past.get(s, [])
	if at < 0.0 or trail.is_empty():
		return [s.global_position, s.height()]
	var i := clampf(trail.size() - 1 - (tick - 1 - at), 0, trail.size() - 1)
	var a: Array = trail[floori(i)]
	var b: Array = trail[ceili(i)]
	if a[0].distance_to(b[0]) > 3.0:  # a spawn, not a step
		return b
	return [a[0].lerp(b[0], i - floorf(i)), lerpf(a[1], b[1], i - floorf(i))]


func _physics_process(delta: float) -> void:
	tick += 1
	if not over:
		_step(delta)
		for s: Soldier in past:
			past[s].append([s.global_position, s.height()])
			if past[s].size() > REMEMBER:
				past[s].pop_front()
	ticked.emit()


func _step(delta: float) -> void:
	for s in soldiers:
		if s.state.alive:
			var brain = brains.get(s)
			if brain is RemoteBrain:
				for cmd: PlayerCommand in brain.due(s):
					s.step(cmd, delta)
			elif brain:
				s.step(brain.command(delta), delta)
			if not Level.PLAY_AREA.grow(0.5).has_point(s.global_position):
				rescues += 1
				respawn(s)
		else:
			if brains.get(s) is RemoteBrain:
				brains[s].due(s)  # what they press while down counts for nothing
			s.state.respawn_in -= delta
			if s.state.respawn_in <= 0.0:
				respawn(s)


	for g: Grenade in grenades.duplicate():
		if g.step(delta):
			grenades.erase(g)
			explode(g.global_position, g.thrower)
			g.queue_free()


func throw_grenade(by: Soldier, from: Vector3, speed: Vector3, fuse: float) -> void:
	var g := Grenade.new()
	g.thrower = by
	g.fuse = fuse
	g.velocity = speed
	add_child(g)
	g.global_position = from
	g.reset_physics_interpolation()
	grenades.append(g)
	grenade_thrown.emit(g)


## Hurts enemies and the thrower, less with distance, and not through walls.
func explode(at: Vector3, by: Soldier) -> void:
	exploded.emit(at)
	var frag := Armory.equipment("frag")
	var space := get_world_3d().direct_space_state
	for s in soldiers:
		if not s.state.alive or (s.state.team == by.state.team and s != by):
			continue
		var feet := s.global_position
		var d := at.distance_to(Geometry3D.get_closest_point_to_segment(at, feet, feet + Vector3.UP * s.height()))
		if d >= frag.radius_m:
			continue
		for h: float in [.5, .9, .15]:
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .1, feet + Vector3.UP * s.height() * h, Soldier.LAYER_WORLD)
			if space.intersect_ray(ray).is_empty():
				apply_damage(s, by, remap(maxf(d, frag.full_damage_m), frag.full_damage_m, frag.radius_m, frag.damage, frag.damage_at_edge), false, "grenade", at)
				break


## `from` is where it came from, if not the attacker's own position.
func apply_damage(victim: Soldier, attacker: Soldier, amount: float, headshot: bool, how := "shot", from := Vector3.INF) -> void:
	if over or not victim.state.alive:
		return
	var hurt_by := victim.state.damaged_by
	var own := attacker == victim
	if not own:
		hurt_by[attacker.state.id] = hurt_by.get(attacker.state.id, 0.0) + amount
	var lethal := victim.take_damage(amount, attacker.eye() if from == Vector3.INF else from)
	if not own:
		hit_landed.emit(attacker, victim, headshot, lethal, amount)
	if lethal:
		victim.state.respawn_in = RESPAWN_TIME
		if not own:  # your own grenade costs you a life but gives nobody a point
			attacker.state.kills += 1
			score[attacker.state.team] += 1
		killed.emit(victim, attacker, headshot, how)
		for id: int in hurt_by:
			if id != attacker.state.id:
				assisted.emit(soldiers[id], victim)
		if score[attacker.state.team] >= score_limit:
			over = true
			finished.emit(attacker.state.team)


## The free spawn at this team's end that is furthest from any enemy.
func _pick_spawn(team: int) -> Transform3D:
	var best: Transform3D = level.spawns[team][0]
	var best_score := -INF
	for spot: Transform3D in level.spawns[team]:
		var value := randf() * 6.0
		var nearest := 40.0
		for other in soldiers:
			if not other.state.alive:
				continue
			var d := other.global_position.distance_to(spot.origin)
			if d < 1.5:
				value -= 1000.0
			if other.state.team != team:
				nearest = minf(nearest, d)
		value += nearest
		if value > best_score:
			best_score = value
			best = spot
	return best
