class_name Levels
extends RefCounted
## Every level there is, in the order the menu shows them. `pictures/<id>.jpg` is its card.

const ALL := {
	"kestrel": {"name": "Kestrel Yard", "about": "Rail freight yard in a quarry", "script": preload("res://scripts/level/kestrel_yard.gd")},
	"crash": {"name": "Talon Down", "about": "Helicopter crash in a desert town", "script": preload("res://scripts/level/crash_site.gd")},
	"crane": {"name": "Kingpost", "about": "Building site round a crane to climb", "script": preload("res://scripts/level/crane_site.gd")},
	"market": {"name": "Undertow", "about": "Flooded market under a highway", "script": preload("res://scripts/level/market.gd")},
	"nightjar": {"name": "Nightjar Junction", "about": "Night rail yard with a passing train", "script": preload("res://scripts/level/night_yard.gd")},
	"ship": {"name": "Deadweight", "about": "Container ship in a thunderstorm", "script": preload("res://scripts/level/cargo_ship.gd")},
	"highline": {"name": "Highline", "about": "Cable-car station in the snow", "script": preload("res://scripts/level/highline.gd")},
	"silo": {"name": "Blackwell", "about": "Missile silo with moving blast doors", "script": preload("res://scripts/level/silo.gd")},
	"island": {"name": "Gannet Island", "about": "Parachute in, last squad wins", "modes": ["royale", "walk"], "script": preload("res://scripts/level/gannet_island.gd")},
}


## Someone may have saved the name of a level that is no longer there.
static func known(id: String) -> String:
	return id if ALL.has(id) else ALL.keys()[0]


## The kinds of round it can be played in; keys of Modes.ALL.
static func modes(id: String) -> Array:
	return ALL[known(id)].get("modes", ["kills", "points", "range"])


static func make(id := "") -> Level:
	id = known(id)
	var level: Level = ALL[id].script.new()
	level.id = id
	return level
