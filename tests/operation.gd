extends Node
## Operations: every path through one, what each brings, saving and coming back, and damaged saves.
## Run: godot --headless --fixed-fps 60 --path . res://tests/operation.tscn
## With `-- income`, it also plays thousands by the numbers alone and prints what they bring.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func _ready() -> void:
	Profile.path = "user://test_operation.json"
	DirAccess.remove_absolute(Profile.path)
	Profile.load_from_disk()
	table()
	every_path()
	what_the_enemy_does()
	resupply()
	paid_once()
	specialties()
	second()
	coming_back()
	damaged()
	offers()
	friends()
	places()
	own()
	if "income" in OS.get_cmdline_user_args():
		income()
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func table() -> void:
	var t := Operation.table()
	var right := true
	for o: Dictionary in t.operations:
		right = right and o.rounds.size() == 3 and not Operation.row("responses", o.known_for).is_empty()
		for r: Array in o.rounds:
			right = right and Levels.ALL.has(r[0]) and r[1] in Levels.modes(r[0]) and r[1] in ["kills", "points"]
	check(right, "every operation has three rounds that exist")
	var guns := Armory.for_sale()
	check(t.responses.all(func(r: Dictionary) -> bool: return (r.get("guns", []) + ([r.launcher] if r.has("launcher") else [])).all(func(g: String) -> bool: return g in guns)), "the enemy's guns exist")
	check(t.operations.size() >= Operation.OFFERED * 2, "there are enough operations for three new ones")


## Wins, losses and leaving in every round, by every road, and withdrawing: 3 * 2 * 3 * (3 + 1) ways.
func every_path() -> void:
	var ways := 0
	var least := 99
	var most := -99
	var odd := []
	for a in 3:
		for by: String in Operation.ROADS:
			for b in 3:
				for c in 4:
					var o := Operation.begin("cold_iron")
					var seen := [o.stage]
					var ended := [a, b, c]
					for i in 3:
						if i == 2 and c == 3:
							o.withdraw()
						else:
							if i:
								o.go(by if i == 1 else "final")
								seen.append(o.stage)
							o.finish(ended[i] == 0, {"kills": 10}, ended[i] == 2)
						seen.append(o.stage)
						least = mini(least, o.held)
						most = maxi(most, o.held)
					ways += 1
					var want := ["round_1", "resupply_1", "round_2", "resupply_2"] + (["report"] if c == 3 else ["final", "report"])
					if seen != want:
						odd.append(seen)
	check(odd.is_empty(), "all %d ways through go by the same stages %s" % [ways, odd.slice(0, 1)])
	check(least == 0 and most == 5, "commendations stay between 0 and 5 on every one (%d to %d)" % [least, most])
	var o := Operation.begin("cold_iron")
	check(not o.withdraw() and not o.give_up() and not o.go("safe") and o.payout().is_empty(), "nothing can be skipped during a round")
	o.finish(true, {"kills": 15})
	check(not o.finish(true) and o.held == 1, "a round ends only once")
	check(not o.withdraw() and not o.go("final"), "after the first round there is only the safe and the hard road")
	o.go("hard")
	o.finish(false, {"kills": 5})
	check(o.held == 0, "losing on the hard road takes one back")
	check(not o.go("safe") and o.withdraw() and o.payout().commendations == 0, "after the second round one can withdraw")
	o = Operation.begin("cold_iron")
	o.finish(true, {"kills": 15})
	check(o.give_up() and o.payout() == {"commendations": 0, "money": 0}, "giving up pays nothing")


func at_first_stop(far: int, won := true) -> Operation:
	var o := Operation.begin("cold_iron")
	o.finish(won, {"kills": 10, "far": far})
	return o


