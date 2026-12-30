extends Node
## What the player has earned: money, rifles, rifle XP and how each rifle is set up, and what
## else they have bought (see Shop). Also their rank and badges (see Ranks).

signal changed

const FORMAT := 4  ## of the saved file; 1 had no operations, 2 no specialties, 3 no setups
const SETTLED_KEPT := 60
const START_GUN := "m4"
const START_SIDEARM := "glock"

var path := "user://profile.json"  ## tests point this somewhere else
var money := 0
var owned: Array = []
var equipped := START_GUN
var sidearm := START_SIDEARM  ## the pistol or launcher carried
var xp := {}  ## gun id -> total XP
var builds := {}  ## gun id -> {"attachments": {slot: id}, "marks": {"1": id}}, and "finish": id and "stars": number if it has any
var setups := {}  ## gun id -> {"at": the one in `builds` now, "bought": how many, "kept": [{"attachments", "marks"}]}; none for a gun with one
var painted := {}  ## gun id -> finishes bought for it
var gear: Array = []  ## bought
var worn := {}  ## kind of gear -> id
var throws := "frag"  ## what takes the place of one frag grenade
var rank_xp := 0  ## towards the player's own rank, not a gun's
var feats := {}  ## badge id -> how often, or the most at once
var shown: Array = []  ## badges others see, by id
var commendations := 0
var specialties: Array = []  ## owned, by id
var second_rifle := ""  ## for the specialty of that kind; see rifle_two
var design := {}  ## the operation the player made last, see Operation.allowed_design
var specialty := ""  ## taken along on the next operation, or none
var seasoned := false  ## has played an operation to its end, which brings the first specialty for free
var offers: Array = []  ## operations to choose from, by id
var operation: Operation  ## under way, or null
var joined: Operation  ## the player's part in a friend's, or null
var settled: Array = []  ## keys of what has been paid out, so that nothing is paid twice


func _ready() -> void:
	# A test build works on a copy, as an older version drops what it does not know when it saves.
	if "test" in str(ProjectSettings.get_setting("application/config/version", "")):
		var real := path
		path = "user://profile-test.json"
		if FileAccess.file_exists(real) and not FileAccess.file_exists(path):
			DirAccess.copy_absolute(real, path)
	load_from_disk()


func reset() -> void:
	var start: Dictionary = Armory.table().shop.start
	money = 0
	owned = start.owned.duplicate()
	equipped = START_GUN
	sidearm = START_SIDEARM
	xp = start.xp.duplicate()
	builds = {}
	setups = {}
	painted = {}
	gear = []
	worn = {}
	throws = "frag"
	rank_xp = 0
	feats = {}
	shown = []
	commendations = 0
	specialties = []
	specialty = ""
	second_rifle = ""
	design = {}
	seasoned = false
	offers = Operation.offers([])
	operation = null
	joined = null
	settled = []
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
	_load_setups(d.get("setups"))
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
	if d.get("boosts") is Array:  # paid for and never used, before they left the shop
		for b: Variant in d.boosts:
			money += int(Shop.table().refunds.get(b, 0))
	rank_xp = maxi(0, int(d.get("rank_xp", 0)))
	for id: String in d.get("feats", {}):
		if Ranks.badge(id):
			feats[id] = int(d.feats[id])
	for id: String in d.get("shown", []):
		if badge_tier(id) and id not in shown and shown.size() < int(Ranks.table().most_shown):
			shown.append(id)
	commendations = maxi(0, int(d.get("commendations", 0)))
	if d.get("offers") is Array:
		offers = Operation.offers(d.offers)
	operation = Operation.from(d.get("operation"))
	joined = Operation.from(d.get("joined"))
	if d.get("settled") is Array:
		settled = d.settled.filter(func(key: Variant) -> bool: return key is String)
	if d.get("specialties") is Array:
		for id: Variant in d.specialties:
			if Operation.row("specialties", id) and id not in specialties:
				specialties.append(id)
	if d.get("specialty") is String and d.specialty in specialties:
		specialty = d.specialty
	if d.get("second_rifle") is String:
		second_rifle = d.second_rifle
	design = Operation.allowed_design(d.get("design"))
	seasoned = d.get("seasoned") == true or int(d.get("format", 1)) == 2 and not settled.is_empty()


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
	f.store_string(JSON.stringify({"format": FORMAT, "money": money, "owned": owned, "equipped": equipped, "sidearm": sidearm, "xp": xp, "builds": builds,
			"setups": setups, "painted": painted, "gear": gear, "worn": worn, "throws": throws,
			"rank_xp": rank_xp, "feats": feats, "shown": shown,
			"commendations": commendations, "specialties": specialties, "specialty": specialty, "second_rifle": second_rifle, "design": design, "seasoned": seasoned, "offers": offers, "operation": operation.save() if operation else {}, "joined": joined.save() if joined else {}, "settled": settled}, " "))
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
	return {"throw": throws if money >= Shop.throw_price(throws) else "frag", "gear": worn.duplicate(), "card": card()}


