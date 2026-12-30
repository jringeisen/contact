class_name Responses
extends RefCounted
## Turns what the enemy does differently in an operation (see Operation) into the guns of its bots and
## into orders for them (see BotBrain.orders). Never into better aim or damage; heavies wear plates, which they leave behind.


## Changes the rows of the enemy's soldiers in a round's roster. Each change takes its own ones; the rest stay as they are.
static func arm(squad: Array, ids: Array) -> void:
	var free := squad.duplicate()
	var many := ids.map(func(id: String) -> int: return int(Operation.row("responses", id).count))
	while many and many.reduce(func(a: int, b: int) -> int: return a + b) > squad.size():
		many[many.find(many.max())] -= 1  # so that each of them is seen
	for n in ids.size():
		var r := Operation.row("responses", ids[n])
		for i: int in many[n]:
			var one: Dictionary = free.pop_front()
			if r.has("guns"):
				one.guns[0] = [r.guns[i % r.guns.size()], {}]
			if r.has("launcher"):
				one.guns[1] = [r.launcher, {}]
			if r.has("plates"):
				one.guns.append({"throw": "frag", "gear": {}, "fitted": int(r.plates)})
			if r.has("throws"):
				one.guns.append({"throw": r.throws, "gear": {}})
			one.orders = {}
			for order: String in ["flank", "closes_to", "perched", "suppress", "downs_air", "smokes"]:
				if r.has(order):
					one.orders[order] = r[order]
