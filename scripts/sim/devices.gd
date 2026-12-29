class_name Devices
extends RefCounted
## What the specialties of an operation do in a round (see Operation): enemies marked by a spotter, decoys
## that sound like gunfire, and mines. The host decides; for someone who joined (see Replica) this only shows it.

signal spotted(victim: Soldier, by: Soldier)  ## newly marked
signal marking(victim: Soldier, by: Soldier)  ## marked, or for longer
signal decoy_began(d: Decoy)
signal decoy_shot(d: Decoy)
signal decoy_ended(d: Decoy)
signal mine_laid(m: Mine)
signal mine_gone(m: Mine)  ## it went off, or an older one was given up for a new one

const TICKS := 60


class Decoy:
	var at := Vector3.ZERO
	var by: Soldier
	var ends := 0
	var next := 0  ## tick of its next shot
	var burst := 0  ## shots left in this burst


class Mine:
	var at := Vector3.ZERO
	var normal := Vector3.UP
	var by: Soldier
	var armed := 0  ## the tick from which it goes off
	var hit := false  ## by another blast, so it goes off too


var decoys: Array[Decoy] = []
var mines: Array[Mine] = []  ## oldest first
var marks := {}  ## enemy -> [the tick it wears off, the team that sees it]
var aims := {}  ## spotter -> [the enemy they have in the sights or null, for how long]
var following := false  ## the host does it all
var _game: Match


func _init(m: Match) -> void:
	_game = m


static func rule(id: String) -> Dictionary:
	return Operation.row("specialties", id)


func step(delta: float) -> void:
	for s in _game.soldiers:
		if s.has_specialty("spotter") and (not following or _game.brains.has(s)):
			_spot(s, delta)
	for foe: Soldier in marks.keys():
		if not foe.state.alive or _game.tick >= marks[foe][0]:
			marks.erase(foe)
		elif _game.tick % TICKS == 0:
			_tell(foe)
	for d: Decoy in decoys.duplicate():
		_sound(d)
	for m: Mine in mines.duplicate() if not following else []:
		if m in mines and (m.hit or _game.tick >= m.armed and _stepped_on(m)):
			mines.erase(m)
			mine_gone.emit(m)
			_game.explode(m.at + m.normal * .15, m.by, rule("sapper"), "mine")
			if _game.over:
				return


# --- Spotter ------------------------------------------------------------------

func _spot(s: Soldier, delta: float) -> void:
	var foe := _in_sights(s) if s.state.on_foot() and s.state.aim_amount > .8 else null
	var aim: Array = aims.get_or_add(s, [null, 0.0])
	aim[1] = aim[1] + delta if foe and foe == aim[0] else 0.0
	aim[0] = foe
	if foe and aim[1] >= float(rule("spotter").hold_s):
		aim[1] = 0.0
		if not following:
			mark(foe, s)


func mark(foe: Soldier, by: Soldier) -> void:
	var new := not marks.has(foe)
	marks[foe] = [_game.tick + int(rule("spotter").marked_s * TICKS), by.state.team]
	marking.emit(foe, by)
	if new:
		_tell(foe)
		spotted.emit(foe, by)


## How near someone is to marking the enemy in their sights, 0 to 1.
func spotting(s: Soldier) -> float:
	var aim: Array = aims.get(s, [null, 0.0])
	return clampf(aim[1] / rule("spotter").hold_s, 0, 1) if aim[0] and not marked(aim[0], s.state.team) else 0.0


## The enemy nearest to the middle of the sights, if it is close enough to that and in plain view.
func _in_sights(s: Soldier) -> Soldier:
	var eye := s.eye()
	var ahead := s.view_basis() * Vector3.FORWARD
	var best: Soldier
	var least := INF
	for foe in _game.soldiers:
		if foe.state.team == s.state.team or not foe.state.on_foot():
			continue
		var to := foe.heart(.6) - eye
		var off := ahead.angle_to(to)
		if off < least and off < deg_to_rad(rule("spotter").within_deg) + atan(.45 / maxf(.5, to.length())):
			best = foe
			least = off
	if best and [best.heart(.6), best.eye()].any(func(at: Vector3) -> bool: return _game.clear(eye, at) and not _game.smoky(eye, at)):
		return best
	return null


