class_name Replica
extends Match
## The match as seen by someone who joined. The host decides everything; this
## follows it. The player's own soldier moves at once, ahead of the host's word,
## and is put right if the host disagrees. Everyone else is shown a moment late,
## so that their movement is smooth.

const BEHIND := 5.0  ## ticks everyone else is shown behind the newest news
const TICK := 1.0 / 60.0

var me: Soldier
var round_id := 0
var send := Callable()  ## takes a packet of commands
var agreed := 0  ## guesses the host confirmed
var corrections := 0  ## times the host disagreed

var _news: Array = []  ## unpacked states, oldest first
var _view := -1.0  ## the host's tick everyone else is shown at
var _number := 0  ## of the last command made
var _recent: Array = []  ## [number, command], to send again
var _guesses: Array = []  ## [number, command, what it led to], not yet confirmed
var _launched := {}  ## numbers of the player's own rockets already in the air, as shots are played again after a correction
var _blast_due := Vector3.INF  ## where the host has just said one of them went off
var _later: Array = []  ## [tick, Callable], events waiting until they are seen to happen


# Only the host may do these.
func respawn(_s: Soldier) -> void: pass
func throw_grenade(_by: Soldier, _from: Vector3, _speed: Vector3, _fuse: float, _kind := "frag") -> void: pass
func go_off(_kind: String, _at: Vector3, _by: Soldier) -> void: pass
func explode(_at: Vector3, _by: Soldier, _rule := {}, _how := "grenade", _spare := false) -> void: pass
func use_reward(_s: Soldier, _kind: int) -> void: pass
func use(_s: Soldier) -> void: pass
func mark(_s: Soldier, _seen: float) -> void: pass
func tended(_s: Soldier) -> void: pass
func trade(_s: Soldier) -> void: pass


## The driver's own computer shows a crash at once. What it does is for the host to say.
func car_crash(hit: Impact) -> void:
	if royale and not over and not royale.cars[hit.car].heeded(hit):
		show_impact(hit)


func show_impact(hit: Impact) -> void:
	if hit.broke >= 0:
		level.breakables[hit.broke].smash()
	impact.emit(hit)


func hurt_car(_c: Car, _amount: float, _by: Soldier) -> void: pass
func hurt_support(_sup: Support, _amount: float, _by: Soldier) -> void: pass
func apply_damage(_victim: Soldier, _attacker: Soldier, _amount: float, _headshot: bool, _how := "shot", _from := Vector3.INF) -> void: pass


func _init() -> void:
	devices.following = true


func hear_state(data: PackedByteArray) -> void:
	var news := Wire.unpack_match(data, round_id, soldiers.size())
	if news.is_empty() or (_news and news.tick <= _news[-1].tick):
		return
	_news.append(news)
	if _news.size() > 60:
		_news.pop_front()
	if news.score.size() == score.size():
		score = news.score
	for i in mini(points.size(), news.points.size()):
		for key: String in ["team", "hold", "here"]:
			points[i].set(key, news.points[i][key])
	for i in soldiers.size():
		soldiers[i].state.kills = news.soldiers[i].kills
		soldiers[i].state.deaths = news.soldiers[i].deaths
	if not news.me is Array or news.me.size() != 9:
		return
	me.state.streak = news.me[5]
	me.state.rewards = news.me[6]
	me.state.armor = news.me[7]
	var mates := Wire.mates(self, me)
	if news.me[8] is Array and news.me[8].size() == mates.size():
		for i in mates.size():
			if news.me[8][i] is int and mates[i].state.alive:
				mates[i].state.health = clampf(news.me[8][i], 0, PlayerState.MAX_HEALTH)
	if news.me[0] == me.life and me.state.alive:
		me.state.health = news.me[1]
		me.state.since_damage = news.me[2]
		_check_guess(news.done, news.me[4])


## Compares what the host made of a command with what was guessed. If they differ,
## starts again from the host's word and replays everything pressed since.
func _check_guess(done: int, truth: Array) -> void:
	while _guesses and _guesses[0][0] < done:
		_guesses.pop_front()
	if _guesses.is_empty() or _guesses[0][0] != done:
		return
	if not Soldier.differs(_guesses[0][2], truth):
		agreed += 1
		return
	corrections += 1
	_guesses.pop_front()
	var look := Vector2(me.state.yaw, me.state.pitch)
	me.load_save(truth)
	me.set_block_signals(true)  # it has all been seen and heard already
	for g: Array in _guesses:
		me.step(g[1], TICK)
		g[2] = me.save()
	me.set_block_signals(false)
	me.state.yaw = look.x
	me.state.pitch = look.y


