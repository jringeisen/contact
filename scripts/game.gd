class_name Game
extends Node3D
## Wires the round, the player's input and the visuals together.

var level: Level
var current: Match
var player: Soldier
var input: LocalInput
var view: FirstPersonView
var effects: Effects
var air: AirView
var field: RoyaleView  ## what only Closing Ground shows: helicopters, what lies about, cars, the edge of the area
var ground: PointsView  ## the edges of the points, in that mode
var hud: Hud
var menu := Menu.new()
var armory := ArmoryScreen.new()
var frame_info := FrameInfo.new()
var tally: Tally  ## what this round does for the player's rank and badges; none on the live range
var pace: Pace  ## how quickly fights come and end
var operation: Operation  ## under way, also between its rounds; null while playing single rounds
var session := Session.new()  ## the connection to others, when playing together
var paused := false

var _round: Node3D
var _earned := 0  ## money made this round
var _did := {}  ## and what counts for Supply in an operation, see Operation.worth
var _squad := {}  ## how everyone playing on this side made their kills, which the enemy of an operation answers to
var _praise := 0  ## commendations for the place in Closing Ground
var _menu_camera := Camera3D.new()
var _menu_time := 0.0
var _since_tune := 0.0
var _steady := SteadyFrames.new()
var _cover: Control  ## hides the first pictures of a round
var _walking := false  ## only looking round the level
var _stop := 0  ## of the island's places, the one N goes to next
var _building: Control  ## says that a level is being built
var _away := false  ## another app is in front
var _late_ms := int(OS.get_environment("MOUSE_LATE")) if OS.has_environment("MOUSE_LATE") else 4  ## ms to wait in each frame before reading the mouse again, see `_process`; MOUSE_LATE=0 before the game's command turns it off, to compare
var _paced := false  ## playing, with the screen setting the pace
var _wanted := 60  ## frames a second to draw just now; `Engine.max_fps` is 0 while the screen sets the pace
var _ui := CanvasLayer.new()


func _ready() -> void:
	# Only soldiers move on physics ticks; everything else is placed per frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui.child_entered_tree.connect(func(n: Node) -> void:  # a theme does not reach through a CanvasLayer
		if n is Control:
			n.theme = Lettering.theme())
	add_child(_ui)
	_ui.add_child(menu)
	_ui.add_child(armory)
	_ui.add_child(frame_info)
	# The armory covers the whole screen, so the level behind it need not be drawn.
	armory.visibility_changed.connect(func() -> void:
		get_viewport().disable_3d = armory.visible
		_limit_frames())
	menu.visibility_changed.connect(_limit_frames)
	Settings.changed.connect(_limit_frames)
	_limit_frames()
	if OS.get_environment("LOOK_LOG"):
		var log: Node = load("res://scripts/view/look_log.gd").new()
		log.game = self
		add_child(log)
	armory.closed.connect(_on_armory_closed)
	menu.armory_pressed.connect(func() -> void:
		menu.hide()
		armory.open())
	menu.show_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	_use_level(Settings.level)
	add_child(_menu_camera)
	_menu_camera.fov = 50
	Settings.changed.connect(apply_quality)
	menu.level_picked.connect(_on_level_picked)
	menu.card_changed.connect(_show_card)
	# The window only reaches its full-screen size some time after launch.
	get_viewport().size_changed.connect(_scale_view)
	_connect_session()
	menu.play_pressed.connect(start_round)
	menu.resume_pressed.connect(func() -> void: set_paused(false))
	menu.quit_round_pressed.connect(leave_round)
	menu.operation_on = func() -> Operation: return operation
	menu.operations.handed.connect(_hand_over)
	menu.operations.opened.connect(_open_operation)
	menu.operations.closed.connect(_close_operation)
	menu.operations.chosen.connect(func(id: String) -> void:
		if not is_instance_valid(_building):
			operation = Profile.start_operation(id)
			if operation:
				start_round())
	menu.operations.went.connect(func(road: String) -> void:
		if not is_instance_valid(_building) and operation.go(road):
			Profile.keep_operation(operation)  # before the round, so that closing the game does not take it back
			start_round())
	leave_round()
	if Updates.misplaced():
		menu.show_move()


