class_name Sides
extends RefCounted
## The two sides a player can join. A match has one of each.

const ALL := {
	"us": {
		"name": "United States", "short": "US", "unit": "82nd Airborne", "rifle": "m4", "model": "paratrooper",
		"names": ["Miller", "Reyes", "Carter", "Okafor", "Brooks", "Halloran"],
		"sleeve": Color(.60, .55, .43), "glove": Color(.36, .34, .25),
	},
	"russia": {
		"name": "Russia", "short": "RUS", "unit": "Spetsnaz", "rifle": "ak47", "model": "spetsnaz",
		"names": ["Petrov", "Volkov", "Sokolov", "Morozov", "Orlov", "Zaitsev"],
		"sleeve": Color(.36, .38, .28), "glove": Color(.17, .175, .15),
	},
}


static func other(side: String) -> String:
	return "russia" if side == "us" else "us"
