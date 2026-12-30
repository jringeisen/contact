class_name Operation
extends RefCounted
## An operation: three linked rounds with a resupply stop between them. Supply earned in a round
## buys tools for the next ones, winning brings commendations, and the enemy answers how it lost.
## Only the rules, over the plain data that Profile saves. The numbers are in data/operations.json.
##
## Stages: round_1, resupply_1, round_2, resupply_2, final, report. From resupply_2 one can also
## withdraw straight to the report.

const PATH := "res://data/operations.json"
const ROUNDS := ["round_1", "round_2", "final"]
const STOPS := ["resupply_1", "resupply_2"]
const ROADS := ["safe", "hard"]
const OFFERED := 3
const OWN := "own"  ## the id of one that the player made; for money only

static var _table := {}

var key := ""  ## different for each one, so that nothing is paid twice
var id := ""
var stage := "round_1"
var supply := 0
var held := 0  ## commendations, not safe until the end
var specialty := ""  ## taken along for all three rounds, or none
var second := ""  ## another one, bought at a stop
var given_up := false
var design := {}  ## of one that the player made: {rounds, responses}, see allowed_design
var tools: Array = []  ## bought, and not used up
var road := "first"  ## taken to the round now played or played last; a key of the table's stakes
var responses: Array = []  ## what the enemy does differently
var results: Array = []  ## of each round: {won, quit, missed, kills, supply, stake, way, tools, responses}; `way` is how the squad won it, or ""


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _table


static func row(group: String, wanted: Variant) -> Dictionary:
	for r: Dictionary in table()[group]:
		if wanted is String and r.id == wanted:
			return r
	return {}


## Those to choose from: the ones kept from before that still exist, and the next ones in the table.
static func offers(kept: Array, finished := "") -> Array:
	var out := []
	for o: Variant in kept:
		if row("operations", o) and o != finished and o not in out and out.size() < OFFERED:
			out.append(o)
	var all: Array = table().operations.map(func(r: Dictionary) -> String: return r.id)
	var from := all.find(finished)
	for o: String in kept:
		from = maxi(from, all.find(o)) if finished else from
	for i in all.size():
		var next: String = all[(from + 1 + i) % all.size()]
		if out.size() < OFFERED and next not in out and next != finished:
			out.append(next)
	return out


static func begin(p_id: String, p_key := "%08x" % randi(), p_specialty := "", p_design := {}) -> Operation:
	var o := Operation.new()
	if p_id == OWN:
		o.design = p_design.duplicate(true)
		o.responses = p_design.responses.duplicate()
	o.specialty = p_specialty
	o.id = p_id
	o.key = p_key
	return o


## From saved data, or null if it is damaged or no longer exists.
static func from(d: Variant) -> Operation:
	if not d is Dictionary or not _exists(d) or not d.get("key") is String or d.key == "":
		return null
	var at: Variant = d.get("stage")
	if not at is String or at not in ROUNDS + STOPS + ["report"]:
		return null
	var o := begin(d.id, d.key, "", allowed_design(d.get("design")))
	o.stage = at
	o.supply = maxi(0, _whole(d.get("supply")))
	o.held = clampi(_whole(d.get("held")), 0, _most())
	if d.get("road") is String and table().stakes.has(d.road):
		o.road = d.road
	if row("specialties", d.get("specialty")):
		o.specialty = d.specialty
	if row("specialties", d.get("second")) and goes_with(d.second, o.specialty):
		o.second = d.second
	o.given_up = d.get("given_up") == true
	for group: String in ["tools", "responses"]:
		if d.get(group) is Array:
			for one: Variant in d[group]:
				if row(group, one) and one not in o.get(group):
					o.get(group).append(one)
	if o.second == "":
		o.tools.erase("second")
	if d.get("results") is Array:
		for r: Variant in d.results:
			if r is Dictionary and o.results.size() < ROUNDS.size():
				o.results.append({"won": r.get("won") == true, "quit": r.get("quit") == true, "missed": r.get("missed") == true, "kills": _whole(r.get("kills")), "supply": _whole(r.get("supply")),
						"stake": _whole(r.get("stake")), "way": _way(r), "tools": _known("tools", r.get("tools")), "responses": _known("responses", r.get("responses"))})
	if o.results.size() < o._played():
		return null
	return o


## Saved before friends could come along, a lost round had one too.
static func _way(r: Dictionary) -> String:
	return str(r.get("way", "")) if r.get("won") == true or r.has("missed") else ""


static func _whole(n: Variant) -> int:
	return int(n) if n is float or n is int else 0


## Three rounds and what the enemy does in all of them, or empty if anything about it is wrong.
static func allowed_design(d: Variant) -> Dictionary:
	if not d is Dictionary or not d.get("rounds") is Array or d.rounds.size() != ROUNDS.size():
		return {}
	for r: Variant in d.rounds:
		if not r is Array or r.size() != 2 or not r[0] is String or not Levels.ALL.has(r[0]) or r[1] not in modes_for(r[0]):
			return {}
	var out := {"rounds": d.rounds.duplicate(true), "responses": []}
	for one: String in _known("responses", d.get("responses")):
		if one not in out.responses:
			out.responses.append(one)
	return out