## Puts up a level in place of the one there is. Takes a moment.
func _use_level(id: String) -> void:
	id = Levels.known(id)
	if level and level.id == id:
		return
	if level:
		level.free()  # at once, so that its walls do not end up in the new one's ways
	level = Levels.make(id)
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	Fire.use(level)
	apply_quality()


## The level that the next round is played in.
func _next_level() -> String:
	if operation:
		return operation.plan()[0]
	return Levels.known(session.lobby.get("level", "") if session.active() and not session.hosting else Settings.level)


## Between rounds, brings the next level behind the menu, and says so meanwhile.
func _prepare_level() -> void:
	if current or level == null or level.id == _next_level():
		return
	if not is_instance_valid(_building):
		await _say_building()
		if current == null:
			_use_level(_next_level())


## Covers the screen until the level is up. It is drawn before this returns.
func _say_building() -> void:
	_building = _cover_with("Building %s…" % Levels.ALL[_next_level()].name)
	await get_tree().process_frame
	await get_tree().process_frame
	_building.queue_free()


func _on_level_picked() -> void:
	if session.hosting:
		session.share_lobby()
	_prepare_level()


func apply_quality() -> void:
	draw_level(level, Settings.quality, get_viewport())
	_scale_view()


## Everything that a setting for graphics (0 to 2) changes in how a level is drawn, apart from how many lines it has.
static func draw_level(level: Level, q: int, view: Viewport) -> void:
	var env := level.environment
	env.ssao_enabled = q >= 1
	env.ssao_intensity = 2.2
	env.ssao_radius = 1.1
	env.ssil_enabled = q >= 2
	env.volumetric_fog_enabled = q >= 2
	env.volumetric_fog_density = level.haze
	env.volumetric_fog_albedo = Color(.9, .88, .84)
	env.volumetric_fog_sky_affect = .2
	# Without glow, OpenGL sets colours before adding up the lights, and soldiers turn nearly black.
	env.glow_enabled = q >= 1 or Materials.simple()
	level.b.wear.show(q >= (2 if Materials.simple() else 1))  # Intel Macs have the least to spare
	if "growth" in level:
		level.growth.scale_to(q)
		level.ground_for(q)
	level.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# Soft shadows and contact shading are the two dearest effects per pixel.
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	RenderingServer.directional_shadow_atlas_set_size([2048, 3072, 4096][q], true)
	level.sun.light_angular_distance = .5 if q >= 2 else 0.0  # above 0, shadows widen with distance at extra cost
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if q >= 2 else RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
			true, .5, 2, 30, 80)
	# OpenGL has no screen-space smoothing, so edges need MSAA from Medium up.
	view.msaa_3d = Viewport.MSAA_2X if q >= (1 if Materials.simple() else 2) else Viewport.MSAA_DISABLED


## Draws 3D with about as many lines as the setting asks for, and scales that up to the window.
## On a very large screen the picture this scales is already half the window each way; see BigScreen.
func _scale_view() -> void:
	var vp := get_viewport()
	var target: float = [800.0, 1080.0, 1440.0][Settings.quality]
	# Apple's own upscaler costs less than FSR, but exists only with Metal.
	var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
	if Materials.simple():
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR  # all that OpenGL has
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL if metal else Viewport.SCALING_3D_MODE_FSR
	if not Settings.steady:
		_steady.share = 1.0
	vp.scaling_3d_scale = clampf(target / maxf(1.0, vp.size.y), .33, 1.0) * _steady.share


## Draws no more frames than the moment needs. Without a limit, a 120 Hz screen
## doubles the work, and menus cost as much as playing.
func _limit_frames() -> void:
	var fps: int = Settings.max_fps
	var playing := false
	if _away:
		fps = 30 if session.active() else 10  # others are waiting on this computer
	elif menu.visible and not armory.visible:
		fps = mini(fps, 30)
	else:
		playing = true
	_wanted = fps
	# A limit is kept by sleeping, which drifts against the screen's own beat until frames are dropped several in a row.
	# So when the screen shows no more than is wanted anyway, it alone sets the pace.
	_paced = playing and _screen_paces(fps)
	Engine.max_fps = 0 if _paced else fps


