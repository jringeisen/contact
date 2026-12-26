class_name Modes
extends RefCounted
## The kinds of round there are, in the order the menu goes through them.

const ALL := {
	"kills": {"name": "Team deathmatch"},
	"points": {"name": "Capture the points"},
}
const KILLS_TO_WIN := 30


static func known(id: Variant) -> String:
	return id if id is String and ALL.has(id) else ALL.keys()[0]


static func after(id: String) -> String:
	var ids := ALL.keys()
	return ids[(ids.find(id) + 1) % ids.size()]


## The score that wins.
static func limit(id: String) -> int:
	return clampi(int(Tuning.points().score_limit), 1, 200) if id == "points" else KILLS_TO_WIN


static func goal(id: String) -> String:
	if id == "points":
		return "Hold A, B and C to score. First team to %d wins." % limit(id)
	return "First team to %d kills wins." % limit(id)
