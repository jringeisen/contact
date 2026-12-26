class_name ControlPoint
extends RefCounted
## A place that two teams fight over. Whoever stands there alone pulls it their way; while
## both are there, nothing moves. An enemy's point is emptied first and then taken, so it
## takes twice as long as one that nobody holds.

const HIGH := 3.0  ## metres above the ground that still count

enum Change { NONE, LOST, TAKEN }

var id := 0
var at: Vector3
var reach := 5.0
var team := -1  ## who holds it, or -1
var hold := 0.0  ## 1 is wholly team 0's, -1 team 1's
var here := [0, 0]  ## how many of each team stand on it


func _init(p_id := 0, p_at := Vector3.ZERO, p_reach := 5.0) -> void:
	id = p_id
	at = p_at
	reach = p_reach


func letter() -> String:
	return "ABCDEFGH"[id]


func inside(feet: Vector3) -> bool:
	return Vector2(feet.x - at.x, feet.z - at.z).length() <= reach and feet.y > at.y - 1.0 and feet.y < at.y + HIGH


func contested() -> bool:
	return here[0] > 0 and here[1] > 0


## How much of it a team has, 0 to 1.
func share(of_team: int) -> float:
	return maxf(0.0, hold if of_team == 0 else -hold)


## Nothing left to do there for a team, unless someone comes.
func safe(for_team: int) -> bool:
	return team == for_team and share(for_team) >= 1.0 and here[1 - for_team] == 0


func step(delta: float) -> Change:
	var t := Tuning.points()
	var rate: float = delta / maxf(.1, t.capture_time)
	if contested():
		return Change.NONE
	if here[0] + here[1] == 0:  # goes back to whoever has it
		hold = move_toward(hold, 0.0 if team < 0 else (1.0 if team == 0 else -1.0), rate)
		return Change.NONE
	var by := 0 if here[0] > 0 else 1
	var most: float = maxf(1.0, t.most_helpers)
	rate *= 1.0 + (minf(here[by], most) - 1.0) * t.extra_speed
	hold = move_toward(hold, 1.0 if by == 0 else -1.0, rate)
	if team == 1 - by and share(team) <= 0.0:
		team = -1
		return Change.LOST
	if team < 0 and share(by) >= 1.0:
		team = by
		return Change.TAKEN
	return Change.NONE