func what_the_enemy_does() -> void:
	check(at_first_stop(6).answers("safe") == ["rush"], "kills from far off bring a rush")
	check(at_first_stop(1).answers("safe") == ["marksmen"], "kills up close bring marksmen")
	check(at_first_stop(4).answers("safe") == ["heavies"], "with some of both, heavies come")
	check(at_first_stop(4).answers("hard") == ["heavies", "rush"], "and on the hard road also what it is known for")
	var called := Operation.begin("cold_iron")
	called.finish(true, {"kills": 10, "far": 6, "air": 3})
	check(called.answers("safe") == ["air_defense"], "kills by what was called in bring air defense")
	check(at_first_stop(6).answers("hard").size() == 2, "the hard road brings two changes")
	check(at_first_stop(6, false).answers("safe") == [] and at_first_stop(6, false).answers("hard").size() == 1, "a lost round brings one fewer")
	var o := at_first_stop(1)
	o.go("safe")
	check(o.responses == ["marksmen"], "it does so in the next round")
	o.finish(true, {"kills": 10, "far": 0})
	check(o.answers("final") == ["rush"], "and never the same thing twice")
	o.go("final")
	var squad := Sides.squad("russia", 1, 6)
	Responses.arm(squad, o.responses)
	var guns := squad.map(func(r: Dictionary) -> String: return r.guns[0][0])
	check(guns == ["svd", "svd", "mp5", "m1014", "mp5", "ak47"], "two marksmen, three who rush, and one as before: %s" % [guns])
	check(squad[0].orders == {"perched": true} and squad[2].orders.flank == .8, "each with their orders")
	squad = Sides.squad("russia", 1, 6)
	Responses.arm(squad, ["rush", "heavies", "air_defense"])
	var each := squad.map(func(r: Dictionary) -> String: return "%s %s %d" % [r.guns[0][0], r.guns[1][0], r.guns[2].fitted if r.guns.size() > 2 else 0])
	check(each == ["mp5 glock 0", "m1014 glock 0", "m249 glock 2", "m249 glock 2", "ak47 rpg7 0", "ak47 rpg7 0"], "three changes fit into one squad: %s" % [each])
	check(not Shop.allowed_kit({"fitted": 2}).has("fitted"), "another computer cannot come with plates fitted")
	check(Sides.squad("russia", 1, 1)[0].guns[0][0] == "ak47", "other rounds keep their guns")


func resupply() -> void:
	check(Operation.worth(true, {"kills": 15}) == 210 and Operation.worth(false, {"kills": 10}) == 190, "a win with 15 kills is worth 210 Supply, a loss with 10 kills 190")
	var o := at_first_stop(0)
	check(o.supply == 160 and o.buy("plates") and o.supply == 10, "plates cost 150 Supply")
	check(not o.buy("pouch") and not o.buy("plates") and not o.buy("nothing"), "nothing without the Supply, twice, or that does not exist")
	o.go("safe")
	check(not o.can_buy("pouch"), "nothing during a round")
	o.supply = 300
	o.finish(false, {"kills": 1})
	o.buy("airstrike")
	check(o.tools == ["plates", "airstrike"], "plates stay for the whole operation")
	o.go("final")
	o.finish(true, {})
	check(o.tools == ["plates"], "an airstrike is for one round")
	o = Operation.begin("cold_iron")
	o.finish(true, {"kills": 9}, true)
	check(Operation.worth(true, {"kills": 2, "packs": 2}) == 120, "a heavy's pack is worth 20")
	check(o.supply == 0 and not o.results[0].won, "a round that was left is lost and brings no Supply")


func paid_once() -> void:
	Profile.money = 100
	var o := Profile.start_operation("cold_iron")
	o.finish(true, {"kills": 10})
	Profile.keep_operation()
	check(Profile.commendations == 0 and Profile.money == 100, "nothing is paid before the end")
	o.go("safe")
	o.finish(true, {"kills": 10})
	o.withdraw()
	Profile.keep_operation()
	check(Profile.commendations == 2 and Profile.money == 100 + 320 * 2, "the end pays what is held, and $2 for each Supply")
	check("cold_iron" not in Profile.offers and Profile.offers.size() == 3, "and puts another operation on the table")
	var table := Profile.offers.duplicate()
	Profile.keep_operation()
	Profile.load_from_disk()
	Profile.keep_operation()
	check(Profile.commendations == 2 and Profile.money == 740 and Profile.offers == table, "only once, also after starting the game again")
	check(Profile.operation.stage == "report", "the report waits until it is read")
	Profile.close_operation()
	Profile.load_from_disk()
	check(Profile.operation == null and Profile.commendations == 2, "and is then gone")


