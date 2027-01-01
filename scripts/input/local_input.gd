class_name LocalInput
extends Node
## Turns keyboard and mouse into PlayerCommands for the person at this computer.
## KeyBindings says which key does what.

signal nothing_to_call(kind: int)  ## asked for a reward that has not been earned

const BASE_SENSITIVITY := 0.0022  ## radians per mouse count at sensitivity 1

var soldier: Soldier
var enabled := false:
	set(on):
		if on != enabled:  # a button let go in the meantime would go unnoticed
			_down.clear()
			_ctrl_click = false
		enabled = on
var yaw := 0.0
var pitch := 0.0

var _settle := Vector2.ZERO  ## recoil still to settle back, radians: side, up
var _rise := Vector2.ZERO  ## recoil on its way into the view
var _since_kick := 99.0
var _lag := 1.0
var _fire_queued := false  ## clicked since the last tick
var _clicked := false  ## the same, for `take_click`
var _click_view := Vector2.ZERO  ## where the view pointed at that moment
var _down := {}  ## mouse buttons held down, as codes of KeyBindings
var _ctrl_click := false  ## the left button is down, but reported as the right one; see _button
var _aim_toggle := false
var _crouch_toggle := false
var _prone_toggle := false
var _jump_queued := false
var _slide_queued := false
var _reload_queued := false
var _melee_queued := false
var _plate_queued := false
var _trade_queued := false
var _use_queued := false
var _mark_queued := false
var _rewards := []  ## to call in, one a tick; see PlayerCommand.reward
var choosing_strike := false  ## the airstrike key is held, to choose the place
var strike_ok := false  ## and there is ground there; AirView says so
var map_open := false  ## the map of the whole level, in Closing Ground
var _slot := 0
var _seat: Support  ## the helicopter being ridden in
var _sight := Vector3.ZERO  ## the place its minigun's sight rests on
var _sight_tick := 0.0  ## when that was last worked out
var _rested := Vector2.ZERO  ## and the yaw and pitch that gave
var followed: Soldier  ## the enemy the minigun's sight goes along with
var _followed_at := Vector3.ZERO  ## where they were then
var _since_mouse := 9.0
var _later := Vector2.ZERO  ## with `Settings.smooth_mouse`, the half of this frame's mouse movement that the next one shows
var _due := Vector2.ZERO  ## and the half kept from the frame before
var _heading := INF  ## of the car they were in on the last picture
var _wheel_at := 0  ## when the wheel last switched guns, ms


func attach(s: Soldier) -> void:
	soldier = s
	s.kicked.connect(_on_kick)


func reset_view(p_yaw: float) -> void:
	yaw = p_yaw
	pitch = 0.0
	_settle = Vector2.ZERO
	_rise = Vector2.ZERO
	_later = Vector2.ZERO
	_due = Vector2.ZERO
	_fire_queued = false
	_aim_toggle = false
	_crouch_toggle = false
	_prone_toggle = false
	choosing_strike = false
	_rewards.clear()
	_slot = 0
	_seat = null


## Buttons are read before anything on the screen can take them, or one could seem held for ever.
func _input(event: InputEvent) -> void:
	if not enabled or not event is InputEventMouseButton:
		return
	var code := -_button(event)
	if not KeyBindings.allowed(code):  # the wheel
		return
	if event.pressed:
		_down[code] = true
		_press(KeyBindings.action_of(code))
	else:
		_down.erase(code)
		_release(KeyBindings.action_of(code))


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		var aim := soldier.shown_aim()
		var zoom := lerpf(1.0, Tuning.gunplay().aim_sensitivity / soldier.aim_zoom(), aim * aim * (3 - 2 * aim))  # eased like the zoom itself
		var k: float = BASE_SENSITIVITY * Settings.sensitivity * zoom
		var by: Vector2 = -event.screen_relative * k
		_since_mouse = 0.0
		if Settings.smooth_mouse:
			# A mouse that reports 90 times a second gives one frame in two a double share, and an even
			# hand turns the view unevenly. So half of every movement is shown a frame later.
			by /= 2
			_later += by
		_look(by)
	elif event is InputEventKey and not event.echo:
		var action := KeyBindings.action_of(event.physical_keycode)
		if event.pressed:
			_press(action)
		else:
			_release(action)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# One flick of a wheel can send many steps; count them as one.
		if Time.get_ticks_msec() - _wheel_at > 250:
			_slot = 1 - _slot
		_wheel_at = Time.get_ticks_msec()


