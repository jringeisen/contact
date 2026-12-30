extends "res://tests/royale_shots.gd"
## Still pictures of crashes, taken as royale_shots takes its own:
## xvfb-run godot --path . --fixed-fps 60 res://tests/crash_shots.tscn -- <folder> [people tree wall damage crate]

const FIELD := Vector3(-60, 0, 12)


func at_wheel(s: Soldier, c: Car, at: Vector3, yaw: float, speed: float) -> void:
	at.y = game.level.floor_at(at) + .05
	s.spawn(at, yaw)
	c.at = at
	c.yaw = yaw
	c.settle()
	s.sit(c.id + 1, 0, at, yaw)
	s.state.car_speed = speed
	s.velocity = Basis(Vector3.UP, yaw) * Vector3.FORWARD * speed
	s.state.on_floor = true
	game.input.reset_view(yaw)


func pedal(on: bool) -> void:
	var go := InputEventKey.new()
	go.physical_keycode = KEY_W
	go.pressed = on
	Input.parse_input_event(go)


func pictures(only: Array) -> void:
	var m := game.current
	var r := m.royale
	var p := game.player
	m.tick = int(r.off_land * 60.0) + 1200
	for s in m.soldiers:
		on_ground(s, Vector3(-60 + s.state.id * 2.0, 0, 95))
	var c: Car = r.cars[0]
	if "people" in only:
		for kind: Array in [["killed", 22.0, 0.0], ["corner", 22.0, .75], ["down", 6.5, 0.0], ["under", 9.0, 0.0]]:
			var foe := m.soldiers[5]
			on_ground(foe, FIELD + Vector3(kind[2], 0, -2), 1.2)
			if kind[0] == "under":
				foe.state.prone_amount = 1.0
				foe.state.lie_yaw = 1.2
				foe.state.down = 1.0
			at_wheel(p, c, FIELD + Vector3(0, 0, 4.5), 0.0, kind[1])
			pedal(true)
			for i in 6:
				var h := c.shown()
				look(h * Vector3(-5.2, 1.9, -5.0), h * Vector3(0, .9, -2.4), 50)
				await frames([5, 5, 6, 8, 14, 60][i])
				h = c.shown()
				look(h * Vector3(-5.2, 1.9, -5.0), h * Vector3(0, .9, -2.4), 50)
				await frames(1)
				await save("people_%s_%d" % [kind[0], i])
			pedal(false)
			await frames(60)
			foe.spawn(foe.global_position, 0)
	if "wall" in only or "tree" in only:
		for kind: String in ["tree", "wall"]:
			if kind not in only:
				continue
			var goal := Vector3(-88.9, 0, 34.0) if kind == "tree" else FIELD + Vector3(0, 0, -8)
			if kind == "wall":
				var body := StaticBody3D.new()
				body.collision_layer = Soldier.LAYER_WORLD
				body.set_meta("surface", "hard")
				var shape := CollisionShape3D.new()
				shape.shape = BoxShape3D.new()
				shape.shape.size = Vector3(16, 3, .3)
				body.add_child(shape)
				Parts.add(body, Parts.block(shape.shape.size, .02), AirModels._coat(Color(.6, .58, .55)))
				add_child(body)
				goal.y = game.level.floor_at(goal)
				body.global_position = goal + Vector3(0, 1.4, -.15)
			for crash: Array in [["head", 0.0, 21.0, 0.0], ["corner", .55, 21.0, 0.0], ["glance", 0.0, 18.0, 1.25]]:
				if kind == "tree" and crash[0] == "glance":
					continue
				c.renew()
				m.car_back.emit(c)
				var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, crash[3])
				at_wheel(p, c, goal - way * 5.0 + Vector3(crash[1], 0, .8), crash[3], crash[2])
				pedal(true)
				for i in 5:
					await frames([6, 4, 5, 8, 50][i])
					var h := c.shown()
					look(h * (Vector3(-4.6, 1.7, -3.4) if kind == "tree" or crash[0] == "glance" else Vector3(-4.4, 2.0, .9)), h * Vector3(0, .8, -.9), 48)
					await frames(1)
					await save("%s_%s_%d" % [kind, crash[0], i])
				pedal(false)
				own()
				await frames(20)
				await save("%s_%s_own" % [kind, crash[0]])
	if "damage" in only:
		for step: Array in [["light", .3], ["mid", .6], ["bad", .8], ["dead", 1.3]]:
			c.renew()
			m.car_back.emit(c)
			at_wheel(p, c, FIELD, .6, 0.0)
			for row: Array in [[Vector3(.35, .85, -1.9), Vector3(0, 0, 1), Impact.Zone.FRONT], [Vector3(-.84, .85, -.9), Vector3(1, 0, .2), Impact.Zone.LEFT], [Vector3(.3, .8, 1.9), Vector3(0, 0, -1), Impact.Zone.REAR]]:
				var h := Impact.new()
				var here := c.place()
				h.tier = Impact.Tier.HEAVY
				h.into = 22.0 * step[1]
				h.local = row[0]
				h.at = here * h.local
				h.normal = here.basis * row[1].normalized()
				h.zone = row[2]
				h.surface = "hard"
				m.impact.emit(h)
				c.dent(h.zone, Tuning.crash().zone_ruined * step[1])
			await frames(70)
			var h := c.shown()
			look(h * Vector3(-3.0, 1.9, -3.4), h * Vector3(0, .8, -.4), 45)
			await frames(1)
			await save("damage_%s_front" % step[0])
			look(h * Vector3(1.9, 2.3, -3.3), h * Vector3(0, .9, -.9), 45)
			await frames(1)
			await save("damage_%s_top" % step[0])
			look(h * Vector3(3.0, 1.9, 3.6), h * Vector3(0, .8, .4), 45)
			await frames(1)
			await save("damage_%s_back" % step[0])
	if "crate" in only:
		for one in game.level.breakables.slice(0, 40):
			var from: Vector3 = one.middle + Vector3(0, 0, 7)
			if one.size.x < 2 and m.clear(from + Vector3.UP, one.middle + Vector3(0, .6, 1)) and absf(game.level.floor_at(from) - game.level.floor_at(one.middle)) < .3:
				at_wheel(p, c, from, 0.0, 14)
				look(one.middle + Vector3(-5, 2.2, 2), one.middle, 55)
				for i in 3:
					await frames([26, 8, 60][i])
					await save("crate_%d" % i)
				break