func specialties() -> void:
	Profile.reset()
	Profile.commendations = 1
	check(Profile.specialty_price("decoy") == 2 and not Profile.get_specialty("decoy"), "before a whole operation, the first specialty has its price")
	var o := Profile.start_operation("cold_iron")
	o.finish(true, {"kills": 5})
	o.give_up()
	Profile.keep_operation()
	check(not Profile.seasoned, "giving up does not make it free")
	o = Profile.start_operation("high_water")
	o.finish(false, {}, true)
	o.go("safe")
	o.finish(false, {}, true)
	o.withdraw()
	Profile.keep_operation()
	check(not Profile.seasoned, "nor does leaving every round")
	o = Profile.start_operation("long_night")
	o.finish(false, {"kills": 5})
	o.go("safe")
	o.finish(false, {"kills": 5})
	o.withdraw()
	Profile.keep_operation()
	check(Profile.seasoned and Profile.commendations == 1, "playing one to its end does, also without winning")
	check(Profile.get_specialty("decoy") and Profile.commendations == 1 and Profile.specialty == "decoy", "it is taken for free, and goes along")
	check(not Profile.get_specialty("sapper") and not Profile.get_specialty("decoy") and Profile.next_specialty() == "spotter", "the next one has to be paid for")
	Profile.commendations = 5
	check(Profile.get_specialty("sapper") and Profile.commendations == 3 and not Profile.get_specialty("sapper") and not Profile.get_specialty("nothing"), "with 2 commendations, once")
	Profile.take_specialty("decoy")
	o = Profile.start_operation("cold_iron")
	Profile.take_specialty("sapper")
	Profile.load_from_disk()
	check(Profile.operation.specialty == "decoy" and Profile.specialty == "sapper" and Profile.specialties == ["decoy", "sapper"] and Profile.seasoned, "one under way keeps the one it began with, also after starting the game again")
	check(not Profile.take_specialty("spotter") and Profile.take_specialty("") and Profile.specialty == "", "only owned ones go along, or none")
	for old: Array in [['{"format": 2, "settled": ["a"], "commendations": 3}', true], ['{"format": 2, "commendations": 0}', false], ['{"format": 3, "settled": ["a"], "specialties": ["decoy", "decoy", 4, "wings"], "specialty": "sapper"}', false]]:
		var f := FileAccess.open(Profile.path, FileAccess.WRITE)
		f.store_string(old[0])
		f.close()
		Profile.load_from_disk()
		check(Profile.seasoned == old[1], "whether the first is free is right for %s" % old[0].left(40))
	check(Profile.specialties == ["decoy"] and Profile.specialty == "", "and names that cannot be are left out")
	Profile.reset()
	Profile.save()


func second() -> void:
	var o := Operation.begin("cold_iron", "k", "spotter")
	o.finish(true, {"kills": 20})
	check(not o.buy_second("spotter") and not o.buy_second("nothing") and o.supply == 260, "the second specialty is another one")
	check(o.buy_second("decoy") and o.supply == 60 and o.along() == ["spotter", "decoy"], "and costs 200 Supply")
	o.go("safe")
	o.finish(true, {"kills": 20})
	check(not o.buy_second("sapper") and Operation.from(o.save()).along() == ["spotter", "decoy"], "it stays, and there is no third")
	var bad := o.save()
	bad.second = "nothing"
	check(Operation.from(bad).along() == ["spotter"] and "second" not in Operation.from(bad).tools, "one that cannot be can be bought again")


func coming_back() -> void:
	Profile.commendations = 2
	var o := Profile.start_operation("high_water")
	o.finish(true, {"kills": 12, "far": 8})
	o.buy("pouch")
	Profile.keep_operation()
	var was := o.save()
	Profile.load_from_disk()
	check(Profile.operation != o and str(Profile.operation.save()) == str(was), "between rounds, everything is as it was")
	check(not Profile.pick_up_operation(), "and no round is lost")
	Profile.operation.go("hard")
	Profile.keep_operation()
	Profile.load_from_disk()
	check(Profile.operation.stage == "round_2" and Profile.pick_up_operation(), "closing the game during a round")
	check(Profile.operation.stage == "resupply_2" and Profile.operation.held == 0 and Profile.operation.results[-1].quit, "loses it")
	check(Profile.operation.tools == ["pouch"], "and keeps the tools")
	Profile.operation.go("final")
	Profile.keep_operation()
	Profile.load_from_disk()
	Profile.pick_up_operation()
	check(Profile.operation.stage == "report" and Profile.commendations == 2, "in the final too, without touching what was saved up")
	Profile.close_operation()


