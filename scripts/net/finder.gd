class_name Finder
extends Node
## Finds games on the same network. The one looking calls out to everyone, and
## hosts answer.

signal changed

const PORT := 24660
const ASK := "contact?"
const ANSWER := "contact!"
const FORGET := 4.0  ## seconds without an answer

var games := {}  ## "address:port" -> {name, address, port, key, version, age}

var _socket := PacketPeerUDP.new()
var _hosting := {}
var _wait := 0.0


## Answers anyone who calls out, from now on.
func answer(host_name: String, port: int, key: int) -> void:
	_hosting = {"name": host_name, "port": port, "key": key, "version": Session.version()}
	_socket.close()
	_socket.bind(PORT)
	_socket.set_broadcast_enabled(true)
	# macOS asks its permission question at the first message out, so send one now.
	_call_out()


func look() -> void:
	_hosting = {}
	_socket.close()
	_socket.bind(0)
	_socket.set_broadcast_enabled(true)
	_call_out()


func _call_out() -> void:
	_wait = 1.0
	var to := ["255.255.255.255"]
	var home := Invite.home_address()
	if home:
		to.append(home.get_basename() + ".255")
	for a: String in to:
		_socket.set_dest_address(a, PORT)
		_socket.put_packet(ASK.to_utf8_buffer())


func _process(delta: float) -> void:
	if not _socket.is_bound():
		return
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		var from := _socket.get_packet_ip()
		if packet.size() > 400:
			continue
		var text := packet.get_string_from_utf8()
		if _hosting:
			if text == ASK:
				_socket.set_dest_address(from, _socket.get_packet_port())
				_socket.put_packet((ANSWER + JSON.stringify(_hosting)).to_utf8_buffer())
		elif text.begins_with(ANSWER):
			_heard(from, text.trim_prefix(ANSWER))
	if _hosting:
		return
	_wait -= delta
	if _wait <= 0.0:
		_call_out()
	for id: String in games.keys():
		games[id].age += delta
		if games[id].age > FORGET:
			games.erase(id)
			changed.emit()


func _heard(from: String, text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var d: Dictionary = json.data
	if not (d.get("name") is String and d.get("port") is float and d.get("key") is float and d.get("version") is String):
		return
	var id := "%s:%d" % [from, d.port]
	var is_new := not games.has(id)
	games[id] = {"name": Session.clean_name(d.name), "address": from, "port": int(d.port), "key": int(d.key), "version": d.version.left(16), "age": 0.0}
	if is_new:
		changed.emit()
