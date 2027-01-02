extends Node3D
## Still pictures of Closing Ground, saved to the folder given after `--`, then any of: fly fall chute ground
## loot outdoors marks wounded radio powers car edge watch map end. Needs a display: xvfb-run godot --path . --fixed-fps 60 res://tests/royale_shots.tscn -- <folder> car

class Still extends RefCounted:
	var c := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		var now := PlayerCommand.new()
		for key: String in ["move", "yaw", "pitch", "slot", "jump", "aim", "fire", "crouch", "sprint"]:
			now.set(key, c.get(key))
		return now
	func reset() -> void:
		pass
	func hurt_from(_a: Vector3) -> void:
		pass

## Holds the key that helps someone up.
class Helper extends Still:
	func command(_d: float) -> PlayerCommand:
		var now := PlayerCommand.new()
		now.help = true
		now.pitch = -.5
		return now

var game: Game
var out := ""
var cam := Camera3D.new()
var brains := {}


## Only the last few are drawn. That needs --fixed-fps, and would have to go if the game got particles from the graphics card.
func frames(n: int) -> void:
	for i in n:
		RenderingServer.render_loop_enabled = i >= n - 5
		if game.paused or get_tree().paused:  # another window came in front; without taking the mouse back
			game.paused = false
			get_tree().paused = false
			game.input.enabled = true
			game.menu.hide()
		await get_tree().process_frame


func save(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, what], .88)
	print("ok    ", what)


func look(from: Vector3, to: Vector3, fov := 50.0) -> void:
	cam.make_current()
	cam.fov = fov
	cam.look_at_from_position(from, to)
	game.hud.hide()


func own() -> void:
	game.view.camera.make_current()
	game.hud.show()


func on_ground(s: Soldier, at: Vector3, yaw := 0.0) -> void:
	at.y = game.level.floor_at(at) + .05
	s.spawn(at, yaw)
	if s == game.player:
		game.input.reset_view(yaw)
	elif brains.has(s):
		brains[s].c.yaw = yaw


