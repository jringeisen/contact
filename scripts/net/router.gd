class_name Router
extends Node
## Asks the home router (by UPnP) to let friends on other networks reach this game,
## and takes that back afterwards. Routers answer slowly, so it works on a thread.

signal done(address: String, problem: String)  ## address is "" if it did not work

const LEASE := 4 * 3600  ## seconds after which the router forgets it by itself

var _thread: Thread
var _upnp: UPNP
var _port := 0


func open(port: int) -> void:
	if _thread:
		return
	_port = port
	_thread = Thread.new()
	_thread.start(_ask.bind(port))


func _ask(port: int) -> void:
	var u := UPNP.new()
	var address := ""
	var problem := ""
	u.discover(2500, 2, "InternetGatewayDevice")
	var gate := u.get_gateway()
	if gate == null or not gate.is_valid_gateway():
		problem = "Your router did not answer. Its UPnP setting may be off."
	else:
		address = u.query_external_address()
		if address == "" or Invite.is_private(address):
			address = ""
			problem = "Your internet provider shares one address between homes, so friends cannot reach this computer directly."
		else:
			var said := u.add_port_mapping(port, port, "Contact game", "UDP", LEASE)
			if said != UPNP.UPNP_RESULT_SUCCESS:
				said = u.add_port_mapping(port, port, "Contact game", "UDP", 0)  # some allow only lasting ones
			if said != UPNP.UPNP_RESULT_SUCCESS:
				address = ""
				problem = "Your router refused to let friends in (code %d)." % said
			else:
				_upnp = u
	_finish.call_deferred(address, problem)


func _finish(address: String, problem: String) -> void:
	_thread.wait_to_finish()
	_thread = null
	done.emit(address, problem)


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	if _upnp:
		_upnp.delete_port_mapping(_port, "UDP")
		_upnp = null
