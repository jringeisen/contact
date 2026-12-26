class_name Armory
extends RefCounted
## The weapon table: which guns are for sale, what fits them and what it costs.
## A build is {"attachments": {slot: id}, "marks": {"1": "1a"}}.

const PATH := "res://data/weapons.json"

static var _table := {}


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _table


static func weapon(id: String) -> Dictionary:
	return _find(table().weapons, id)


static func attachment(id: String) -> Dictionary:
	return _find(table().attachments, id)


static func mark(id: String) -> Dictionary:
	return _find(table().marks, id)


static func _find(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.id == id:
			return row
	return {}


## Guns that can be bought, cheapest first: "primary", "secondary" or both.
static func for_sale(slot := "") -> Array:
	var ids: Array = table().shop.prices.keys().filter(func(id: String) -> bool: return slot == "" or weapon(id).slot == slot)
	ids.sort_custom(func(a: String, b: String) -> bool: return price(a) < price(b))
	return ids


static func sidearm(id: String) -> bool:
	return weapon(id).slot == "secondary"


## Carried in the pistol's place, but fires rockets.
static func launcher(id: String) -> bool:
	return weapon(id).has("rocket")


## Numbers for "frag" and "melee".
static func equipment(id: String) -> Dictionary:
	return table().equipment[id]


static func price(id: String) -> int:
	return int(table().shop.prices[id])


static func fitting(id: String, slot: String) -> Array:
	return table().attachments.filter(func(a: Dictionary) -> bool: return a.slot == slot and id in a.guns)


## The places on a gun that take a part. All of them can be filled at once.
static func slots(id: String) -> Array:
	return table().rules.slots.filter(func(slot: String) -> bool: return not fitting(id, slot).is_empty())


static func level_for(xp: int) -> int:
	var level := 0
	for need: float in table().weapon_xp.total_xp_to_reach_level:
		if xp >= need:
			level += 1
	return level


static func max_level() -> int:
	return table().weapon_xp.total_xp_to_reach_level.size()


## Total XP at which a level starts.
static func xp_at(level: int) -> int:
	return int(table().weapon_xp.total_xp_to_reach_level[clampi(level, 1, max_level()) - 1])


## Names of what a gun gains on reaching a level.
static func unlocks(id: String, level: int) -> Array:
	var out := []
	for a: Dictionary in table().attachments:
		if id in a.guns and int(a.unlock_level) == level:
			out.append(a.name)
	for m: Dictionary in table().marks:
		if int(m.level) == level:
			out.append(m.name)
	return out


## A build with everything left out that the table does not allow on this gun.
## For guns described by another computer, so nothing about `build` is trusted.
static func allowed(id: String, build: Variant) -> Dictionary:
	var out := {"attachments": {}, "marks": {}}
	if not build is Dictionary:
		return out
	var fitted: Variant = build.get("attachments")
	if fitted is Dictionary:
		for a: Variant in fitted.values():
			var row := attachment(a) if a is String else {}
			if row and id in row.guns:
				out.attachments[row.slot] = a
	var chosen: Variant = build.get("marks")
	if chosen is Dictionary:
		for m: Variant in chosen.values():
			var row := mark(m) if m is String else {}
			if row:
				out.marks[str(int(row.mark))] = m
	if Shop.finish(build.get("finish")):
		out.finish = build.finish
	var stars: Variant = build.get("stars")
	if stars is int and stars > 0:
		out.stars = mini(stars, Shop.MOST_STARS)
	return out


## A rifle, a pistol and a kit (see Shop) from another computer, made safe: [[id, build], [id, build], kit].
static func allowed_loadout(guns: Variant) -> Array:
	var out := [["m4", allowed("m4", null)], ["glock", allowed("glock", null)], Shop.allowed_kit(null)]
	if not guns is Array or guns.size() != 3:
		return out
	for i in 2:
		var g: Variant = guns[i]
		if g is Array and g.size() == 2 and g[0] is String and g[0] in for_sale("secondary" if i else "primary"):
			out[i] = [g[0], allowed(g[0], g[1])]
	out[2] = Shop.allowed_kit(guns[2])
	return out


## Summed percentage changes from everything fitted.
static func modifiers(build: Dictionary) -> Dictionary:
	var sum := {}
	var rows := []
	for id: String in build.get("attachments", {}).values():
		rows.append(attachment(id))
	for id: String in build.get("marks", {}).values():
		rows.append(mark(id))
	for row: Dictionary in rows:
		for key: String in row.mods:
			sum[key] = sum.get(key, 0.0) + row.mods[key]
	return sum


## Multiplier for one stat, inside the limits the design sets.
static func scale(sum: Dictionary, key: String) -> float:
	var rules: Dictionary = table().rules
	var top: float = rules.mag_max_pct if key == "mag" else rules.modifier_max_pct
	return 1.0 + clampf(sum.get(key, 0.0), rules.modifier_min_pct, top) / 100.0
