class_name RoyaleBrain
extends BotBrain
## A bot in Closing Ground: chooses where to land, looks for a gun, stays with its squad, and keeps inside the
## area. It sees, aims and fights as BotBrain does.

const SEES := 110.0
const SEARCH := 45.0  ## metres within which it goes and gets things
const RUN := 5.2  ## metres a second it counts on, across country
const NEAR_MATE := 16.0
const STAYS := 70.0  ## metres round the place it landed at that it searches first
const CALM := 25.0  ## seconds after everyone has jumped in which people with empty hands are left alone

const ANSWERS := 90.0  ## metres to a marked place that it goes to
const HEEDS := 20.0  ## seconds it takes at most over that
const LEAVES := 20.0  ## seconds it leaves a thing alone that someone else has marked
const AIDS := 80.0  ## metres to someone wounded that it goes to help
const QUIET := 3.0  ## seconds without danger before it goes to someone that far off; less for someone nearer
const DANGER := 45.0  ## metres within which an enemy in sight keeps it from helping
const WAITERS := .25  ## share of bots that leave someone wounded lying there, to catch whoever comes to help
const FINISHES := 14.0  ## metres from which a bot shoots someone wounded. From further off it has to come over, which leaves their squad some time.

const LURES := 250.0  ## metres from which a call by radio draws other squads, one in three
const POWERS := 90.0  ## metres it goes to a radio that does something else for its squad
const CALL_FROM := 400.0  ## metres it goes to a radio
const TAG_FROM := 180.0  ## and to a tag

const TOO_CLOSE := 14.0  ## metres to an enemy from which turning to run is worse than fighting on
const REMEMBERS := 6.0  ## seconds it counts on an enemy still being about after it saw them
const TOGETHER := 50.0  ## metres within which those of its squad count as on its side in a fight

const CALLS_EVERY := 12.0  ## seconds between the enemies that bots of one squad point out

var want: Royale.Loot  ## going to get this
var heading := Vector3.INF  ## where it means to go when nothing else matters

var _royale: Royale
var _heard: Royale.Mark  ## the last one it took notice of
var _told := Vector3.INF  ## a marked place it is going to, or waiting at
var _told_time := 0.0
var _left := {}  ## ids of things marked by someone else -> the tick until which it leaves them
var _called: Soldier  ## the enemy it last thought of pointing out
var _aid: Soldier  ## wounded, and it is on its way to them
var _aid_wait := 0.0
var _errand := Vector3.INF  ## where someone wounded, a tag, or the radio to call from is
var _errand_asked := 0
var _later := {}  ## ids of tags it could not get to -> the tick from which it tries again
var _unseen := 99.0  ## seconds since it was last in danger
var _waits := false  ## one of the WAITERS
var _bait: Soldier
var _spot := Vector3.INF  ## to land on
var _spot_wait := 0.0
var _jump_in := -1.0
var _shunned := {}  ## ids of things it could not get to
var _rest := 0.0  ## time left standing about
var _fleeing := false  ## from outside the area
var _margin := 10.0  ## seconds it leaves itself for getting to the next area
var _want_time := 0.0
var _use_wait := 0.0
var _asked: Ways.Asked  ## the way it waits for, going on along the old one
var _instead := Vector3.INF  ## where it wants to go by now, if not there
var _chose := -99  ## the tick it last chose where to go
var _board := 0.0  ## until looking again whether a person is waiting in a car
var _was_at := Vector3.ZERO
var _held_up := 0.0  ## time without getting anywhere
var _stray := 0.0  ## time left walking off in any direction, to get free

var _met := {}  ## enemy -> the tick it last saw them
var _back_to := Vector3.INF  ## where it is pulling back to
var _back_time := 0.0  ## seconds it gives that at most
var _odds_wait := 0.0


func _init(p_me: Soldier, p_match: Match, p_skill: float) -> void:
	super(p_me, p_match, p_skill)
	_royale = p_match.royale
	view_range = SEES
	_margin = _rng.randf_range(2.0, 28.0)
	_waits = _rng.randf() < WAITERS


func reset() -> void:
	super()
	want = null
	_asked = null
	_chose = -99
	heading = Vector3.INF
	_spot = Vector3.INF
	_jump_in = -1.0
	_shunned.clear()
	_later.clear()
	_errand = Vector3.INF
	_rest = 0.0
	_told = Vector3.INF
	_left.clear()
	_called = null
	_aid = null
	_bait = null
	_met.clear()
	_back_to = Vector3.INF


func hear(at: Vector3, from_team: int, reach := WeaponStats.HEARD_FROM) -> void:
	if not me.state.flying() and not me.weapon.unarmed():
		super(at, from_team, minf(reach, 45.0))


func hurt_from(at: Vector3) -> void:
	if at.distance_to(me.global_position) > 2.5:  # not the area itself
		super(at)