## How a level can be played in an operation.
static func modes_for(level: String) -> Array:
	return Levels.modes(level).filter(func(m: String) -> bool: return m in ["kills", "points"])


static func _exists(d: Dictionary) -> bool:
	return not allowed_design(d.get("design")).is_empty() if d.get("id") is String and d.id == OWN else not row("operations", d.get("id")).is_empty()


## Whether two different specialties can go along together. Only one can take the pistol's place.
static func goes_with(one: String, other: String) -> bool:
	return one != other and not (row("specialties", one).has("instead_of_pistol") and row("specialties", other).has("instead_of_pistol"))


static func _known(group: String, ids: Variant) -> Array:
	return ids.filter(func(one: Variant) -> bool: return not row(group, one).is_empty()) if ids is Array else []


## The most commendations one operation can bring.
static func _most() -> int:
	var s: Dictionary = table().stakes
	return int(s.first[0]) + maxi(s.safe[0], s.hard[0]) + int(s.final[0])


## Rounds that must be over at this stage.
func _played() -> int:
	return {"round_1": 0, "resupply_1": 1, "round_2": 1, "resupply_2": 2, "final": 2, "report": 1}[stage]


func save() -> Dictionary:
	return {"key": key, "id": id, "design": design, "stage": stage, "supply": supply, "held": held, "specialty": specialty, "second": second, "given_up": given_up, "tools": tools.duplicate(), "road": road, "responses": responses.duplicate(), "results": results.duplicate(true)}


## Its row in the table: name, rounds and what its enemy is known for.
func about() -> Dictionary:
	return {"id": OWN, "name": "Your own", "rounds": design.rounds, "known_for": ""} if id == OWN else row("operations", id)


func title() -> String:
	return about().name


func in_round() -> bool:
	return stage in ROUNDS


func at_stop() -> bool:
	return stage in STOPS


## The round now played, or the next one: 0 to 2.
func number() -> int:
	return {"round_1": 0, "resupply_1": 1, "round_2": 1}.get(stage, 2)


## Its level and mode.
func plan() -> Array:
	return about().rounds[number()]


## Those that go along to a round.
func along() -> Array:
	return [specialty, second].filter(func(s: String) -> bool: return s != "")


## How the squad won the last round: "far", "near", "air", "held", "mixed", or "" if it did not.
func way() -> String:
	return results[-1].way if results else ""


## What the enemy adds if the next round is reached by this road: one thing on the safe road and in the
## final, two on the hard one, and one fewer after a lost round, so that losing does not pile up.
func answers(by: String) -> Array:
	if id == OWN:
		return []
	var most := (2 if by == "hard" else 1) - (0 if way() else 1)
	var known: String = about().known_for
	var mode: String = plan()[1]
	var new: Array = table().responses.map(func(r: Dictionary) -> String: return r.id).filter(func(r: String) -> bool: return r not in responses and row("responses", r).get("only", mode) == mode)
	var fits := func(r: String) -> int: return 2 * int(row("responses", r).answers == way()) + int(r == known)
	new.sort_custom(func(a: String, b: String) -> bool: return fits.call(a) > fits.call(b))
	return new.slice(0, maxi(0, most))


## [won, lost]: commendations that the round by this road brings, or takes from those held.
static func stake(by: String) -> Array:
	return table().stakes[by].map(func(n: float) -> int: return int(n))


## The same for this operation: one that the player made brings none and takes none.
func risk(by: String) -> Array:
	return [0, 0] if id == OWN else stake(by)


## The roads there are from this stop.
func roads() -> Array:
	return {"resupply_1": ["safe"] if id == OWN else ROADS, "resupply_2": ["final"]}.get(stage, [])


## Leaves the stop for the next round.
func go(by: String) -> bool:
	if by not in roads():
		return false
	responses.append_array(answers(by))
	road = by
	stage = "round_2" if stage == "resupply_1" else "final"
	return true


func can_buy(tool: String) -> bool:
	var r := row("tools", tool)
	return at_stop() and not r.is_empty() and tool not in tools and supply >= int(r.price)


func buy(tool: String) -> bool:
	if not can_buy(tool):
		return false
	supply -= int(row("tools", tool).price)
	tools.append(tool)
	return true


## Buys the tool "second" for one more specialty. Whether the player owns it is for Profile to say.
func buy_second(which: String) -> bool:
	if row("specialties", which).is_empty() or not goes_with(which, specialty) or not buy("second"):
		return false
	second = which
	return true


## What a round was worth. `did` is {"kills", "assists", "points", "packs", "far", "air"}: packs are taken
## from fallen heavies, the last two are kills from far off and by what was called in.
static func worth(won: bool, did: Dictionary) -> int:
	var s: Dictionary = table().supply
	return int(did.get("kills", 0) * s.kill + did.get("assists", 0) * s.assist + did.get("points", 0) * s.point + did.get("packs", 0) * s.pack + (s.won if won else s.lost))


