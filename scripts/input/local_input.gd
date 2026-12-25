class_name LocalInput
extends Node
## Turns keyboard and mouse into PlayerCommands for the person at this computer.

const BASE_SENSITIVITY := 0.0022  ## radians per mouse count at sensitivity 1

var soldier: Soldier
var enabled := false
var yaw := 0.0
var pitch := 0.0

var _settle := 0.0  ## recoil climb still to settle back, radians
var _aim_toggle := false
var _crouch_toggle := false
var _jump_queued := false
var _slide_queued := false
var _reload_queued := false
var _melee_queued := false
var _slot := 0
var _wheel_at := 0  ## when the wheel last switched guns, ms


func attach(s: Soldier) -> void:
	soldier = s
	s.kicked.connect(_on_kick)


func reset_view(p_yaw: float) -> void:
	yaw = p_yaw
	pitch = 0.0
	_settle = 0.0
	_aim_toggle = false
	_crouch_toggle = false
	_slot = 0


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		var zoom := lerpf(1.0, 0.84 / soldier.weapon.aim_zoom(), soldier.state.aim_amount)
		var k: float = BASE_SENSITIVITY * Settings.sensitivity * zoom
		yaw = wrapf(yaw - event.screen_relative.x * k, -PI, PI)
		var dy: float = -event.screen_relative.y * k
		pitch = clampf(pitch + dy, -1.5, 1.5)
		if dy < 0.0:  # the player is already pulling the recoil down, so do not settle it twice
			_settle = maxf(0.0, _settle + dy)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				_jump_queued = not _crouch_toggle
				_crouch_toggle = false
			KEY_R: _reload_queued = true
			KEY_C:
				if soldier.state.move != PlayerState.Move.NORMAL or (Input.is_physical_key_pressed(KEY_SHIFT) and _axis(KEY_S, KEY_W) > 0.0):
					_slide_queued = true
				else:
					_crouch_toggle = not _crouch_toggle
			KEY_SHIFT: _aim_toggle = false
			KEY_Q: _aim_toggle = not _aim_toggle
			KEY_V: _melee_queued = true
			KEY_1: _slot = 0
			KEY_2: _slot = 1
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# One flick of a wheel can send many steps; count them as one.
		if Time.get_ticks_msec() - _wheel_at > 250:
			_slot = 1 - _slot
		_wheel_at = Time.get_ticks_msec()


func command(delta: float) -> PlayerCommand:
	var c := PlayerCommand.new()
	if enabled:
		c.move = Vector2(_axis(KEY_A, KEY_D), _axis(KEY_S, KEY_W))
		c.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		c.sprint = Input.is_physical_key_pressed(KEY_SHIFT)
		if c.sprint and c.move.y > 0.0:
			_crouch_toggle = false
		c.aim = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _aim_toggle
		c.crouch = _crouch_toggle
		c.jump = _jump_queued
		c.jump_held = Input.is_physical_key_pressed(KEY_SPACE)
		c.slide = _slide_queued
		c.reload = _reload_queued
		c.grenade = Input.is_physical_key_pressed(KEY_G)
		c.melee = _melee_queued
	c.slot = _slot
	_jump_queued = false
	_slide_queued = false
	_reload_queued = false
	_melee_queued = false
	if not c.fire and _settle > 0.0:
		var back := minf(_settle, _settle * 9.0 * delta + 0.0004)
		_settle -= back
		pitch -= back
	c.yaw = yaw
	c.pitch = pitch
	return c


func _axis(neg: Key, pos: Key) -> float:
	return float(Input.is_physical_key_pressed(pos)) - float(Input.is_physical_key_pressed(neg))


func _on_kick(up: float, side: float) -> void:
	pitch = clampf(pitch + up, -1.5, 1.5)
	yaw = wrapf(yaw + side, -PI, PI)
	_settle += up * soldier.weapon.recoil_recovery
