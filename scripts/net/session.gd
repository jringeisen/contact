class_name Session
extends Node
## The connection between computers playing together: finding each other, the
## lobby, and carrying a round. One player hosts; there is no server elsewhere.
## Everything received is checked, because anyone could be sending it.

signal lobby_changed
signal joined  ## the host let us in
signal round_ready(info: Dictionary)  ## see plan_round
signal ended(why: String)  ## no longer connected; "" if we chose to leave
signal seat_left(id: int)  ## host: whoever played this soldier is gone
signal seat_taken(id: int, person: Dictionary)  ## host: someone takes over a bot
signal seat_named(id: int, to: String)

enum { TALK, STATE, SHOTS }  ## channels
const RELIABLE := ENetPacketPeer.FLAG_RELIABLE
const LOOSE := ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT
const TEAM_SIZE := 6
const PATIENCE := 8.0  ## seconds to wait for an answer when joining
const BIGGEST := 8192  ## bytes taken from someone who joins

var hosting := false
var lobby := {}  ## {people: [{name, team, card, ready}], together, side, level, mode, playing, operation}: what every player sees
var operation := {}  ## host: the one they play, see Operation.shared; empty for single rounds
var code := ""  ## invites from the same network
var far_code := ""  ## invites from anywhere, once the router agrees
var far_state := ""  ## what to tell the host about that
var finder := Finder.new()
var router := Router.new()

var _net: ENetConnection
var _port := 0
var _key := 0
var _people := {}  ## host: peer -> {name, team, loadout, seat, brain, age, known}
var _my_team := 0
var _host: ENetPacketPeer  ## for someone who joined
var _hello := []
var _sent := []  ## the last loadout sent
var _waited := 0.0
var _round := 0
var _info := {}
var _match: Match
var _replica: Replica
var _settled := false  ## a round has been going for a while, so nobody is still building its level


static func version() -> String:
	return ProjectSettings.get_setting("application/config/version")


static func clean_name(text: Variant) -> String:
	var out := ""
	if text is String:
		for c: String in text.left(64).strip_edges():
			if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 and out.length() < 16:
				out += c
	return out if out else "Player"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -10  # hear the news before the match moves
	add_child(finder)
	add_child(router)
	router.done.connect(func(address: String, problem: String) -> void:
		far_code = Invite.encode(address, _port, _key) if address else ""
		far_state = "" if address else problem
		lobby_changed.emit())


func _exit_tree() -> void:
	_hang_up(true)


# --- Hosting ------------------------------------------------------------------

## Opens a lobby. Returns what went wrong, or "".
func host() -> String:
	_net = ENetConnection.new()
	_port = 0
	for p in range(Invite.PORT, Invite.PORT + Invite.PORTS):
		if _net.create_host_bound("*", p, TEAM_SIZE * 2 - 1, 3) == OK:
			_port = p
			break
	if _port == 0:
		_net = null
		return "Could not open a game on this computer. Close other copies of Contact and try again."
	hosting = true
	_key = Crypto.new().generate_random_bytes(2).decode_u16(0) & 0x7fff
	var home := Invite.home_address()
	code = Invite.encode(home, _port, _key) if home else ""
	finder.answer(clean_name(Settings.player_name), _port, _key)
	_my_team = 0
	share_lobby()
	return ""


## Lets friends on other networks join, by asking the router for a way in.
func open_to_internet() -> void:
	far_state = "Asking your router…"
	router.open(_port)
	lobby_changed.emit()


## Shows everyone how the host's operation stands, or that there is none.
func share_operation(o: Operation) -> void:
	operation = o.shared() if o else {}
	for p: Dictionary in _people.values():
		p.ready = false
	share_lobby()


## Tells everyone who is here and what the host has chosen.
func share_lobby() -> void:
	var people := [{"name": clean_name(Settings.player_name), "team": _team(_my_team), "card": Profile.card(), "ready": true}]
	for p: Dictionary in _known():
		people.append({"name": p.name, "team": _team(p.team), "card": p.loadout[2].get("card", {}), "ready": p.ready})
	lobby = {"people": people, "together": Settings.together, "side": Settings.side, "level": Settings.level, "mode": Settings.kind(), "playing": _match != null and not _match.over, "operation": operation}
	_tell_all(["lobby", lobby])
	lobby_changed.emit()


## Moves someone to the other team. 0 is the host, then the others in order.
func switch_team(i: int) -> void:
	if i == 0:
		_my_team = 1 - _my_team
	else:
		_known()[i - 1].team = 1 - _known()[i - 1].team
	share_lobby()


func _team(chosen: int) -> int:
	return 0 if Settings.together else chosen


func _known() -> Array:
	return _people.values().filter(func(p: Dictionary) -> bool: return p.known)