## True if waiting for the screen already holds the game to `fps` frames a second or fewer.
func _screen_paces(fps: int) -> bool:
	if DisplayServer.get_name() == "headless":
		return false  # no screen to wait for
	if DisplayServer.window_get_vsync_mode() not in [DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE]:
		return false
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz < 1.0:  # unknown
		hz = 60.0
	return fps >= roundi(hz)


## Starts a round. When playing together, only the host does this.
func start_round() -> void:
	if is_instance_valid(_building):
		return
	if level.id != _next_level():  # picked since the last round; `_begin` puts it up
		await _say_building()
	if session.active():
		if session.hosting:
			session.start_round(operation)
		return
	var guns := Profile.loadout()
	if operation:
		RoundPlan.equip(guns, Profile.brought(operation))
	_begin(RoundPlan.make([{"name": "You", "team": 0, "bot": false, "guns": guns}], true, operation))


## Sets up a round from its plan; see Session.start_round for what is in it.
func _begin(info: Dictionary) -> void:
	_drop_round()
	_use_level(info.level)
	get_tree().paused = false
	paused = false
	armory.hide()
	if session.active() and not session.hosting:
		Tuning.adopt(info.get("tuning"))
	elif not session.active():
		Tuning.reload()
	_round = Node3D.new()
	_round.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_round)
	var following := session.active() and not session.hosting
	if following:
		operation = Profile.follow_operation(info.operation)
	current = Replica.new() if following else Match.new()
	current.level = level
	Materials.area = level.scanned
	current.sides = info.sides
	current.salt = info.salt
	level.begin(current)
	current.score_limit = info.limit
	current.set_mode(info.mode)
	_round.add_child(current)
	effects = Effects.new()
	_round.add_child(effects)
	effects.marks.use(level)
	if level.surface() > -INF:
		effects.wet(level)

	_earned = 0
	_did = {"kills": 0, "assists": 0, "points": 0, "packs": 0}
	_squad = {"kills": 0, "far": 0, "air": 0}
	_praise = 0
	for r: Dictionary in info.roster:
		current.add_soldier(r.name, r.team, r.bot, WeaponStats.from_table(r.guns[0][0], r.guns[0][1]), WeaponStats.from_table(r.guns[1][0], r.guns[1][1]))
		if r.guns.size() > 2:
			current.outfit(current.soldiers[-1], r.guns[2])
	player = current.soldiers[info.you]
	if following:
		(current as Replica).me = player
	input = LocalInput.new()
	_round.add_child(input)
	input.attach(player)
	current.brains[player] = input
	view = FirstPersonView.new()
	view.setup(player, input, effects, current.sides[player.state.team])
	current.killed.connect(view.on_killed)
	_round.add_child(view)

	for s in current.soldiers:
		if s == player:
			continue
		if not following:
			var brain := session.brain_for(s.state.id) if session.active() else null
			if brain:
				current.brains[s] = brain
			else:
				_give_to_bot(s, info.get("skill", Settings.bot_skill))
				current.brains[s].orders = info.roster[s.state.id].get("orders", {})
		var v := SoldierView.new()
		v.setup(s, effects, current.sides[s.state.team], s.state.team != player.state.team)
		current.killed.connect(v.on_killed)
		_round.add_child(v)
	if current.royale:
		field = RoyaleView.new()
		field.setup(current, player, view, effects)
		_round.add_child(field)
		var own := SoldierView.new()  # seen from behind while driving
		own.own = true
		own.setup(player, effects, current.sides[player.state.team])
		_round.add_child(own)
		current.royale.squad_out.connect(func(squad: int, place: int) -> void:
			if squad == player.state.team:
				_place(place))
		current.royale.armed.connect(func(s: Soldier, slot: int) -> void:
			if s == player:
				input.want_slot(slot)
				Sfx.play_ui("switch", -6))
	for s in current.soldiers:
		s.fired.connect(_on_fired.bind(s))
		s.struck.connect(_on_struck.bind(s))
	current.spawned.connect(func(s: Soldier) -> void:
		if s == player:
			input.reset_view(s.state.yaw)
		elif current.brains.has(s):
			current.brains[s].reset())
	current.grenade_thrown.connect(func(g: Grenade) -> void:
		effects.show_grenade(g)
		if g.thrower == player:
			Sfx.play_ui("throw", -8)
		else:
			Sfx.play_at("throw", g.global_position, -4, 18)
		if g.thrower == player and Shop.throw_price(g.kind) and not player.has_tool("pouch"):
			hud.spend(Shop.grenade(g.kind).name, Profile.pay_throw(g.kind))
			_hand_over())  # there may be no money left for the next one
	current.waded.connect(func(s: Soldier, loud: bool) -> void:
		effects.splash(s.global_position, 1.0 if loud else .4, false))
	current.smoke_began.connect(func(s: Smoke) -> void:
		effects.show_smoke(s, current)
		Sfx.play_at("smoke", s.at, 0, 30))
	current.flash_burst.connect(func(at: Vector3) -> void:
		effects.flash(at)
		Sfx.play_at("explosion", at, 0, 60, 1.7))
	current.blinded.connect(func(s: Soldier, seconds: float) -> void:
		if s == player and seconds > .8:
			Sfx.play_ui("ring", linear_to_db(clampf(seconds / 3.0, .2, 1.0)) - 10))
	current.rocket_launched.connect(func(r: Rocket) -> void: effects.show_rocket(r, view.rifle.muzzle.global_position if r.by == player else Vector3.INF))
	current.rocket_ended.connect(effects.end_rocket)
	current.exploded.connect(_on_exploded)
	current.finished.connect(_on_finished)
	pace = Pace.new()
	pace.watch(current, player)
	tally = null
	if not current.practice:
		tally = Tally.new()
		tally.watch(current, player)
		tally.promoted.connect(func(step: int) -> void:
			hud.promoted(step)
			_show_card())
		tally.badge_won.connect(func(id: String, tier: int) -> void:
			hud.badge_won(id, tier)
			_show_card())
	current.killed.connect(_on_killed)
	current.assisted.connect(func(helper: Soldier, _victim: Soldier) -> void:
		if helper == player:
			_earn("Assist", "assist", "", true, false, "assists"))
	if info.operation:
		current.steps_heard = Operation.table().steps_heard_m
		var plates := PlatesView.new()
		plates.setup(current, player)
		_round.add_child(plates)
		var things := DevicesView.new()
		things.setup(current, player, effects)
		_round.add_child(things)
	air = AirView.new()
	air.setup(current, player, input, effects)
	_round.add_child(air)
	ground = PointsView.new()
	ground.setup(current, player.state.team)
	_round.add_child(ground)
	current.point_changed.connect(_on_point_changed)
	current.plate_taken.connect(func(p: Array, by: Soldier) -> void:
		if by == player and p[3] and operation:
			_did.packs += 1
			hud.award("A heavy's pack", 0, int(Operation.table().supply.pack)))
	hud = Hud.new()
	hud.setup(current, player, view, input)
	frame_info.watch(current, player, input, view)
	_ui.add_child(hud)
	_ui.move_child(hud, 0)
	if following:
		session.follow(current)
	elif session.active():
		session.carry(current)
	for s in current.soldiers:
		current.respawn(s)
	view.camera.make_current()
	menu.hide()
	input.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_stop = 0
	_walking = info.mode == "walk"
	if _walking:
		hud.notice("N goes to the next place, F3 shows the frame rate")
	if operation and operation.responses:
		hud.alert("The enemy: %s" % " and ".join(operation.responses.map(func(id: String) -> String: return Operation.row("responses", id).name)), false)
	_rehearse()
	if following:
		session.send_loadout()