## The round is over. One that was left counts as lost and brings no Supply, or leaving would pay.
## `squad` is what all its people did, if there were more than this one; the enemy answers to that.
func finish(won: bool, did := {}, quit := false, squad := did) -> bool:
	if not in_round():
		return false
	won = won and not quit
	var before := held
	held = maxi(0, held + risk(road)[0 if won else 1])
	var got := 0 if quit else worth(won, did)
	supply += got
	var kills := int(did.get("kills", 0))
	var all := int(squad.get("kills", 0))
	var share := float(squad.get("far", 0)) / maxi(1, all)
	var how := "far" if share >= table().far_from else ("near" if share <= table().near_to else "mixed")
	if float(squad.get("air", 0)) / maxi(1, all) >= table().air_from:
		how = "air"
	elif squad.get("held", false):
		how = "held"
	results.append({"won": won, "quit": quit, "missed": false, "kills": kills, "supply": got, "stake": held - before, "way": "" if not won else how if all or how == "held" else "mixed", "tools": tools.duplicate(), "responses": responses.duplicate()})
	_use_up()
	stage = {"round_1": "resupply_1", "round_2": "resupply_2", "final": "report"}[stage]
	return true


func _use_up() -> void:
	tools = tools.filter(func(t: String) -> bool: return row("tools", t).lasts)


# --- With friends -------------------------------------------------------------
# The host's operation leads. Everyone else has one of their own with the same key, which goes where the host's goes
# and keeps what is theirs: Supply, tools, commendations and specialty.

## What the others need to know of the host's.
func shared() -> Dictionary:
	return {"key": key, "id": id, "design": design, "stage": stage, "road": road, "responses": responses.duplicate(), "ways": results.map(func(r: Dictionary) -> String: return r.way)}


## Whether this can have come from `shared`.
static func is_shared(d: Variant) -> bool:
	return d is Dictionary and d.get("key") is String and d.key != "" and d.key.length() < 40 and _exists(d) \
			and d.get("stage") is String and d.stage in ROUNDS + STOPS + ["report"] and d.get("road") is String and table().stakes.has(d.road) \
			and d.get("responses") is Array and d.get("ways") is Array and d.ways.size() <= ROUNDS.size() and d.ways.all(func(w: Variant) -> bool: return w is String)


## Goes where the host's stands now. Rounds that this player was not there for bring nothing and cost nothing.
func follow(d: Dictionary) -> void:
	if stage == "report":
		return
	while results.size() > d.ways.size():  # they left a round that is still going on, and are back
		var undone: Dictionary = results.pop_back()
		held -= undone.stake
		supply -= undone.supply
	while results.size() < d.ways.size():
		results.append({"won": d.ways[results.size()] != "", "quit": false, "missed": true, "kills": 0, "supply": 0, "stake": 0, "way": "", "tools": [], "responses": []})
		_use_up()
	for i in results.size():
		results[i].way = d.ways[i]
	responses = _known("responses", d.responses)
	road = d.road
	stage = d.stage


## What someone else brings to a round (see Profile.brought) comes from another computer, so it is checked: things that exist, each once, and a second specialty only with the tool for it.
static func allowed_brought(d: Variant) -> Dictionary:
	var out := {"key": "", "tools": [], "specialties": [], "rifle": []}
	if not d is Dictionary:
		return out
	if d.get("key") is String:
		out.key = d.key
	for t: String in _known("tools", d.get("tools")):
		if t not in out.tools:
			out.tools.append(t)
	for s: String in _known("specialties", d.get("specialties")):
		if out.specialties.all(func(o: String) -> bool: return goes_with(o, s)) and out.specialties.size() < (2 if "second" in out.tools else 1):
			out.specialties.append(s)
	var gun: Variant = d.get("rifle")
	if "two_rifles" in out.specialties and gun is Array and gun.size() == 2 and gun[0] is String and gun[0] in Armory.for_sale("primary"):
		out.rifle = [gun[0], Armory.allowed(gun[0], gun[1])]
	return out


## Ends it before the final, with what is held.
func withdraw() -> bool:
	if stage != "resupply_2":
		return false
	stage = "report"
	return true


## Ends it at any stop, for nothing.
func give_up() -> bool:
	if not at_stop():
		return false
	held = 0
	supply = 0
	given_up = true
	stage = "report"
	return true


## Whether it was played to an end: not given up, and with a round that was not left.
func played_out() -> bool:
	return stage == "report" and not given_up and results.any(func(r: Dictionary) -> bool: return not r.quit and not r.missed)


## What the end pays: the commendations held, and money for the Supply left.
func payout() -> Dictionary:
	return {"commendations": held, "money": supply * int(table().supply.cash_each)} if stage == "report" else {}