## Works out who plays in the next round, and sends it to everyone.
## {round, salt, level, mode, sides, limit, roster: [{name, team, bot, guns}], you, tuning, operation}
## `o` is the host's operation if this is a round of it.
func start_round(o: Operation = null) -> void:
	_round = (_round + 1) & 255
	operation = o.shared() if o else {}
	var roster := [{"name": clean_name(Settings.player_name), "team": _team(_my_team), "bot": false, "guns": Profile.loadout()}]
	if o:
		RoundPlan.equip(roster[0].guns, Profile.brought(o))
	for p: Dictionary in _known():
		p.ready = false
		var team := _team(p.team)
		if roster.filter(func(r: Dictionary) -> bool: return r.team == team).size() >= TEAM_SIZE:
			team = 1 - team
		p.seat = roster.size()
		p.brain = RemoteBrain.new()
		roster.append({"name": p.name, "team": team, "bot": false, "guns": _guns_of(p)})
	_info = RoundPlan.make(roster, Settings.together, o)
	_info.merge({"round": _round, "tuning": Tuning.shared()})
	for peer: ENetPacketPeer in _people:
		if _people[peer].known:
			_send_round(peer)
	round_ready.emit(_info)
	share_lobby()


## What someone brings to the round, with the tools and specialties of the operation if there is one.
func _guns_of(p: Dictionary) -> Array:
	var guns: Array = p.loadout.duplicate(true)
	if operation:
		var b: Dictionary = p.brought.duplicate(true)
		if b.key != operation.key:  # they have nothing yet, but what they chose to take along
			b = {"tools": [], "specialties": b.specialties.slice(0, 1), "rifle": b.rifle}
		RoundPlan.equip(guns, b)
	return guns


func _send_round(peer: ENetPacketPeer) -> void:
	var theirs := _info.duplicate()
	theirs.you = _people[peer].seat
	_tell(peer, ["round", theirs])


## The commands of whoever plays a soldier from elsewhere, or null.
func brain_for(id: int) -> RemoteBrain:
	for p: Dictionary in _people.values():
		if p.seat == id:
			return p.brain
	return null


