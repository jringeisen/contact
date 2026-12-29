class_name Responses
extends RefCounted
## Turns what the enemy does differently in an operation (see Operation) into the guns of its bots and
## into orders for them (see BotBrain.orders). Never into better aim, health or damage.


## Changes the rows of the enemy's soldiers in a round's roster. Those with a job of their own come first.
static func arm(squad: Array, ids: Array) -> void:
	var free := squad.duplicate()
	var rows := ids.map(func(id: String) -> Dictionary: return Operation.row("responses", id))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.has("count") and not b.has("count"))
	for r: Dictionary in rows:
		for i in mini(int(r.get("count", free.size())), free.size()):
			var one: Dictionary = free.pop_front()
			one.guns[0] = [r.guns[i % r.guns.size()], {}]
			one.orders = {}
			for order: String in ["flank", "closes_to", "perched"]:
				if r.has(order):
					one.orders[order] = r[order]