## Draws everything a fight can show once, behind a cover. Whatever the graphics card
## has to prepare for it then happens here, not at the first shot.
func _rehearse() -> void:
	if is_instance_valid(_cover):
		_cover.queue_free()
	var cover := _cover_with("Get ready")
	_cover = cover
	var shown := effects
	await get_tree().process_frame
	if field:
		var guns := field.guns_about()
		for id: String in guns:
			RifleModel.prepare(id, guns[id])
			await get_tree().process_frame
			if effects != shown or not is_instance_valid(shown):
				break
	for i in 5:
		if effects != shown or not is_instance_valid(shown):
			break
		if i < 2:
			var eye := view.camera.global_transform
			shown.rehearse(eye.origin - eye.basis.z * 2.5, eye.basis.x, [] if i else current.sides)
			air.rehearse(eye.origin - eye.basis.z * 6.0)
			ground.rehearse(eye.origin - eye.basis.z * 4.0)
			if field:
				field.rehearse(eye.origin - eye.basis.z * 2.5, eye.basis.x)
			if "growth" in level:
				level.growth.rehearse(eye.origin - eye.basis.z * 9.0)
			if level.train:
				level.train.rehearse(eye.origin - eye.basis.z * 14.0)
		view.rehearse(true)
		await get_tree().process_frame
	if is_instance_valid(shown) and effects == shown and current:
		view.rehearse(false)
		air.rehearsed()
		ground.rehearsed()
		if "growth" in level:
			level.growth.rehearsed()
		if level.train:
			level.train.rehearsed()
		shown.clear()
	if is_instance_valid(cover):
		var tw := cover.create_tween()
		tw.tween_property(cover, "modulate:a", 0.0, .25)
		tw.tween_callback(cover.queue_free)