## Host: passes on everything that happens in a round.
func carry(m: Match) -> void:
	_match = m
	for s in m.soldiers:
		m.past[s] = []
		s.fired.connect(func(from: Vector3, hits: Array) -> void:
			_event(["fired", s.state.id, from, hits], func(p: Dictionary) -> bool: return p.seat != s.state.id, SHOTS))
		s.struck.connect(func(at: Vector3, normal: Vector3, kind: String) -> void:
			_event(["struck", s.state.id, at, normal, kind], func(p: Dictionary) -> bool: return p.seat != s.state.id, SHOTS))
		s.damaged.connect(func(amount: float, from: Vector3) -> void:
			_event(["hurt", amount, from], func(p: Dictionary) -> bool: return p.seat == s.state.id))
		s.flinched.connect(func() -> void: _event(["flinched", s.state.id], Callable(), SHOTS))
	m.spawned.connect(func(s: Soldier) -> void:
		_event(["spawn", s.state.id, s.life, s.global_position, s.state.yaw, s.loadout(), s.state.move == PlayerState.Move.FALL]))
	m.hit_landed.connect(func(by: Soldier, victim: Soldier, head: bool, lethal: bool, amount: float) -> void:
		_event(["hit", victim.state.id, head, lethal, amount, victim.state.armor], func(p: Dictionary) -> bool: return p.seat == by.state.id))
	m.killed.connect(func(victim: Soldier, killer: Soldier, head: bool, how: String) -> void:
		_event(["killed", victim.state.id, killer.state.id, head, how]))
	m.assisted.connect(func(helper: Soldier, victim: Soldier) -> void:
		_event(["assisted", helper.state.id, victim.state.id]))
	m.grenade_thrown.connect(func(g: Grenade) -> void:
		_event(["grenade", g.thrower.state.id, g.global_position, g.velocity, g.fuse, g.kind]))
	m.smoke_began.connect(func(s: Smoke) -> void: _event(["smoke", s.at, s.began]))
	m.devices.marking.connect(func(s: Soldier, by: Soldier) -> void: _event(["marked", s.state.id, by.state.id]))
	m.devices.decoy_began.connect(func(d: Devices.Decoy) -> void: _event(["decoy", d.by.state.id, d.at]))
	m.devices.mine_laid.connect(func(d: Devices.Mine) -> void: _event(_mine(d)))
	m.devices.mine_gone.connect(func(d: Devices.Mine) -> void: _event(["mine_gone", d.at]))
	m.devices.beacon_set.connect(func(b: Devices.Beacon) -> void: _event(_beacon(b)))
	m.devices.beacon_gone.connect(func(b: Devices.Beacon, broken: bool) -> void: _event(["beacon_gone", b.at, broken]))
	m.plate_dropped.connect(func(p: Array) -> void:
		_event(["plate", p[0], p[3]], func(q: Dictionary) -> bool: return q.seat == p[2].state.id))
	m.plate_taken.connect(func(p: Array, by: Soldier) -> void:
		_event(["plate_taken", p[0], by != null], func(q: Dictionary) -> bool: return q.seat == p[2].state.id))
	m.traded.connect(func(s: Soldier, kind: int) -> void:
		_event(["traded", kind], func(p: Dictionary) -> bool: return p.seat == s.state.id))
	m.flash_burst.connect(func(at: Vector3) -> void: _event(["flash", at]))
	m.blinded.connect(func(s: Soldier, seconds: float) -> void:
		_event(["blinded", seconds], func(p: Dictionary) -> bool: return p.seat == s.state.id))
	m.rocket_launched.connect(func(r: Rocket) -> void:  # whoever fired it already sees it
		_event(["rocket", r.by.state.id, r.key, r.global_position, r.way], func(p: Dictionary) -> bool: return p.seat != r.by.state.id))
	m.rocket_ended.connect(func(r: Rocket, how: Rocket.End, normal: Vector3) -> void:
		_event(["rocket_ended", r.by.state.id, r.key, r.global_position, how, normal]))
	m.exploded.connect(func(at: Vector3, size: float) -> void: _event(["exploded", at, size]))
	m.reward_earned.connect(func(s: Soldier, kind: int) -> void:
		_event(["earned", kind], func(p: Dictionary) -> bool: return p.seat == s.state.id))
	m.support_called.connect(func(sup: Support) -> void: _event(_support(sup)))
	m.support_ended.connect(func(sup: Support, by: Soldier) -> void:
		_event(["support_ended", sup.id, by.state.id if by else -1]))
	m.support_hit.connect(func(by: Soldier, down: bool) -> void:
		_event(["support_hit", down], func(p: Dictionary) -> bool: return p.seat == by.state.id))
	m.support_hurt.connect(func(sup: Support) -> void:
		_event(["support_hurt", sup.id, sup.health], func(p: Dictionary) -> bool: return p.seat == sup.owner.state.id))
	m.support_fired.connect(func(sup: Support, from: Vector3, to: Vector3, normal: Vector3, kind: String) -> void:
		# A gunner's own computer shows their shots at once.
		_event(["support_fired", sup.id, from, to, normal, kind], func(p: Dictionary) -> bool: return not sup.crewed or p.seat != sup.owner.state.id, SHOTS))
	m.incoming.connect(func(f: Support.Falling) -> void:
		_event(["incoming", f.at, f.lands, f.by.state.id, f.kind]))
	m.point_changed.connect(func(p: ControlPoint, team: int, by: Array) -> void:
		_event(["point", p.id, team, by.map(func(s: Soldier) -> int: return s.state.id)]))
	m.car_moved.connect(func(c: Car) -> void: _event(["car", c.id, c.at, c.yaw, c.health, c.zones]))
	m.impact.connect(func(h: Impact) -> void:
		var d: Soldier = m.royale.cars[h.car].driver()
		# Whoever drives has seen it hit something already, though not someone: that is only known here.
		_event(["crash", h.pack()], func(p: Dictionary) -> bool: return h.victim >= 0 or d == null or p.seat != d.state.id))
	m.car_back.connect(func(c: Car) -> void: _event(["car_back", c.id]))
	m.car_wrecked.connect(func(c: Car) -> void: _event(["car_wrecked", c.id, c.at]))
	if m.royale:
		m.royale.loot_taken.connect(func(l: Royale.Loot, by: Soldier) -> void: _event(["loot_taken", l.id, by.state.id]))
		m.royale.loot_put.connect(func(l: Royale.Loot) -> void: _event(["loot_put", l.pack()]))
		m.royale.armed.connect(func(s: Soldier, slot: int) -> void:
			_event(["armed", s.state.id, slot, s.guns[slot].id, s.guns[slot].build]))
		m.royale.collected.connect(func(s: Soldier, what: String) -> void:
			_event(["collected", what], func(p: Dictionary) -> bool: return p.seat == s.state.id))
		m.royale.marked.connect(func(k: Royale.Mark) -> void:
			_event(k.pack(), func(p: Dictionary) -> bool: return m.soldiers[p.seat].state.team == k.by.state.team))
		m.royale.went_down.connect(func(s: Soldier, by: Soldier, how: String) -> void: _event(["wounded", s.state.id, by.state.id, how]))
		m.royale.helped_up.connect(func(s: Soldier, by: Soldier) -> void: _event(["helped", s.state.id, by.state.id]))
		m.royale.called.connect(func(c: Royale.Call) -> void: _event(c.pack()))
		m.royale.squad_out.connect(func(squad: int, place: int) -> void: _event(["squad_out", squad, place]))
	m.finished.connect(func(winner: int) -> void:
		_event(["finished", winner, m.score])
		share_lobby.call_deferred())
	m.ticked.connect(_send_state)


