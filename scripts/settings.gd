extends Node
## Player preferences, saved between sessions.

signal changed

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High"]

var sensitivity := 1.0
var toggle_aim := true  ## a right click aims until the next one, which an Apple mouse needs; otherwise only while it is held
var keys := {}:  ## keys the player changed, see KeyBindings
	set(now):
		keys = now
		KeyBindings.fill(now)
var fov := 90.0  ## horizontal degrees on a 16:9 screen
var volume := 0.8
var quality := 1
# The next three are not the player's to set and are not saved; tests change them.
var smooth_mouse := true  ## show half of each mouse movement a frame later, which evens out a mouse that reports unevenly
var max_fps := 60  ## frames a second while playing; higher runs hotter
var steady := true  ## draw less sharp when needed to keep 60 frames a second
var side := "us"  ## the player's side; the enemy is the other one
var level := ""  ## the level to play, a key in Levels.ALL
var mode := ""  ## the kind of round, a key in Modes.ALL
var enemies := 5
var teammates := 2
var bot_skill := 0.4
var player_name := ""  ## as others see it when playing together
var together := true  ## with others: one team against bots, rather than against each other
var bots_each := 2  ## bots on each team when playing against each other


func _ready() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		for key in _keys():
			var kept: Variant = f.get_value("settings", key, get(key))
			if key != "keys" or kept is Dictionary:
				set(key, kept)
	if not Sides.ALL.has(side):
		side = "us"
	level = Levels.known(level)
	mode = Modes.known(mode)
	apply()


## The kind of round to play, which depends on what the level has.
func kind() -> String:
	return Modes.on(level, mode)


func save() -> void:
	var f := ConfigFile.new()
	for key in _keys():
		f.set_value("settings", key, get(key))
	f.save(PATH)
	apply()


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	changed.emit()


func _keys() -> Array:
	return ["sensitivity", "toggle_aim", "keys", "fov", "volume", "quality", "side", "level", "mode", "enemies", "teammates", "bot_skill",
		"player_name", "together", "bots_each"]
