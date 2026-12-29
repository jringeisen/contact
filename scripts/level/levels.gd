class_name Levels
extends RefCounted
## Every level there is, in the order the menu shows them. `pictures/<id>.jpg` is its card.

const ALL := {
	"kestrel": {"name": "Kestrel Yard", "about": "Rail freight yard in a quarry", "script": preload("res://scripts/level/kestrel_yard.gd")},
	"crash": {"name": "Talon Down", "about": "Helicopter crash in a desert town", "script": preload("res://scripts/level/crash_site.gd")},
	"crane": {"name": "Kingpost", "about": "Building site round a crane to climb", "script": preload("res://scripts/level/crane_site.gd")},
	"island": {"name": "Gannet Island", "about": "Closing Ground: parachute in, find guns, last squad wins", "modes": ["royale", "walk"], "script": preload("res://scripts/level/gannet_island.gd")},
}


## Someone may have saved the name of a level that is no longer there.
static func known(id: String) -> String:
	return id if ALL.has(id) else ALL.keys()[0]


## The kinds of round it can be played in; keys of Modes.ALL.
static func modes(id: String) -> Array:
	return ALL[known(id)].get("modes", ["kills", "points"])


static func make(id := "") -> Level:
	id = known(id)
	var level: Level = ALL[id].script.new()
	level.id = id
	return level
