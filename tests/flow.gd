extends Node3D
## Plays rounds between bots and measures the flow of a match: respawns, how enemies
## fight and which moves they use.
## Run: godot --headless --fixed-fps 60 --path . res://tests/flow.tscn -- [seconds] [seed] [file for positions]

var game: Match
var level: Level
var failures := 0
var waits := []
var gaps := []
var watched := 0
var hurt_soon := 0
var spawns := 0
var moves := {}
var rode := 0  ## times someone got into a cable car
var riding := {}
var kills := 0
var behind := 0
var above := 0  ## kills by someone more than 5 m up
var reach := []
var bare := 0  ## ticks spent reloading in sight of an enemy
var reloading := 0
var places := {"kill": [], "death": [], "spawn": [], "walk": []}
var died := {}
var born := {}


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func sees(a: Soldier, b: Soldier) -> bool:
	for h: float in [b.eye_height(), b.height() * .55]:
		var q := PhysicsRayQueryParameters3D.create(a.eye(), b.global_position + Vector3.UP * h, Soldier.LAYER_WORLD)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true
	return false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := int(args[0]) if args.size() > 0 else 120
	seed(int(args[1]) if args.size() > 1 else 1)
	level = Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	for i in 4:
		await get_tree().physics_frame
	game = Match.new()
	game.level = level
	game.score_limit = 9999
	add_child(game)
	for i in 10:
		var s := game.add_soldier("Bot%d" % i, i % 2, true, WeaponStats.from_table("m4" if i % 2 else "ak47"))
		var brain := BotBrain.new(s, game, .4)
		game.brains[s] = brain
		s.damaged.connect(func(_a: float, from: Vector3) -> void:
			brain.hurt_from(from)
			if s.state.alive and game.tick - born.get(s, -999) < 120 and not s.has_meta("soon"):
				s.set_meta("soon", true)
				hurt_soon += 1)
		s.moved.connect(func(how: String) -> void: moves[how] = moves.get(how, 0) + 1)
	game.spawned.connect(_on_spawn)
	game.killed.connect(_on_kill)
	for s in game.soldiers:
		s.fired.connect(func(from: Vector3, _h: Array) -> void:
			for o: Soldier in game.brains:
				if o.state.alive:
					game.brains[o].hear(from, s.state.team, s.weapon.heard_from))
	for s in game.soldiers:
		game.respawn(s)
	var began := Time.get_ticks_msec()
	for i in seconds * 60:
		await game.ticked
		if i % 6 == 0:
			_watch(i)
		for s in game.soldiers:
			if (s.state.rides > 0) != riding.has(s):
				if riding.erase(s):
					continue
				riding[s] = true
				rode += 1
	var cost := (Time.get_ticks_msec() - began) / float(seconds * 60)
	gaps.sort()
	waits.sort()
	reach.sort()
	print("%d kills in %d s, %.2f ms a tick" % [kills, seconds, cost])
	print("respawn: wait %.2f s; nearest enemy at least %.1f m, usually %.1f m; %d of %d in an enemy's sight; %d hurt within 2 s" % [
			waits[-1], gaps[0], gaps[gaps.size() / 2], watched, spawns, hurt_soon])
	print("kills: usual distance %.1f m; %.0f%% from the side or behind; %d by someone high up" % [reach[reach.size() / 2], 100.0 * behind / kills, above])
	print("reloading in sight of an enemy: %.0f%% of reloading time" % (100.0 * bare / maxi(1, reloading)))
	print("moves: %s" % [moves])
	if game.level.carriers:
		check(rode > 0, "bots rode a car %d times" % rode)
	check(game.rescues == 0, "nobody left the level")
	check(waits[-1] < 3.0, "respawns in under 3 s")
	check(watched == 0 and gaps[0] >= 15.0, "always out of sight and at least 15 m from an enemy")
	if args.size() > 2:
		FileAccess.open(args[2], FileAccess.WRITE).store_string(JSON.stringify(places))
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func _on_spawn(s: Soldier) -> void:
	s.remove_meta("soon") if s.has_meta("soon") else null
	born[s] = game.tick
	if not died.has(s):
		return
	spawns += 1
	places.spawn.append([s.global_position.x, s.global_position.z])
	waits.append((game.tick - died[s]) / 60.0)
	var near := 99.0
	var seen := false
	for o in game.soldiers:
		if o.state.team != s.state.team and o.state.alive:
			near = minf(near, o.global_position.distance_to(s.global_position))
			if sees(o, s):
				seen = true
				print("      back in sight at %s of someone at %s, eye %s, moving %s, tick %d" % [s.global_position, o.global_position, o.eye(), o.velocity, game.tick - born.get(o, 0)])
	gaps.append(near)
	watched += int(seen)


func _on_kill(victim: Soldier, killer: Soldier, _head: bool, how: String) -> void:
	died[victim] = game.tick
	kills += 1
	above += int(killer.global_position.y > 5.0)
	reach.append(victim.global_position.distance_to(killer.global_position))
	var to := (killer.global_position - victim.global_position).normalized()
	if how != "grenade" and (-Basis(Vector3.UP, victim.state.yaw).z).dot(to) < .26:
		behind += 1
	places.kill.append([killer.global_position.x, killer.global_position.z])
	places.death.append([victim.global_position.x, victim.global_position.z])


func _watch(i: int) -> void:
	for s in game.soldiers:
		if not s.state.alive:
			continue
		if i % 30 == 0:
			places.walk.append([snappedf(s.global_position.x, .1), snappedf(s.global_position.z, .1), snappedf(s.global_position.y, .1)])
		if s.state.reloading():
			reloading += 1
			bare += int(game.soldiers.any(func(o: Soldier) -> bool: return o.state.team != s.state.team and o.state.alive and sees(o, s)))
