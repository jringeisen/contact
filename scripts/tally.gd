class_name Tally
extends RefCounted
## Counts what the player does in one round towards their rank and badges, and saves it in Profile.
## It only listens, so it works the same for a Match and a Replica.

signal promoted(step: int)
signal badge_won(id: String, tier: int)

var player: Soldier
var before := 0  ## XP when the round began
var gained := {}  ## key in the table's "earn" -> [times, XP]
var badges := []  ## [id, tier] won this round

var _deaths := 0
var _run := 0  ## kills in this life


func watch(m: Match, p: Soldier) -> void:
	player = p
	before = Profile.rank_xp
	m.killed.connect(_on_killed)
	m.assisted.connect(func(helper: Soldier, _victim: Soldier) -> void:
		if helper == player:
			_count({"assist": 1}, {"assists": 1}))
	m.point_changed.connect(func(_p: ControlPoint, team: int, by: Array) -> void:
		if team == player.state.team and player in by:
			_count({"point": 1}, {"points": 1}))
	m.support_ended.connect(func(sup: Support, by: Soldier) -> void:
		if by == player and sup.owner.state.team != player.state.team:
			_count({"helicopter": 1}, {"helicopters": 1}))
	m.finished.connect(_on_finished)


func _on_killed(victim: Soldier, killer: Soldier, headshot: bool, how: String) -> void:
	if victim == player:
		_deaths += 1
		_run = 0
		return
	if killer != player:
		return
	_run += 1
	var xp := {"kill": 1}
	var feats := {"kills": 1, "run": _run}
	if headshot:
		xp.headshot = 1
		feats.headshots = 1
	if how == "shot" and victim.global_position.distance_to(player.global_position) >= Ranks.table().long_shot_m:
		feats.long_shots = 1
	elif how == "melee":
		feats.melee = 1
	elif how == "grenade":
		feats.grenades = 1
	elif how in Support.HOW:
		feats.support = 1
	_count(xp, feats)


func _on_finished(winner: int) -> void:
	var xp := {"finish": 1}
	var feats := {}
	if winner == player.state.team:
		xp.win = 1
		feats.wins = 1
		if _deaths == 0 and gained.get("kill", [0])[0] >= Ranks.table().unhurt_win_kills:
			feats.unhurt = 1
	_count(xp, feats)


func _count(events: Dictionary, feats: Dictionary) -> void:
	var sum := 0
	for e: String in events:
		var xp := int(Ranks.table().earn[e])
		var row: Array = gained.get_or_add(e, [0, 0])
		row[0] += 1
		row[1] += xp
		sum += xp
	var was := Profile.rank()
	var won := Profile.serve(sum, feats)
	for step in range(was + 1, Profile.rank() + 1):
		promoted.emit(step)
	for b: Array in won:
		badges.append(b)
		badge_won.emit(b[0], b[1])


## For the screen after the round.
func report() -> Dictionary:
	return {"before": before, "after": Profile.rank_xp, "gained": gained, "badges": badges}
