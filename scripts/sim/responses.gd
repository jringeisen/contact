class_name Responses
extends RefCounted
## Turns what the enemy does differently in an operation (see Operation) into the guns of its bots and
## into orders for them (see BotBrain.orders). Never into better aim, health or damage.


## Changes the rows of the enemy's soldiers in a round's roster. Each change takes its own ones; the rest stay as they are.
static func arm(squad: Array, ids: Array) -> void:
	var free := squad.duplicate()
	for id: String in ids:
		var r := Operation.row("responses", id)
		for i in mini(int(r.count), free.size()):
			var one: Dictionary = free.pop_front()
			one.guns[0] = [r.guns[i % r.guns.size()], {}]
			one.orders = {}
			for order: String in ["flank", "closes_to", "perched"]:
				if r.has(order):
					one.orders[order] = r[order]