func damaged() -> void:
	var good := at_first_stop(5).save()
	check(Operation.from(good) != null, "a good one is read")
	for bad: Array in [["id", "nowhere"], ["id", 4], ["key", ""], ["stage", "somewhere"], ["stage", null], ["results", []]]:
		var d := good.duplicate(true)
		d[bad[0]] = bad[1]
		check(Operation.from(d) == null, "not with %s %s" % bad)
	var odd := good.duplicate(true)
	odd.merge({"held": 900, "supply": -5, "tools": ["plates", "plates", 7, "cannon"], "responses": {}, "road": []}, true)
	var o := Operation.from(odd)
	check(o.held == 5 and o.supply == 0 and o.tools == ["plates"] and o.responses == [], "numbers and names that cannot be are put right")
	check(Operation.from([]) == null and Operation.from(null) == null and Operation.from({}) == null, "nor from nothing")
	var f := FileAccess.open(Profile.path, FileAccess.WRITE)
	f.store_string('{"money": 77, "rank_xp": 5}')
	f.close()
	Profile.load_from_disk()
	check(Profile.money == 77 and Profile.offers.size() == 3 and Profile.operation == null, "progress from before operations is kept")


func offers() -> void:
	var now := Operation.offers([])
	var seen := now.duplicate()
	var whole := true
	for i in 30:
		var done: String = now[i % 3]
		now = Operation.offers(now, done)
		whole = whole and now.size() == 3 and done not in now
		for o: String in now:
			if o not in seen:
				seen.append(o)
	check(whole and seen.size() == Operation.table().operations.size(), "all operations come up in turn, three at a time")


func income() -> void:
	seed(1)
	for share: float in [.3, .5, .7]:
		for by: String in Operation.ROADS:
			var praise := 0
			var cash := 0
			var tools := {}
			for i in 5000:
				var o := Operation.begin("cold_iron")
				while o.stage != "report":
					if o.at_stop():
						var all: Array = Operation.table().tools.map(func(r: Dictionary) -> String: return r.id)
						all.shuffle()
						for t: String in all:
							if o.buy(t):
								tools[t] = tools.get(t, 0) + 1
						if o.stage == "resupply_2" and o.held > 0 and share < .5:
							o.withdraw()
							break
						o.go(by if o.stage == "resupply_1" else "final")
					var won := randf() < share
					o.finish(won, {"kills": randi_range(6, 18) if won else randi_range(3, 13), "far": randi_range(0, 8)})
				praise += o.payout().commendations
				cash += o.payout().money
			print("%d%% won, %s road: %.2f commendations and $%d for Supply an operation; bought %s" % [share * 100, by, praise / 5000.0, cash / 5000, tools])