func command(delta: float) -> PlayerCommand:
	_use_wait -= delta
	_take_way()
	_unseen = 0.0 if _in_danger() else _unseen + delta
	if me.state.wounded:
		return _crawl(delta)
	if me.state.flying():
		return _fly(delta)
	if me.state.in_car():
		return _ride_along(delta)
	_spot = Vector3.INF
	var was := _fleeing
	_fleeing = _must_go()
	if _fleeing and (not was or _arrived()) and _repath <= 5.0:
		_leave_things()
		_repath = 0.0
		_choose_destination()
	_board -= delta
	if _board <= 0.0 and not _visible:
		_board = .4
		var person := _person()
		if person and person.state.move == PlayerState.Move.DRIVE and _get_in(person):
			_leave_things()
			if me.state.in_car():
				return _ride_along(delta)
	_answer(delta)
	_mind_wounded(delta)
	_mind_odds(delta)
	var c := super(delta)
	_get_free(c, delta)
	_tend(c, delta)
	_call_out(c)
	return c


# --- With the squad ----------------------------------------------------------

## What a person in its squad points out: goes to a place, looks for an enemy there, and leaves a thing to them.
func _answer(delta: float) -> void:
	_told_time -= delta
	if _told != Vector3.INF and (_told_time <= 0.0 or _fleeing):
		_told = Vector3.INF
	var last: Royale.Mark
	for m in _royale.marks_of(me.state.team):
		if not m.by.state.is_bot and m.by != me and (last == null or m.ends > last.ends):
			last = m
	if last == null or last == _heard:
		return
	_heard = last
	match last.kind:
		"place":
			if not _fleeing and me.global_position.distance_to(last.at) < ANSWERS and _royale.safe_by(last.at, game.tick) > 5.0:
				_leave_things()
				_told = last.at
				_told_time = HEEDS
				_repath = 0.0
				_path.clear()
		"enemy":
			if not _visible and _armed():
				_leave_things()
				_last_known = last.at
				_lost_for = 0.0
				_repath = 0.0
		"thing":
			_left[last.loot] = game.tick + int(LEAVES * Royale.TICKS)
			if want and want.id == last.loot:
				want = null
				_repath = 0.0


## Looks whether someone of its squad lies wounded whom it can get to, and nobody else is seeing to.
func _mind_wounded(delta: float) -> void:
	if _aid and not (_aid.state.alive and _aid.state.wounded):
		_aid = null
		_repath = 0.0
	_aid_wait -= delta
	if _aid_wait > 0.0 or me.state.action == PlayerState.Act.TEND:
		return
	_aid_wait = .5
	var was := _aid
	_aid = null
	var least := AIDS * minf(1.0, _unseen / QUIET)
	for s in game.soldiers:
		if s == me or s.state.team != me.state.team or not s.state.alive or not s.state.wounded or _royale.safe_by(s.global_position, game.tick) < 4.0:
			continue
		var d := s.global_position.distance_to(me.global_position)
		var helper := _royale.helper_of(s)
		if d < least and (helper == null or helper == me) and not game.soldiers.any(func(o: Soldier) -> bool:
				var b = game.brains.get(o)
				return o != me and o.state.team == me.state.team and b is RoyaleBrain and b._aid == s and o.state.alive and not o.state.wounded):
			least = d
			_aid = s
	if _aid and _aid != was:
		_leave_things()
		_repath = 0.0
	# The moment there is no danger, it thinks of whoever is out.
	var before := _errand
	_errand = _aid.global_position if _aid else Vector3.INF
	if _aid == null and _unseen > 2.0 and _armed() and _royale.may_call() \
			and game.soldiers.any(func(s: Soldier) -> bool: return s.state.team == me.state.team and not s.state.alive and not _royale.coming.has(s.state.id)):
		var tag := _tag()
		var radio := _radio() if tag == null else null
		_errand = tag.at if tag else radio.at if radio else Vector3.INF
	if _errand != Vector3.INF and (before == Vector3.INF or before.distance_to(_errand) > 3.0):
		_leave_things()
		_told = Vector3.INF
		_repath = 0.0


## Pulls back from more enemies than there are of its own. Whoever gets away can come back for the wounded, or take a
## tag to a radio; a squad that fights on to the last is simply gone. It counts only those it has seen.
func _mind_odds(delta: float) -> void:
	_back_time -= delta
	if _back_to != Vector3.INF and (_back_time <= 0.0 or _fleeing or me.global_position.distance_to(_back_to) < 3.0):
		_back_to = Vector3.INF
		_repath = 0.0
	_odds_wait -= delta
	if _odds_wait > 0.0:
		return
	_odds_wait = .4
	if _visible:
		for s in game.soldiers:
			if s.state.team != me.state.team and s.state.on_foot() and not s.state.wounded \
					and (s == _target or s.global_position.distance_to(_target.global_position) < TOGETHER and can_see(s)):
				_met[s] = game.tick
	if _back_to != Vector3.INF or _fleeing or not _armed() or not (_visible or _lost_for < 1.5) or not _outnumbered():
		return
	if me.global_position.distance_to(_last_known) < TOO_CLOSE:
		return
	var at := _way_out()
	if at == Vector3.INF:
		_odds_wait = 2.0
		return
	_leave_things()
	_back_to = at
	_back_time = 12.0
	_repath = _back_time
	_go_to(at)