## Covers the screen with a few words.
func _cover_with(text: String) -> ColorRect:
	var cover := ColorRect.new()
	cover.color = Color(.05, .06, .06)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := Label.new()
	words.text = text
	words.add_theme_font_size_override("font_size", 46)
	words.add_theme_font_override("font", Lettering.large())
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(words)
	_ui.add_child(cover)
	return cover


func _give_to_bot(s: Soldier, skill: float = Settings.bot_skill) -> void:
	var brain: BotBrain = RoyaleBrain.new(s, current, skill) if current.royale else BotBrain.new(s, current, skill)
	current.brains[s] = brain
	s.damaged.connect(func(_a: float, from: Vector3) -> void: brain.hurt_from(from))


# --- Playing together ---------------------------------------------------------

func _connect_session() -> void:
	add_child(session)
	menu.session = session
	session.round_ready.connect(_begin)
	session.lobby_changed.connect(_follow_host)
	session.lobby_changed.connect(menu.refresh_lobby)
	session.lobby_changed.connect(_prepare_level)
	session.joined.connect(func() -> void:
		if current:  # the host went back to the lobby
			_to_menu()
		menu.show_lobby())
	session.ended.connect(func(why: String) -> void:
		if operation and why:
			var kept := Profile.host_gone()
			if kept:
				why += " You keep the %s you held." % OperationScreens.praise(kept)
		operation = null
		_to_menu()
		menu.show_together(why))
	session.seat_left.connect(func(id: int) -> void:
		_give_to_bot(current.soldiers[id])
		current.soldiers[id].kit = current.soldiers[id].kit.duplicate()
		for own: String in ["card", "tools", "specialties"]:  # a bot has no rank, and would not know what to do with the rest
			current.soldiers[id].kit.erase(own)
		current.soldiers[id].state.is_bot = true
		current.brains[current.soldiers[id]].reset())
	session.seat_taken.connect(func(id: int, person: Dictionary) -> void:
		var s := current.soldiers[id]
		s.state.is_bot = false
		current.brains[s] = person.brain
		s.carry_next(person.loadout)
		s.kit = {}  # not what the one before them had
		s.state.rewards = [0, 0, 0, 0]
		current.outfit(s, person.loadout[2])
		current.respawn(s))
	session.seat_named.connect(func(id: int, to: String) -> void:
		current.soldiers[id].state.name = to)


