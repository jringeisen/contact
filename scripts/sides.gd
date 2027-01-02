class_name Sides
extends RefCounted
## The two sides a player can join. A match has one of each. Both are made up. The keys are older than their names,
## and stay as they are because settings, saved files and the names of pictures hold them.
## `sleeve_m`: how many metres of a player's own sleeve textures/sleeve_<side>.png covers.

const ALL := {
	"us": {
		"name": "Tidemark", "short": "TID", "unit": "Coastal Rifles", "rifle": "m4", "model": "operator_us",
		"names": ["Miller", "Reyes", "Carter", "Okafor", "Brooks", "Halloran", "Nguyen", "Bennett", "Castillo", "Whitaker", "Dunn", "Marsh"],
		"sleeve_m": .52, "glove": Color(.36, .34, .25),
	},
	"russia": {
		"name": "Ironridge", "short": "IRN", "unit": "Mountain Guard", "rifle": "ak47", "model": "spetsnaz",
		"names": ["Varga", "Lindqvist", "Novak", "Kessler", "Aydin", "Moreau", "Haas", "Sorel", "Ilves", "Bartos", "Tamm", "Dragan"],
		"sleeve_m": .30, "glove": Color(.17, .175, .15),
	},
}


static func other(side: String) -> String:
	return "russia" if side == "us" else "us"


## Rows for a round's roster: so many bots of one side.
static func squad(side: String, team: int, count: int) -> Array:
	var rows := []
	for i in count:
		rows.append({"name": ALL[side].names[i], "team": team, "bot": true, "guns": [[ALL[side].rifle, {}], ["glock", {}]]})
	return rows