func _outnumbered() -> bool:
	var foes := 0
	for s: Soldier in _met:
		foes += int(game.tick - _met[s] < REMEMBERS * Royale.TICKS and s.state.alive and not s.state.wounded)
	var own := 0
	for s in game.soldiers:
		own += int(s.state.team == me.state.team and s.state.on_foot() and not s.state.wounded and s.global_position.distance_to(me.global_position) < TOGETHER)
	return foes > own


## Somewhere away from the enemy and out of their sight that the area leaves alone for a while, or INF.
func _way_out() -> Vector3:
	var here := me.global_position
	var away := ((here - _last_known) * Vector3(1, 0, 1)).normalized()
	var space := me.get_world_3d().direct_space_state
	for i in 10:  # the nearest first
		var p := here + away.rotated(Vector3.UP, _rng.randf_range(-1.1, 1.1)) * (18.0 + i * 4.0)
		p.y = game.level.floor_at(p)
		if game.level.inland(p) < 4.0 or _royale.safe_by(p, game.tick) < 15.0:
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(_last_known + Vector3.UP * 1.5, p + Vector3.UP * 1.5, Soldier.LAYER_WORLD)).is_empty():
			continue
		var at := NavigationServer3D.map_get_closest_point(me.get_world_3d().navigation_map, p)
		if at.distance_to(p) < 2.0:
			return at
	return Vector3.INF


## An enemy in sight who can shoot back and is near, or a hit a moment ago.
func _in_danger() -> bool:
	return me.state.since_damage < 1.0 or _visible and _target and not _target.state.wounded and _target.global_position.distance_to(me.global_position) < DANGER


## Beside them, kneels and helps. In danger it lets go, unless it is nearly done.
func _tend(c: PlayerCommand, delta: float) -> void:
	var busy := me.state.action == PlayerState.Act.TEND
	var task := _royale.task(me)
	var radio := task is Royale.Radio and (busy or not _others_call())
	if task == null or not (task == _aid or radio) or (_in_danger() and not (busy and me.state.action_left < 1.2)):
		return
	for key: String in ["fire", "aim", "sprint", "jump", "reload", "grenade", "melee", "use"]:
		c.set(key, false)
	c.move = Vector2.ZERO
	c.slot = me.state.slot
	c.crouch = true
	c.help = true
	_turn_to(task.at + Vector3.UP * .6 if radio else _aid.global_position, delta)
	_held_up = 0.0
	_stray = 0.0


## Whether someone else of its squad is at a radio already.
func _others_call() -> bool:
	return game.soldiers.any(func(s: Soldier) -> bool: return s != me and s.state.team == me.state.team and s.state.action == PlayerState.Act.TEND and _royale.task(s) is Royale.Radio)


## The radio it can get to in time to call someone back, or null. With a person about it only goes to one close by.
func _radio() -> Royale.Radio:
	if not _armed() or not _royale.may_call() or _royale.to_call(me.state.team).is_empty():
		return null
	var best: Royale.Radio
	var least := CALL_FROM if _person() == null else 60.0
	for r in _royale.radios:
		var d := r.at.distance_to(me.global_position)
		var there := game.tick + (d * 1.35 / RUN + 8.0) * Royale.TICKS
		if r.kind == "back" and not r.used and d < least and there < _royale.calls_end() and _royale.safe_by(r.at, there) > 5.0:
			least = d
			best = r
	return best


## A radio close by that does something else for its squad, or null. People are left to use them as they like.
func _power() -> Royale.Radio:
	if _person():
		return null
	for r in _royale.radios:
		if r.kind != "back" and not r.used and _royale.would_do(r, me) and r.at.distance_to(me.global_position) < POWERS and _royale.safe_by(r.at, game.tick + 20.0 * Royale.TICKS) > 10.0:
			return r
	return null


## A tag of its squad's that lies about, with nobody after it.
func _tag() -> Royale.Loot:
	if not _royale.may_call():
		return null
	for l: Royale.Loot in _royale.loot.values():
		var d := l.at.distance_to(me.global_position)
		if l.kind == "tag" and d < TAG_FROM and _royale.wants(me, l) and _later.get(l.id, 0) < game.tick and _royale.safe_by(l.at, game.tick + (d * 1.35 / RUN + 5.0) * Royale.TICKS) > 10.0 \
				and not game.soldiers.any(func(s: Soldier) -> bool:
					var b = game.brains.get(s)
					return s != me and s.state.team == me.state.team and s.state.alive and b is RoyaleBrain and b.want == l):
			return l
	return null


## Where another squad has just called from, if this one is drawn there.
func _drawn_to() -> Vector3:
	for c in _royale.on_air:
		var own := c.by.state.team == me.state.team
		if c.radio.kind == "supply":  # worth it for anyone, half of them
			if (own or hash([game.salt, c.tick, me.state.team]) % 2 == 0) and game.tick < c.tick + 45.0 * Royale.TICKS \
					and c.over.distance_to(me.global_position) < LURES and _royale.safe_by(c.over, game.tick) > 15.0:
				return c.over
		elif not own and game.tick < c.tick + 32.0 * Royale.TICKS and hash([game.salt, c.tick, me.state.team]) % 3 == 0 \
				and c.radio.at.distance_to(me.global_position) < LURES and _royale.safe_by(c.radio.at, game.tick) > 20.0:
			return c.radio.at
	return Vector3.INF