func _on_fired(from: Vector3, hits: Array, s: Soldier) -> void:
	for h: Dictionary in hits:
		var top := level.surface()
		if h.point.y < top and from.y > top:  # the water stops the eye, not the bullet
			effects.splash(from.lerp(h.point, (from.y - top) / (from.y - h.point.y)), .5, h == hits[0])
			if h.kind != "body":
				continue
		effects.impact(h.point, h.normal, _worn_at(h.point, s) if h.kind == "body" else h.kind, true, h == hits[0])
	if hits and "growth" in level:
		effects.through_leaves(from, hits[0].point)
	var gun := s.weapon
	var quiet := gun.heard_from < WeaponStats.HEARD_FROM
	if s != player:  # their own is played with the rest of the shot, in FirstPersonView
		var d := from.distance_to(player.eye())
		Sfx.play_at(Sfx.shot_of(gun), from, -4, 55, Sfx.shot_pitch(gun))
		if d > 25 and not quiet:
			Sfx.play_at("shot_far", from, -8, 80)
		if s.state.team != player.state.team and hits:
			_near_miss(from, hits[0].point)
	for other: Soldier in current.brains:
		var brain = current.brains[other]
		if brain is BotBrain and other.state.alive:
			brain.hear(from, s.state.team, s.heard_from())


## What a bullet hit on a person there: "helmet", "plate" or "body". Only for show, so it goes by what is seen here.
func _worn_at(at: Vector3, shooter: Soldier) -> String:
	var nearest: Soldier
	var off := 1.3
	for s in current.soldiers:
		var d := at.distance_to(s.feet() + Vector3.UP * s.height() * .5)
		if s != shooter and d < off:
			nearest = s
			off = d
	if nearest == null:
		return "body"
	if at.distance_to(nearest.head()) < Soldier.HEAD * 1.25 and at.y > nearest.head().y:  # the face is bare
		return "helmet"
	return "plate" if nearest.state.armor > 0.0 else "body"


func _on_struck(at: Vector3, normal: Vector3, kind: String, s: Soldier) -> void:
	if kind != "none":
		effects.impact(at, normal, kind, false)
		Sfx.play_at("melee_hit", at, -2, 20)


func _on_exploded(at: Vector3, size := 1.0) -> void:
	effects.explode(at, size, not current.clear(at, at + Vector3.DOWN * 3.0))  # high up there is no dirt to throw
	level.on_blast(at, size)
	var d := at.distance_to(player.eye())
	Sfx.play_at("explosion", at, 4, 90 * size, 1.0 / size)
	view.blast(d / size)
	if at.y < level.surface() + .6:
		effects.splash(at, 5.0 * size)


func _near_miss(from: Vector3, to: Vector3) -> void:
	var p := Geometry3D.get_closest_point_to_segment(player.eye(), from, to)
	if p.distance_to(player.eye()) < 1.8 and p.distance_to(from) > 4 and p.distance_to(to) > .5:
		Sfx.play_at("whizz", p, -2, 20)