## Bots of the spotter's side know where a marked enemy is, as if they had heard them.
func _tell(foe: Soldier) -> void:
	for other: Soldier in _game.brains:
		if _game.brains[other] is BotBrain and other.state.alive:
			_game.brains[other].hear(foe.global_position, foe.state.team, rule("spotter").told_m)


func marked(foe: Soldier, team: int) -> bool:
	return marks.has(foe) and marks[foe][1] == team


# --- Decoy --------------------------------------------------------------------

func start_decoy(at: Vector3, by: Soldier) -> void:
	var d := Decoy.new()
	d.at = at
	d.by = by
	d.ends = _game.tick + int(rule("decoy").lasts_s * TICKS)
	d.next = _game.tick
	decoys.append(d)
	decoy_began.emit(d)


## Short bursts, as a person fires them. Enemy bots hear each burst.
func _sound(d: Decoy) -> void:
	if _game.tick >= d.ends:
		decoys.erase(d)
		decoy_ended.emit(d)
		return
	if _game.tick < d.next:
		return
	if d.burst <= 0:
		d.burst = randi_range(3, 6)
		for other: Soldier in _game.brains:
			if _game.brains[other] is BotBrain and other.state.alive:
				_game.brains[other].fooled_by(d, rule("decoy").heard_m)
	d.burst -= 1
	d.next = _game.tick + (6 if d.burst else randi_range(25, 70))
	decoy_shot.emit(d)


# --- Mine ---------------------------------------------------------------------

## Where a mine would lie if put down now: [place, normal], or nothing if there is no firm ground in front.
func place_for(s: Soldier) -> Array:
	var level: Level = _game.level
	if not s.state.on_floor or s.state.rides or s.state.move != PlayerState.Move.NORMAL:
		return []
	var space := _game.get_world_3d().direct_space_state
	var ahead := Basis(Vector3.UP, s.state.yaw) * Vector3.FORWARD
	for far: float in [.8, .45]:
		var over := s.feet() + ahead * far + Vector3.UP * .8
		if not _game.clear(s.feet() + Vector3.UP * .8, over):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 1.3, Soldier.LAYER_WORLD))
		if hit and hit.normal.y > .75 and hit.position.y > level.water and not (level.train and level.train.on_track(hit.position)):
			return [hit.position, hit.normal]
	return []


## Returns whether there was a place for it.
func lay(s: Soldier) -> bool:
	var spot := place_for(s)
	if spot.is_empty():
		return false
	if following:
		return true
	var own := mines.filter(func(m: Mine) -> bool: return m.by == s)
	if own.size() >= int(rule("sapper").most):
		mines.erase(own[0])
		mine_gone.emit(own[0])
	put_mine(spot[0], spot[1], s)
	return true


func put_mine(at: Vector3, normal: Vector3, by: Soldier) -> void:
	var m := Mine.new()
	m.at = at
	m.normal = normal
	m.by = by
	m.armed = _game.tick + int(rule("sapper").arms_s * TICKS)
	mines.append(m)
	mine_laid.emit(m)


func take_mine(at: Vector3) -> void:
	for m in mines:
		if m.at.distance_to(at) < .05:
			mines.erase(m)
			mine_gone.emit(m)
			return


func _stepped_on(m: Mine) -> bool:
	for s in _game.soldiers:
		if s.state.team == m.by.state.team or not s.state.on_foot():
			continue
		var to := s.feet() - m.at
		if absf(to.y) < 1.0 and Vector2(to.x, to.z).length() < rule("sapper").trigger_m and _game.clear(m.at + m.normal * .15, s.feet() + Vector3.UP * .3):
			return true
	return false


## A blast sets off mines near it.
func shake(at: Vector3, reach: float) -> void:
	for m in mines:
		if m.at.distance_to(at) < reach * .6 and _game.clear(at + Vector3.UP * .1, m.at + m.normal * .15):
			m.hit = true


## Whether someone of this team who comes back here would soon tread on one.
func mined(at: Vector3, team: int) -> bool:
	return mines.any(func(m: Mine) -> bool: return m.by.state.team != team and m.at.distance_to(at) < 5.0)