## Wounded: crawls to whoever of the squad is up.
func _crawl(delta: float) -> PlayerCommand:
	var c := PlayerCommand.new()
	_visible = false
	_cover = null
	_way = null
	_aid = null
	want = null
	var to: Soldier
	for s in game.soldiers:
		if s != me and s.state.team == me.state.team and s.state.on_foot() and not s.state.wounded and not s.state.flying() \
				and (to == null or s.global_position.distance_to(me.global_position) < to.global_position.distance_to(me.global_position)):
			to = s
	_repath -= delta
	if to and to.global_position.distance_to(me.global_position) > 2.5:
		if _repath <= 0.0:
			_repath = 2.5
			_go_to(to.global_position)
		_follow(c, delta, false)
	c.jump = false
	c.yaw = _yaw
	c.pitch = _pitch
	return c


## Points out an enemy it has just made out, if a person in its squad is there to be told. Not each of them every time.
func _call_out(c: PlayerCommand) -> void:
	if not _visible or _target == _called or _seen_for < _reaction or _angle_off(_target.heart()) > .03:
		return
	_called = _target
	if _person() == null or game.tick < _royale.calls.get(me.state.team, 0):
		return
	_royale.calls[me.state.team] = game.tick + int(CALLS_EVERY * Royale.TICKS)
	c.mark = true


## Up a tower, takes the ladder down. Held up anywhere else, walks off some way or other.
func _get_free(c: PlayerCommand, delta: float) -> void:
	if _way:
		return
	var here := me.global_position
	if here.distance_to(_was_at) > 1.0 or (_visible and _armed()) or _rest > 0.0 or _cover:
		_was_at = here
		_held_up = 0.0
	_held_up += delta
	if _held_up > 3.0:
		_held_up = 0.0
		_was_at = here
		if here.y > game.level.floor_at(here) + 4.0 and _take_ladder():
			return
		_stray = 1.4
		_strafe = _rng.randf() * TAU
		_path.clear()
		_repath = 0.0
	if _stray > 0.0:
		_stray -= delta
		var way := Basis(Vector3.UP, _strafe - _yaw) * Vector3.FORWARD
		c.move = Vector2(way.x, -way.z)
		c.sprint = false
		c.jump = c.jump or (me.state.on_floor and fmod(_stray, .7) < delta)


func _take_ladder() -> bool:
	for l in game.level.ladders:
		var here := l.local(me.global_position)
		if absf(me.global_position.y - l.top) < 1.5 and Vector2(here.x, here.z).length() < 9.0:
			_survey = LevelSurvey.new()  # knows of no ways, but the climbing asks for one
			_way = LevelSurvey.Way.new()
			_way.kind = LevelSurvey.Link.LADDER
			_way.ladder = l
			_way.from = l.landing()
			_way.to = l.at + l.out * .8
			_way_time = 0.0
			return true
	return false


## People get a moment to find a gun after the landing, unless they come close.
func _spares(s: Soldier) -> bool:
	if s.state.wounded and s.global_position.distance_to(me.global_position) > FINISHES:
		if s.global_position.distance_to(me.global_position) < 60.0:
			_bait = s
		return true
	return not s.state.is_bot and s.weapon.unarmed() and game.tick < maxf(_royale.off_land * Royale.TICKS, s.born) + CALM * Royale.TICKS and s.global_position.distance_to(me.global_position) > 10.0


## The first person in the squad who is alive, or null.
func _person() -> Soldier:
	for s in game.soldiers:
		if s.state.team == me.state.team and s != me and s.state.alive and not s.state.is_bot:
			return s
	return null


## The one the others go along with, unless wounded: a person if there is one, or else the first bot.
func _leader() -> Soldier:
	var p := _person()
	if p:
		return p
	for s in game.soldiers:
		if s.state.team == me.state.team and s.state.alive and not s.state.wounded:
			return s
	return me


# --- Down from the helicopter ------------------------------------------------

func _fly(delta: float) -> PlayerCommand:
	var c := PlayerCommand.new()
	var st := me.state
	_yaw = _royale.door_yaw(me) if st.move == PlayerState.Move.RIDE else _yaw
	c.yaw = _yaw
	_spot_wait -= delta
	var person := _person()
	if st.move == PlayerState.Move.RIDE:
		if person:
			if person.state.move != PlayerState.Move.RIDE and _jump_in < 0.0:
				_jump_in = _rng.randf_range(.3, 1.2)
		else:
			_plan_again()
			if _spot == Vector3.INF:
				_spot = _landing(_plan())
			if _royale.along.dot(_spot - me.global_position) < 95.0 and _jump_in < 0.0:
				_jump_in = _rng.randf_range(.0, .9)
		if _jump_in >= 0.0:
			_jump_in -= delta
			c.jump = _jump_in < 0.0
			_jump_in = maxf(_jump_in, 0.0)
		return c
	if person and _spot_wait <= 0.0:  # wherever they are coming down
		_spot_wait = 1.5
		_spot = _landing(person.global_position + person.velocity * Vector3(1, 0, 1) * (2.0 if person.state.flying() else 0.0), 14.0)
	elif _spot == Vector3.INF:
		_spot = _landing(_plan() if me.born < _royale.off_land * Royale.TICKS else _mate(), 25.0 if me.born > _royale.off_land * Royale.TICKS else 55.0)
	var to := _spot - me.global_position
	var far := Vector2(to.x, to.z).length()
	_turn_to(Vector3(_spot.x, me.eye().y - far * .2, _spot.z) if far > 3.0 else me.eye() + Basis(Vector3.UP, _yaw) * Vector3.FORWARD, delta)
	c.yaw = _yaw
	c.pitch = _pitch
	c.move = _towards(_spot) * clampf(far / 6.0, 0.0, 1.0)
	c.jump = st.move == PlayerState.Move.FALL and far > maxf(0.0, -to.y - 45.0) * .4 + 80.0
	return c