## Turns the view by what the hand did.
func _look(by: Vector2) -> void:
	yaw = wrapf(yaw + by.x, -PI, PI)
	pitch = clampf(pitch + by.y, -1.5, 1.5)
	# What the player pulls back themselves must not settle a second time.
	_settle.y = _less(_settle.y, by.y)
	_settle.x = _less(_settle.x, by.x)
	_stay_in_door()


func _press(action: String) -> void:
	match action:
		"fire":
			_fire_queued = true
			_clicked = not soldier.state.alive
			_click_view = Vector2(yaw, pitch)
		"aim":
			if Settings.toggle_aim and not choosing_strike:
				_aim_toggle = not _aim_toggle
			choosing_strike = false
		"jump":
			_jump_queued = not _crouch_toggle and not _prone_toggle  # from the ground it only stands up
			_crouch_toggle = false
			_prone_toggle = false
		"reload": _reload_queued = true
		"crouch":
			if soldier.state.move != PlayerState.Move.NORMAL or (_held("sprint") and _axis("back", "forward") > 0.0):
				_slide_queued = true
			else:
				_crouch_toggle = _prone_toggle or not _crouch_toggle
				_prone_toggle = false
		"prone":
			_prone_toggle = not _prone_toggle and soldier.state.move in [PlayerState.Move.NORMAL, PlayerState.Move.SLIDE]
			_crouch_toggle = false
		"sprint":
			_aim_toggle = false
			_prone_toggle = false
		"melee": _melee_queued = true
		"gun_1": _slot = 0
		"gun_2": _slot = 1
		"plate": _plate_queued = true
		"trade": _trade_queued = true
		"use": _use_queued = soldier.game.royale != null
		"mark": _mark_queued = soldier.game.royale != null
		"map": map_open = not map_open and soldier.game.royale != null
		"recon", "airstrike", "helicopter", "artillery" when soldier.game.royale == null: _ask_reward(KeyBindings.REWARDS.find(action))


func _release(action: String) -> void:
	if action == "airstrike":
		if choosing_strike and strike_ok:
			_rewards.append(1 + Support.Kind.AIRSTRIKE)
		choosing_strike = false


func _held(action: String) -> bool:
	for code: int in KeyBindings.codes(action):
		if _down.has(code) if code < 0 else Input.is_physical_key_pressed(code as Key):
			return true
	return false


## The button that was really pressed or let go. On a Mac, a left click with Ctrl held is reported
## as a right click, and Ctrl lies down. The event's mask still tells which buttons are down.
## Once Ctrl does nothing in the game, it stays the right click that a Mac makes of it.
func _button(event: InputEventMouseButton) -> MouseButton:
	if event.button_index == MOUSE_BUTTON_RIGHT:
		var left_down := event.button_mask & MOUSE_BUTTON_MASK_LEFT != 0
		if event.pressed and event.ctrl_pressed and left_down and not _down.has(KeyBindings.LEFT) and KeyBindings.action_of(KEY_CTRL):
			_ctrl_click = true
			return MOUSE_BUTTON_LEFT
		if not event.pressed and _ctrl_click and not left_down:
			_ctrl_click = false
			return MOUSE_BUTTON_LEFT
	return event.button_index


## Most rewards start at once. An airstrike shows where it would land until the key is let go.
func _ask_reward(kind: int) -> void:
	if not soldier.state.alive or soldier.game.over:
		return
	if soldier.state.rewards[kind] <= 0:
		nothing_to_call.emit(kind)
	elif kind == Support.Kind.AIRSTRIKE:
		choosing_strike = true
	else:
		_rewards.append(1 + kind)


