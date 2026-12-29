class_name Shop
extends RefCounted
## What money buys besides guns: smoke and flash grenades, gun finishes, starting a gun over
## for a star, soldier gear, and boosts for one round. The numbers are in data/supplies.json.
## A kit is {"throw": "frag", "gear": {kind: id}, "boosts": [id], "card": see Ranks}, and goes with the guns.

const PATH := "res://data/supplies.json"
const MOST_STARS := 999

static var _table := {}


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _table


static func finish(id: Variant) -> Dictionary:
	return _find("finishes", id)


static func gear(id: Variant) -> Dictionary:
	return _find("gear", id)


static func boost(id: Variant) -> Dictionary:
	return _find("boosts", id)


static func _find(group: String, id: Variant) -> Dictionary:
	if id is String:
		for row: Dictionary in table()[group]:
			if row.id == id:
				return row
	return {}


static func gear_of(kind: String) -> Array:
	return table().gear.filter(func(g: Dictionary) -> bool: return g.kind == kind)


## What starting a gun over costs someone who has this many stars on it.
static func star_price(stars: int) -> int:
	return int(table().prestige.price) + int(table().prestige.more_each_time) * stars


## The rule of a "smoke" or "flash" grenade; empty for a frag.
static func grenade(kind: String) -> Dictionary:
	return table().grenades.get(kind, {})


static func throw_price(kind: String) -> int:
	return int(grenade(kind).get("price", 0))


static func fuse(kind: String) -> float:
	if kind == "decoy":
		return Operation.row("specialties", kind).fuse_s
	return grenade(kind).fuse_s if grenade(kind) else Armory.equipment("frag").fuse_s


## A kit from another computer with everything left out that does not exist.
static func allowed_kit(kit: Variant) -> Dictionary:
	var out := {"throw": "frag", "gear": {}, "boosts": []}
	if not kit is Dictionary:
		return out
	var throws: Variant = kit.get("throw")
	if throws is String and grenade(throws):
		out["throw"] = throws
	var worn: Variant = kit.get("gear")
	if worn is Dictionary:
		for id: Variant in worn.values():
			if gear(id):
				out.gear[gear(id).kind] = id
	var boosts: Variant = kit.get("boosts")
	if boosts is Array:
		for id: Variant in boosts:
			if boost(id) and id not in out.boosts:
				out.boosts.append(id)
	if kit.get("card") is Dictionary:
		out["card"] = Ranks.allowed_card(kit.card)
	return out


## The sum of one number over the boosts in a kit.
static func boosted(kit: Dictionary, key: String) -> int:
	var sum := 0
	for id: String in kit.get("boosts", []):
		sum += int(boost(id).get(key, 0))
	return sum