## A friend's operation, which the player goes along with.
func friends() -> void:
	Profile.reset()
	Profile.specialties = ["sapper", "decoy"]
	Profile.specialty = "sapper"
	var host := Operation.begin("cold_iron")
	check(Profile.follow_operation({}) == null and Profile.brought() == {"key": "", "tools": [], "specialties": ["sapper"], "rifle": []}, "without one, only the specialty comes along")
	var o := Profile.follow_operation(host.shared())
	check(o == Profile.joined and o.key == host.key and o.specialty == "sapper" and Profile.operation == null, "someone who joins has one of their own")
	host.finish(true, {"kills": 20}, false, {"kills": 25, "far": 20})
	o.finish(true, {"kills": 5})
	Profile.follow_operation(host.shared())
	check(o.supply == 110 and host.supply == 260 and o.held == 1, "each with their own Supply")
	check(host.way() == "far" and o.way() == "far" and o.answers("safe") == ["rush"], "the enemy answers what the whole squad did")
	o.buy("pouch")
	check(host.go("hard"), "the host takes the hard road")
	Profile.follow_operation(host.shared())
	check(o.stage == "round_2" and o.road == "hard" and o.responses == host.responses and o.tools == ["pouch"], "and the others go along")
	o.finish(false, {}, true)
	check(o.held == 0 and o.stage == "resupply_2", "leaving loses the round")
	Profile.follow_operation(host.shared())
	check(o.held == 1 and o.stage == "round_2" and o.results.size() == 1, "coming back into it undoes that")
	Profile.load_from_disk()
	o = Profile.joined
	check(o and o.stage == "round_2" and o.tools == ["pouch"], "it is saved")
	host.finish(true, {"kills": 9})
	Profile.follow_operation(host.shared())
	check(o.results[1].missed and o.held == 1 and o.supply == 10 and o.way() == "near", "a round they were not there for brings nothing")
	check(Profile.host_gone() == 1 and Profile.commendations == 1 and Profile.host_gone() == 0, "when the host goes away, what is held is paid once")
	host.withdraw()
	Profile.follow_operation(host.shared())
	check(o.stage == "report" and Profile.commendations == 1 and Profile.money == 20, "at its end only what came since")
	Profile.close_operation()
	check(Profile.joined == null and Profile.follow_operation(host.shared()) == null, "and it does not begin again")
	check(Operation.is_shared(host.shared()), "what the host sends is taken")
	for bad: Array in [["key", 4], ["id", "nowhere"], ["stage", "x"], ["road", null], ["ways", [1]], ["ways", ["", "", "", ""]], ["responses", 2]]:
		var d := host.shared()
		d[bad[0]] = bad[1]
		check(not Operation.is_shared(d), "but not with %s %s" % bad)
	check(Operation.allowed_brought({"key": "a", "tools": ["plates", "plates", "tank", 3], "specialties": ["decoy", "sapper", "x"]}) == {"key": "a", "tools": ["plates"], "specialties": ["decoy"], "rifle": []}, "tools and specialties from elsewhere are checked")


func places() -> void:
	Profile.reset()
	var got := [1, 2, 3, 4, 8, 0].map(func(n: int) -> int: return Profile.pay_place("round%d" % n, n))
	check(got == [2, 1, 1, 0, 0, 0] and Profile.commendations == 4, "the top three in Closing Ground bring 2, 1 and 1")
	check(Profile.pay_place("round1", 1) == 0 and Profile.commendations == 4, "once for each round")


## One that the player made.
func own() -> void:
	Profile.reset()
	check(Profile.start_operation("own") == null, "there is none without a design")
	Profile.design = {"rounds": [["silo", "kills"], ["silo", "points"], ["ship", "kills"]], "responses": ["rush", "smoke"]}
	check(Profile.start_operation("own") == null, "nor without a commendation")
	Profile.commendations = 3
	var o := Profile.start_operation("own")
	check(o and Profile.commendations == 2 and o.plan() == ["silo", "kills"] and o.responses == ["rush", "smoke"], "it costs one, and the enemy does its worst from the start")
	o.finish(true, {"kills": 30})
	check(o.held == 0 and o.supply == 360 and o.roads() == ["safe"] and o.answers("safe") == [], "winning brings Supply only, and there is one road")
	Profile.save()
	Profile.load_from_disk()
	o = Profile.operation
	check(o and o.id == "own" and o.go("safe") and o.plan() == ["silo", "points"], "it is saved")
	check(Operation.is_shared(o.shared()), "friends can come along")
	o.finish(false, {})
	o.go("final")
	o.finish(true, {})
	var offers := Profile.offers.duplicate()
	Profile.keep_operation()
	check(Profile.commendations == 2 and Profile.money == o.supply * 2 and Profile.offers == offers, "at the end it pays money")
	for bad: Variant in [null, {}, {"rounds": []}, {"rounds": [["silo", "kills"], ["silo", "kills"], ["moon", "kills"]]}, {"rounds": [["silo", "kills"], ["silo", "kills"], ["silo", "royale"]]}, {"rounds": [["silo", "kills"], ["island", "kills"], ["silo", "points"]]}]:
		check(Operation.allowed_design(bad) == {}, "not %s" % [bad])
	o = Operation.begin("dead_load")
	o.finish(true, {"kills": 10}, false, {"kills": 30, "held": true})
	check(o.way() == "held" and o.answers("safe") == ["smoke"], "an enemy who hardly held a point brings smoke")
	o = Operation.begin("broken_wing")
	o.finish(true, {"kills": 10}, false, {"kills": 30, "held": true})
	check("smoke" not in o.answers("hard"), "but not to a round without points")
