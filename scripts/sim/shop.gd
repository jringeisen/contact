class_name Shop
extends RefCounted
## What money buys besides guns: smoke and flash grenades, gun finishes, more saved setups
## for a gun, and soldier gear. The numbers are in data/supplies.json.
## A kit is {"throw": "frag", "gear": {kind: id}, "card": see Ranks}, and goes with the guns.

const PATH := "res://data/supplies.json"
const MOST_STARS := 999  ## that a gun can show; no more than `most_stars` can be had now

static var _table := {}


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _table


static func finish(id: Variant) -> Dictionary:
	return _find("finishes", id)


static func gear(id: Variant) -> Dictionary:
	return _find("gear", id)


static func _find(group: String, id: Variant) -> Dictionary:
	if id is String:
		for row: Dictionary in table()[group]:
			if row.id == id:
				return row
	return {}


static func gear_of(kind: String) -> Array:
	return table().gear.filter(func(g: Dictionary) -> bool: return g.kind == kind)


## What one more setup costs for a gun that has this many, or -1 if it has all.
static func setup_price(have: int) -> int:
	return int(table().setups[have - 1]) if have <= table().setups.size() else -1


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
	var out := {"throw": "frag", "gear": {}}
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
	if kit.get("card") is Dictionary:
		out["card"] = Ranks.allowed_card(kit.card)
	return out
