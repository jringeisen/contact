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

static var _table := {}

var key := ""  ## different for each one, so that nothing is paid twice
var id := ""
var stage := "round_1"
var supply := 0
var held := 0  ## commendations, not safe until the end
var specialty := ""  ## taken along for all three rounds, or none
var second := ""  ## another one, bought at a stop
var given_up := false
var tools: Array = []  ## bought, and not used up
var road := "first"  ## taken to the round now played or played last; a key of the table's stakes
var responses: Array = []  ## what the enemy does differently
var results: Array = []  ## of each round: {won, quit, kills, supply, stake, way, tools, responses}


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


static func begin(p_id: String, p_key := "%08x" % randi(), p_specialty := "") -> Operation:
	var o := Operation.new()
	o.specialty = p_specialty
	o.id = p_id
	o.key = p_key
	return o


## From saved data, or null if it is damaged or no longer exists.
static func from(d: Variant) -> Operation:
	if not d is Dictionary or not row("operations", d.get("id")) or not d.get("key") is String or d.key == "":
		return null
	var at: Variant = d.get("stage")
	if not at is String or at not in ROUNDS + STOPS + ["report"]:
		return null
	var o := begin(d.id, d.key)
	o.stage = at
	o.supply = maxi(0, _whole(d.get("supply")))
	o.held = clampi(_whole(d.get("held")), 0, _most())
	if d.get("road") is String and table().stakes.has(d.road):
		o.road = d.road
	if row("specialties", d.get("specialty")):
		o.specialty = d.specialty
	if row("specialties", d.get("second")) and d.second != o.specialty:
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
				o.results.append({"won": r.get("won") == true, "quit": r.get("quit") == true, "kills": _whole(r.get("kills")), "supply": _whole(r.get("supply")),
						"stake": _whole(r.get("stake")), "way": str(r.get("way", "")), "tools": _known("tools", r.get("tools")), "responses": _known("responses", r.get("responses"))})
	if o.results.size() < o._played():
		return null
	return o


static func _whole(n: Variant) -> int:
	return int(n) if n is float or n is int else 0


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
	return {"key": key, "id": id, "stage": stage, "supply": supply, "held": held, "specialty": specialty, "second": second, "given_up": given_up, "tools": tools.duplicate(), "road": road, "responses": responses.duplicate(), "results": results.duplicate(true)}


func title() -> String:
	return row("operations", id).name


func in_round() -> bool:
	return stage in ROUNDS


func at_stop() -> bool:
	return stage in STOPS


## The round now played, or the next one: 0 to 2.
func number() -> int:
	return {"round_1": 0, "resupply_1": 1, "round_2": 1}.get(stage, 2)


## Its level and mode.
func plan() -> Array:
	return row("operations", id).rounds[number()]


## Those that go along to a round.
func along() -> Array:
	return [specialty, second].filter(func(s: String) -> bool: return s != "")


## How the player won the last round: "far", "near", "air", "mixed", or "" if they did not win it.
func way() -> String:
	return results[-1].way if results and results[-1].won else ""


## What the enemy adds if the next round is reached by this road: one thing on the safe road and in the
## final, two on the hard one, and one fewer after a lost round, so that losing does not pile up.
func answers(by: String) -> Array:
	var last_won: bool = not results.is_empty() and results[-1].won
	var most := (2 if by == "hard" else 1) - (0 if last_won else 1)
	var known: String = row("operations", id).known_for
	var new: Array = table().responses.map(func(r: Dictionary) -> String: return r.id).filter(func(r: String) -> bool: return r not in responses)
	var fits := func(r: String) -> int: return 2 * int(row("responses", r).answers == way()) + int(r == known)
	new.sort_custom(func(a: String, b: String) -> bool: return fits.call(a) > fits.call(b))
	return new.slice(0, maxi(0, most))


## [won, lost]: commendations that the round by this road brings, or takes from those held.
static func stake(by: String) -> Array:
	return table().stakes[by].map(func(n: float) -> int: return int(n))


## The roads there are from this stop.
func roads() -> Array:
	return {"resupply_1": ROADS, "resupply_2": ["final"]}.get(stage, [])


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
	if which == specialty or row("specialties", which).is_empty() or not buy("second"):
		return false
	second = which
	return true


## What a round was worth. `did` is {"kills", "assists", "points", "packs", "far", "air"}: packs are taken
## from fallen heavies, the last two are kills from far off and by what was called in.
static func worth(won: bool, did: Dictionary) -> int:
	var s: Dictionary = table().supply
	return int(did.get("kills", 0) * s.kill + did.get("assists", 0) * s.assist + did.get("points", 0) * s.point + did.get("packs", 0) * s.pack + (s.won if won else s.lost))


## The round is over. One that was left counts as lost and brings no Supply, or leaving would pay.
func finish(won: bool, did := {}, quit := false) -> bool:
	if not in_round():
		return false
	won = won and not quit
	var before := held
	held = maxi(0, held + stake(road)[0 if won else 1])
	var got := 0 if quit else worth(won, did)
	supply += got
	var kills := int(did.get("kills", 0))
	var share := float(did.get("far", 0)) / maxi(1, kills)
	var how := "far" if share >= table().far_from else ("near" if share <= table().near_to else "mixed")
	if float(did.get("air", 0)) / maxi(1, kills) >= table().air_from:
		how = "air"
	results.append({"won": won, "quit": quit, "kills": kills, "supply": got, "stake": held - before, "way": how if kills else "mixed", "tools": tools.duplicate(), "responses": responses.duplicate()})
	tools = tools.filter(func(t: String) -> bool: return row("tools", t).lasts)
	stage = {"round_1": "resupply_1", "round_2": "resupply_2", "final": "report"}[stage]
	return true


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
	return stage == "report" and not given_up and results.any(func(r: Dictionary) -> bool: return not r.quit)


## What the end pays: the commendations held, and money for the Supply left.
func payout() -> Dictionary:
	return {"commendations": held, "money": supply * int(table().supply.cash_each)} if stage == "report" else {}