## Where to come down again: beside whoever of the squad is there.
func _mate() -> Vector3:
	for s in game.soldiers:
		if s != me and s.state.team == me.state.team and s.state.on_foot() and not s.state.flying():
			return s.global_position
	return _plan()


## The place its squad has agreed on: one near the way they fly, with few others going there.
func _plan() -> Vector3:
	var team := me.state.team
	if _royale.plans.has(team):
		return _royale.plans[team]
	var side := _royale.along.cross(Vector3.UP)
	var best := Vector3.ZERO
	var least := INF
	var people := game.soldiers.filter(func(s: Soldier) -> bool: return not s.state.is_bot and s.state.alive and s.state.move != PlayerState.Move.RIDE)
	var apart: float = Tuning.royale().land_apart_m
	for at in _royale.landings:
		var cost := absf(side.dot(at - _royale.from)) * .004 + _rng.randf() * 1.2
		if _royale.spots_near(at) < 6:
			cost += .8  # not much to find
		for p: Vector3 in _royale.plans.values():
			cost += 4.0 * clampf(1.0 - p.distance_to(at) / maxf(1.0, apart), 0.0, 1.0)
		if people.any(func(s: Soldier) -> bool: return Vector2(s.global_position.x - at.x, s.global_position.z - at.z).length() < 130.0):
			cost += 5.0
		if cost < least:
			least = cost
			best = at
	_royale.plans[team] = best
	return best


## Open ground beside something worth having, near a place.
func _landing(near: Vector3, reach := 55.0) -> Vector3:
	var level := game.level
	var spots := Array(level.loot_spots).filter(func(p: Vector3) -> bool: return Vector2(p.x - near.x, p.z - near.z).length() < reach and p.y < level.floor_at(p) + 6.0)
	var map := me.get_world_3d().navigation_map
	var asked := 0
	for i in 24:
		var by: Vector3 = spots[_rng.randi() % spots.size()] if spots else near
		var p := by + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(4.0, 12.0 + i * .5)
		p.y = level.floor_at(p)
		if level.inland(p) > 4.0 and game.open_sky(p + Vector3.UP):
			asked += 1
			if NavigationServer3D.map_get_closest_point(map, p).distance_to(p) < 1.0 or asked > 3:
				return p
	return Vector3(near.x, level.floor_at(near), near.z)


## A squad of bots goes somewhere else if people are already on their way down there.
func _plan_again() -> void:
	var at: Vector3 = _royale.plans.get(me.state.team, Vector3.INF)
	if at != Vector3.INF and game.soldiers.any(func(s: Soldier) -> bool:
			return not s.state.is_bot and s.state.alive and s.state.move != PlayerState.Move.RIDE and Vector2(s.global_position.x - at.x, s.global_position.z - at.z).length() < 110.0):
		_royale.plans.erase(me.state.team)
		_spot = Vector3.INF


# --- In a car ----------------------------------------------------------------

## Only ever goes along with a person. Shoots from the seat, and gets out when they do.
func _ride_along(delta: float) -> PlayerCommand:
	var c := PlayerCommand.new()
	_think -= delta
	if _think <= 0.0:
		_think = .15
		_look_for_enemies()
	_seen_for = _seen_for + delta if _visible else 0.0
	_lost_for = 0.0 if _visible else _lost_for + delta
	_beat += delta
	var car := _royale.cars[me.state.car - 1]
	if _visible and not me.weapon.unarmed():
		_shoot(c, delta)
		c.melee = false
	else:
		_turn_to(me.eye() + car.shown().basis * Vector3(_strafe * .8, 0, -1), delta * .5)
	var low := me.state.ammo < me.weapon.magazine * (.2 if _visible else .6)
	_choose_gun(c, delta, low)
	c.reload = low
	c.yaw = _yaw
	c.pitch = _pitch
	var driver := car.driver()
	if (driver == null or driver.state.is_bot) and _use_wait <= 0.0:
		_use_wait = 1.0
		c.use = true
	_path.clear()
	return c


# --- On the ground -------------------------------------------------------------

