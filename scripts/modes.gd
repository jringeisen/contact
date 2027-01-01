class_name Modes
extends RefCounted
## The kinds of round there are, in the order the menu goes through them.

const ALL := {
	"kills": {"name": "Team deathmatch"},
	"points": {"name": "Capture the points"},
	"range": {"name": "Live range"},
	"royale": {"name": "Closing Ground"},
	"walk": {"name": "Walk round"},
}
const KILLS_TO_WIN := 30
const RANGE_S := 300  ## how long the live range lasts


static func known(id: Variant) -> String:
	return id if id is String and ALL.has(id) else ALL.keys()[0]


## The mode for a level: the one asked for if the level has it, and otherwise its first.
static func on(level: String, id: Variant) -> String:
	var ids := Levels.modes(level)
	return id if id in ids else ids[0]


static func after(id: String, level: String) -> String:
	var ids := Levels.modes(level)
	return ids[(ids.find(id) + 1) % ids.size()]


## The score that wins.
static func limit(id: String) -> int:
	return clampi(int(Tuning.points().score_limit), 1, 200) if id == "points" else KILLS_TO_WIN


static func goal(id: String) -> String:
	if id == "royale":
		return "Squads of %d. Help up your wounded, call back your dead. The last squad standing wins." % Royale.SQUAD
	if id == "walk":
		return "Walk round it. N goes to the next place, F3 shows the frame rate."
	if id == "range":
		return "%d minutes of fighting with no money, XP or score." % (RANGE_S / 60)
	if id == "points":
		return "Hold A, B and C to score. First team to %d wins." % limit(id)
	return "First team to %d kills wins." % limit(id)
