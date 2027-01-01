class_name PlayerCommand
extends RefCounted
## What a player wants to do on one tick. A keyboard, a bot or (later) a network
## packet can all produce one; the simulation never reads input devices itself.

var move := Vector2.ZERO  ## x = right, y = forward, length <= 1
var yaw := 0.0  ## radians, absolute view angle
var pitch := 0.0  ## radians, positive looks up
var fire := false
var aim := false
var sprint := false
var crouch := false
var prone := false  ## wants to lie down, or to stay lying
var jump := false  ## pressed just now
var jump_held := false
var slide := false  ## pressed just now
var reload := false
var slot := 0  ## which gun to hold: 0 rifle, 1 pistol
var grenade := false  ## held down: pin out. Let go: thrown
var special := false  ## the same for the smoke or flash grenade
# The next five are for the tools and specialties of an operation.
var flash := false  ## the same for the flash of a full pouch
var plate := false  ## pressed just now: fit an armor plate
var device := false  ## held down: like a grenade for a decoy, or lays a mine
var device_2 := false  ## the same for the device of a second specialty
var trade := false  ## pressed just now: two rewards for a better one
var melee := false
var use := false  ## pressed just now: pick up, get in or out
var mark := false  ## pressed just now: point out to the squad what is looked at, in Closing Ground
var help := false  ## held down: help up someone wounded, in Closing Ground
var reward := 0  ## calls in a reward just now: 1 + its Support.Kind
var lag := 1.0  ## how far the picture was from the tick before last to the last one, 0 to 1; down to -1 if ticks have passed since
var seen := -1.0  ## the match tick this player was looking at, when they play from elsewhere
var life := 0  ## which of their lives this was meant for


func to_dict() -> Dictionary:
	return {"m": move, "y": yaw, "p": pitch, "f": fire, "a": aim, "s": sprint, "c": crouch, "z": prone, "j": jump, "h": jump_held, "l": slide, "r": reload,
		"w": slot, "g": grenade, "e": special, "k": melee, "u": use, "o": reward, "b": flash, "t": plate, "d": device, "2": device_2, "x": trade, "q": mark, "i": help}