func _mine(m: Devices.Mine) -> Array:
	return ["mine", m.by.state.id, m.at, m.normal]


func _beacon(b: Devices.Beacon) -> Array:
	return ["beacon", b.by.state.id, b.at, b.normal]


func _support(sup: Support) -> Array:
	return ["support", sup.id, sup.kind, sup.owner.state.id, sup.began, sup.at, sup.along, sup.crewed]


func _send_state() -> void:
	if _match.tick % 2:
		return
	for peer: ENetPacketPeer in _people:
		var p: Dictionary = _people[peer]
		if p.seat >= 0:
			peer.send(STATE, Wire.pack_match(_round, _match, _match.soldiers[p.seat], p.brain.done), LOOSE)


## Sends something that happened to everyone in the round, or those `who` picks.
func _event(what: Array, who := Callable(), channel := TALK) -> void:
	for peer: ENetPacketPeer in _people:
		var p: Dictionary = _people[peer]
		if p.seat >= 0 and (who.is_null() or who.call(p)):
			_tell(peer, ["event", _round, _match.tick, what], channel)


## Host: the round is over or abandoned.
func drop_round() -> void:
	_match = null
	_replica = null
	for p: Dictionary in _people.values():
		p.seat = -1


func close_round() -> void:
	drop_round()
	if hosting:
		_tell_all(["closed"])
		share_lobby()


# --- Joining ------------------------------------------------------------------

func join(address: String, port: int, key: int) -> void:
	_net = ENetConnection.new()
	_net.create_host(1, 3)
	_host = _net.connect_to_host(address, port, 3)
	_hello = ["hello", version(), key, clean_name(Settings.player_name), _my_loadout()]
	_waited = 0.0
	if _host == null:
		_give_up("That address does not work.")


func in_lobby() -> bool:
	return hosting or not lobby.is_empty()


func active() -> bool:
	return _net != null


## Someone who joined: the round to feed with news.
func follow(r: Replica) -> void:
	_replica = r
	r.round_id = _round
	r.send = func(packet: PackedByteArray) -> void:
		if _host:
			_host.send(STATE, packet, 0)


## The guns to carry from the next spawn on.
func send_loadout() -> void:
	if _host:
		var now := _my_loadout()
		if now != _sent:
			_sent = now
			_tell(_host, ["loadout", now])


## With what the player brings to an operation, for the host to check.
func _my_loadout() -> Array:
	var out := Profile.loadout()
	out[2]["brought"] = Profile.brought()
	return out


## Someone who joined: whether they are done at the resupply stop.
func send_ready(on: bool) -> void:
	if _host:
		_tell(_host, ["ready", on])


func leave() -> void:
	if _net:
		_hang_up()
		ended.emit("")


func _give_up(why: String) -> void:
	_hang_up()
	ended.emit(why)


func _hang_up(closing := false) -> void:
	if _net:
		for peer in _net.get_peers():
			peer.peer_disconnect_now()
		_net.flush()
		_net.destroy()
	_net = null
	_host = null
	_match = null
	_replica = null
	_people.clear()
	_sent = []
	operation = {}
	lobby = {}
	hosting = false
	code = ""
	far_code = ""
	far_state = ""
	# New ones, so that sockets and the router's way in are closed.
	if not closing:
		var fresh := Finder.new()
		for c in finder.changed.get_connections():
			fresh.changed.connect(c.callable)
		finder.queue_free()
		finder = fresh
		add_child(finder)
		var told := router.done.get_connections()
		router.queue_free()
		router = Router.new()
		for c in told:
			router.done.connect(c.callable)
		add_child(router)


# --- Traffic ------------------------------------------------------------------

func _tell(peer: ENetPacketPeer, what: Array, channel := TALK) -> void:
	peer.send(channel, var_to_bytes(what), RELIABLE if channel == TALK else LOOSE)


func _tell_all(what: Array) -> void:
	for peer: ENetPacketPeer in _people:
		if _people[peer].known:
			_tell(peer, what)


## How long someone may be silent before they count as gone. While a level is built, a computer answers nothing for
## some seconds, and an old one for longer.
func _wait_for(peer: ENetPacketPeer) -> void:
	if _settled:
		peer.set_timeout(32, 4000, 8000)
	else:
		peer.set_timeout(32, 15000, 30000)


