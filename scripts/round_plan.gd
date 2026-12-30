class_name RoundPlan
## Who plays in a round, on which level and by which rules: the same for one person alone and for several together.


## Everything a round needs, see Session.start_round. `people` are rows of those who play, the host first. The rest are
## bots. `o` is the operation that this is a round of: always six against six and bots of some skill, or an easy win
## would be worth as much.
static func make(people: Array, together: bool, o: Operation = null) -> Dictionary:
	var size := Session.TEAM_SIZE
	var mode: String = o.plan()[1] if o else Settings.kind()
	var sides := [Settings.side, Sides.other(Settings.side)]
	var roster := people
	if mode == "royale":
		roster = Royale.roster(people, together, Settings.side)
		sides = Royale.uniforms(Settings.side)
	for team in 0 if mode in ["royale", "walk"] else 2:
		var here := roster.filter(func(r: Dictionary) -> bool: return r.team == team).size()
		var bots: int = size if o else [Settings.teammates, Settings.enemies][team] if together else Settings.bots_each
		roster.append_array(Sides.squad(sides[team], team, mini(bots, size - here)))
	var info := {"salt": randi(), "level": Settings.level, "mode": mode, "sides": sides, "limit": Modes.limit(mode), "roster": roster, "you": 0, "operation": {}}
	if o:
		Responses.arm(roster.filter(func(r: Dictionary) -> bool: return r.team == 1), o.responses)
		info.level = o.plan()[0]
		info.limit = int(Operation.table().limits.get(mode, info.limit))
		info.skill = maxf(Settings.bot_skill, Operation.table().skill_at_least)
		info.operation = o.shared()
	return info


## Adds what someone brings to an operation (see Profile.brought) to their guns.
static func equip(guns: Array, brought: Dictionary) -> void:
	guns[2].tools = brought.tools
	guns[2].specialties = brought.specialties
	if brought.get("rifle"):
		guns[1] = brought.rifle
	elif "beacon" in brought.specialties:
		guns[1] = ["", {}]
