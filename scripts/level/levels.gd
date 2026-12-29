class_name Levels
extends RefCounted
## Every level there is, in the order the menu shows them. `pictures/<id>.jpg` is its card.

const ALL := {
	"kestrel": {"name": "Kestrel Yard", "about": "Rail freight yard in a quarry", "script": preload("res://scripts/level/kestrel_yard.gd")},
	"crash": {"name": "Talon Down", "about": "Helicopter crash in a desert town", "script": preload("res://scripts/level/crash_site.gd")},
	"crane": {"name": "Kingpost", "about": "Building site round a crane to climb", "script": preload("res://scripts/level/crane_site.gd")},
	"island": {"name": "Gannet Island", "about": "Walk only. N goes to the next place", "walk": true, "script": preload("res://scripts/level/gannet_island.gd")},
}


## Someone may have saved the name of a level that is no longer there.
static func known(id: String) -> String:
	return id if ALL.has(id) else ALL.keys()[0]


## Whether a level is only there to walk round, with no bots.
static func walk(id: String) -> bool:
	return ALL[known(id)].get("walk", false)


static func make(id := "") -> Level:
	id = known(id)
	var level: Level = ALL[id].script.new()
	level.id = id
	return level
