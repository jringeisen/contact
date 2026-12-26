extends Node
## What the player has earned: money, rifles, rifle XP and how each rifle is set up, and what
## else they have bought (see Shop).

signal changed

const START_GUN := "m4"
const START_SIDEARM := "glock"

var path := "user://profile.json"  ## tests point this somewhere else
var money := 0
var owned: Array = []
var equipped := START_GUN
var sidearm := START_SIDEARM  ## the pistol or launcher carried
var xp := {}  ## gun id -> total XP
var builds := {}  ## gun id -> {"attachments": {slot: id}, "marks": {"1": id}}, and "finish": id and "stars": number if it has any
var painted := {}  ## gun id -> finishes bought for it
var gear: Array = []  ## bought
var worn := {}  ## kind of gear -> id
var throws := "frag"  ## what takes the place of one frag grenade
var boosts: Array = []  ## paid for, waiting for the next round


func _ready() -> void:
	load_from_disk()


func reset() -> void:
	var start: Dictionary = Armory.table().shop.start
	money = 0
	owned = start.owned.duplicate()
	equipped = START_GUN
	sidearm = START_SIDEARM
	xp = start.xp.duplicate()
	builds = {}
	painted = {}
	gear = []
	worn = {}
	throws = "frag"
	boosts = []
	for id: String in start.attachments:
		builds[id] = {"attachments": start.attachments[id].duplicate(), "marks": {}}


func load_from_disk() -> void:
	reset()
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		DirAccess.rename_absolute(path, path + ".unreadable")  # keep it, but let the player carry on
		return
	var d: Dictionary = json.data
	_rename(d, Armory.table().shop.renamed)
	money = int(d.get("money", 0))
	xp.merge(d.get("xp", {}), true)
	var sold := Armory.for_sale()
	for id: String in d.get("owned", []):
		if id in sold and id not in owned:
			owned.append(id)
	for key: String in ["equipped", "sidearm"]:
		if d.get(key, "") in owned:
			_equip(d[key])
	# Refit through the same checks as the menu, so a changed table cannot break a save.
	for id: String in d.get("builds", {}):
		if id not in owned:
			continue
		builds[id] = {"attachments": {}, "marks": {}}
		for a: String in d.builds[id].get("attachments", {}).values():
			_fit(id, a)
		for m: String in d.builds[id].get("marks", {}).values():
			_pick(id, m)
		var stars := int(d.builds[id].get("stars", 0))
		if stars > 0:
			builds[id].stars = stars
	for id: String in d.get("painted", {}):
		painted[id] = d.painted[id].filter(func(f: String) -> bool: return not Shop.finish(f).is_empty())
		if id in owned and d.get("builds", {}).get(id, {}).get("finish", "") in painted[id]:
			build(id).finish = d.builds[id].finish
	gear = d.get("gear", []).filter(func(g: String) -> bool: return not Shop.gear(g).is_empty())
	for g: String in d.get("worn", {}).values():
		if g in gear:
			worn[Shop.gear(g).kind] = g
	if Shop.grenade(d.get("throws", "")):
		throws = d.throws
	boosts = d.get("boosts", []).filter(func(b: String) -> bool: return not Shop.boost(b).is_empty())


## Progress from before the guns had real names carries over to the gun that took each one's place.
func _rename(d: Dictionary, names: Dictionary) -> void:
	d["owned"] = d.get("owned", []).map(func(id: String) -> String: return names.get(id, id))
	for key: String in ["equipped", "sidearm"]:
		d[key] = names.get(d.get(key, ""), d.get(key, ""))
	for key: String in ["xp", "builds"]:
		var rows: Dictionary = d.get(key, {})
		for old: String in names:
			if rows.has(old):
				rows[names[old]] = rows[old]
				rows.erase(old)


func save() -> void:
	# Write beside the old file and swap, so a crash cannot lose the player's progress.
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_error("Cannot save progress: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({"money": money, "owned": owned, "equipped": equipped, "sidearm": sidearm, "xp": xp, "builds": builds,
			"painted": painted, "gear": gear, "worn": worn, "throws": throws, "boosts": boosts}, " "))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)
	changed.emit()


func owns(id: String) -> bool:
	return id in owned


func level(id: String) -> int:
	return Armory.level_for(int(xp.get(id, 0)))


func build(id: String) -> Dictionary:
	if not builds.has(id):
		builds[id] = {"attachments": {}, "marks": {}}
	return builds[id]


func stats(id := equipped) -> WeaponStats:
	return WeaponStats.from_table(id, build(id))


## The guns carried, as another computer needs them.
func loadout() -> Array:
	return [[equipped, build(equipped).duplicate(true)], [sidearm, build(sidearm).duplicate(true)], kit()]