func _physics_process(delta: float) -> void:
	if _net == null:
		return
	if not hosting and lobby.is_empty():
		_waited += delta
		if _waited > PATIENCE:
			_give_up("No answer. Check the code, and that the host's game is still open.")
			return
	var game_on: Match = _match if hosting else _replica
	var settled := game_on != null and game_on.tick > 600
	if settled != _settled:
		_settled = settled
		for peer: ENetPacketPeer in (_people.keys() if hosting else [_host]):
			if peer:
				_wait_for(peer)
	for i in 500:  # everything that has arrived, within reason
		var news := _net.service(0)
		var peer: ENetPacketPeer = news[1]
		match news[0]:
			ENetConnection.EVENT_CONNECT:
				_wait_for(peer)
				if hosting:
					_people[peer] = {"name": "", "team": 1, "loadout": [], "seat": -1, "brain": null, "age": 0.0, "known": false, "ready": false, "brought": Operation.allowed_brought(null)}
				else:
					_tell(peer, _hello)
			ENetConnection.EVENT_DISCONNECT:
				if hosting:
					_gone(peer)
				else:
					_give_up("The host closed the game, or the connection was lost.")
			ENetConnection.EVENT_RECEIVE:
				var channel: int = news[3]
				var data := peer.get_packet()
				if hosting:
					_from_player(peer, channel, data)
				else:
					_from_host(channel, data)
			_:
				break
		if _net == null:  # one of those ended it
			return
	for peer: ENetPacketPeer in _people.keys():  # those who connect but never say who they are
		var p: Dictionary = _people[peer]
		p.age += delta
		if not p.known and p.age > 5.0:
			_people.erase(peer)
			peer.reset()


func _gone(peer: ENetPacketPeer) -> void:
	var p: Dictionary = _people.get(peer, {})
	_people.erase(peer)
	if p.is_empty() or not p.known:
		return
	if p.seat >= 0 and _match:
		_rename(p.seat, "%s (bot)" % p.name, true)
		seat_left.emit(p.seat)
	share_lobby()


func _rename(id: int, to: String, bot: bool) -> void:
	_info.roster[id].name = to
	_info.roster[id].bot = bot
	seat_named.emit(id, to)
	_event(["seat_named", id, to])


## Host: something from a player. Nothing in it is trusted.
func _from_player(peer: ENetPacketPeer, channel: int, data: PackedByteArray) -> void:
	if not _people.has(peer) or data.size() > BIGGEST:
		return
	var p: Dictionary = _people[peer]
	if channel == STATE:
		if p.seat >= 0:
			p.brain.receive(Wire.unpack_commands(data, _round))
		return
	var what: Variant = bytes_to_var(data) if data.size() >= 4 else null
	if not what is Array or what.is_empty() or not what[0] is String:
		return
	if what[0] == "hello" and not p.known and what.size() == 5:
		var why := ""
		if not what[2] is int or what[2] != _key:
			why = "That code is from an earlier game. Ask the host for the new one."
		elif not what[1] is String or what[1] != version():
			why = _versions_differ(what[1])
		if why:
			_tell(peer, ["no", why])
			_people.erase(peer)
			peer.peer_disconnect_later()
			return
		p.name = clean_name(what[3])
		_take_loadout(p, what[4])
		# Balance the teams, for playing against each other.
		var on_second := _known().filter(func(q: Dictionary) -> bool: return q.team == 1).size() + _my_team
		p.team = 1 if on_second * 2 <= _known().size() + 1 else 0
		p.known = true
		share_lobby()
		if _match and not _match.over:
			_seat_late(peer)
	elif what[0] == "loadout" and p.known and what.size() == 2:
		var card: Dictionary = p.loadout[2].get("card", {})
		_take_loadout(p, what[1])
		if p.loadout[2].get("card", {}) != card:
			share_lobby()
		if p.seat >= 0 and _match:
			_match.soldiers[p.seat].carry_next(_guns_of(p))
	elif what[0] == "ready" and p.known and what.size() == 2 and what[1] is bool and p.ready != what[1]:
		p.ready = what[1]
		share_lobby()


func _take_loadout(p: Dictionary, sent: Variant) -> void:
	p.loadout = Armory.allowed_loadout(sent)
	p.brought = Operation.allowed_brought(sent[2].get("brought") if sent is Array and sent.size() == 3 and sent[2] is Dictionary else null)


## What to tell someone whose game is not the host's version.
static func _versions_differ(theirs: Variant) -> String:
	if not Updates.is_version(theirs):
		return "The host has version %s and you have another. You both need the same one." % version()
	if Updates.newer(version(), theirs):
		return "The host has version %s and you have %s. Update your game, then join again." % [version(), theirs]
	return "The host has version %s and you have %s. Ask them to update their game." % [version(), theirs]


