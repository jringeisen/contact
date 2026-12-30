class_name Tuning
extends RefCounted
## The movement and gunplay numbers, from data/tuning.json. A copy in the user folder
## wins over the built-in one, lists each gun's own numbers as well, and is read again
## whenever it is saved. When playing together, everyone uses the host's numbers.

const BUILT_IN := "res://data/tuning.json"
const OWN := "user://tuning.json"
const CRASH := "res://data/crash.tres"  ## opens in the inspector
## What may be changed about a gun. The rest of its row says what it is.
const GUN_KEYS := ["rpm", "head_mult", "limb_mult", "burst_gap_s", "reload_tactical_s", "reload_empty_s", "ads_ms", "sprint_to_fire_ms",
	"move_mps", "ads_move_mps", "recoil_vertical_deg", "recoil_horizontal_deg", "hip_spread_deg", "ads_spread_deg", "bloom_per_shot_deg", "pellet_spread_deg"]

static var move := {}
static var guns := {}  ## gun id -> its changed numbers, in the weapon table's own words
static var _gunplay := {}
static var _feedback := {}
static var _match := {}
static var _streaks := {}
static var _points := {}
static var _royale := {}
static var _crash: CrashTuning
static var _stamp := -1  ## when the files were last changed


## The numbers in use. Loads them the first time.
static func movement() -> Dictionary:
	if move.is_empty():
		reload()
	return move


static func gunplay() -> Dictionary:
	if _gunplay.is_empty():
		reload()
	return _gunplay


## Respawns, and how bots fight.
static func rounds() -> Dictionary:
	if _match.is_empty():
		reload()
	return _match


## Rewards for kills in a row.
static func streaks() -> Dictionary:
	if _streaks.is_empty():
		reload()
	return _streaks


## Capturing points, and how bots go about it.
static func points() -> Dictionary:
	if _points.is_empty():
		reload()
	return _points


## Closing Ground: the flight, the fall, the area and the cars.
static func royale() -> Dictionary:
	if _royale.is_empty():
		reload()
	return _royale


## Vehicles hitting people, walls and each other, and what that does to them.
static func crash() -> CrashTuning:
	if _crash == null:
		reload()
	return _crash


## How shots, hits and movement look and sound. Each player keeps their own.
static func feedback() -> Dictionary:
	if _feedback.is_empty():
		reload()
	return _feedback


static func reload() -> void:
	var base := _read(BUILT_IN)
	var own := _read(OWN)
	move = base.get("movement", {}).duplicate()
	_gunplay = base.get("gunplay", {}).duplicate()
	_feedback = base.get("feedback", {}).duplicate()
	_match = base.get("match", {}).duplicate()
	_streaks = base.get("streaks", {}).duplicate()
	_points = base.get("points", {}).duplicate()
	_royale = base.get("royale", {}).duplicate()
	_crash = load(CRASH).duplicate()
	guns = {}
	# A copy kept from another version would hide new numbers.
	if own.get("version", "") == _version():
		_apply_all(own)
		_apply(_feedback, own.get("feedback"))
	_stamp = _changed()


## Reads the numbers again if a file was saved. Returns true if it did.
static func poll() -> bool:
	if _changed() == _stamp:
		return false
	reload()
	return true


## Everything another computer needs to play by the same numbers.
static func shared() -> Dictionary:
	return {"movement": movement(), "gunplay": gunplay(), "match": rounds(), "streaks": streaks(), "points": points(), "royale": royale(), "crash": crash().to_dict(), "guns": guns}


## Takes numbers from another computer. Only known ones of the right kind count.
static func adopt(from: Variant) -> void:
	var ours := [_read(OWN).get("version", "")]
	reload()
	if ours[0] == _version():  # start from the built-in numbers, not our own copy
		var base := _read(BUILT_IN)
		move = base.movement.duplicate()
		_gunplay = base.gunplay.duplicate()
		_match = base.match.duplicate()
		_streaks = base.streaks.duplicate()
		_points = base.points.duplicate()
		_royale = base.royale.duplicate()
		_crash = load(CRASH).duplicate()
		guns = {}
	_apply_all(from)


## A gun's row with any changed numbers in it.
static func gun(row: Dictionary) -> Dictionary:
	movement()  # loads them
	if row.is_empty() or not guns.has(row.id):
		return row
	var out := row.duplicate(true)
	out.merge(guns[row.id], true)
	if out.has("damage"):
		for i in mini(out.damage_steps.size(), out.damage.size()):
			out.damage_steps[i].damage = out.damage[i]
	return out


## Writes a copy to edit and returns where it is.
static func write_copy() -> String:
	if _read(OWN).get("version", "") != _version():
		var f := FileAccess.open(OWN, FileAccess.WRITE)
		if f == null:
			return ""
		var all := {}
		for row: Dictionary in Armory.table().weapons:
			var mine := {"damage": row.damage_steps.map(func(d: Dictionary) -> float: return d.damage)}
			for key: String in GUN_KEYS:
				if row.has(key):
					mine[key] = row[key]
			all[row.id] = mine
		f.store_string(JSON.stringify({"version": _version(), "movement": movement(), "gunplay": gunplay(), "match": rounds(), "streaks": streaks(), "points": points(), "royale": royale(), "crash": crash().to_dict(), "feedback": feedback(), "guns": all}, " ", false))
		f.close()
		_stamp = _changed()
	return ProjectSettings.globalize_path(OWN)


static func _version() -> String:
	return ProjectSettings.get_setting("application/config/version")


static func _number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)


static func _apply_all(from: Variant) -> void:
	if not from is Dictionary:
		return
	_apply(move, from.get("movement"))
	_apply(_gunplay, from.get("gunplay"))
	_apply(_match, from.get("match"))
	_apply(_streaks, from.get("streaks"))
	_apply(_points, from.get("points"))
	_apply(_royale, from.get("royale"))
	_crash.adopt(from.get("crash"))
	var theirs: Variant = from.get("guns")
	if not theirs is Dictionary:
		return
	for row: Dictionary in Armory.table().weapons:
		var mine: Variant = theirs.get(row.id)
		if not mine is Dictionary:
			continue
		var kept := {}
		for key: String in GUN_KEYS:
			if row.has(key) and _number(mine.get(key)):
				var least := 1.0 if key == "rpm" or key.ends_with("_ms") else (.05 if key.begins_with("reload") or key.ends_with("_mps") else 0.0)
				kept[key] = clampf(mine[key], least, 5000.0)
		var hurt: Variant = mine.get("damage")
		if hurt is Array and hurt.size() == row.damage_steps.size() and hurt.all(_number):
			kept.damage = hurt.map(func(d: float) -> float: return clampf(d, 0.0, 1000.0))
		guns[row.id] = kept


static func _apply(to: Dictionary, from: Variant) -> void:
	if not from is Dictionary:
		return
	for key: String in to:
		var v: Variant = from.get(key)
		if to[key] is bool:
			if v is bool:
				to[key] = v
		elif _number(v):
			to[key] = clampf(v, -80.0 if key.ends_with("_db") else 0.0, 5000.0 if key.ends_with("_health") else 1000.0 if key.ends_with("_height_m") else 200.0)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("%s, line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	return json.data if json.data is Dictionary else {}


static func _changed() -> int:
	return hash([FileAccess.get_modified_time(BUILT_IN) if FileAccess.file_exists(BUILT_IN) else 0,
		FileAccess.get_modified_time(OWN) if FileAccess.file_exists(OWN) else 0])