## Whether it is time to run for the next area.
func _must_go() -> bool:
	var here := me.global_position
	if _royale.safe_by(here, game.tick) < 6.0:
		return true
	var next := _royale.next_area(game.tick)
	var out: float = Vector2(here.x - next[0].x, here.z - next[0].z).length() - next[1] * .85
	if out <= 0.0:
		return false
	return next[3] or out * 1.35 / RUN + _margin > next[2] + 15.0


func _leave_things() -> void:
	want = null
	_rest = 0.0
	_flank = Vector3.INF
	_cover = null


## Keeps running and shoots on the way when the area is closing in on it.
func _pressing() -> bool:
	if _fleeing and _royale.safe_by(me.global_position, game.tick) < 25.0 and not me.weapon.unarmed():
		return _path_i < _path.size()
	if _back_to != Vector3.INF:
		return _path_i < _path.size()
	if _errand == Vector3.INF or _in_danger() or me.weapon.unarmed():
		return false
	# An enemy far off does not keep it from a squadmate who needs it.
	if _path_i >= _path.size() and _asked == null and _errand.distance_to(me.global_position) > 1.6 and game.tick > _errand_asked + 90:
		_errand_asked = game.tick
		_go_to(_errand)
	return _path_i < _path.size()


func _choose_gun(c: PlayerCommand, delta: float, low: bool) -> void:
	var st := me.state
	var other := me.guns[1 - st.slot]
	var none := me.weapon.unarmed() or st.ammo + st.reserve == 0
	if not other.unarmed() and none and st.stowed_ammo + st.stowed_reserve > 0:
		_slot = 1 - st.slot
	elif st.slot == 1 and (me.guns[0].unarmed() or st.stowed_ammo + st.stowed_reserve == 0):
		_slot = 1
	else:
		super(c, delta, low)
		return
	c.slot = _slot
	_beat += delta
	if me.weapon.fire_mode != "auto":
		c.fire = c.fire and fmod(_beat, .26) < .1


func _armed() -> bool:
	return range(2).any(func(i: int) -> bool:
		return not me.guns[i].unarmed() and (me.state.ammo + me.state.reserve if i == me.state.slot else me.state.stowed_ammo + me.state.stowed_reserve) > 0)


func _needs_cover() -> bool:
	return _armed() and not _fleeing and super()


## There is no survey of so large a level, so it tries places around it.
func _find_cover() -> void:
	_cover_wait = 1.5
	var here := me.global_position
	if here.distance_to(_last_known) < 5.0:
		return
	var threat := _target.eye() if _visible else _last_known + Vector3.UP * 1.5
	var space := me.get_world_3d().direct_space_state
	var map := me.get_world_3d().navigation_map
	var turn := _rng.randf() * TAU
	var asked := 0
	for i in 14:  # nearest first
		var p := here + Vector3.FORWARD.rotated(Vector3.UP, turn + i * 2.4) * (2.0 + i * .9)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(threat, p + Vector3.UP * .95, Soldier.LAYER_WORLD)).is_empty():
			continue
		var at := NavigationServer3D.map_get_closest_point(map, p)  # takes most of a millisecond here
		asked += 1
		if at.distance_to(p) < 1.5 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(threat, at + Vector3.UP * .95, Soldier.LAYER_WORLD)).is_empty():
			_cover = LevelSurvey.Spot.new()
			_cover.at = at
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(threat, at + Vector3.UP * 1.6, Soldier.LAYER_WORLD)).is_empty():
				_cover.tall = 255
			_cover_time = 0.0
			_exposed = 0.0
			_go_to(at)
			return
		if asked >= 3:
			return


func _fight(c: PlayerCommand, delta: float) -> void:
	if _armed():
		super(c, delta)
		return
	# With empty hands: at them if they are close or have nothing either, or else away to find a gun.
	var far := me.global_position.distance_to(_target.global_position)
	if far < 3.5 or (far < 14.0 and _target.weapon.unarmed() and want == null):
		_turn_to(_target.heart(), delta)
		c.move = Vector2(0, 1)
		c.sprint = far > 5.0
		c.melee = far < 1.9 and _seen_for > .2
		_path.clear()
	else:
		_travel(c, delta)


func _travel(c: PlayerCommand, delta: float) -> void:
	if want:
		_want_time -= delta
		if _royale.loot.get(want.id) != want:
			want = null
			_repath = 0.0
		elif _fetch(c, delta):
			return
	if _rest > 0.0 and _lost_for > 1.0 and not _fleeing:
		_stand_about(c, delta)
		return
	_repath -= delta
	if _arrived() or _repath <= 0.0:
		_choose_destination()
	_follow(c, delta, true)


func _arrived() -> bool:
	return _asked == null and _path_i >= _path.size()


## Far places are looked up beside the game, or a frame with a few of those would take far too long.
func _go_to(goal: Vector3) -> void:
	if _asked:
		_instead = goal
	elif me.global_position.distance_to(goal) < 12.0:
		super(goal)
	else:
		_instead = Vector3.INF
		_asked = Ways.Asked.new(me.get_world_3d().navigation_map, me.global_position, goal)


