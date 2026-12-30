class_name Breakable
extends Node3D
## Something on a level that a vehicle can knock to pieces: a crate, a market stall, a fence. Build it with `b`, then
## call `finish`. It stands in `Level.breakables`, whose order is the same on every computer.

var b: LevelBuilder
var size := Vector3.ONE  ## roughly, for the pieces it falls into
var middle := Vector3.ZERO
var surface := "wood"
var color := Color(.55, .43, .29)
var broken := false

var _bodies: Array[StaticBody3D] = []


func _init(level: Level, p_middle: Vector3, p_size: Vector3, reach := 0.0) -> void:
	middle = p_middle
	size = p_size
	level.add_child(self)
	b = LevelBuilder.new(self)
	b.scanned = level.scanned
	b.reach = reach
	level.breakables.append(self)


func finish() -> void:
	b.finish()
	for n in get_children():
		if n is StaticBody3D:
			n.set_meta("breakable", self)
			_bodies.append(n)


func smash() -> void:
	_stand(false)


## Whole again, for a new round.
func mend() -> void:
	_stand(true)


func _stand(whole: bool) -> void:
	broken = not whole
	visible = whole
	for n in _bodies:
		n.collision_layer = Soldier.LAYER_WORLD if whole else 0
