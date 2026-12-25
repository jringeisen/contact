class_name RemoteBrain
extends RefCounted
## Plays one soldier on the host with the commands a person elsewhere sends.

const LATE := 4  ## commands waiting before two are played in one tick to catch up
const MOST := 40  ## waiting commands kept

var done := 0  ## number of the last command played
var _last := 0  ## number of the last command received
var _waiting: Array = []  ## [number, PlayerCommand]


func reset() -> void:
	pass


## Adds newly received commands. Each packet repeats earlier ones, in case some were lost.
func receive(commands: Array) -> void:
	for c: Array in commands:
		if c[0] > _last and c[0] < _last + 600:
			_last = c[0]
			_waiting.append(c)
	while _waiting.size() > MOST:
		done = _waiting.pop_front()[0]


## The commands to play this tick: usually one, none if they are held up on the way.
func due(s: Soldier) -> Array:
	var out := []
	for i in (2 if _waiting.size() > LATE else 1):
		if _waiting:
			var c: Array = _waiting.pop_front()
			done = c[0]
			if c[1].life == s.life & 255:
				out.append(c[1])
	return out
