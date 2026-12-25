class_name Tuning
extends RefCounted
## The movement numbers, from data/tuning.json. A copy in the user folder wins over
## the built-in one, and is read again whenever it is saved. When playing together,
## everyone uses the host's numbers.

const BUILT_IN := "res://data/tuning.json"
const OWN := "user://tuning.json"

static var move := {}
static var _stamp := -1  ## when the files were last changed


## The numbers in use. Loads them the first time.
static func movement() -> Dictionary:
	if move.is_empty():
		reload()
	return move


static func reload() -> void:
	var base := _read(BUILT_IN)
	var own := _read(OWN)
	move = base.get("movement", {}).duplicate()
	# A copy kept from another version would hide new numbers.
	if own.get("version", "") == _version():
		_apply(own.get("movement"))
	_stamp = _changed()


## Reads the numbers again if a file was saved. Returns true if it did.
static func poll() -> bool:
	if _changed() == _stamp:
		return false
	reload()
	return true


## Takes numbers from another computer. Only known ones of the right kind count.
static func adopt(from: Variant) -> void:
	reload()
	_apply(from)


## Writes a copy to edit and returns where it is.
static func write_copy() -> String:
	if _read(OWN).get("version", "") != _version():
		var f := FileAccess.open(OWN, FileAccess.WRITE)
		if f == null:
			return ""
		f.store_string(JSON.stringify({"version": _version(), "movement": movement()}, " ", false))
		f.close()
		_stamp = _changed()
	return ProjectSettings.globalize_path(OWN)


static func _version() -> String:
	return ProjectSettings.get_setting("application/config/version")


static func _apply(from: Variant) -> void:
	if not from is Dictionary:
		return
	for key: String in move:
		var v: Variant = from.get(key)
		if move[key] is bool:
			if v is bool:
				move[key] = v
		elif (v is float or v is int) and is_finite(v):
			move[key] = clampf(v, 0.0, 200.0)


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
