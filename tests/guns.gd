extends Node3D
## Measures every gun and checks it against the targets.
## Run: godot --headless --fixed-fps 60 --path . res://tests/guns.tscn
## Any frame rate must print the same numbers; the last line sums them up.

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

## Nothing but a bare floor, so nothing gets in the way.
class Yard extends Match:
	func _step(delta: float) -> void:
		for x in soldiers:
			x.step(brains[x].command(delta), delta)

const YARD := Vector3(-300, .05, 0)
const RANGES := [8.0, 20.0, 35.0, 55.0]

var game: Match
var hand := Hand.new()
var s: Soldier
var target: Soldier
var failures := 0
var trail := []
var kicks := []


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1
	trail.append(what)


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func take(w: WeaponStats) -> void:
	game.score.fill(0)  # or the match would end
	s.next_weapon = w
	hand.cmd = PlayerCommand.new()
	s.spawn(YARD, 0)
	target.spawn(YARD + Vector3(50, 0, 50), 0)
	await tick(20)


## Fires as fast as the gun goes and returns the tick of each shot.
func shoot(shots: int, most := 900) -> Array:
	var at := []
	for n in most:
		hand.cmd.fire = s.weapon.fire_mode == "auto" or n % 2 == 0
		var before := s.state.shots_fired
		await tick()
		if s.state.shots_fired > before:
			at.append(n)
		if (shots > 0 and at.size() == shots) or (shots == 0 and not target.state.alive):
			break
	hand.cmd.fire = false
	return at


func _ready() -> void:
	var level := Levels.make(OS.get_environment("LEVEL"))
	add_child(level)
	game = Yard.new()
	game.level = level
	game.salt = 7  # the same scatter on every run
	add_child(game)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = Vector3(300, 1, 300)
	floor_body.add_child(c)
	add_child(floor_body)
	floor_body.global_position = YARD - Vector3(0, .55, 0)
	s = game.add_soldier("A", 0, false)
	target = game.add_soldier("B", 1, false)
	game.brains[s] = hand
	game.brains[target] = Hand.new()
	s.kicked.connect(func(up: float, side: float) -> void: kicks.append(Vector2(side, up)))
	await rates()
	await kills()
	await scatter()
	await recoil()
	await reloads()
	await sprint_fire()
	await replay()
	print("%d failures, fingerprint %d" % [failures, hash(trail)])
	get_tree().quit(1 if failures else 0)


func rates() -> void:
	for id: String in Armory.for_sale():
		var w := WeaponStats.from_table(id)
		w.magazine = 60
		await take(w)
		hand.cmd.aim = true
		var n := 0
		while s.state.aim_amount < 1.0:
			await tick()
			n += 1
		check(absf(n / 60.0 - w.aim_time) <= 1 / 60.0, "%s aims in %.3f s (%.3f asked)" % [id, n / 60.0, w.aim_time])
		var at := await shoot(4 if w.rounds_per_minute < 200 else 31)
		if w.fire_mode == "burst":
			check(at[2] - at[0] == 8 and at[3] - at[2] in [9, 10], "%s burst: three shots in %d ticks, next burst after %d" % [id, at[2] - at[0], at[3] - at[2]])
		else:
			# Clicking has to let go in between, which can cost a single-shot gun a tick.
			var rpm: float = 3600.0 * (at.size() - 1) / (at[-1] - at[0])
			check(absf(rpm / w.rounds_per_minute - 1) < (.02 if w.fire_mode == "auto" else .12), "%s fires %.0f a minute (%.0f asked)" % [id, rpm, w.rounds_per_minute])


