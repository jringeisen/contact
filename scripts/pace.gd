class_name Pace
extends RefCounted
## Times how quickly one soldier's fights come and end. It only listens, and changes nothing.

var between: Array[float] = []  ## seconds from a spawn or a kill until they next hit someone or are hit
var to_kill: Array[float] = []  ## seconds from their first hit on someone to killing them

var _m: Match
var _who: Soldier
var _quiet_since := -1.0  ## -1 during a fight
var _first := {}  ## victim -> when they were first hit in this life


func watch(m: Match, who: Soldier) -> void:
	_m = m
	_who = who
	m.spawned.connect(func(s: Soldier) -> void:
		_first.erase(s)
		if s == who:
			_quiet_since = _now())
	m.hit_landed.connect(func(by: Soldier, victim: Soldier, _head: bool, _lethal: bool, _amount: float) -> void:
		if by == who:
			_fight()
			_first.get_or_add(victim, _now()))
	who.damaged.connect(func(_amount: float, _from: Vector3) -> void: _fight())
	m.killed.connect(_on_killed)


func _now() -> float:
	return _m.now() / 60.0


func _fight() -> void:
	if _quiet_since >= 0.0:
		between.append(_now() - _quiet_since)
	_quiet_since = -1.0


func _on_killed(victim: Soldier, killer: Soldier, _head: bool, _how: String) -> void:
	if killer == _who and victim != _who:
		if _first.has(victim):
			to_kill.append(_now() - _first[victim])
		if _who.state.alive:
			_quiet_since = _now()
	_first.erase(victim)


## The middle value of each, as one long walk should not count for more than a fight.
func report() -> Dictionary:
	return {"fights": between.size(), "between": _middle(between), "kills": to_kill.size(), "to_kill": _middle(to_kill)}


static func _middle(all: Array[float]) -> float:
	if all.is_empty():
		return 0.0
	var a := all.duplicate()
	a.sort()
	return a[a.size() / 2]
