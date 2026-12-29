class_name Ranks
extends RefCounted
## Ranks and badges. They are for show only: no rule of a round reads them. The numbers are in
## data/ranks.json. A step is one grade of one rank, from 0 (Private I) up.
## A card is what others see of someone: {"rank": step, "badges": [[id, tier], ...]}. It travels in
## the kit (see Shop). Tiers are 1 bronze, 2 silver and 3 gold.

const PATH := "res://data/ranks.json"
const TIERS := ["", "Bronze", "Silver", "Gold"]
const GRADES := ["I", "II", "III", "IV", "V"]

static var _table := {}


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _table


static func top_step() -> int:
	return table().ranks.size() * int(table().grades) - 1


## Total XP at which a step starts.
static func xp_at(step: int) -> int:
	return int(table().first_step_xp) * step + int(table().more_each_step_xp) * step * (step - 1) / 2


static func step_for(xp: int) -> int:
	var step := 0
	while step < top_step() and xp >= xp_at(step + 1):
		step += 1
	return step


static func title(step: int) -> String:
	var grades := int(table().grades)
	return "%s %s" % [table().ranks[step / grades], GRADES[step % grades]]


## How much of the way from this step to the next is done, 0 to 1.
static func share(xp: int) -> float:
	var step := step_for(xp)
	return 1.0 if step == top_step() else clampf(inverse_lerp(xp_at(step), xp_at(step + 1), xp), 0, 1)


static func badge(id: Variant) -> Dictionary:
	if id is String:
		for b: Dictionary in table().badges:
			if b.id == id:
				return b
	return {}


## The tier that a count reaches, or 0.
static func tier(id: String, count: int) -> int:
	return badge(id).need.filter(func(n: float) -> bool: return count >= n).size()


## A card from anywhere with everything left out that does not exist; empty if there is none.
static func allowed_card(card: Variant) -> Dictionary:
	if not card is Dictionary:
		return {}
	var rank: Variant = card.get("rank")
	var out := {"rank": clampi(rank, 0, top_step()) if rank is int else 0, "badges": []}
	var shown: Variant = card.get("badges")
	if shown is Array:
		var seen := []
		for b: Variant in shown.slice(0, int(table().most_shown)):
			if b is Array and b.size() == 2 and b[1] is int and badge(b[0]) and b[0] not in seen:
				seen.append(b[0])
				out.badges.append([b[0], clampi(b[1], 1, 3)])
	return out


## Bots have none.
static func card_of(s: Soldier) -> Dictionary:
	return {} if s.state.is_bot else allowed_card(s.kit.get("card"))