func _take_way() -> void:
	if _asked == null or not _asked.done():
		return
	var asked := _asked
	_asked = null
	if _instead != Vector3.INF and _instead.distance_to(asked.goal) > 2.0:
		_go_to(_instead)
		return
	_path = asked.path()
	_path_i = 0


## The last steps to something on the ground. Says whether that is what it did.
func _fetch(c: PlayerCommand, delta: float) -> bool:
	var to := want.at - me.global_position
	var far := Vector2(to.x, to.z).length()
	if _want_time <= 0.0 or (_arrived() and (far > 3.0 or absf(to.y) > 1.5)):
		_shunned[want.id] = true  # no way there
		if want.kind == "tag":  # or something kept it, and it tries again
			_shunned.erase(want.id)
			_later[want.id] = game.tick + int(8.0 * Royale.TICKS)
		want = null
		_repath = 0.0
		return false
	if absf(to.y) > 1.2 or far > 2.6 or not game.clear(me.eye(), want.at + Vector3.UP * .25):
		return false
	_want_time = minf(_want_time, 2.5)
	_turn_to(want.at, delta)
	c.move = _towards(want.at) if far > .5 else Vector2.ZERO
	if want.kind == "gun" and far < 1.9 and _use_wait <= 0.0 and not me.state.busy() and _royale.in_reach(me) == want:
		c.use = true
		_use_wait = .5
	return true


## Looks about for a moment.
func _stand_about(c: PlayerCommand, delta: float) -> void:
	_rest -= delta
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = _rng.randf_range(.8, 2.0)
		_crouch = _rng.randf() < .3
		_gaze = me.eye() + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * 20.0
	_turn_to(_last_known + Vector3.UP * 1.3 if _lost_for < 4.0 else _gaze, delta * .6)
	c.crouch = _crouch


func _choose_destination() -> void:
	if game.tick - _chose < 12 or not _royale.may_choose():
		return  # in a moment
	_chose = game.tick
	_repath = _rng.randf_range(7.0, 12.0)
	if _back_to != Vector3.INF and not _fleeing:
		_go_to(_back_to)
		return
	if _aid:
		_go_to(_aid.global_position)
		_repath = 1.5
		return
	if _recall():
		return
	if _fleeing:
		_go_to(_safe_place())
		return
	var here := me.global_position
	if _bait and _bait.state.alive and _bait.state.wounded and _armed() and here.distance_to(_bait.global_position) < 60.0:
		_last_known = _bait.global_position
		if _waits:
			_rest = _rng.randf_range(2.0, 4.0)
		else:
			_go_to(_bait.global_position)
			_repath = 2.0
		return
	_bait = null
	var armed := _armed()
	if _flank != Vector3.INF and here.distance_to(_flank) < 3.0:
		_flank = Vector3.INF
		_lost_for = minf(_lost_for, 3.0)
	if armed and _lost_for < 6.0 and not _outnumbered() and here.distance_to(_last_known) < 80.0:
		if not _flank_considered:
			_flank_considered = true
			if _rng.randf() < Tuning.rounds().bot_flank_chance:
				_flank = _way_round()
		_go_to(_flank if _flank != Vector3.INF else _last_known)
		return
	_flank = Vector3.INF
	want = _find_something(armed) if _told == Vector3.INF or not armed else null
	if want:
		_want_time = 6.0 + here.distance_to(want.at) * .6
		_repath = _want_time
		_go_to(want.at)
		return
	if _told != Vector3.INF:
		if here.distance_to(_told) < 6.0:
			_rest = _rng.randf_range(1.5, 3.0)  # has a look round
		else:
			_go_to(_around(_told, .5, 4.0))
			_repath = 4.0
		return
	var lead := _leader()
	var person := not lead.state.is_bot
	if lead != me and not lead.state.flying():
		var brain = game.brains.get(lead)
		var to := lead.global_position
		if brain is RoyaleBrain and brain.heading != Vector3.INF:
			to = brain.heading
		if here.distance_to(to) > (NEAR_MATE if person else 25.0):
			_go_to(_around(to, 3.0, 9.0))
			_repath = 2.5 if person else 8.0
			return
		_rest = _rng.randf_range(.8, 2.0)
		if _rng.randf() < .5:
			_go_to(_around(to, 3.0, 12.0))
		return
	var lure := _drawn_to() if armed else Vector3.INF
	if lure != Vector3.INF and here.distance_to(lure) > 12.0:
		heading = lure
		_go_to(_around(lure, 6.0, 14.0))
		_repath = 5.0
		return
	var power := _power() if armed else null
	if power:
		heading = power.at
		_repath = 3.0
		if here.distance_to(power.at) > 1.6:
			_go_to(power.at)
		return
	var radar := _royale.sweeping(me.state.team, game.tick)
	if radar != Vector3.INF and armed:  # at the nearest of those it shows
		var foe: Soldier
		for s in game.soldiers:
			if s.state.team != me.state.team and s.state.on_foot() and s.global_position.distance_to(radar) < float(Tuning.royale().sweep_m) \
					and (foe == null or s.global_position.distance_to(here) < foe.global_position.distance_to(here)):
				foe = s
		if foe:
			heading = foe.global_position
			_go_to(heading)
			_repath = 3.0
			return
	# Leads: on through the island, towards where the area is going, by way of places with things.
	if heading != Vector3.INF and here.distance_to(heading) < 6.0:
		heading = Vector3.INF
		_rest = _rng.randf_range(1.0, 5.0)
		return
	if heading == Vector3.INF or _rng.randf() < .2:
		heading = _next_stop()
	_go_to(heading)