## Runs something when everyone else is shown at that tick.
func at_tick(t: int, what: Callable) -> void:
	_later.append([t, what])


func spawn_soldier(s: Soldier, life: int, at: Vector3, yaw: float, guns: Array, falling := false) -> void:
	s.carry_next(guns)
	s.next_kit = {}
	s.kit = guns[2]
	if s == me:
		_guesses.clear()
		s.spawn(at, yaw)
		if royale and falling:
			s.jump_in()
		elif royale:
			s.fly_in()
		s.life = life
	else:
		if s.next_weapon:
			s.guns[0] = s.next_weapon
		if s.next_sidearm:
			s.guns[1] = s.next_sidearm
		s.next_weapon = null
		s.next_sidearm = null
		s.weapon = s.guns[s.state.slot]
	if royale:
		royale.came(s)
	spawned.emit(s)


## Someone has another gun. How much is in it comes with the next news.
func arm(s: Soldier, slot: int, gun: WeaponStats) -> void:
	s.guns = [gun if slot == 0 else s.guns[0], gun if slot == 1 else s.guns[1]]
	s.weapon = s.guns[s.state.slot]
	royale.armed.emit(s, slot)


func fall(s: Soldier) -> void:
	if s == me:
		s.state.alive = false
		s.state.wounded = false
		s.state.health = 0.0
		s.state.reload_left = 0.0
		s.state.action = PlayerState.Act.NONE
		s.state.respawn_in = Tuning.rounds().respawn_time
		s.place(s.global_position, false)
		_guesses.clear()


func show_grenade(by: Soldier, from: Vector3, speed: Vector3, fuse: float, kind: String) -> void:
	super.throw_grenade(by, from, speed, fuse, kind)


## The player's own flies at once, ahead of the host's word, like the shot itself.
func launch_rocket(by: Soldier, from: Vector3, way: Vector3) -> void:
	if by == me and not _launched.has(by.state.shots_fired):
		_launched[by.state.shots_fired] = true
		_add_rocket(Rocket.new(by, by.weapon, by.state.shots_fired, way), from)


## Someone else's.
func show_rocket(by: Soldier, key: int, from: Vector3, way: Vector3) -> void:
	for g in by.guns:
		if g.rocket:
			_add_rocket(Rocket.new(by, g, key, way), from)
			return


func stop_rocket(by: Soldier, key: int, at: Vector3, how: Rocket.End, normal: Vector3) -> void:
	if by == me and how == Rocket.End.BLAST:
		_blast_due = at
	for r in rockets:
		if r.by == by and r.key == key:
			rockets.erase(r)
			r.global_position = at
			rocket_ended.emit(r, how, normal)
			r.queue_free()
			return


## Whether a blast is that of the player's own rocket, which they need not wait to see.
func own_blast(at: Vector3) -> bool:
	if _blast_due.distance_to(at) > 1.0:
		return false
	_blast_due = Vector3.INF
	return true


## What everyone else is shown at, and so whatever is in the air too.
func now() -> float:
	return _view


func sky_tick(seen: float) -> float:
	return seen if seen >= 0.0 else now()


func show_support(id: int, kind: int, by: Soldier, start: int, at: Vector3, along: Vector3, crewed: bool) -> void:
	var sup := Support.new()
	sup.id = id
	sup.kind = kind
	sup.owner = by
	sup.began = start
	sup.at = at
	sup.along = along
	sup.crewed = crewed
	sup.health = Tuning.streaks().helicopter_health
	supports.append(sup)
	support_called.emit(sup)


func end_support(id: int, by: Soldier) -> void:
	for sup in supports:
		if sup.id == id:
			supports.erase(sup)
			support_ended.emit(sup, by)
			return


func show_falling(at: Vector3, lands: int, by: Soldier, kind: int) -> void:
	var f := Support.Falling.new()
	f.at = at
	f.lands = lands
	f.by = by
	f.kind = kind
	falling.append(f)
	incoming.emit(f)


func show_blast(at: Vector3, size: float) -> void:
	_take_grenade("frag", at)
	exploded.emit(at, size)


func show_smoke(at: Vector3, began: int) -> void:
	_take_grenade("smoke", at)
	start_smoke(at, began)


func show_flash(at: Vector3) -> void:
	_take_grenade("flash", at)
	flash_burst.emit(at)


func show_decoy(at: Vector3, by: Soldier) -> void:
	_take_grenade("decoy", at)
	devices.start_decoy(at, by)