## For another scene with pictures of its own.
func pictures(_only: Array) -> void:
	pass


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	out = OS.get_cmdline_user_args()[0]
	var only := OS.get_cmdline_user_args().slice(1)
	Profile.path = "user://test_shots.json"
	Profile.reset()
	Settings.quality = int(OS.get_environment("SHOT_QUALITY")) if OS.has_environment("SHOT_QUALITY") else 1
	Settings.level = "island"
	Settings.mode = "royale"
	Settings.steady = false
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	seed(7)
	game.start_round()
	await frames(3)
	add_child(cam)
	cam.far = 1500
	var m := game.current
	var r := m.royale
	var p := game.player
	for s in m.soldiers:
		if s != p:
			brains[s] = Still.new()
			m.brains[s] = brains[s]
	await frames(20)
	await pictures(only)
	if "wounded" in only:
		for s in m.soldiers:
			s.state.move = PlayerState.Move.NORMAL
			on_ground(s, Vector3(200 + s.state.id * 3, 0, 60))
			s.hold(0, WeaponStats.from_table("m4"), 30, 90)
		var mate := m.soldiers[1]
		var foe := m.soldiers[4]
		on_ground(p, Vector3(-60.3, 0, 26.4), 0.0)
		on_ground(mate, Vector3(-59.3, 0, 20.4), 0.6)
		on_ground(m.soldiers[2], Vector3(-64, 0, 18), 2.0)
		await frames(40)
		m.apply_damage(mate, foe, 500, false)
		await frames(60)
		await save("wounded_mate")
		look(mate.global_position + Vector3(3.2, 1.6, 2.4), mate.global_position + Vector3.UP * .3)
		await frames(6)
		await save("wounded_seen")
		own()
		on_ground(p, mate.global_position + Vector3(.3, 0, 1.5), 0.0)
		game.input.pitch = -.5
		await frames(20)
		await save("wounded_prompt")
		var c := PlayerCommand.new()
		c.help = true
		c.pitch = -.5
		p.state.action = PlayerState.Act.TEND
		p.state.action_total = 4.0
		p.state.action_left = 1.8
		m.brains[p] = Helper.new()
		await frames(12)
		await save("wounded_help")
		look(mate.global_position + Vector3(3.2, 1.6, 1.4), mate.global_position + Vector3.UP * .5)
		await frames(6)
		await save("wounded_help_seen")
		own()
		p.stop_tending()
		m.brains[p] = game.input
		mate.get_up(30)
		m.apply_damage(p, foe, 500, false)
		var friend := m.soldiers[2]  # seen kneeling beside us
		on_ground(friend, p.global_position + Vector3(-.5, 0, -1.3), PI)
		m.brains[friend] = Helper.new()
		await frames(70)
		get_tree().paused = false
		game.menu.hide()
		await save("wounded_own")
	if "radio" in only:
		for s in m.soldiers:
			s.state.move = PlayerState.Move.NORMAL
			on_ground(s, Vector3(200 + s.state.id * 3, 0, 60))
			s.hold(0, WeaponStats.from_table("m4"), 30, 90)
		m.tick = int(r.off_land * 60) + 600
		for i in r.radios.size():
			var at := r.radios[i].at
			var eye := at
			for k in 12:  # from wherever it can be seen
				eye = at + Vector3.FORWARD.rotated(Vector3.UP, k * .5236) * 5.0 + Vector3.UP * 1.9
				if m.clear(eye, at + Vector3.UP * .8) and game.level.floor_at(eye) < eye.y - 1.0:
					break
			look(eye, at + Vector3.UP * .7)
			await frames(25)
			await save("radio_%d_%s" % [i, r.radios[i].kind])
		own()
		var mate := m.soldiers[1]
		var foe := m.soldiers[4]
		on_ground(p, Vector3(-60.3, 0, 26.4), 0.0)
		on_ground(mate, Vector3(-59.3, 0, 22.4), 0.6)
		on_ground(m.soldiers[2], Vector3(-64, 0, 18), 2.0)
		await frames(20)
		m.apply_damage(mate, foe, 500, false)
		r.downs[mate].tick -= 60
		m.apply_damage(mate, foe, 500, false)
		await frames(90)
		await save("radio_tag")
		var at := r.radios[0].at
		r.tags[1] = p
		for id: int in r.loot.keys():
			if r.loot[id].kind == "tag":
				r.drop_out(id)
		on_ground(p, at + Vector3(0, 0, 1.6), 0.0)
		game.input.pitch = -.35
		await frames(20)
		await save("radio_prompt")
		r._call(r.radios[0], p)
		await frames(20)
		await save("radio_called")
		m.tick = int(r.back_at(r.on_air[0])) - 20
		game.input.pitch = 1.1
		await frames(70)
		await save("radio_back")
		var over: Vector3 = r.returner(r.on_air[0], m.tick).origin
		look(over + Vector3(22, -9, 26), over, 50)
		await frames(3)
		await save("radio_helicopter")
		own()
	if "powers" in only:
		for s in m.soldiers:
			s.state.move = PlayerState.Move.NORMAL
			on_ground(s, Vector3(-95 + s.state.id * 4, 0, -110))
			s.hold(0, WeaponStats.from_table("m4"), 30, 90)
		m.tick = int(r.off_land * 60) + 600
		var of := func(kind: String) -> Royale.Radio: return r.radios.filter(func(o: Royale.Radio) -> bool: return o.kind == kind)[0]
		on_ground(p, of.call("sweep").at + Vector3(0, 0, 1.5), PI)
		await frames(20)
		await save("powers_prompt")
		r._call(of.call("sweep"), p)
		await frames(100)
		await save("powers_sweep")
		on_ground(p, of.call("supply").at + Vector3(0, 0, 1.5))
		r._call(of.call("supply"), p)
		var c := r.on_air[-1]
		m.tick = int(r.supply_down(c)) - 500
		game.input.yaw = atan2(p.global_position.x - c.over.x, p.global_position.z - c.over.z)
		game.input.pitch = .15
		await frames(20)
		await save("powers_supply")
		var eye := c.over
		for k in 24:  # from where no tree is in the way
			eye = c.over + Vector3.FORWARD.rotated(Vector3.UP, k * .262) * 34.0
			eye.y = game.level.floor_at(eye) + 2.0
			if m.clear(eye, r.supply_at(c, m.tick)):
				break
		look(eye, r.supply_at(c, m.tick), 50)
		await frames(6)
		await save("powers_falls")
		await frames(60)
		await save("powers_falls_later")
		m.tick = int(r.supply_down(c)) + 2
		look(c.over + Vector3(4, 2.2, 3), c.over + Vector3.UP * .4)
		await frames(90)
		await save("powers_crate")
		own()
		on_ground(p, of.call("lamp").at + Vector3(0, 0, 1.5))
		r._call(of.call("lamp"), p)
		await frames(20)
		game.input.map_open = true
		await frames(6)
		await save("powers_map")
		game.input.map_open = false
		for k in 3:
			look([Vector3(250, 30, -10), Vector3(300, 14, 10), Vector3(262, 24, -90)][k], game.level.lamp, 60)
			await frames(40)
			await frames(8)
			await save("powers_lamp%d" % k)
		own()
	if "fly" in only:
		m.tick = int(r.over_land * 60.0) - 240
		game.input.pitch = -.28
		await frames(6)
		await save("fly_own")
		game.input.yaw += 1.2
		game.input.pitch = -.05
		await frames(2)
		await save("fly_side")
		for i in 2:
			var h := r.flyer(r.berth(p)[0], m.tick)
			look(h * [Vector3(9, 2.2, -7), Vector3(-3.4, .7, -1.0)][i], h * [Vector3(0, .3, 1), Vector3(0, .3, .2)][i])
			await frames(1)
			h = r.flyer(r.berth(p)[0], m.tick)
			look(h * [Vector3(9, 2.2, -7), Vector3(-3.4, .7, -1.0)][i], h * [Vector3(0, .3, 1), Vector3(0, .3, .2)][i])
			await save("fly_near%d" % i)
		own()
	if "fall" in only or "chute" in only:
		m.tick = int(lerpf(r.over_land, r.off_land, .4) * 60.0)
		for s in m.soldiers:
			if s != p:
				brains[s].c.jump = s.state.team < 4
				brains[s].c.yaw = 0.0
		await frames(12)
		for s: Soldier in brains:
			brains[s].c.jump = false
		game.input._jump_queued = true
		await frames(60)
		game.input.pitch = -.7
		await frames(2)
		if "fall" in only:
			await save("fall_own")
			var o := m.soldiers[1]
			look(o.global_position + Vector3(3, 1.5, -3.5) + o.velocity / 60.0, o.global_position + Vector3.UP + o.velocity / 60.0)
			await save("fall_near")
			own()
		game.input._jump_queued = true
		for s: Soldier in brains:
			brains[s].c.jump = true
		await frames(70)
		for s: Soldier in brains:
			brains[s].c.jump = false
			brains[s].c.move = Vector2(0, 1)
		game.input.pitch = -.25
		await frames(40)
		await save("chute_own")
		game.input.pitch = .95
		await frames(30)
		await save("chute_up")
		for i in 2:
			var o := m.soldiers[1]
			var by := o.velocity / 60.0
			look(o.global_position + [Vector3(7, 3, -10), Vector3(1.6, 1.6, -2.6)][i] + by, o.global_position + [Vector3(0, 4, 0), Vector3(0, 1.2, 0)][i] + by)
			await save("chute_near%d" % i)
		own()
	var a := r.areas[0] as Array
	m.tick = int(r.off_land * 60.0) + 1200
	var town := Vector3(0, 0, 0)
	var best := 0
	for l: Royale.Loot in r.loot.values():
		var n := r.near(l.at, 7.0).size()
		if n > best and game.level.floor_at(l.at) + .3 > l.at.y:
			best = n
			town = l.at
	for s in m.soldiers:  # everyone on the ground, out of the way
		on_ground(s, Vector3(s.state.id * 2.0 - 24, 0, 30) + town)
	if "ground" in only:
		for i in range(1, 6):
			on_ground(m.soldiers[i], town + Vector3(i * 1.6 - 4, 0, -5), PI)
		m.soldiers[2].hold(0, WeaponStats.from_table("m4"), 30, 60)
		brains[m.soldiers[1]].c.move = Vector2(0, 1)
		brains[m.soldiers[1]].c.sprint = true
		on_ground(m.soldiers[1], town + Vector3(-2.5, 0, -9), PI)
		on_ground(p, town)
		await frames(26)
		await save("ground_own")
		var o := m.soldiers[3]
		look(o.global_position + Vector3(.8, 1.4, 2.6), o.global_position + Vector3(0, .95, 0))
		m.soldiers[3].state.action = PlayerState.Act.NONE
		await save("ground_near")
		o = m.soldiers[1]
		look(o.global_position + Vector3(2.4, 1.2, 2.2), o.global_position + Vector3(0, .95, .4))
		await save("ground_run")
		own()
	if "loot" in only:
		var l: Royale.Loot
		for o in r.near(town, 9.0):
			if o.kind == "gun":
				l = o
		on_ground(p, l.at + Vector3(0, 0, 1.6))
		p.global_position.y = l.at.y + .05
		p.reset_physics_interpolation()
		game.input.pitch = -.75
		await frames(60)
		await save("loot_own")
		game.input.pitch = -.1
		await frames(2)
		await save("loot_room")
		game.input.pitch = -.75
		game.input._use_queued = true
		await frames(60)
		game.input.pitch = -.15
		await frames(4)
		await save("loot_taken")
		var line := Node3D.new()
		game.add_child(line)
		var at := p.global_position + Vector3(0, 30, 0)
		line.global_position = at
		var x := -1.2
		for kind: String in ["ammo", "armor", "frag"]:
			var t := FieldModels.thing(kind)
			line.add_child(t)
			t.position.x = x
			x += .45
		var g := RifleModel.new(false, "ak47", {})
		line.add_child(g)
		g.transform = Transform3D(Basis(Vector3.BACK, PI / 2 - .06), Vector3(.5, .03, .1))
		look(at + Vector3(-.3, .9, 1.4), at + Vector3(-.3, 0, 0), 60)
		await frames(2)
		await save("loot_things")
		own()
	if "outdoors" in only:  # a gun lying in the grass of the woods and at the quarry
		for l: Royale.Loot in r.loot.values():
			var i := GannetIsland.OUTDOORS.find(Vector2(l.at.x, l.at.z))
			if l.kind == "gun" and (i in [0, 1, 2, 3, 4, 5] or i in range(22, 30)):
				on_ground(p, l.at + Vector3(0, 0, 7))
				game.input.pitch = -.15
				await frames(30)
				await save("outdoors_%d_q%d" % [i, Settings.quality])
	if "marks" in only:  # what the squad points out, and two spare plates
		on_ground(p, town)
		for i in range(1, 3):
			on_ground(m.soldiers[i], town + Vector3(i * 3.0 - 4.5, 0, -7), PI)
		m.soldiers[1].state.health = 40.0
		p.hold(0, WeaponStats.from_table("m4"), 30, 60)
		p.state.armor = 100.0
		p.state.plates = 2
		var thing: Royale.Loot = r.near(town, 9.0)[0]
		var all := [[p, "place", town + Vector3(-9, 0, -26), -1], [m.soldiers[1], "enemy", town + Vector3(5, 1, -18), -1], [m.soldiers[2], "thing", thing.at, thing.id]]
		for one: Array in all:
			var k := Royale.Mark.new()
			k.by = one[0]
			k.kind = one[1]
			k.at = one[2]
			if k.kind == "place":
				k.at.y = game.level.floor_at(k.at)
			k.loot = one[3]
			k.ends = m.tick + 480
			r.point_out(k)
		await frames(20)
		await save("marks_own")
		game.input.yaw += PI
		await frames(6)
		await save("marks_behind")
		game.input.yaw -= PI
		game.input.map_open = true
		await frames(6)
		await save("marks_map")
		game.input.map_open = false
		p.hold(0, WeaponStats.from_table("m4"), 30, 60)
		p.state.plates = 0
	if "car" in only:
		var c: Car = r.cars[0]
		for other in r.cars:
			if absf(game.level.floor_at(other.at) - other.at.y) < .3 and game.level.on_road(other.at):
				c = other
		var h := c.place()
		look(h * Vector3(-4.4, 2.3, -5.6), h * Vector3(0, 1.1, 0), 45)
		await frames(3)
		await save("car_empty")
		look(h * Vector3(4.4, 2.8, 5.2), h * Vector3(0, 1.1, 0), 45)
		await save("car_back")
		on_ground(p, h * Vector3(-2.6, 0, 0))
		await frames(3)
		own()
		game.input.yaw = h.basis.get_euler().y - PI / 2
		await frames(2)
		await save("car_beside")
		c.enter(p)
		var mates := [m.soldiers[1], m.soldiers[2]]
		mates[0].hold(0, WeaponStats.from_table("ak47"), 30, 60)
		for s: Soldier in mates:
			c.enter(s)
			brains[s].c.yaw = c.yaw + (.9 if s == mates[1] else -.4)
		var go := InputEventKey.new()
		go.physical_keycode = KEY_W
		go.pressed = true
		Input.parse_input_event(go)
		await frames(80)
		await save("car_drive")
		h = c.shown()
		look(h * Vector3(-3.4, 3.2, -3.6), h * Vector3(0, 1.9, .5), 45)
		await save("car_people")
		look(h * Vector3(0, 4.2, 2.6), h * Vector3(0, 1.8, .4), 50)
		await save("car_hatch")
		go = go.duplicate()
		go.pressed = false
		Input.parse_input_event(go)
		own()
		await frames(150)
		c.leave(p)
		c.leave(mates[0])
		c.enter(mates[0])  # and now the other way round
		c.enter(p)
		p.hold(0, WeaponStats.from_table("ak47"), 30, 60)
		await frames(40)
		for turn: float in [0.0, 2.4]:
			game.input.yaw = c.place().basis.get_euler().y + turn
			game.input.pitch = -.12
			await frames(20)
			await save("car_guest%d" % int(turn))
		c.leave(p)
		on_ground(p, c.place() * Vector3(-7, 0, 3))
		for s: Soldier in mates:
			c.leave(s)
		c.hurt(9999, m.soldiers[-1])
		await frames(90)
		h = c.place()
		look(h * Vector3(-4.8, 2.8, -6), h * Vector3(0, 1.2, 0))
		await save("car_wreck")
		own()
		on_ground(p, town)
	if "edge" in only:
		m.tick = int(a[1]) - 60
		var area := r.area(m.tick)
		for i in 40:
			var from: Vector3 = area[0] + Vector3.FORWARD.rotated(Vector3.UP, i * .35) * (area[1] - 14.0)
			var to: Vector3 = from + (from - area[0]).normalized() * 30.0
			from.y = game.level.floor_at(from) + 1.6
			to.y = game.level.floor_at(to) + 3.0
			if game.level.inland(from) > 20.0 and i > 3 and m.clear(from, to) and m.open_sky(from):
				on_ground(p, from, i * .35)
				break
		await frames(4)
		await save("edge_own")
		on_ground(p, p.global_position + Vector3.FORWARD.rotated(Vector3.UP, game.input.yaw) * 22.0, game.input.yaw + 2.5)
		await frames(75)
		await save("edge_outside")
	if "map" in only:
		on_ground(p, town)
		game.input.map_open = true
		await frames(6)
		await save("map")
		game.input.map_open = false
	if "watch" in only:
		on_ground(p, town)
		on_ground(m.soldiers[1], town + Vector3(1.5, 0, -6))
		await frames(4)
		m.apply_damage(p, m.soldiers[-1], 500, false, "shot")
		await frames(60)
		await save("watch_dead")
		await frames(150)
		await save("watch")
	if "end" in only:
		for s in m.soldiers:
			if s.state.team == 0 and s.state.alive:
				m.apply_damage(s, m.soldiers[-1], 500, false, "shot")
		await frames(140)
		await save("end")
	get_tree().quit()