func _on_killed(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> void:
	var far: bool = how == "shot" and victim.global_position.distance_to(killer.global_position) >= Operation.table().far_m
	if not killer.state.is_bot and killer.state.team != victim.state.team:
		_squad.kills += 1
		_squad.far += int(far)
		_squad.air += int(how in Support.HOW)
	if killer == player and victim != player:
		var what: String = {"grenade": "Blew up %s", "rocket": "Rocket hit %s", "melee": "Struck down %s", "airstrike": "Airstrike hit %s", "helicopter": "Helicopter hit %s", "minigun": "Gunned down %s", "shot_down": "Shot down %s", "car": "Ran over %s", "car_blast": "Blew up %s", "barrage": "Barrage hit %s", "mine": "Your mine got %s"}.get(how, "Headshot on %s" if headshot else "Killed %s")
		if level.indoors and how in Support.HOW:
			what = Support.cause(how, true).capitalize().replace(" D", " d").replace(" B", " b") + " hit %s"
		_earn(what % victim.state.name, "kill", "headshot_bonus" if headshot else "", how in ["shot", "rocket"], how == "rocket", "kills")


func _on_point_changed(p: ControlPoint, team: int, by: Array) -> void:
	if team == player.state.team and player in by:
		_earn("Took %s" % p.letter(), "objective", "", true, false, "points")


## Pays the player from the table and gives the same event's XP to the gun in hand,
## unless the gun had no part in it.
func _earn(what: String, event: String, bonus := "", gun_did_it := true, by_rocket := false, did := "") -> void:
	if current.practice:
		return
	var supply := 0
	if operation and did:
		_did[did] += 1
		supply = int(Operation.table().supply[did.trim_suffix("s")])
	var pay: Dictionary = Armory.table().shop.earn
	var learn: Dictionary = Armory.table().weapon_xp
	var cash := int(pay.get(event, 0) + pay.get(bonus, 0))
	_earned += cash
	hud.award(what, cash, supply)
	var gun := player.weapon
	if by_rocket and player.guns[1].rocket:  # it may have been put away while the rocket flew
		gun = player.guns[1]
	for level: int in Profile.earn(gun.id, cash, int(learn.get(event, 0) + learn.get(bonus, 0)) if gun_did_it else 0):
		hud.level_up(gun.display_name, level, Armory.unlocks(gun.id, level))


func _on_finished(winner: int) -> void:
	input.enabled = false
	_squad["held"] = not current.points.is_empty() and current.score[0] >= current.score[1] * Operation.table().held_from
	if operation and operation.finish(winner == player.state.team, _did, false, _squad):
		Profile.keep_operation(operation)
		if session.hosting:
			session.share_operation.call_deferred(operation)  # once they have heard that the round is over
	if current.royale and winner == player.state.team:
		_place(1)
	_earn("Round finished", "match_complete", "match_won_bonus" if winner == player.state.team else "")
	await get_tree().create_timer(1.6).timeout
	if current == null or not current.over:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var mine := player.state.team
	hud.hide()
	if current.practice:
		menu.show_practice(player.state.kills, player.state.deaths, pace.report())
		return
	if current.royale:
		menu.show_placed(current.royale.places.get(mine, 1), player.state.kills, _earned, tally.report(), Scoreboard.squads(current, player), _praise)
		return
	menu.show_end(winner == mine, current.score[mine], current.score[1 - mine], player.state.kills, player.state.deaths, _earned, tally.report(), Scoreboard.rows(current, player))


## The player's squad has finished in Closing Ground.
func _place(place: int) -> void:
	_praise += Profile.pay_place("%08x" % current.salt, place)


func set_paused(on: bool) -> void:
	if current == null or current.over:
		return
	paused = on
	get_tree().paused = on and not session.active()  # others play on
	input.enabled = not on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if on:
		menu.show_pause()
	else:
		menu.hide()


## New purchases and fittings reach the player at the next spawn.
func _on_armory_closed() -> void:
	menu.refresh()
	_hand_over()


## The player's rank or badges are not what they were: tells everyone who sees them.
func _show_card() -> void:
	if current:
		player.kit = player.kit.duplicate()
		player.kit["card"] = Profile.card()
	if session.hosting:
		session.share_lobby()
	_hand_over()


## Tells whoever runs the round what the player now carries.
func _hand_over() -> void:
	if session.active() and not session.hosting:
		session.send_loadout()  # the host hands it over
	elif current and not current.over:
		var guns := Profile.loadout()
		if operation:
			RoundPlan.equip(guns, Profile.brought(operation))
		player.carry_next(guns)


func leave_round() -> void:
	if operation:
		var left := operation.finish(false, {}, true)
		if left:
			Profile.keep_operation(operation)
		if left and session.active() and not session.hosting:
			session.leave()
			return
		_to_menu()
		if left and session.hosting:
			session.close_round()
		session.drop_round()
		if session.hosting:
			session.share_operation(operation)
		menu.operations.show_operation(operation, left)
		return
	if session.hosting:
		_to_menu()
		session.close_round()
		menu.show_lobby()
	elif session.active():
		session.leave()
	else:
		_to_menu()
		menu.show_start()


## Carries on with the one under way, or shows which there are.
func _open_operation() -> void:
	var lost := Profile.pick_up_operation()
	operation = Profile.operation
	if session.hosting:
		session.share_operation(operation)
	_prepare_level()
	menu.operations.show_operation(operation, lost)


func _close_operation() -> void:
	operation = null
	_to_menu()
	if session.hosting:
		session.share_operation(null)
	if session.active():
		menu.show_lobby()
	else:
		menu.show_start()


## Someone who joined goes where the host's operation goes.
func _follow_host() -> void:
	if session.hosting or not session.in_lobby():
		return
	operation = Profile.follow_operation(session.lobby.operation)
	if current or not (menu.at_lobby() or menu.operations.showing()):
		return
	if operation and not operation.in_round():
		menu.operations.show_operation(operation)
	elif operation == null and menu.operations.showing():
		menu.show_lobby()


func _to_menu() -> void:
	_drop_round()
	get_tree().paused = false
	paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu_camera.make_current()
	_prepare_level()


func _drop_round() -> void:
	if _round:
		_round.process_mode = Node.PROCESS_MODE_DISABLED  # it lasts until the end of the frame, but must do nothing more
		_round.queue_free()
		hud.queue_free()
	_round = null
	frame_info.watch(null, null, null, null)
	hud = null
	current = null


func _process(delta: float) -> void:
	if _paced and _late_ms > 0 and current:
		# The engine reads the mouse as a frame begins, which with vsync is just when the screen has shown a picture, and
		# macOS hands out the mouse's reports a moment after that. So a report often missed its frame: the view stood still
		# for that one and turned twice as far in the next, in half of all frames of a round on the island. Waiting a little
		# and reading again gets most of them into this one. The wait comes out of time spent waiting for the screen anyway.
		OS.delay_usec(_late_ms * 1000)
		DisplayServer.process_events()
		Input.flush_buffered_events()
	_tune(delta)
	if current and not menu.visible and not armory.visible and not _away and Settings.steady and _steady.count(delta, _wanted):
		_scale_view()
	if level:
		level.show_carriers(current.on_screen() if current else _menu_time * 60)
	if _menu_camera.current:
		_menu_time += delta
		_menu_camera.global_transform = level.menu_view(_menu_time)


## Picks up saved changes to the tuning file, but never in the middle of playing together.
func _tune(delta: float) -> void:
	_since_tune += delta
	if _since_tune > .5 and not session.active():
		_since_tune = 0.0
		if Tuning.poll() and hud:
			for s in current.soldiers:
				for g in s.guns:
					g.fill(g.id, g.build)
			hud.notice("Settings reloaded")


## Switches thrust jump and wall run, to compare with staying on the ground.
func _switch_advanced() -> void:
	if hud == null:
		return
	if session.active():
		hud.notice("Movement can only be switched when playing alone")
		return
	var t := Tuning.movement()
	t.advanced_movement = not t.advanced_movement
	hud.notice("Thrust jump and wall run %s" % ("on" if t.advanced_movement else "off"))


## On a level that is only there to walk round, takes the player to its next place.
func _next_stop() -> void:
	if current == null or paused or not _walking:
		return
	if session.active():
		hud.notice("Going to the next place only works when playing alone")
		return
	_stop += 1
	var to: Array = level.stop(_stop)
	player.spawn(to[1], to[2])
	input.reset_view(to[2])
	hud.notice(to[0])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_N:
			_next_stop()
		elif event.physical_keycode == KEY_F4:
			_switch_advanced()
		elif event.physical_keycode == KEY_F6:
			set_paused(true)
			OS.shell_show_in_file_manager(Tuning.write_copy())
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		frame_info.visible = not frame_info.visible
	elif event.is_action_pressed("ui_cancel") and armory.visible:
		armory.close()
	elif event.is_action_pressed("ui_cancel") and current:
		set_paused(not paused)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and current and not paused:
		set_paused(true)
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		_limit_frames()