func rank() -> int:
	return Ranks.step_for(rank_xp)


func badge_tier(id: String) -> int:
	return Ranks.tier(id, int(feats.get(id, 0))) if Ranks.badge(id) else 0


## What others see of the player, see Ranks.
func card() -> Dictionary:
	return {"rank": rank(), "badges": shown.map(func(id: String) -> Array: return [id, badge_tier(id)])}


## Adds XP towards the rank, and to the counts of badges. Returns the badges won, as [id, tier].
func serve(xp_gained: int, did: Dictionary) -> Array:
	rank_xp += xp_gained
	var won := []
	for id: String in did:
		var was := badge_tier(id)
		var n := int(feats.get(id, 0))
		feats[id] = maxi(n, did[id]) if Ranks.badge(id).get("best", false) else n + int(did[id])
		if badge_tier(id) > was:
			won.append([id, badge_tier(id)])
			if was == 0 and shown.size() < int(Ranks.table().most_shown):
				shown.append(id)  # until they choose for themselves
	save()
	return won


## Shows a badge to others, or stops showing it. One too many takes the place of the first.
func toggle_shown(id: String) -> void:
	if id in shown:
		shown.erase(id)
	elif badge_tier(id):
		shown.append(id)
		if shown.size() > int(Ranks.table().most_shown):
			shown.pop_front()
	save()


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


## How many setups a gun has: one, and more by money or by its stars.
func setup_count(id: String) -> int:
	return mini(1 + int(setups.get(id, {}).get("bought", 0)) + stars(id), 1 + Shop.table().setups.size())


func setup_at(id: String) -> int:
	return int(setups.get(id, {}).get("at", 0))


func setup_price(id: String) -> int:
	return Shop.setup_price(setup_count(id))


## Opens one more setup for a gun and turns to it. It starts as a copy.
func buy_setup(id: String) -> bool:
	var price := setup_price(id)
	if price < 0 or not owns(id) or not _pay(price):
		return false
	var row := _setups_of(id)
	row.bought = int(row.bought) + 1
	return use_setup(id, setup_count(id) - 1)


## Puts one setup of a gun away and takes out another.
func use_setup(id: String, n: int) -> bool:
	if n < 0 or n >= setup_count(id):
		return false
	var row := _setups_of(id)
	var b := build(id)
	var now := {"attachments": b.attachments.duplicate(), "marks": b.marks.duplicate()}
	while row.kept.size() < setup_count(id):
		row.kept.append(now.duplicate(true))
	row.kept[int(row.at)] = now
	row.at = n
	b.attachments = row.kept[n].attachments.duplicate()
	b.marks = row.kept[n].marks.duplicate()
	save()
	return true


func _setups_of(id: String) -> Dictionary:
	return setups.get_or_add(id, {"at": 0, "bought": 0, "kept": []})


## After the builds, through the same checks.
func _load_setups(d: Variant) -> void:
	if not d is Dictionary:
		return
	for id: Variant in d:
		if id not in owned or not d[id] is Dictionary:
			continue
		var row := _setups_of(id)
		row.bought = clampi(int(d[id].get("bought", 0)), 0, Shop.table().setups.size())
		var out := build(id).duplicate(true)
		var rows: Variant = d[id].get("kept")
		for one: Variant in rows if rows is Array else []:
			if row.kept.size() >= setup_count(id) or not one is Dictionary:
				continue
			builds[id].attachments = {}
			builds[id].marks = {}
			for a: Variant in one.get("attachments", {}).values():
				_fit(id, a)
			for m: Variant in one.get("marks", {}).values():
				_pick(id, m)
			row.kept.append({"attachments": builds[id].attachments, "marks": builds[id].marks})
		builds[id] = out
		row.at = clampi(int(d[id].get("at", 0)), 0, setup_count(id) - 1)


func stars(id: String) -> int:
	return int(build(id).get("stars", 0))


func can_start_over(id: String) -> bool:
	return owns(id) and level(id) >= Armory.max_level() and stars(id) < int(Shop.table().most_stars)


## Takes a gun of the highest level back to level 1, with nothing fitted, for a star. That opens a setup.
func start_over(id: String) -> bool:
	if not can_start_over(id):
		return false
	if setups.has(id):
		setups[id].at = 0
		setups[id].kept = []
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
	build(id).attachments[a.slot] = attachment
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
	if id:  # no gun in hand, as after a landing in Closing Ground
		xp[id] = int(xp.get(id, 0)) + gained_xp
	save()
	return range(before + 1, level(id) + 1)


