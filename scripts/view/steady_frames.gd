class_name SteadyFrames
extends RefCounted
## Holds the frame rate by drawing the world a little less sharp, only when it has to.
## `share` is the part of the usual resolution that is drawn.

const LEAST := .6
const STEP := .1
const SLOW := 1.07  ## this much over the time a frame may take is too slow

var share := 1.0

var _time := 0.0
var _frames := 0
var _slow := 0  ## seconds in a row that were too slow
var _good := 0.0  ## seconds since the last slow one
var _before := 0.0  ## usual frame time before the last step down, ms, or 0
var _tested := 0  ## seconds since that step
var _patience := 20.0  ## good seconds before trying a sharper picture
var _rest := 0.0  ## seconds to leave things alone, when sharpness is not what costs time
var _risen := 99.0  ## seconds since the picture was last made sharper


func reset() -> void:
	_time = 0.0
	_frames = 0
	_slow = 0
	_before = 0.0


## Counts one frame. True if `share` changed.
func count(delta: float, limit: int) -> bool:
	if delta > .25:  # loading, or the app was away
		reset()
		return false
	_time += delta
	_frames += 1
	if _time < 1.0:
		return false
	var ms := _time * 1000.0 / _frames
	_time = 0.0
	_frames = 0
	return _judge(ms, 1000.0 / mini(60, limit) * SLOW)


func _judge(ms: float, most: float) -> bool:
	_rest -= 1.0
	_risen += 1.0
	if _before > 0.0:
		_tested += 1
		if _tested < 3:
			return false
		var helped := ms < _before * .96
		_before = 0.0
		if not helped:  # the processor is the slow part, so blurring gains nothing
			_rest = 60.0
			share = minf(1.0, share + STEP)
			return true
	if ms <= most:
		_slow = 0
		_good += 1.0
		if share < 1.0 and _good >= _patience:
			share = minf(1.0, share + STEP)
			_good = 0.0
			_risen = 0.0
			return true
		return false
	_slow += 1
	_good = 0.0
	if _slow < 2 or _rest > 0.0 or share <= LEAST + .001:
		return false
	if _risen < 8.0:  # that was too sharp; wait longer before the next try
		_patience = minf(320.0, _patience * 2.0)
	_slow = 0
	_before = ms
	_tested = 0
	share = maxf(LEAST, share - STEP)
	return true
