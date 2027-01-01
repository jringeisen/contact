extends Node
## For finding out why turning looks uneven, not for players: with LOOK_LOG=1 before the game's command, writes down for every
## frame how long it took, how many reports the mouse sent in it and how far they turned, and where the view then pointed.
## The lines go to `user://look_log.csv` when the game is left.

var game: Game
var _rows := PackedStringArray(["ms,reports,counts_x,counts_y,yaw,camera_yaw,ticks,playing"])
var _last := 0
var _reports := 0
var _counts := Vector2.ZERO
var _ticks := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 9999  # after everything has turned the view
	Input.use_accumulated_input = false  # every report of the mouse on its own


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_reports += 1
		_counts += event.screen_relative


func _physics_process(_delta: float) -> void:
	_ticks += 1


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var cam := get_viewport().get_camera_3d()
	var playing := game.current != null and not game.menu.visible and not game.armory.visible
	_rows.append("%.2f,%d,%.1f,%.1f,%.5f,%.5f,%d,%d" % [(now - _last) / 1000.0, _reports, _counts.x, _counts.y, game.input.yaw if is_instance_valid(game.input) else 0.0,
			cam.global_rotation.y if cam else 0.0, _ticks, int(playing)])
	_last = now
	_reports = 0
	_counts = Vector2.ZERO
	_ticks = 0


func _exit_tree() -> void:
	var f := FileAccess.open("user://look_log.csv", FileAccess.WRITE)
	f.store_string("\n".join(_rows.slice(maxi(1, _rows.size() - 36000)) if _rows.size() > 36001 else _rows))