func command(_delta: float) -> PlayerCommand:
	var c := PlayerCommand.new()
	if enabled:
		c.move = Vector2(_axis("left", "right"), _axis("back", "forward"))
		c.fire = _fire_queued or _held("fire")
		c.sprint = _held("sprint")
		if c.sprint and c.move.y > 0.0:
			_crouch_toggle = false
		c.aim = _aim_toggle if Settings.toggle_aim else _held("aim")
		c.crouch = _crouch_toggle
		c.prone = _prone_toggle
		c.jump = _jump_queued
		c.jump_held = _held("jump")
		c.slide = _slide_queued
		c.reload = _reload_queued
		c.grenade = _held("grenade")
		var pouch := soldier.has_tool("pouch")
		c.special = _held("special") or (_held("use") and soldier.game.royale == null and not pouch)
		c.flash = pouch and _held("use")
		c.plate = _plate_queued
		c.device = _held("device")
		c.device_2 = _held("device_2")
		c.trade = _trade_queued
		c.melee = _melee_queued
		c.use = _use_queued
		c.mark = _mark_queued
		c.help = _held("use") and soldier.game.royale != null
		c.reward = _rewards.pop_front() if _rewards else 0
	else:
		_rewards.clear()
		choosing_strike = false
	c.slot = _slot
	_jump_queued = false
	_slide_queued = false
	_reload_queued = false
	_melee_queued = false
	_use_queued = false
	_mark_queued = false
	_plate_queued = false
	_trade_queued = false
	c.yaw = _click_view.x if _fire_queued else yaw
	c.pitch = _click_view.y if _fire_queued else pitch
	_fire_queued = false
	# What was on the screen: this and everyone else's place, a little behind the rules.
	c.lag = maxf(_lag, -1.0)
	c.seen = soldier.game.tick - 2 + _lag
	_lag -= 1.0  # a slow screen can have several ticks to a picture
	return c


## The key for the scores is held.
func wants_scores() -> bool:
	return enabled and _held("scores")


## A click the rules have not got to yet.
func click_waiting() -> bool:
	return _fire_queued and enabled and not soldier.game.over


## Whether there was a click, which is then over. For someone who is out of the round.
func take_click() -> bool:
	var was := _fire_queued or _clicked
	_fire_queued = false
	_clicked = false
	return was


## Asked to lie down, and could not for want of room.
func cramped() -> bool:
	var st := soldier.state
	return _prone_toggle and st.on_foot() and st.on_floor and st.move == PlayerState.Move.NORMAL and st.crouch_amount == 1.0 and st.prone_amount == 0.0


func recoil_left() -> float:
	return _settle.length()


func _less(left: float, by: float) -> float:
	return left if left * by >= 0.0 else (maxf(0.0, left + by) if left > 0.0 else minf(0.0, left + by))


## Recoil moves the view, never the other way round: mouse movement is added directly above.
func _process(delta: float) -> void:
	_lag = Engine.get_physics_interpolation_fraction()
	if soldier == null:
		return
	if _due != Vector2.ZERO and enabled:
		_look(_due)
	_due = _later
	_later = Vector2.ZERO
	_ride()
	_drive(delta)
	var t := Tuning.gunplay()
	_since_kick += delta
	if _rise != Vector2.ZERO:
		var go: Vector2 = _rise * (1 - exp(-delta * t.recoil_rise_rate)) if _rise.length() > .00002 else _rise
		_rise -= go
		_turn(go)
	if _settle != Vector2.ZERO and _since_kick > t.recoil_settle_after:
		var back: Vector2 = _settle * (1 - exp(-delta * t.recoil_settle_rate)) if _settle.length() > .0002 else _settle
		_settle -= back
		_turn(-back)


## In a car the view turns as the car does. The driver's also comes back round behind it when the mouse rests.
func _drive(delta: float) -> void:
	_since_mouse += delta
	if not soldier.state.in_car() or not soldier.state.alive:
		_heading = INF
		return
	var c: Car = soldier.game.royale.cars[soldier.state.car - 1]
	var now := c.shown().basis.get_euler().y
	if _heading == INF:
		if soldier.state.move == PlayerState.Move.DRIVE:
			yaw = now
			pitch = -.10
	else:
		yaw = wrapf(yaw + angle_difference(_heading, now), -PI, PI)
	_heading = now
	if soldier.state.move == PlayerState.Move.DRIVE and _since_mouse > 1.2 and c.speed() > 4.0:
		var k := 1 - exp(-delta * 2.2 * clampf(_since_mouse - 1.2, 0, 1))
		yaw = lerp_angle(yaw, now, k)
		pitch = lerpf(pitch, -.10, k)


