class_name LocalInput
extends Node
## Turns keyboard and mouse into PlayerCommands for the person at this computer.

signal nothing_to_call(kind: int)  ## asked for a reward that has not been earned

const REWARD_KEYS := [KEY_3, KEY_4, KEY_5, KEY_6]  ## by Support.Kind
const BASE_SENSITIVITY := 0.0022  ## radians per mouse count at sensitivity 1

var soldier: Soldier
var enabled := false
var yaw := 0.0
var pitch := 0.0

var _settle := Vector2.ZERO  ## recoil still to settle back, radians: side, up
var _rise := Vector2.ZERO  ## recoil on its way into the view
var _since_kick := 99.0
var _lag := 1.0
var _fire_queued := false  ## clicked since the last tick
var _click_view := Vector2.ZERO  ## where the view pointed at that moment
var _aim_toggle := false
var _crouch_toggle := false
var _prone_toggle := false
var _jump_queued := false
var _slide_queued := false
var _reload_queued := false
var _melee_queued := false
var _rewards := []  ## to call in, one a tick; see PlayerCommand.reward
var choosing_strike := false  ## the airstrike key is held, to choose the place
var strike_ok := false  ## and there is ground there; AirView says so
var _slot := 0
var _seat: Support  ## the helicopter being ridden in
var _door := 0.0  ## the way its door faced when last looked
var _wheel_at := 0  ## when the wheel last switched guns, ms


func attach(s: Soldier) -> void:
	soldier = s
	s.kicked.connect(_on_kick)


func reset_view(p_yaw: float) -> void:
	yaw = p_yaw
	pitch = 0.0
	_settle = Vector2.ZERO
	_rise = Vector2.ZERO
	_fire_queued = false
	_aim_toggle = false
	_crouch_toggle = false
	_prone_toggle = false
	choosing_strike = false
	_rewards.clear()
	_slot = 0
	_seat = null


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		var aim := soldier.shown_aim()
		var zoom := lerpf(1.0, Tuning.gunplay().aim_sensitivity / soldier.aim_zoom(), aim * aim * (3 - 2 * aim))  # eased like the zoom itself
		var k: float = BASE_SENSITIVITY * Settings.sensitivity * zoom
		var dx: float = -event.screen_relative.x * k
		yaw = wrapf(yaw + dx, -PI, PI)
		var dy: float = -event.screen_relative.y * k
		pitch = clampf(pitch + dy, -1.5, 1.5)
		# What the player pulls back themselves must not settle a second time.
		_settle.y = _less(_settle.y, dy)
		_settle.x = _less(_settle.x, dx)
		_stay_in_door()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				_jump_queued = not _crouch_toggle and not _prone_toggle  # from the ground it only stands up
				_crouch_toggle = false
				_prone_toggle = false
			KEY_R: _reload_queued = true
			KEY_C:
				if soldier.state.move != PlayerState.Move.NORMAL or (Input.is_physical_key_pressed(KEY_SHIFT) and _axis(KEY_S, KEY_W) > 0.0):
					_slide_queued = true
				else:
					_crouch_toggle = _prone_toggle or not _crouch_toggle
					_prone_toggle = false
			KEY_Z:
				_prone_toggle = not _prone_toggle and soldier.state.move in [PlayerState.Move.NORMAL, PlayerState.Move.SLIDE]
				_crouch_toggle = false
			KEY_SHIFT:
				_aim_toggle = false
				_prone_toggle = false
			KEY_Q: _aim_toggle = not _aim_toggle
			KEY_V: _melee_queued = true
			KEY_1: _slot = 0
			KEY_2: _slot = 1
			KEY_3, KEY_4, KEY_5, KEY_6: _ask_reward(REWARD_KEYS.find(event.physical_keycode))
	elif event is InputEventKey and not event.pressed and event.physical_keycode == REWARD_KEYS[Support.Kind.AIRSTRIKE]:
		if choosing_strike and strike_ok:
			_rewards.append(1 + Support.Kind.AIRSTRIKE)
		choosing_strike = false
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		choosing_strike = false
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_fire_queued = true
		_click_view = Vector2(yaw, pitch)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# One flick of a wheel can send many steps; count them as one.
		if Time.get_ticks_msec() - _wheel_at > 250:
			_slot = 1 - _slot
		_wheel_at = Time.get_ticks_msec()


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
		c.move = Vector2(_axis(KEY_A, KEY_D), _axis(KEY_S, KEY_W))
		c.fire = _fire_queued or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		c.sprint = Input.is_physical_key_pressed(KEY_SHIFT)
		if c.sprint and c.move.y > 0.0:
			_crouch_toggle = false
		c.aim = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _aim_toggle
		c.crouch = _crouch_toggle
		c.prone = _prone_toggle
		c.jump = _jump_queued
		c.jump_held = Input.is_physical_key_pressed(KEY_SPACE)
		c.slide = _slide_queued
		c.reload = _reload_queued
		c.grenade = Input.is_physical_key_pressed(KEY_G)
		c.special = Input.is_physical_key_pressed(KEY_F)
		c.melee = _melee_queued
		c.reward = _rewards.pop_front() if _rewards else 0
	else:
		_rewards.clear()
		choosing_strike = false
	c.slot = _slot
	_jump_queued = false
	_slide_queued = false
	_reload_queued = false
	_melee_queued = false
	c.yaw = _click_view.x if _fire_queued else yaw
	c.pitch = _click_view.y if _fire_queued else pitch
	_fire_queued = false
	# What was on the screen: this and everyone else's place, a little behind the rules.
	c.lag = maxf(_lag, -1.0)
	c.seen = soldier.game.tick - 2 + _lag
	_lag -= 1.0  # a slow screen can have several ticks to a picture
	return c


## A click the rules have not got to yet.
func click_waiting() -> bool:
	return _fire_queued and enabled and not soldier.game.over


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
	_ride()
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


## In the gunner's seat the view is carried round with the helicopter. Getting in starts it
## looking down at the level, and getting out turns it back to the way the soldier faces.
func _ride() -> void:
	var sup := soldier.ride()
	if sup:
		var door := sup.door_yaw(_on_screen())
		if sup != _seat:
			_level_out(door, -.42)
		else:
			yaw = wrapf(yaw + angle_difference(_door, door), -PI, PI)
		_seat = sup
		_door = door
		_stay_in_door()
	elif _seat and soldier.state.move != PlayerState.Move.ABOARD:
		if soldier.state.alive:
			_level_out(soldier.state.faced, 0.0)
		_seat = null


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


func _axis(neg: Key, pos: Key) -> float:
	return float(Input.is_physical_key_pressed(pos)) - float(Input.is_physical_key_pressed(neg))


func _on_kick(up: float, side: float) -> void:
	_rise += Vector2(side, up)
	_settle += Vector2(side, up) * Tuning.gunplay().recoil_settle_share
	_since_kick = 0.0