## Time from the first hit to the kill, all to the body.
func kills() -> void:
	var took := {}
	for id: String in Armory.for_sale():
		if Armory.launcher(id):  # see tests/rockets
			continue
		var w := WeaponStats.from_table(id)
		w.recoil_up = 0
		w.recoil_side = 0
		took[id] = []
		var line := id
		for d: float in RANGES:
			await take(w)
			target.spawn(YARD + Vector3(0, 0, -d), PI)
			hand.cmd.aim = true
			hand.cmd.pitch = -atan((s.eye_height() - 1.15) / d)
			await tick(45)
			var at := await shoot(0)
			took[id].append(1000.0 / 60 * (at[-1] - at[0]) if at else 9999.0)
			line += " | %d m: %d shots %.0f ms" % [d, at.size(), took[id][-1]]
		check(not took[id].has(9999.0), line)
	check(took.m4[0] >= 230 and took.m4[2] <= 335 and took.ak47[0] >= 230 and took.ak47[0] <= 335, "assault rifles kill in 230 to 335 ms")
	check(took.mp5[0] < took.m4[0] and took.mp5[0] < took.ak47[0], "up close the MP5 beats the assault rifles")
	check(took.mp5[2] > took.m4[2] and took.mp5[2] > took.ak47[2], "at 35 m it is slower than both")
	check(took.famas[0] <= took.m4[0] and took.famas[2] > took.m4[2], "the FAMAS is no slower than the M4 up close and loses to it at 35 m")
	check(took.scorpion[0] <= took.mp5[0] and took.scorpion[2] > took.mp5[2], "the Skorpion is no slower than the MP5 up close and slower at 35 m")
	check(took.m249[0] >= took.ak47[0], "the M249 does not outpace the AK-47 up close")
	check(took.svd == [took.svd[0], took.svd[0], took.svd[0], took.svd[0]] and took.svd[0] > 0.0, "the Dragunov takes two shots to the body anywhere")
	check(took.m24[0] == 0.0 and took.m24[2] == 0.0, "the M24 kills with one shot to the body")
	check(took.m82 == [0.0, 0.0, 0.0, 0.0], "the Barrett kills with one shot to the body anywhere")


## Bullets fill the cone that the crosshair shows, and no more.
func scatter() -> void:
	for how: String in ["still", "running", "in the air", "aimed", "aimed, running"]:
		var w := WeaponStats.from_table("m4")
		w.bloom_per_shot = 0.0
		w.recoil_up = 0
		w.recoil_side = 0
		w.magazine = 400
		await take(w)
		if "running" in how:
			hand.cmd.move = Vector2(0, 1)
		hand.cmd.aim = "aimed" in how
		await tick(30)
		var worst := [0.0, 0.0]
		var look := func(from: Vector3, hits: Array) -> void:
			worst[0] = maxf(worst[0], rad_to_deg((hits[0].point - from).angle_to(s.view_basis() * Vector3.FORWARD)))
			worst[1] = maxf(worst[1], s.current_spread())
		s.fired.connect(look)
		var shots := 0
		while shots < 120:
			if how == "in the air":
				s.global_position.y = 6.0
				s.velocity.y = 0.0
				s.state.on_floor = false
			var before := s.state.shots_fired
			hand.cmd.fire = true
			await tick()
			shots += s.state.shots_fired - before
		s.fired.disconnect(look)
		check(worst[0] <= worst[1] + .03 and worst[0] >= worst[1] * .93 - .01, "%s: shots land up to %.2f degrees off, cone %.2f" % [how, worst[0], worst[1]])
		if "aimed" in how:
			check(worst[0] < .03, "   exactly where the sight points")


## The same path each time, near enough to learn, but never quite the same.
func recoil() -> void:
	for id: String in ["m4", "ak47", "mp5"]:
		var paths := []
		for spray in 2:
			if spray == 0:
				await take(WeaponStats.from_table(id))
				hand.cmd.aim = true
				await tick(30)
			else:
				await tick(30)  # long enough for the pattern to begin again
				s.state.ammo = 30
			kicks.clear()
			await shoot(20)
			var at := Vector2.ZERO
			var path := []
			for k: Vector2 in kicks:
				at += k
				path.append(at)
			paths.append(path)
		var apart := 0.0
		for i in 20:
			apart = maxf(apart, paths[0][i].distance_to(paths[1][i]))
		var far: float = paths[0][-1].length()
		check(apart > 0.0 and apart < far * .12, "%s: 20 shots climb %.1f degrees and end %.1f to the side; two sprays stay within %.2f" % [id,
				rad_to_deg(paths[0][-1].y), rad_to_deg(-paths[0][-1].x), rad_to_deg(apart)])