## In the gunner's seat the sight stays on the place it points at while the helicopter flies on,
## so that the mouse only has to do the aiming. Near an enemy in sight it also goes most of
## the way with them. Getting in starts it looking down at the level, and getting out turns
## it back to the way the soldier faces.
func _ride() -> void:
	var sup := soldier.ride()
	if sup:
		if sup != _seat:
			_level_out(sup.door_yaw(_on_screen()), -.42)
			_seat = sup
			followed = null
			_rest_sight(_on_screen())
		else:
			if Vector2(yaw, pitch) != _rested:  # turned by the player since the last picture
				_rest_sight(_sight_tick)
			_follow()
			_keep_sight()
	elif _seat and soldier.state.move != PlayerState.Move.ABOARD:
		if soldier.state.alive:
			_level_out(soldier.state.faced, 0.0)
		_seat = null
		followed = null


## Takes hold of the place the sight is on, as seen from the helicopter at that tick.
func _rest_sight(tick: float) -> void:
	var eye := _seat.gunner_eye(tick, yaw, pitch)
	var look := Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD
	if followed:
		_sight = eye + look * eye.distance_to(_followed_at)
	else:
		var hit := soldier.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + look * soldier.game.level.eye_reach, Soldier.LAYER_WORLD))
		_sight = hit.position if hit else eye + look * soldier.game.level.eye_reach
	_sight_tick = tick
	_rested = Vector2(yaw, pitch)


## Turns back to that place from where the helicopter is now, as far as the gun can.
func _keep_sight() -> void:
	var tick := _on_screen()
	for i in 3:  # the eye moves a little as the gun turns
		var to := _sight - _seat.gunner_eye(tick, yaw, pitch)
		yaw = atan2(-to.x, -to.z)
		pitch = atan2(to.y, Vector2(to.x, to.z).length())
	var free := Vector2(yaw, pitch)
	_stay_in_door()
	_sight_tick = tick
	_rested = Vector2(yaw, pitch)
	if absf(angle_difference(free.x, yaw)) > .0001 or absf(free.y - pitch) > .0001:
		_rest_sight(tick)


## Moves the sight along with the enemy nearest to it.
func _follow() -> void:
	if followed:
		var went := _middle(followed) - _followed_at
		if went.length() < 3.0:  # a step, not a new life
			_sight += went * float(Tuning.streaks().gunner_follow)
	var was := followed
	var eye := _seat.gunner_eye(_sight_tick, yaw, pitch)
	var line := (_sight - eye).normalized()
	followed = null
	var nearest: float = Tuning.streaks().gunner_follow_m
	for s: Soldier in soldier.game.soldiers:
		if s.state.team == soldier.state.team or not s.state.on_foot():
			continue
		var to := _middle(s) - eye
		var off := to.cross(line).length() * (.6 if s == was else 1.0)  # not back and forth between two
		if off < nearest and to.dot(line) > 0.0 and soldier.game.sees(eye, _middle(s)):
			nearest = off
			followed = s
	if followed:
		_followed_at = _middle(followed)
	if followed != was:  # the same line, but held at another distance
		_sight = eye + line * (eye.distance_to(_followed_at) if followed else eye.distance_to(_sight))


func _middle(s: Soldier) -> Vector3:
	return s.get_global_transform_interpolated().origin + s.heart(.6) - s.global_position


func _level_out(p_yaw: float, p_pitch: float) -> void:
	yaw = p_yaw
	pitch = p_pitch
	_settle = Vector2.ZERO
	_rise = Vector2.ZERO
	_aim_toggle = false
	_crouch_toggle = false
	_prone_toggle = false


func _stay_in_door() -> void:
	var sup := soldier.ride()
	if sup:
		var aim := sup.hold_aim(yaw, pitch, _on_screen())
		yaw = aim.x
		pitch = aim.y


## The tick that things in the air are drawn at just now.
func _on_screen() -> float:
	return soldier.game.now() + Engine.get_physics_interpolation_fraction() - 1.0


func _turn(by: Vector2) -> void:
	yaw = wrapf(yaw + by.x, -PI, PI)
	pitch = clampf(pitch + by.y, -1.5, 1.5)


## A gun just picked up is the one wanted in hand.
func want_slot(slot: int) -> void:
	_slot = slot


func _axis(neg: String, pos: String) -> float:
	return float(_held(pos)) - float(_held(neg))


func _on_kick(up: float, side: float) -> void:
	_rise += Vector2(side, up)
	_settle += Vector2(side, up) * Tuning.gunplay().recoil_settle_share
	_since_kick = 0.0
