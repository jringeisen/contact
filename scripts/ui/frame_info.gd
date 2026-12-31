class_name FrameInfo
extends Label
## Figures for tuning, on the left. F3 shows or hides it.

const MOVES := ["", "slide", "wall run", "mantle", "ladder"]

var _game: Match
var _player: Soldier
var _input: LocalInput
var _view: FirstPersonView
var _frames := PackedFloat32Array()  ## the last second or so, ms
var _times := PackedFloat32Array()  ## the last ten seconds or so, ms
var _top := 0.0  ## fastest in the last few seconds
var _top_age := 0.0
var _hurting := {}  ## enemy -> [time of the first hit, hits], for the time a kill took
var _dealt := "none"
var _taken := "none"
var _kill := "none"


func _ready() -> void:
	position = Vector2(20, 14)
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	add_theme_constant_override("outline_size", 5)
	hide()


## Follows a player's round, or none.
func watch(game: Match, player: Soldier, input: LocalInput, view: FirstPersonView) -> void:
	_game = game
	_player = player
	_input = input
	_view = view
	_hurting.clear()
	_dealt = "none"
	_taken = "none"
	_kill = "none"
	position.y = 14.0 if game == null else 222.0  # below the map
	if game == null:
		return
	game.hit_landed.connect(_on_hit)
	game.spawned.connect(func(s: Soldier) -> void: _hurting.erase(s))
	player.damaged.connect(func(amount: float, _from: Vector3) -> void: _taken = "%.0f" % amount)


func _on_hit(shooter: Soldier, victim: Soldier, headshot: bool, lethal: bool, amount: float) -> void:
	if shooter != _player:
		return
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if not _hurting.has(victim) or now - _hurting[victim][2] > 5.0:
		_hurting[victim] = [now, 0, now]
	_hurting[victim][1] += 1
	_hurting[victim][2] = now
	_dealt = "%.0f%s" % [amount, " head" if headshot else ""]
	if lethal:
		_kill = "%.0f ms, %d hits" % [(now - _hurting[victim][0]) * 1000, _hurting[victim][1]]
		_hurting.erase(victim)


static func movement_name(st: PlayerState) -> String:
	if not st.alive:
		return "down"
	if st.move != PlayerState.Move.NORMAL:
		return MOVES[st.move]
	if st.thrusting:
		return "thrust"
	if not st.on_floor:
		return "air"
	return "sprint" if st.sprinting else "bipod set" if st.mount == 1.0 else "prone" if st.prone_amount > .5 else ("crouch" if st.crouch_amount > .5 else ("run" if Vector2(st.velocity.x, st.velocity.z).length() > .3 else "still"))


func _process(delta: float) -> void:
	_frames.append(delta * 1000)
	if _frames.size() > 90:
		_frames.remove_at(0)
	_times.append(delta * 1000)
	if _times.size() > 600:
		_times = _times.slice(60)
	if not visible:
		return
	var vp := get_viewport()
	var full := Vector2(vp.size)
	var drawn := full * vp.scaling_3d_scale
	var worst := 0.0
	for ms in _frames:
		worst = maxf(worst, ms)
	var late := 0
	var longest := 0.0
	for ms in _times:
		late += int(ms > 1000.0 / 60 * 1.25)
		longest = maxf(longest, ms)
	text = "%d fps, limit %s   %.1f ms, worst %.1f\n%d x %d drawn, %d x %d shown\n%s graphics, %s\nlast %d frames: %d late, longest %.0f ms" % [Engine.get_frames_per_second(), Engine.max_fps if Engine.max_fps > 0 else "the screen's",
			delta * 1000, worst, drawn.x, drawn.y, full.x, full.y, Settings.QUALITY_NAMES[Settings.quality], RenderingServer.get_current_rendering_driver_name(), _times.size(), late, longest]
	if _player == null or not is_instance_valid(_player):
		return
	var st := _player.state
	var speed := Vector2(st.velocity.x, st.velocity.z).length()
	_top_age += delta
	if speed >= _top or _top_age > 3.0:
		_top = speed
		_top_age = 0.0
	text += "\n\n%.1f m/s (top %.1f), up %.1f\n%s%s, %.2f m above ground level\nenergy %d%%, advanced movement %s (F4)" % [speed, _top, st.velocity.y,
			movement_name(st), ", aiming" if st.aim_amount > .5 else "", st.position.y, st.energy * 100, "on" if Tuning.movement().advanced_movement else "off"]
	text += "\nspread %.2f°\nrecoil: aim %.2f°, gun %.3f\ndamage dealt %s, taken %s\nlast kill %s" % [_player.current_spread(),
			rad_to_deg(_input.recoil_left()), _view._kick, _dealt, _taken, _kill]