## What goes with the guns, see Shop. Without the money for a smoke or flash grenade it is a frag.
func kit() -> Dictionary:
	return {"throw": throws if money >= Shop.throw_price(throws) else "frag", "gear": worn.duplicate(), "boosts": boosts.duplicate()}


func _pay(price: int) -> bool:
	if money < price:
		return false
	money -= price
	return true


## Buys a finish for one gun and puts it on.
func buy_finish(id: String, finish: String) -> bool:
	var row := Shop.finish(finish)
	if row.is_empty() or not owns(id) or finish in painted.get(id, []) or not _pay(int(row.price)):
		return false
	painted.get_or_add(id, []).append(finish)
	return paint(id, finish)


## Puts on a finish that has been bought, or takes it off with "".
func paint(id: String, finish: String) -> bool:
	if finish == "":
		build(id).erase("finish")
	elif finish in painted.get(id, []):
		build(id).finish = finish
	else:
		return false
	save()
	return true


func stars(id: String) -> int:
	return int(build(id).get("stars", 0))


func can_start_over(id: String) -> bool:
	return owns(id) and level(id) >= Armory.max_level() and stars(id) < Shop.MOST_STARS and money >= Shop.star_price(stars(id))


## Takes a gun of the highest level back to level 1, with nothing fitted, for a star.
func start_over(id: String) -> bool:
	if not can_start_over(id) or not _pay(Shop.star_price(stars(id))):
		return false
	var b := build(id)
	b.stars = stars(id) + 1
	b.attachments = {}
	b.marks = {}
	xp[id] = 0
	save()
	return true


## Buys a piece of gear and puts it on.
func buy_gear(id: String) -> bool:
	var row := Shop.gear(id)
	if row.is_empty() or id in gear or not _pay(int(row.price)):
		return false
	gear.append(id)
	return wear(row.kind, id)


## Puts on gear that has been bought, or takes that kind off with "".
func wear(kind: String, id: String) -> bool:
	if id == "":
		worn.erase(kind)
	elif id in gear and Shop.gear(id).kind == kind:
		worn[kind] = id
	else:
		return false
	save()
	return true


## Chooses what takes the place of one frag grenade. It is paid for as it is thrown.
func choose_throw(kind: String) -> void:
	throws = kind if Shop.grenade(kind) else "frag"
	save()


func pay_throw(kind: String) -> int:
	var price := mini(money, Shop.throw_price(kind))
	money -= price
	save()
	return price


func buy_boost(id: String) -> bool:
	var row := Shop.boost(id)
	if row.is_empty() or id in boosts or not _pay(int(row.price)):
		return false
	boosts.append(id)
	save()
	return true


## A round has begun with these.
func use_boosts(used: Array) -> void:
	if used:
		boosts = boosts.filter(func(b: String) -> bool: return b not in used)
		save()


func buy(id: String) -> bool:
	if owns(id) or money < Armory.price(id):
		return false
	money -= Armory.price(id)
	owned.append(id)
	_equip(id)
	save()
	return true


func equip(id: String) -> bool:
	if not owns(id):
		return false
	_equip(id)
	save()
	return true


func _equip(id: String) -> void:
	if Armory.sidearm(id):
		sidearm = id
	else:
		equipped = id


## The gun carried in the same place as this one.
func carried(id: String) -> String:
	return sidearm if Armory.sidearm(id) else equipped


## Fits an attachment, replacing whatever was in that slot.
func fit(id: String, attachment: String) -> bool:
	if not _fit(id, attachment):
		return false
	save()
	return true


func _fit(id: String, attachment: String) -> bool:
	var a := Armory.attachment(attachment)
	if a.is_empty() or not owns(id) or id not in a.guns or level(id) < int(a.unlock_level):
		return false
	var fitted: Dictionary = build(id).attachments
	if not fitted.has(a.slot) and fitted.size() >= Armory.max_attachments(id):
		return false
	fitted[a.slot] = attachment
	return true


func unfit(id: String, slot: String) -> void:
	build(id).attachments.erase(slot)
	save()


## Chooses one of the two upgrades at a mark, or clears it with "".
func choose_mark(id: String, mark: int, choice: String) -> bool:
	if choice == "":
		build(id).marks.erase(str(mark))
	elif not _pick(id, choice):
		return false
	save()
	return true


func _pick(id: String, choice: String) -> bool:
	var m := Armory.mark(choice)
	if m.is_empty() or not owns(id) or level(id) < int(m.level):
		return false
	build(id).marks[str(int(m.mark))] = choice
	return true


## Adds money and rifle XP. Returns the rifle levels gained, usually none.
func earn(id: String, cash: int, gained_xp: int) -> Array:
	var before := level(id)
	money += cash
	xp[id] = int(xp.get(id, 0)) + gained_xp
	save()
	return range(before + 1, level(id) + 1)