func reloads() -> void:
	await take(WeaponStats.from_table("m4"))
	for empty: bool in [false, true]:
		s.state.ammo = 0 if empty else 10
		hand.cmd.reload = true
		await tick()
		hand.cmd.reload = false
		var n := 0
		while s.state.ammo < 30:
			await tick()
			n += 1
		var filled := n
		while s.state.reloading():
			await tick()
			n += 1
		check(absf(filled / 60.0 - 1.28) < .03, "%s reload: rounds are in after %.2f s, ready after %.2f s" % ["empty" if empty else "part", filled / 60.0, n / 60.0])
	var run := func(on: bool) -> void:
		hand.cmd.sprint = on
		hand.cmd.move = Vector2(0, 1) if on else Vector2.ZERO
	for late: bool in [false, true]:
		await take(WeaponStats.from_table("m4"))
		s.state.ammo = 10
		await press("reload")
		await tick(85 if late else 40)
		run.call(true)
		await tick(2)
		check(not s.state.reloading() and s.state.sprinting and s.state.ammo == (30 if late else 10),
				"sprinting %s drops the reload at once, %d rounds" % ["after the magazine is in" if late else "early", s.state.ammo])
	await take(WeaponStats.from_table("m4"))
	run.call(true)
	await tick(20)
	s.state.ammo = 10
	await press("reload")
	await tick(20)
	check(s.state.reloading() and not s.state.sprinting, "reloading while holding sprint drops to a run")
	await tick(120)
	check(s.state.ammo == 30 and s.state.sprinting, "and the sprint picks up again when it is done")
	s.state.ammo = 0
	await tick(20)
	check(not s.state.reloading(), "an empty gun does not stop a sprint")
	run.call(false)
	await tick(5)
	check(s.state.reloading(), "but reloads when the sprint ends")
	await tick(20)
	hand.cmd.slot = 1
	await tick(2)
	check(not s.state.reloading(), "swapping drops the reload")


func press(what: String) -> void:
	hand.cmd.set(what, true)
	await tick()
	hand.cmd.set(what, false)


## Every click in a sprint fires once the gun is up, and the sprint picks up again by itself.
func sprint_fire() -> void:
	for id: String in Armory.for_sale():
		var w := WeaponStats.from_table(id)
		for how: String in ["tap", "hold"]:
			await take(w)
			hand.cmd.move = Vector2(0, 1)
			hand.cmd.sprint = true
			await tick(40)
			var before := s.state.shots_fired
			var first := 0
			var was_sprinting := s.state.sprinting
			for n in 60:
				hand.cmd.fire = how == "hold" or n == 0
				await tick()
				if first == 0 and s.state.shots_fired > before:
					first = n + 1
			var shots := s.state.shots_fired - before
			var once := 3 if w.fire_mode == "burst" else 1
			hand.cmd.fire = false
			await tick(30)
			check(was_sprinting and first > 0 and first / 60.0 <= w.sprint_to_fire + .034 and (shots == once or (how == "hold" and w.fire_mode == "auto" and shots > 5)) and s.state.sprinting,
					"%s, %s in a sprint: first shot after %.2f s (%.2f to raise the gun), %d fired, then sprints on" % [id, how, first / 60.0, w.sprint_to_fire, shots])
	await take(WeaponStats.from_table("m4"))
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.sprint = true
	await tick(40)
	var fired := s.state.shots_fired
	for n in 60:
		hand.cmd.fire = n % 12 < 2
		await tick()
	check(s.state.shots_fired - fired == 5, "M4, five clicks a second in a sprint: %d of 5 fired" % (s.state.shots_fired - fired))
	hand.cmd.sprint = false
	await tick()
	hand.cmd.sprint = true
	hand.cmd.fire = false
	await tick(2)
	check(s.state.sprinting, "pressing sprint again after a shot sprints at once")


## The same commands from the same saved moment must give the same shots, which online play relies on.
func replay() -> void:
	await take(WeaponStats.from_table("m4"))
	s.state.ammo = 9
	var start := s.save()
	var ends := []
	for go in 2:
		s.load_save(start)
		kicks.clear()
		for i in 200:
			var c := PlayerCommand.new()
			c.fire = i % 40 < 33
			c.aim = i > 20
			c.sprint = i > 120 and i < 130
			c.move = Vector2(0, 1)
			s.step(c, 1 / 60.0)
		ends.append([s.save(), kicks.duplicate()])
	check(ends[0][1] == ends[1][1] and not Soldier.differs(ends[0][0], ends[1][0]), "the same commands give the same shots and recoil")