## What a fallen enemy leaves for this player.
func show_plate(at: Vector3, pack: bool) -> void:
	plates.append([at, 0, me, pack])
	plate_dropped.emit(plates[-1])


func take_plate(at: Vector3, taken: bool) -> void:
	for p: Array in plates:
		if p[0].distance_to(at) < .05:
			plates.erase(p)
			plate_taken.emit(p, me if taken else null)
			return


## The one that has just gone off here.
func _take_grenade(kind: String, at: Vector3) -> void:
	for g in grenades:
		if g.kind == kind and g.fuse < .5 and g.global_position.distance_to(at) < 4.0:
			_remove(g)
			return


func _remove(g: Grenade) -> void:
	grenades.erase(g)
	g.queue_free()


func _physics_process(delta: float) -> void:
	was_now = now()
	tick += 1
	_show_others()
	_step_water(delta)
	if level.train:
		level.train.be(now(), salt)
	take_along()
	while _later and (_view >= _later[0][0] or _later[0][0] - _view > 60):
		_later.pop_front()[1].call()
	for g: Grenade in grenades.duplicate():
		if g.fuse > delta:
			_carry(g)
			g.step(delta)
		else:  # the host says when it goes off
			g.fuse -= delta
			if g.fuse < -1.0:
				_remove(g)
	for r: Rocket in rockets.duplicate():
		if r.met:  # the host says when it goes off
			r.behind += 1
			if r.behind > 90:
				rockets.erase(r)
				r.queue_free()
		elif r.step(self, delta) or r.flown > Rocket.LEVEL_EDGE:
			r.met = true
			r.behind = 0.0
	_clear_eyes(delta)
	devices.step(delta)
	if royale:
		for c in royale.cars:
			c.follow()
		royale.news()
	falling = falling.filter(func(f: Support.Falling) -> bool: return f.lands > _view)
	if over:
		return
	if _view >= 0.0:
		level.keep_time(_view)
	me.state.respawn_in = maxf(0.0, me.state.respawn_in - delta)
	var brain = brains.get(me)
	if brain == null or _news.is_empty():
		return
	var cmd: PlayerCommand = brain.command(delta)
	cmd.seen = _view
	cmd.life = me.life & 255
	cmd = Wire.as_sent(cmd)
	_number += 1
	_recent.append([_number, cmd])
	if _recent.size() > Wire.SEND_AGAIN:
		_recent.pop_front()
	if me.state.alive:
		me.step(cmd, delta)
		_guesses.append([_number, cmd, me.save()])
		if _guesses.size() > 180:
			_guesses.pop_front()
	send.call(Wire.pack_commands(round_id, _recent))
	ticked.emit()


func _show_others() -> void:
	if _news.is_empty():
		return
	var want: float = _news[-1].tick - BEHIND
	if absf(want - _view) > 20:
		_view = want
	else:  # run a little faster or slower rather than jump
		_view += 1.0 + clampf((want - _view) * .04, -.25, .25)
	while _news.size() > 2 and _news[1].tick <= _view:
		_news.pop_front()
	var a: Dictionary = _news[0]
	var b: Dictionary = _news[1] if _news.size() > 1 else a
	var k := clampf((_view - a.tick) / maxf(1, b.tick - a.tick), 0, 1)
	for i in soldiers.size():
		var s := soldiers[i]
		if s == me:
			continue
		var p: Dictionary = a.soldiers[i]
		var q: Dictionary = b.soldiers[i]
		if p.alive != q.alive or p.position.distance_to(q.position) > 3.0 + p.velocity.length() * .15:
			p = q if k >= .5 else p
			q = p
		var st := s.state
		for key: String in ["on_floor", "sprinting", "move", "slot", "action", "reload_total", "action_total", "special_held", "car", "seat", "wounded"]:
			st.set(key, p[key])
		var since: float = maxf(0, _view - a.tick) * TICK
		st.reload_left = maxf(0.0, p.reload_left - since)
		st.action_left = maxf(0.0, p.action_left - since)
		st.yaw = lerp_angle(p.yaw, q.yaw, k)
		st.pitch = lerpf(p.pitch, q.pitch, k)
		for key: String in ["crouch_amount", "prone_amount", "mount", "lie_rise"]:
			st.set(key, lerpf(p[key], q[key], k))
		st.lie_yaw = lerp_angle(p.lie_yaw, q.lie_yaw, k)
		st.aim_amount = lerpf(p.aim_amount, q.aim_amount, k)
		st.velocity = p.velocity.lerp(q.velocity, k)
		s.velocity = st.velocity
		s.weapon = s.guns[st.slot]
		s.place(p.position.lerp(q.position, k), p.alive)
