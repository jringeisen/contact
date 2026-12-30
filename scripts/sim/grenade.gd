class_name Grenade
extends CharacterBody3D
## A live grenade: flies, bounces and rolls until its fuse runs out. The
## Match steps it and works out what it does.

signal bounced(speed: float)
signal plunged  ## into water

const RADIUS := .045
const GRAVITY := 9.8
const BOUNCE := .38  ## share of speed kept after hitting something
const ROLL_DRAG := 5.0
const SINK := .35  ## share of speed kept on going into water

var thrower: Soldier
var kind := "frag"  ## or "smoke", "flash" or "decoy"
var fuse := 4.0
var water := -INF  ## height of the surface
var rides := 0  ## which of the level's carriers takes it along, counted from 1
var age := 0.0  ## ticks since it was thrown
var rolling := false  ## on the ground, not in the air


func _ready() -> void:
	collision_layer = 0
	collision_mask = Soldier.LAYER_WORLD | Soldier.LAYER_BOUNDS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	var c := CollisionShape3D.new()
	c.shape = ball
	add_child(c)


## Returns true when it goes off.
func step(delta: float) -> bool:
	fuse -= delta
	if fuse <= 0.0:
		return true
	velocity.y -= GRAVITY * delta
	var above := global_position.y > water
	var hit := move_and_collide(velocity * delta)
	if above and global_position.y <= water:
		velocity *= SINK
		plunged.emit()
	rolling = false
	if hit:
		var n := hit.get_normal()
		var into := -velocity.dot(n)
		if into > .8:
			bounced.emit(into)
			velocity = velocity.bounce(n) * BOUNCE
		else:  # rolling: keep to the surface and slow down
			rolling = true
			velocity = velocity.slide(n).move_toward(Vector3.ZERO, ROLL_DRAG * delta)
	return false
