extends Control
## How evenly the mouse itself reports, apart from the game: an empty window that reads the mouse as often as it can
## for 12 seconds, while someone moves it steadily from side to side. Says how many reports a second arrive and how
## long the gaps between them are. A view turned by a mouse can be no smoother than this.
## With `game` after `--` it does the same in the game, standing in the island's town, six times over: as it is played,
## and reading the mouse a second time later and later in each frame. With vsync the engine reads it just as the screen
## has shown a picture, which is when macOS hands out the reports, so a report is often a moment too late for its frame.

const SECONDS := 12.0

var _at := PackedInt64Array()  ## when each report came, usec
var _far := PackedFloat32Array()  ## and how far it went
var _from := 0


func _ready() -> void:
	if "game" in OS.get_cmdline_user_args():
		await _in_game()
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 1000
	Input.use_accumulated_input = false
	var l := Label.new()
	l.text = "Move the mouse steadily from side to side until this window closes."
	l.add_theme_font_size_override("font_size", 28)
	l.set_anchors_and_offsets_preset(PRESET_CENTER)
	add_child(l)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if "free" not in OS.get_cmdline_user_args() else Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.0).timeout
	_from = Time.get_ticks_usec()
	await get_tree().create_timer(SECONDS).timeout
	_from = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tell()
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if _from and event is InputEventMouseMotion:
		_at.append(Time.get_ticks_usec())
		_far.append(event.screen_relative.length())


func _tell() -> void:
	print("%d frames a second read the mouse; %d reports in %d s" % [Engine.get_frames_per_second(), _at.size(), SECONDS])
	var gaps := []
	for i in range(1, _at.size()):
		var ms := (_at[i] - _at[i - 1]) / 1000.0
		if ms < 200.0:  # longer than that, the hand was resting
			gaps.append(ms)
	if gaps.size() < 50:
		print("too few reports to say anything; was the mouse moved?")
		return
	var moving := 0.0
	for g: float in gaps:
		moving += g
	var sorted := gaps.duplicate()
	sorted.sort()
	print("while moving: %.0f reports a second; gap usual %.1f ms, 90%% under %.1f, 99%% under %.1f, longest %.1f" % [gaps.size() / moving * 1000.0,
			sorted[sorted.size() / 2], sorted[int(sorted.size() * .9)], sorted[int(sorted.size() * .99)], sorted[-1]])
	var edges := [2, 6, 9, 13, 18, 25, 35, 50, 200]
	var counts := []
	counts.resize(edges.size())
	counts.fill(0)
	var late := 0.0
	for g: float in gaps:
		for k in edges.size():
			if g < edges[k]:
				counts[k] += 1
				break
		if g > 18.0:
			late += g
	var from := 0
	for k in edges.size():
		print("  gaps of %3d to %3d ms: %5d" % [from, edges[k], counts[k]])
		from = edges[k]
	print("%.0f%% of the moving time was spent in gaps longer than a frame at 60 a second" % (late / moving * 100.0))
	print("first gaps, ms: ", gaps.slice(100, 160).map(func(g: float) -> float: return snappedf(g, .1)))


# --- In the game -----------------------------------------------------------------

const PART := 9.0  ## seconds for each way of drawing
const SKIP := 2.0  ## of which the first are not counted

var _frames := PackedInt64Array()  ## when each frame began, usec
var _part := ""
var _wait := -1  ## ms to wait at the end of a frame's work before reading the mouse a second time, or -1 not to


func _process(_delta: float) -> void:
	if _wait >= 0:
		OS.delay_usec(_wait * 1000)
		DisplayServer.process_events()  # the engine reads the mouse once, as a frame begins; this reads it a second time
		Input.flush_buffered_events()
	if _from:
		_frames.append(Time.get_ticks_usec())


func _in_game() -> void:
	Profile.path = "user://test_mouse.json"
	Profile.reset()
	Input.use_accumulated_input = false
	# Only for this run; nothing here is saved.
	Settings.quality = 1
	Settings.max_fps = 60
	Settings.steady = false
	Settings.smooth_mouse = false
	Settings.level = "island"
	Settings.mode = "walk"
	var game: Game = load("res://main.tscn").instantiate()
	BigScreen.hold(self).add_child(game)  # as boot.gd does
	while game.level == null or not game.menu.visible or game.menu._box.get_child_count() < 5:
		await get_tree().process_frame
	game.apply_quality()
	game.start_round()
	while game.current == null:
		await get_tree().process_frame
	var to: Array = game.level.stop(0)
	game.player.spawn(to[1], to[2])
	game.input.yaw = to[2]
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 12)
	l.position = Vector2(60, 60)
	layer.add_child(l)
	var vp := BigScreen.view_of(self)
	process_priority = 9999  # after the game's own work for the frame
	var parts := [["as it is played", -1]]
	for ms: int in [0, 2, 4, 6, 8]:
		parts.append(["read again, %d ms later" % ms, ms])
	for i in parts.size():
		_part = parts[i][0]
		_wait = parts[i][1]
		l.text = "Keep moving the mouse steadily from side to side.\nPart %d of %d: %s" % [i + 1, parts.size(), _part]
		await get_tree().create_timer(SKIP).timeout
		if game.paused:
			game.set_paused(false)
		_at.clear()
		_far.clear()
		_frames.clear()
		_from = Time.get_ticks_usec()
		await get_tree().create_timer(PART - SKIP).timeout
		_from = 0
		_tell_part(get_window().size, vp.scaling_3d_scale)
	game.leave_round()
	get_tree().quit()


## One line for a part: how fast frames and reports came, and how many reports each frame got while the mouse was moving.
func _tell_part(window: Vector2i, scale: float) -> void:
	var fps := (_frames.size() - 1) * 1e6 / maxf(1.0, _frames[-1] - _frames[0]) if _frames.size() > 1 else 0.0
	var gaps := []
	var got := {}  # reports in a frame -> how many such frames
	var k := 0
	var moving := 0
	for i in range(1, _frames.size()):
		var n := 0
		while k < _at.size() and _at[k] < _frames[i]:
			n += 1
			k += 1
		# The hand is moving if a report came within a tenth of a second on either side.
		var before: int = _frames[i] - _at[k - n - 1] if k - n - 1 >= 0 else 1 << 40
		var after: int = _at[k] - _frames[i] if k < _at.size() else 1 << 40
		if n > 0 or (before < 100000 and after < 100000):
			got[n] = got.get(n, 0) + 1
			moving += 1
	for i in range(1, _at.size()):
		var ms := (_at[i] - _at[i - 1]) / 1000.0
		if ms < 100.0:
			gaps.append(ms)
	gaps.sort()
	var keys := got.keys()
	keys.sort()
	var share := ", ".join(keys.map(func(n: int) -> String: return "%d: %d%%" % [n, roundi(got[n] * 100.0 / maxi(1, moving))]))
	var total := 0.0
	for g: float in gaps:
		total += g
	print("%-24s %4d x %4d, 3D %.2f, %3.0f frames/s, %3.0f reports/s, gap usual %4.1f ms, 90%% under %4.1f; reports in a frame: %s" % [_part, window.x, window.y, scale, fps,
			gaps.size() / maxf(1.0, total) * 1000.0, gaps[gaps.size() / 2] if gaps else 0.0, gaps[int(gaps.size() * .9)] if gaps else 0.0, share])