## Puts someone who comes during a round, or comes back, in a bot's place.
func _seat_late(peer: ENetPacketPeer) -> void:
	if _match.royale:
		return  # nobody comes in late: whoever is out comes back only if their squad calls them
	var p: Dictionary = _people[peer]
	var best := -1
	for i in _info.roster.size():
		var r: Dictionary = _info.roster[i]
		if not r.bot:
			continue
		if r.name == "%s (bot)" % p.name:
			best = i
			break
		if best < 0 and r.team == _team(p.team):
			best = i
	if best < 0:
		return  # they wait in the lobby for the next round
	_rename(best, p.name, false)
	for i in _info.roster.size():
		_info.roster[i].guns = _guns_of(p) if i == best else _match.soldiers[i].loadout()
	_info.operation = operation
	p.seat = best
	p.brain = RemoteBrain.new()
	_send_round(peer)
	seat_taken.emit(best, {"brain": p.brain, "loadout": _info.roster[best].guns})
	for sup in _match.supports:  # already in the air
		_tell(peer, ["event", _round, _match.tick, _support(sup)])
	for s in _match.smokes:
		_tell(peer, ["event", _round, _match.tick, ["smoke", s.at, s.began]])
	for m in _match.devices.mines:
		_tell(peer, ["event", _round, _match.tick, _mine(m)])
	for b in _match.devices.beacons:
		_tell(peer, ["event", _round, _match.tick, _beacon(b)])


## Someone who joined: something from the host.
func _from_host(channel: int, data: PackedByteArray) -> void:
	if channel == STATE:
		if _replica:
			_replica.hear_state(data)
		return
	var what: Variant = bytes_to_var(data) if data.size() >= 4 else null
	if not what is Array or what.is_empty():
		return
	match what[0]:
		"no":
			_give_up(str(what[1]))
		"lobby":
			var first := lobby.is_empty()
			lobby = what[1]
			if not Operation.is_shared(lobby.get("operation")):
				lobby["operation"] = {}
			if first:
				joined.emit()
			lobby_changed.emit()
		"round":
			_round = what[1].round
			if not Operation.is_shared(what[1].get("operation")):
				what[1]["operation"] = {}
			round_ready.emit(what[1])
		"closed":
			drop_round()
			joined.emit()
		"event":
			if _replica and what[1] == _round:
				_happened(what[2], what[3])


## A player who joins trusts nothing the host sends. Before an event is acted on,
## this checks it is one we know, is long enough for its handler, and that every
## soldier or point id in it is in range. So a buggy or hostile host cannot make
## this client read past the ends of its own arrays; an unknown or malformed
## event is dropped. (Other fields are left to the handlers, as before.)
func _valid_event(e: Array) -> bool:
	if e.is_empty() or not e[0] is String:
		return false
	var least := {
		"fired": 4, "struck": 5, "flinched": 2, "hurt": 3, "spawn": 6, "hit": 5, "killed": 5,
		"assisted": 3, "grenade": 6, "smoke": 3, "flash": 2, "blinded": 2,
		"exploded": 3, "rocket": 5, "rocket_ended": 6, "earned": 2, "support": 8,
		"support_ended": 3, "support_hit": 2, "support_hurt": 3, "support_fired": 6,
		"incoming": 5, "point": 4, "finished": 3, "seat_named": 3,
		"car": 6, "car_wrecked": 3, "crash": 2, "car_back": 2, "loot_taken": 3, "loot_put": 2, "armed": 5, "collected": 2, "squad_out": 3, "mark": 6, "wounded": 4, "helped": 3, "called": 6,
		"marked": 3, "decoy": 3, "mine": 4, "mine_gone": 2, "beacon": 4, "beacon_gone": 3, "plate": 3, "plate_taken": 3, "traded": 2,
	}
	if not least.has(e[0]) or e.size() < least[e[0]]:
		return false
	var ns: int = _replica.soldiers.size()
	var np: int = _replica.points.size()
	var sid := func(i: int) -> bool: return e[i] is int and e[i] >= 0 and e[i] < ns
	if e[0] in ["car", "car_wrecked", "crash", "car_back", "loot_taken", "loot_put", "armed", "collected", "squad_out", "mark", "wounded", "helped", "called"]:
		return _replica.royale != null and _valid_royale(e, ns)
	match e[0]:
		"fired", "struck", "flinched", "spawn", "hit", "grenade", "rocket", "rocket_ended", "seat_named":
			return sid.call(1)
		"support", "incoming":
			return sid.call(3)
		"killed", "assisted", "marked":
			return sid.call(1) and sid.call(2)
		"decoy", "mine", "beacon":
			return sid.call(1) and e[2] is Vector3 and e[2].is_finite() and (e.size() < 4 or e[3] is Vector3 and e[3].is_normalized())
		"mine_gone", "beacon_gone", "plate", "plate_taken":
			return e[1] is Vector3 and e[1].is_finite() and (e.size() < 3 or e[2] is bool)
		"traded":
			return e[1] is int and e[1] >= 0 and e[1] < Support.KEYS.size()
		"support_ended":
			return e[2] is int and e[2] < ns  # a negative id means "nobody", which the handler allows
		"point":
			return e[1] is int and e[1] >= 0 and e[1] < np and e[3] is Array \
					and e[3].all(func(id: Variant) -> bool: return id is int and id >= 0 and id < ns)
	return true


