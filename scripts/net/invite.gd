class_name Invite
extends RefCounted
## Turns a computer's address into a short code to read out to a friend, and back.
## 32 bits of address, 3 of port and 15 of key, as ten letters and digits.
## The key stops strangers who stumble on the port from joining.

const PORT := 24650  ## a host takes the first free one of PORTS from here
const PORTS := 8
const LETTERS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"  # no I, L, O or U, which are easily misread


static func encode(address: String, port: int, key: int) -> String:
	var bits := 0
	for part in address.split("."):
		bits = bits << 8 | int(part)
	bits = (bits << 3 | (port - PORT)) << 15 | (key & 0x7fff)
	var out := ""
	for i in 10:
		out = LETTERS[bits >> (5 * i) & 31] + out
	return out.left(5) + "-" + out.right(5)


## {address, port, key}, or empty if it is not a code.
static func decode(code: String) -> Dictionary:
	var clean := code.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if clean.length() != 10:
		return {}
	var bits := 0
	for c in clean:
		var v := LETTERS.find(c)
		if v < 0:
			return {}
		bits = bits << 5 | v
	var ip := bits >> 18
	return {"address": "%d.%d.%d.%d" % [ip >> 24 & 255, ip >> 16 & 255, ip >> 8 & 255, ip & 255],
			"port": PORT + (bits >> 15 & 7), "key": bits & 0x7fff}


## This computer's address on the home network, Wi-Fi or cable first; "" if there is none.
static func home_address() -> String:
	var best := ""
	var best_score := 0
	for card: Dictionary in IP.get_local_interfaces():
		for a: String in card.addresses:
			var score := 0
			if a.begins_with("192.168."):
				score = 3
			elif a.begins_with("10.") or is_private(a):
				score = 2
			if score and str(card.name).begins_with("en"):
				score += 3
			if score > best_score:
				best = a
				best_score = score
	return best


## Addresses that cannot be reached from elsewhere on the internet.
static func is_private(a: String) -> bool:
	var p := a.split(".")
	if p.size() != 4:
		return true
	var x := int(p[0])
	var y := int(p[1])
	return x in [0, 10, 127] or x >= 224 or (x == 192 and y == 168) or (x == 172 and y >= 16 and y < 32) or (x == 169 and y == 254) or (x == 100 and y >= 64 and y < 128)
