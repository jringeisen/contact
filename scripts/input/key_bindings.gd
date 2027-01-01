class_name KeyBindings
## Which keys and mouse buttons do what. Up to two for each action, and each does only one thing.
## Settings.keys holds what the player changed. A code is a physical Key, or for a mouse button minus its number.

const LEFT := -MOUSE_BUTTON_LEFT
const RIGHT := -MOUSE_BUTTON_RIGHT
const SLOTS := 2

## In the order of the menu. Something new to press belongs here, with a key that is not taken.
const ACTIONS := {
	"forward": {"name": "Walk forward, climb", "keys": [KEY_W]},
	"back": {"name": "Walk back", "keys": [KEY_S]},
	"left": {"name": "Step left", "keys": [KEY_A]},
	"right": {"name": "Step right", "keys": [KEY_D]},
	"sprint": {"name": "Sprint", "keys": [KEY_SHIFT]},
	"jump": {"name": "Jump, hold to boost", "keys": [KEY_SPACE]},
	"crouch": {"name": "Crouch, slide", "keys": [KEY_C]},
	"prone": {"name": "Lie down", "keys": [KEY_CTRL, KEY_Z]},
	"fire": {"name": "Fire", "keys": [LEFT]},
	"aim": {"name": "Aim", "keys": [RIGHT, KEY_X]},  # the key is for trackpads, see README
	"reload": {"name": "Reload", "keys": [KEY_R]},
	"melee": {"name": "Strike", "keys": [KEY_V]},
	"gun_1": {"name": "Rifle", "keys": [KEY_1]},
	"gun_2": {"name": "Pistol or launcher", "keys": [KEY_2]},
	"grenade": {"name": "Grenade", "keys": [KEY_E, KEY_G]},
	"special": {"name": "Smoke or flash", "keys": [KEY_Q]},
	"plate": {"name": "Fit an armor plate", "keys": [KEY_T]},  # on the island, and in an operation once bought
	"mark": {"name": "Point out to your squad", "keys": [KEY_H, -MOUSE_BUTTON_MIDDLE]},  # only on the island
	"device": {"name": "Decoy or mine", "keys": [KEY_B]},  # in an operation, with that specialty
	"device_2": {"name": "Second decoy or mine", "keys": [KEY_Y]},  # the same for a second specialty
	"use": {"name": "Pick up, get in", "keys": [KEY_F]},  # only on the island; elsewhere it is one more "special", or the flash of a full pouch
	"recon": {"name": "Recon", "keys": [KEY_3]},
	"airstrike": {"name": "Airstrike", "keys": [KEY_4]},
	"helicopter": {"name": "Helicopter", "keys": [KEY_5]},
	"artillery": {"name": "Artillery", "keys": [KEY_6]},
	"trade": {"name": "Trade up rewards", "keys": [KEY_7]},  # in an operation, once bought
	"scores": {"name": "Scores", "keys": [KEY_TAB]},
	"map": {"name": "Island map", "keys": [KEY_M]},
}
const REWARDS := ["recon", "airstrike", "helicopter", "artillery"]  ## by Support.Kind
## Used by the game or the Mac itself. Caps Lock only reports every other press.
const REFUSED := [KEY_NONE, KEY_ESCAPE, KEY_F3, KEY_F4, KEY_F6, KEY_N, KEY_META, KEY_CAPSLOCK]
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "Left click", MOUSE_BUTTON_RIGHT: "Right click", MOUSE_BUTTON_MIDDLE: "Middle click"}

static var _codes := {}  ## action: its codes
static var _actions := {}  ## code: its action


## Takes over what the player changed, {action: [codes]}, which may come from a damaged or older file.
static func fill(changed: Dictionary) -> void:
	_codes = {}
	_actions = {}
	for action: String in ACTIONS:
		if changed.get(action) is Array:
			_give(action, changed[action])
	for action: String in ACTIONS:  # a key the player has given to something else stays there
		if not _codes.has(action):
			_give(action, ACTIONS[action].keys)


static func _give(action: String, wanted: Array) -> void:
	var got := []
	for code: Variant in wanted:
		if code is int and allowed(code) and not _actions.has(code) and got.size() < SLOTS:
			got.append(code)
			_actions[code] = action
	_codes[action] = got


static func codes(action: String) -> Array:
	if _codes.is_empty():
		fill({})
	return _codes[action]


## What a key or button does, or "".
static func action_of(code: int) -> String:
	if _codes.is_empty():
		fill({})
	return _actions.get(code, "")


static func allowed(code: int) -> bool:
	return not code in REFUSED and not -code in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]


## What Settings.keys becomes when the action gets this code in that place, or loses the one there (KEY_NONE).
## The code is taken away from whatever had it.
static func with(action: String, slot: int, code: int) -> Dictionary:
	var changed := {}
	for a: String in ACTIONS:
		var now := codes(a).duplicate()
		if a == action:
			if slot < now.size():
				now[slot] = code
			else:
				now.append(code)
			var once := []
			for i in now.size():
				if now[i] != KEY_NONE and (now[i] != code or i == mini(slot, now.size() - 1)):
					once.append(now[i])
			now = once
		else:
			now.erase(code)
		if now != ACTIONS[a].keys:
			changed[a] = now
	return changed


## What a code is called, with the letter that is printed on this keyboard.
static func title(code: int) -> String:
	if code < 0:
		return MOUSE_NAMES.get(-code, "Mouse button %d" % -code)
	var label := code
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(code as Key)
	return OS.get_keycode_string((label if label else code) as Key)


## The first key of an action, for texts on the screen.
static func key(action: String) -> String:
	return title(codes(action)[0]) if codes(action) else "(no key)"


## The same where there is room for a few letters only.
static func short(action: String) -> String:
	if codes(action).is_empty():
		return ""
	var code: int = codes(action)[0]
	return "M%d" % -code if code < 0 else title(code).left(6)


## All of them: "Right click or X".
static func every(action: String) -> String:
	return " or ".join(codes(action).map(title)) if codes(action) else "(no key)"