## Goes for a squadmate's tag, or with one to a radio, if there is time for it. Says whether it does.
func _recall() -> bool:
	if not _armed() or _unseen < 2.0:  # a shot somewhere is no reason to leave someone
		return false
	var here := me.global_position
	var tag := _tag()
	if tag:
		want = tag
		_want_time = 8.0 + here.distance_to(tag.at) * .6
		_repath = _want_time
		_go_to(tag.at)
		return true
	var radio := _radio()
	if radio:
		want = null
		heading = radio.at
		_repath = 3.0
		if here.distance_to(radio.at) > 1.6:
			_go_to(radio.at)
		return true
	return false


## The nearest thing it has a use for and that nobody of its squad is after.
func _find_something(armed: bool) -> Royale.Loot:
	var here := me.global_position
	var best: Royale.Loot
	var least := INF
	var person := _person()
	var taken := {}
	for s in game.soldiers:
		if s.state.team == me.state.team and s != me:
			var brain = game.brains.get(s)
			if brain is RoyaleBrain and brain.want:
				taken[brain.want.id] = true
	var room := me.guns.any(func(g: WeaponStats) -> bool: return g.unarmed())
	for l in _royale.near(here, SEARCH if armed else 130.0):
		if _shunned.has(l.id) or taken.has(l.id) or _left.get(l.id, 0) > game.tick or l.at.y > game.level.floor_at(l.at) + 6.0 or _royale.safe_by(l.at, game.tick) < 5.0:
			continue
		var cost := here.distance_to(l.at) + absf(l.at.y - here.y) * 4.0
		if l.kind == "gun":
			if l.gun == "rpg7" or (armed and not room) or (armed and cost > 25.0):
				continue
			if l.ammo + l.reserve == 0:
				continue
			cost += 12.0 if armed else 0.0
		elif not _royale.wants(me, l) or not armed:
			continue
		# A person comes first.
		if person and person.global_position.distance_to(l.at) < 6.0 and (person.weapon.unarmed() or l.kind != "gun"):
			continue
		if person and armed and person.global_position.distance_to(l.at) > 35.0:
			continue
		if cost < least:
			least = cost
			best = l
	return best


## Whether it has set off for a seat beside a person who drives, or taken it.
func _get_in(driver: Soldier) -> bool:
	var car := _royale.cars[driver.state.car - 1]
	if car.free_seat(me) < 1:
		return false
	var to := car.place().origin
	if me.global_position.distance_to(to) > 40.0:
		return false
	if car.beside(me.global_position):
		car.enter(me)
		return true
	if _asked == null and (_path.is_empty() or _path[-1].distance_to(to) > 3.5):
		_go_to(to)
	_repath = 1.0
	return true


func _around(at: Vector3, least: float, most: float) -> Vector3:
	var p := at + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(least, most)
	var walk := NavigationServer3D.map_get_closest_point(me.get_world_3d().navigation_map, p)
	return walk if absf(walk.y - at.y) < 3.0 else at


## Somewhere in the next area, no further in than needed at first.
func _safe_place() -> Vector3:
	var next := _royale.foreseen(me.state.team, game.tick)  # further in at once, if it knows where
	if next.is_empty():
		next = _royale.next_area(game.tick)
	var middle: Vector3 = next[0]
	var here := me.global_position
	var line := (here - middle) * Vector3(1, 0, 1)
	for i in 10:
		var p: Vector3 = middle + line.normalized().rotated(Vector3.UP, _rng.randf_range(-.5, .5)) * next[1] * _rng.randf_range(.35, .75)
		if game.level.inland(p) > 6.0:
			p.y = game.level.floor_at(p)
			return p
	return Vector3(middle.x, game.level.floor_at(middle), middle.z)


## Until the first area begins to close, it searches round the place it landed at. Most of what lies about is in the
## town, so squads that only went for the nearest of it all met there within a minute.
func _next_stop() -> Vector3:
	var next := _royale.next_area(game.tick)
	var home: Vector3 = _royale.plans.get(me.state.team, Vector3.INF) if game.tick < _royale.areas[0][0] else Vector3.INF
	var here := me.global_position
	var best := Vector3.INF
	var least := INF
	for p: Vector3 in game.level.patrol_points:
		var far := here.distance_to(p)
		if far < 20.0 or p.y > game.level.floor_at(p) + 6.0:
			continue
		var out: float = maxf(0.0, Vector2(p.x - next[0].x, p.z - next[0].z).length() - next[1] * .8)
		var cost := far + out * 1.5 + _rng.randf() * 90.0
		if home != Vector3.INF:
			cost += maxf(0.0, p.distance_to(home) - STAYS) * 3.0
		if cost < least:
			least = cost
			best = p
	return best if best != Vector3.INF and next[1] > 20.0 else _safe_place()