func _valid_royale(e: Array, ns: int) -> bool:
	var known := func(id: Variant) -> bool: return id is String and (id == "" or not Armory.weapon(id).is_empty())
	match e[0]:
		"car":
			return e[1] is int and e[1] >= 0 and e[1] < _replica.royale.cars.size() and e[2] is Vector3 and e[2].is_finite() and e[3] is float and is_finite(e[3]) and e[4] is float and is_finite(e[4]) \
					and e[5] is Array and e[5].size() == 4 and e[5].all(func(z: Variant) -> bool: return z is float and is_finite(z))
		"crash":
			return Impact.unpack(e[1], _replica) != null
		"car_back":
			return e[1] is int and e[1] >= 0 and e[1] < _replica.royale.cars.size()
		"car_wrecked":
			return e[1] is int and e[1] >= 0 and e[1] < _replica.royale.cars.size() and e[2] is Vector3 and e[2].is_finite()
		"loot_taken":
			return e[1] is int and e[2] is int and e[2] >= 0 and e[2] < ns
		"loot_put":
			var row: Variant = e[1]
			return row is Array and row.size() == 7 and row[0] is int and row[1] is String and (row[1] == "gun" or Royale.NAMES.has(row[1])) \
					and row[2] is Vector3 and row[2].is_finite() and known.call(row[3]) and (row[1] != "gun" or row[3] != "") and row[4] is Dictionary and row[5] is int and row[6] is int \
					and (row[1] != "tag" or row[5] >= 0 and row[5] < ns)
		"armed":
			return e[1] is int and e[1] >= 0 and e[1] < ns and e[2] is int and e[2] in [0, 1] and known.call(e[3]) and e[4] is Dictionary
		"collected":
			return e[1] is String and Royale.NAMES.has(e[1])
		"squad_out":
			return e[1] is int and e[2] is int
		"wounded", "helped":
			return e[1] is int and e[1] >= 0 and e[1] < ns and e[2] is int and e[2] >= 0 and e[2] < ns and (e[0] == "helped" or e[3] is String)
		"called":
			return e[1] is int and e[1] >= 0 and e[1] < _replica.royale.radios.size() and e[2] is int and e[2] >= 0 and e[2] < ns and e[3] is int and e[4] is Vector3 and e[4].is_finite() \
					and e[5] is Array and e[5].size() < Royale.SQUAD and e[5].all(func(id: Variant) -> bool: return id is int and id >= 0 and id < ns)
		"mark":
			return e[1] is int and e[1] >= 0 and e[1] < ns and e[2] in ["place", "enemy", "thing"] and e[3] is Vector3 and e[3].is_finite() and e[4] is int and e[5] is int
	return false


