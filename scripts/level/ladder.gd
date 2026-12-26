class_name Ladder
extends RefCounted
## A ladder up to the open edge of a floor. A level lists its own in `Level.ladders`.

const GAP := .45  ## from the rungs to the middle of whoever climbs
const RUNG := .3  ## between rungs

var at: Vector3  ## where the feet of a climber are at the bottom
var top: float  ## height of the floor it leads to
var out: Vector3  ## level, from the rungs towards the climber


func _init(p_at: Vector3, p_top: float, p_out: Vector3) -> void:
	at = p_at
	top = p_top
	out = p_out


## Where one stands after getting off at the top.
func landing() -> Vector3:
	return Vector3(at.x, top, at.z) - out * 1.0


## A place seen from the ladder: x is how far to its side, y how far up, z how far out from the climber's line.
func local(p: Vector3) -> Vector3:
	var off := p - at
	return Vector3(off.dot(out.cross(Vector3.UP)), off.y, off.dot(out))


## The ladder someone is on, for views: only its climber's own computer knows its number.
static func nearest(all: Array[Ladder], p: Vector3) -> Ladder:
	var best: Ladder = null
	var least := INF
	for l in all:
		var here := l.local(p)
		var far := Vector2(here.x, here.z).length() + maxf(0.0, maxf(-here.y, p.y - l.top)) * 2
		if far < least:
			least = far
			best = l
	return best


## How high a climber's left hand, right hand, left foot or right foot (0 to 3) is: on a rung,
## or on its way to the next. `y` is the height of the climber's feet.
func grip(limb: int, y: float) -> float:
	var early: float = [0.0, .5, .5, 0.0][limb]
	var k := (y - at.y) / (RUNG * 2) + early
	return at.y + (floorf(k) + smoothstep(.5, 1.0, k - floorf(k)) - early) * RUNG * 2 + RUNG * (6 if limb < 2 else 1)


## 1 when that hand or foot is half-way between two rungs, 0 while it holds.
func reaching(limb: int, y: float) -> float:
	var k := (y - at.y) / (RUNG * 2) + float([0.0, .5, .5, 0.0][limb])
	return sin(PI * smoothstep(.5, 1.0, k - floorf(k)))
