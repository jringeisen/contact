class_name Sides
extends RefCounted
## The two sides a player can join. A match has one of each.
## `sleeve_m`: how many metres of a player's own sleeve textures/sleeve_<side>.png covers.

const ALL := {
	"us": {
		"name": "United States", "short": "US", "unit": "82nd Airborne", "rifle": "m4", "model": "operator_us",
		"names": ["Miller", "Reyes", "Carter", "Okafor", "Brooks", "Halloran", "Nguyen", "Bennett", "Castillo", "Whitaker", "Dunn", "Marsh"],
		"sleeve_m": .52, "glove": Color(.36, .34, .25),
	},
	"russia": {
		"name": "Russia", "short": "RUS", "unit": "Spetsnaz", "rifle": "ak47", "model": "operator_russia",
		"names": ["Petrov", "Volkov", "Sokolov", "Morozov", "Orlov", "Zaitsev", "Lebedev", "Kozlov", "Novikov", "Pavlov", "Belov", "Gromov"],
		"sleeve_m": .30, "glove": Color(.17, .175, .15),
	},
}


static func other(side: String) -> String:
	return "russia" if side == "us" else "us"