func _happened(tick: int, e: Array) -> void:
	if not _valid_event(e):
		return
	var r := _replica
	var all := r.soldiers
	match e[0]:
		"fired":
			r.at_tick(tick, func() -> void: all[e[1]].fired.emit(e[2], e[3]))
		"struck":
			r.at_tick(tick, func() -> void: all[e[1]].struck.emit(e[2], e[3], e[4]))
		"flinched":
			r.at_tick(tick, func() -> void: all[e[1]].flinched.emit())
		"hurt":
			r.me.damaged.emit(e[1], e[2])
		"spawn":
			r.spawn_soldier(all[e[1]], e[2], e[3], e[4], e[5], e.size() > 6 and e[6] is bool and e[6])
		"hit":
			if e.size() > 5 and e[5] is float:
				all[e[1]].state.armor = e[5]
			r.hit_landed.emit(r.me, all[e[1]], e[2], e[3], e[4])
		"killed":
			r.fall(all[e[1]])
			r.killed.emit(all[e[1]], all[e[2]], e[3], e[4])
		"assisted":
			r.assisted.emit(all[e[1]], all[e[2]])
		"grenade":
			r.at_tick(tick, r.show_grenade.bind(all[e[1]], e[2], e[3], e[4], e[5]))
		"smoke":
			r.at_tick(tick, r.show_smoke.bind(e[1], e[2]))
		"marked":
			r.at_tick(tick, func() -> void: r.devices.mark(all[e[1]], all[e[2]]))
		"decoy":
			r.at_tick(tick, r.show_decoy.bind(e[2], all[e[1]]))
		"mine":
			r.at_tick(tick, r.devices.put_mine.bind(e[2], e[3], all[e[1]]))
		"mine_gone":
			r.at_tick(tick, r.devices.take_mine.bind(e[1]))
		"beacon":
			r.at_tick(tick, r.devices.put_beacon.bind(e[2], e[3], all[e[1]]))
		"beacon_gone":
			r.at_tick(tick, r.devices.take_beacon.bind(e[1], e[2]))
		"plate":
			r.at_tick(tick, r.show_plate.bind(e[1], e[2]))
		"plate_taken":
			r.at_tick(tick, r.take_plate.bind(e[1], e[2]))
		"traded":
			r.traded.emit(r.me, e[1])
		"flash":
			r.at_tick(tick, r.show_flash.bind(e[1]))
		"blinded":
			r.at_tick(tick, func() -> void:
				r.me.state.blind = e[1]
				r.blinded.emit(r.me, e[1]))
		"exploded":
			r.last_blast = e[1]
			if r.own_blast(e[1]):
				r.show_blast(e[1], e[2])
			else:
				r.at_tick(tick, r.show_blast.bind(e[1], e[2]))
		"rocket":
			r.at_tick(tick, r.show_rocket.bind(all[e[1]], e[2], e[3], e[4]))
		"rocket_ended":
			var stop := r.stop_rocket.bind(all[e[1]], e[2], e[3], e[4], e[5])
			if all[e[1]] == r.me:
				stop.call()
			else:
				r.at_tick(tick, stop)
		"earned":
			r.reward_earned.emit(r.me, e[1])
		"support":
			r.show_support(e[1], e[2], all[e[3]], e[4], e[5], e[6], e[7])
		"support_ended":
			r.at_tick(tick, r.end_support.bind(e[1], all[e[2]] if e[2] >= 0 else null))
		"support_hit":
			r.support_hit.emit(r.me, e[1])
		"support_hurt":
			for sup in r.supports:
				if sup.id == e[1]:
					sup.health = e[2]
					r.support_hurt.emit(sup)
		"support_fired":
			r.at_tick(tick, func() -> void:
				for sup in r.supports:
					if sup.id == e[1]:
						r.support_fired.emit(sup, e[2], e[3], e[4], e[5]))
		"incoming":
			r.show_falling(e[1], e[2], all[e[3]], e[4])
		"point":
			r.point_changed.emit(r.points[e[1]], e[2], e[3].map(func(id: int) -> Soldier: return all[id]))
		"finished":
			r.score = e[2]
			r.over = true
			if r.royale and e[1] >= 0:
				r.royale.places[e[1]] = 1
			r.finished.emit(e[1])
		"car":
			var c: Car = r.royale.cars[e[1]]
			c.at = e[2]
			c.yaw = e[3]
			c.health = e[4]
			var worn := func() -> void: c.zones.assign(e[5])
			if r.me.state.car == c.id + 1:
				worn.call()
			else:
				r.at_tick(tick, worn)
			r.car_moved.emit(c)
		"crash":
			var h := Impact.unpack(e[1], r)
			if h.victim >= 0:
				r.last_ram = h  # word of the death comes right after
			if h.victim == r.me.state.id or r.me.state.car == h.car + 1:
				r.show_impact(h)
			else:
				r.at_tick(tick, r.show_impact.bind(h))
		"car_back":
			r.at_tick(tick, func() -> void:
				r.royale.cars[e[1]].renew()
				r.car_back.emit(r.royale.cars[e[1]]))
		"car_wrecked":
			r.at_tick(tick, func() -> void:
				r.royale.cars[e[1]].at = e[2]
				r.royale.cars[e[1]].wreck()
				r.car_wrecked.emit(r.royale.cars[e[1]]))
		"loot_taken":
			var l: Royale.Loot = r.royale.loot.get(e[1])
			if l:
				r.royale.drop_out(e[1])
				r.royale.took(l, all[e[2]])
				r.royale.loot_taken.emit(l, all[e[2]])
		"loot_put":
			e[1][4] = Armory.allowed(e[1][3], e[1][4])
			r.royale.show(e[1])
		"armed":
			r.arm(all[e[1]], e[2], WeaponStats.from_table(e[3], Armory.allowed(e[3], e[4])))
		"collected":
			r.royale.collected.emit(r.me, e[1])
		"called":
			r.royale.unpack_call(e)
		"wounded":
			r.royale.went_down.emit(all[e[1]], all[e[2]], e[3])
		"helped":
			r.royale.helped_up.emit(all[e[1]], all[e[2]])
		"mark":
			var k := Royale.Mark.new()
			k.by = all[e[1]]
			k.kind = e[2]
			k.at = e[3]
			k.loot = e[4]
			k.ends = e[5]
			r.royale.point_out(k)
		"squad_out":
			r.royale.places[e[1]] = e[2]
			r.royale.squad_out.emit(e[1], e[2])
		"seat_named":
			all[e[1]].state.name = e[2]
			seat_named.emit(e[1], e[2])
