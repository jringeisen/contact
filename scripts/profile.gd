extends Node
## What the player has earned: money, rifles, rifle XP and how each rifle is set up.

signal changed

const START_GUN := "m4"
const START_SIDEARM := "glock"

var path := "user://profile.json"  ## tests point this somewhere else
var money := 0
var owned: Array = []
var equipped := START_GUN
var sidearm := START_SIDEARM  ## the pistol or launcher carried
var xp := {}  ## gun id -> total XP
var builds := {}  ## gun id -> {"attachments": {slot: id}, "marks": {"1": id}}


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
	f.store_string(JSON.stringify({"money": money, "owned": owned, "equipped": equipped, "sidearm": sidearm, "xp": xp, "builds": builds}, " "))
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
	return [[equipped, build(equipped)], [sidearm, build(sidearm)]]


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
