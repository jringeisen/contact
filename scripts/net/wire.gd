class_name Wire
extends RefCounted
## Packs what is sent many times a second into few bytes: players' commands to
## the host, and the state of the match back.

const SEND_AGAIN := 8  ## commands in each packet, so one lost packet loses nothing
const FLAGS := ["fire", "aim", "sprint", "crouch", "jump", "reload", "grenade", "melee", "jump_held", "slide", "special", "prone", "use", "flash", "plate", "device"]  ## 16 bits
const MORE := ["device_2", "trade", "mark", "help"]  ## beside the slot and the reward, and with them 8 bits: this is full too


## `commands` is [[number, PlayerCommand], ...] with numbers one apart.
static func pack_commands(round_id: int, commands: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(round_id)
	b.put_u8(commands.size())
	b.put_u32(commands[0][0] if commands else 0)
	for c: Array in commands:
		var cmd: PlayerCommand = c[1]
		var bits := 0
		for i in FLAGS.size():
			bits |= int(cmd.get(FLAGS[i])) << i
		b.put_u16(bits)
		bits = cmd.slot | cmd.reward << 1
		for i in MORE.size():
			bits |= int(cmd.get(MORE[i])) << (4 + i)
		b.put_u8(bits)
		b.put_u8(cmd.life & 255)
		b.put_half(cmd.move.x)
		b.put_half(cmd.move.y)
		b.put_float(cmd.yaw)
		b.put_float(cmd.pitch)
		b.put_float(cmd.seen)
		b.put_u8(roundi((clampf(cmd.lag, -1, 1) + 1) * 127.5))
	return b.data_array


## The commands in a packet, or none if anything about it is wrong.
static func unpack_commands(data: PackedByteArray, round_id: int) -> Array:
	if data.size() < 6 or data[0] != round_id or data[1] > SEND_AGAIN or data.size() != 6 + data[1] * 21:
		return []
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.seek(2)
	var first := b.get_u32()
	var out := []
	for n in data[1]:
		var cmd := PlayerCommand.new()
		var bits := b.get_u16()
		for i in FLAGS.size():
			cmd.set(FLAGS[i], bits >> i & 1 == 1)
		var held := b.get_u8()
		cmd.slot = held & 1
		cmd.reward = mini(held >> 1 & 7, Support.NAMES.size())
		for i in MORE.size():
			cmd.set(MORE[i], held >> (4 + i) & 1 == 1)
		cmd.life = b.get_u8()
		cmd.move = Vector2(b.get_half(), b.get_half())
		cmd.yaw = b.get_float()
		cmd.pitch = b.get_float()
		cmd.seen = b.get_float()
		cmd.lag = b.get_u8() / 127.5 - 1
		if not (cmd.move.is_finite() and is_finite(cmd.yaw) and is_finite(cmd.pitch) and is_finite(cmd.seen)):
			return []
		out.append([first + n, cmd])
	return out


## A command exactly as it will arrive, so both computers play the same one.
static func as_sent(cmd: PlayerCommand) -> PlayerCommand:
	return unpack_commands(pack_commands(0, [[0, cmd]]), 0)[0][1]


## The match as one player needs it: everyone roughly, and their own soldier exactly.
static func pack_match(round_id: int, m: Match, me: Soldier, done: int) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(round_id)
	b.put_u32(m.tick)
	b.put_u8(m.score.size())
	b.put_u8(m.soldiers.size())
	for n: int in m.score:
		b.put_u8(mini(n, 255))
	for s in m.soldiers:
		var st := s.state
		b.put_u8(int(st.alive) | int(st.on_floor) << 1 | int(st.sprinting) << 2 | st.slot << 3 | st.action << 4 | int(st.special_held) << 7)
		b.put_float(st.position.x)
		b.put_float(st.position.y)
		b.put_float(st.position.z)
		for x: float in [st.velocity.x, st.velocity.y, st.velocity.z, st.yaw, st.pitch, st.reload_left, st.reload_total, st.action_left, st.action_total]:
			b.put_half(x)
		b.put_u8(int(st.crouch_amount * 255))
		b.put_u8(int(st.aim_amount * 255))
		b.put_u8(mini(st.kills, 255))
		b.put_u8(mini(st.deaths, 255))
		b.put_u8(st.move | int(st.wounded) << 7)
		b.put_u8(int(st.prone_amount * 255))
		b.put_u8(int(st.mount * 255))
		b.put_half(st.lie_yaw)
		b.put_half(st.lie_rise)
		b.put_u8(st.car << 2 | st.seat)
	b.put_u8(m.points.size())
	for p in m.points:
		b.put_u8((p.team + 1) | int(p.here[0] > 0) << 2 | int(p.here[1] > 0) << 3)
		b.put_half(p.hold)
	b.put_u32(done)
	_write(b, [me.life, me.state.health, me.state.since_damage, me.state.respawn_in, me.save(), me.state.streak, me.state.rewards, me.state.armor,
		mates(m, me).map(func(s: Soldier) -> int: return ceili(s.state.health))])
	return b.data_array


## The others in someone's squad, in Closing Ground: those whose health they are told.
static func mates(m: Match, me: Soldier) -> Array:
	return m.soldiers.filter(func(s: Soldier) -> bool: return s != me and s.state.team == me.state.team) if m.royale else []


## {tick, score, soldiers: [{...}], points: [{...}], done, me}, or empty if it is from another round.
static func unpack_match(data: PackedByteArray, round_id: int, count: int) -> Dictionary:
	if data.size() < 7 or data[0] != round_id or data[6] != count or data.size() < 7 + data[5] + count * 43 + 9:
		return {}
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.seek(1)
	var out := {"tick": b.get_u32(), "score": [], "soldiers": []}
	var scores := b.get_u8()
	b.get_u8()
	for i in scores:
		out.score.append(b.get_u8())
	for i in count:
		var bits := b.get_u8()
		var row := {"alive": bits & 1 == 1, "on_floor": bits & 2 == 2, "sprinting": bits & 4 == 4, "slot": bits >> 3 & 1, "action": mini(bits >> 4 & 7, PlayerState.Act.TEND), "special_held": bits & 128 == 128}
		row.position = Vector3(b.get_float(), b.get_float(), b.get_float())
		row.velocity = Vector3(b.get_half(), b.get_half(), b.get_half())
		for key: String in ["yaw", "pitch", "reload_left", "reload_total", "action_left", "action_total"]:
			row[key] = b.get_half()
		row.crouch_amount = b.get_u8() / 255.0
		row.aim_amount = b.get_u8() / 255.0
		row.kills = b.get_u8()
		row.deaths = b.get_u8()
		var moves := b.get_u8()
		row.move = mini(moves & 127, PlayerState.Move.SEAT)
		row.wounded = moves & 128 == 128
		row.prone_amount = b.get_u8() / 255.0
		row.mount = b.get_u8() / 255.0
		row.lie_yaw = b.get_half()
		row.lie_rise = b.get_half()
		var sits := b.get_u8()
		row.car = sits >> 2
		row.seat = mini(sits & 3, Car.SEATS.size() - 1)
		out.soldiers.append(row)
	var points := b.get_u8()
	if b.get_available_bytes() < points * 3 + 8:
		return {}
	out.points = []
	for i in points:
		var bits := b.get_u8()
		out.points.append({"team": mini((bits & 3) - 1, 1), "here": [bits >> 2 & 1, bits >> 3 & 1], "hold": clampf(b.get_half(), -1, 1)})
	out.done = b.get_u32()
	out.me = _read(b)
	return out


enum Kind { NONE, NO, YES, NAUGHT, SMALL, WHOLE, ZERO, ONE, FLOAT, DOUBLE, NOWHERE, VECTOR, LIST, OTHER }
const DEEP := 4  ## lists within lists that are read


## Any value, exactly, in fewer bytes than `put_var` takes: that pads each to four and spends four more on its kind,
## and most of what a soldier's own state holds is false, 0 or a small number.
static func _write(b: StreamPeerBuffer, v: Variant) -> void:
	match typeof(v):
		TYPE_NIL:
			b.put_u8(Kind.NONE)
		TYPE_BOOL:
			b.put_u8(Kind.YES if v else Kind.NO)
		TYPE_INT:
			if v == 0:
				b.put_u8(Kind.NAUGHT)
			elif v > 0 and v < 256:
				b.put_u8(Kind.SMALL)
				b.put_u8(v)
			else:
				b.put_u8(Kind.WHOLE)
				b.put_64(v)
		TYPE_FLOAT:
			if v == 0.0:
				b.put_u8(Kind.ZERO)
			elif v == 1.0:
				b.put_u8(Kind.ONE)
			elif PackedFloat32Array([v])[0] == v:
				b.put_u8(Kind.FLOAT)
				b.put_float(v)
			else:
				b.put_u8(Kind.DOUBLE)
				b.put_double(v)
		TYPE_VECTOR3:
			if v == Vector3.ZERO:
				b.put_u8(Kind.NOWHERE)
			else:
				b.put_u8(Kind.VECTOR)
				b.put_float(v.x)
				b.put_float(v.y)
				b.put_float(v.z)
		TYPE_ARRAY when v.size() < 256:
			b.put_u8(Kind.LIST)
			b.put_u8(v.size())
			for one: Variant in v:
				_write(b, one)
		_:
			b.put_u8(Kind.OTHER)
			b.put_var(v)


## What `_write` wrote, or null where the packet ends too soon or holds something else.
static func _read(b: StreamPeerBuffer, depth := 0) -> Variant:
	if b.get_available_bytes() < 1:
		return null
	var kind := b.get_u8()
	if b.get_available_bytes() < {Kind.SMALL: 1, Kind.WHOLE: 8, Kind.FLOAT: 4, Kind.DOUBLE: 8, Kind.VECTOR: 12, Kind.LIST: 1, Kind.OTHER: 8}.get(kind, 0):
		return null
	match kind:
		Kind.NO: return false
		Kind.YES: return true
		Kind.NAUGHT: return 0
		Kind.SMALL: return b.get_u8()
		Kind.WHOLE: return b.get_64()
		Kind.ZERO: return 0.0
		Kind.ONE: return 1.0
		Kind.FLOAT: return b.get_float()
		Kind.DOUBLE: return b.get_double()
		Kind.NOWHERE: return Vector3.ZERO
		Kind.VECTOR: return Vector3(b.get_float(), b.get_float(), b.get_float())
		Kind.LIST:
			if depth >= DEEP:
				return null
			var out := []
			for i in b.get_u8():
				if b.get_available_bytes() < 1:
					return null
				out.append(_read(b, depth + 1))
			return out
		Kind.OTHER: return b.get_var()
	return null