# --- Operations ---------------------------------------------------------------

## With the id Operation.OWN it is the one in `design`, which costs commendations. Null if there are too few.
func start_operation(id: String) -> Operation:
	if id == Operation.OWN:
		if design.is_empty() or commendations < int(Operation.table().own_price):
			return null
		commendations -= int(Operation.table().own_price)
	operation = Operation.begin(id, "%08x" % randi(), specialty, design)
	save()
	return operation


## Every payout of an operation goes through here. The same key only counts once.
func settle(key: String, cash: int, praise: int) -> bool:
	if key in settled:
		return false
	settled.append(key)
	settled = settled.slice(-SETTLED_KEPT)
	money += cash
	commendations += praise
	return true


## Saves how an operation stands, and pays once it has come to its end.
func keep_operation(o := operation) -> void:
	if o.stage == "report":
		var pay := o.payout()
		if settle(o.key, pay.money, pay.commendations):
			if o == operation and o.id != Operation.OWN:
				offers = Operation.offers(offers, o.id)
			seasoned = seasoned or o.played_out()
	save()


## Takes part in a friend's operation, as far as it has come; see Operation.follow. Null if it is over for this player.
func follow_operation(d: Dictionary) -> Operation:
	if d.is_empty():
		return null
	if joined == null or joined.key != d.key:
		if d.key in settled or d.stage == "report":
			return null
		joined = Operation.begin(d.id, d.key, specialty, Operation.allowed_design(d.get("design")))
	joined.follow(d)
	keep_operation(joined)
	return joined


## The friend who hosts is gone. What is held is paid at once, as going on is not in this player's hands.
func host_gone() -> int:
	if joined == null or joined.stage == "report":
		return 0
	var due := joined.held
	joined.held = 0
	if due and not settle("%s:%d" % [joined.key, joined.results.size()], 0, due):
		due = 0
	save()
	return due


## What the player brings to a round of an operation: {key, tools, specialties, rifle}. Without one, as before the first
## round of a friend's, it is only the specialty.
func brought(o := joined) -> Dictionary:
	var out := {"key": "", "tools": [], "specialties": [specialty] if specialty else [], "rifle": []}
	if o and o.stage != "report":
		out.merge({"key": o.key, "tools": o.tools.duplicate(), "specialties": o.along()}, true)
	if "two_rifles" in out.specialties and rifle_two():
		out.rifle = [rifle_two(), build(rifle_two()).duplicate(true)]
	return out


## The long gun carried beside the first one with that specialty, or "" while the player owns no other.
func rifle_two() -> String:
	var others := _other_rifles()
	return second_rifle if second_rifle in others else others[0] if others else ""


func _other_rifles() -> Array:
	return owned.filter(func(id: String) -> bool: return not Armory.sidearm(id) and id != equipped)


func next_rifle_two() -> void:
	var others := _other_rifles()
	if others:
		second_rifle = others[(others.find(rifle_two()) + 1) % others.size()]
		save()


## Pays commendations for a high place in Closing Ground. Returns how many.
func pay_place(round_key: String, place: int) -> int:
	var table: Array = Operation.table().places
	var due := int(table[place - 1]) if place >= 1 and place <= table.size() else 0
	if due == 0 or not settle("place:" + round_key, 0, due):
		return 0
	save()
	return due


## What a specialty costs now: the first one is free after a whole operation.
func specialty_price(id: String) -> int:
	return 0 if seasoned and specialties.is_empty() else int(Operation.row("specialties", id).price)


func can_get_specialty(id: String) -> bool:
	return Operation.row("specialties", id) and id not in specialties and commendations >= specialty_price(id)


## Buys a specialty and takes it along from the next operation on.
func get_specialty(id: String) -> bool:
	if not can_get_specialty(id):
		return false
	commendations -= specialty_price(id)
	specialties.append(id)
	return take_specialty(id)


## Takes along one that is owned, or none with "".
func take_specialty(id: String) -> bool:
	if id and id not in specialties:
		return false
	specialty = id
	save()
	return true


## The one to save for: the cheapest not owned, or "" once all are.
func next_specialty() -> String:
	var left: Array = Operation.table().specialties.filter(func(r: Dictionary) -> bool: return r.id not in specialties)
	left.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.price < b.price)
	return left[0].id if left else ""


## A round that was still going when the game was last closed is lost. Returns whether there was one.
func pick_up_operation() -> bool:
	if operation == null or not operation.in_round():
		return false
	operation.finish(false, {}, true)
	keep_operation()
	return true


## The report has been read.
func close_operation() -> void:
	if operation and operation.stage == "report":
		operation = null
	if joined and joined.stage == "report":
		joined = null
	save()
