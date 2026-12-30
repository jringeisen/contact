class_name OperationScreens
extends RefCounted
## The menu's screens for operations: choosing one, the resupply stop between two rounds, and the report
## at the end. Draws into the Menu it belongs to. The rules are in Operation.

signal opened  ## wants to go on with the one under way, or see which there are
signal closed
signal chosen(id: String)
signal went(road: String)
signal handed  ## the player brings something else to the next round than before

const GOLD := Color(.96, .76, .36)
const DIM := Color(.8, .82, .8)
const GOOD := Color(.55, .85, .55)
const BAD := Color(.95, .50, .38)
const ORDINALS := ["Round 1", "Round 2", "Final"]

var _m: Menu
var _sure := false  ## asked once whether to give up
var _ready_at := ""  ## the stop at which a guest has said they are ready


func _init(menu: Menu) -> void:
	_m = menu


## Whether one of those that belong to an operation under way is on.
func showing() -> bool:
	return _m.visible and _m._screen.is_valid() and _m._screen.get_object() == self and _m._screen.get_method() in ["show_stop", "show_report", "show_second"]


## Plays in someone else's operation: they choose the way, this player only what they bring.
func _guest() -> bool:
	return _m.session.active() and not _m.session.hosting


## The screen that fits how far it has come. `lost` says that a round was left just now, or when the game was closed.
func show_operation(o: Operation, lost := false) -> void:
	_sure = false
	if o == null:
		show_offers()
	elif o.stage == "report":
		show_report(o)
	else:
		show_stop(o, lost)


## For the button after a round.
static func next_step(o: Operation) -> String:
	return "See the report" if o.stage == "report" else "Go to resupply"


static func praise(n: int) -> String:
	return "%d commendation%s" % [n, "" if n == 1 else "s"]


func show_offers() -> void:
	_m._screen = show_offers
	_m._clear()
	_m._darken(.76, .76)
	_m._title("Choose an operation", "Three rounds in a row, six against six. Supply from one round buys tools for the next, and an enemy who loses changes how they fight.")
	var row := _m._row()
	row.add_theme_constant_override("separation", 22)
	for id: String in Profile.offers:
		_offer(id, row)
	_m._gap(6)
	_m._note("Commendations: %d.  Winning rounds brings them, and so does a place in the top three of Closing Ground. They buy specialties: something new your soldier can do. You take one along." % Profile.commendations, GOLD)
	var last := _m._row()
	_m._button("Side: %s" % Sides.ALL[Settings.side].name, func() -> void:
		Settings.side = Sides.other(Settings.side)
		Settings.save()
		show_offers(), false, last)
	specialty_button(last, show_offers)
	_m._button("Design your own", show_design, false, last).name = "design"
	_m._armory_button(last)
	_m._button("Back", closed.emit, false, last)
	_m.show()


## An operation of the player's own making: levels, modes and what the enemy does in all of it. It pays money only.
func show_design() -> void:
	_m._screen = show_design
	_m._clear()
	_m._darken(.76, .76)
	if Profile.design.is_empty():
		Profile.design = {"rounds": [["kestrel", "kills"], ["crash", "points"], ["market", "points"]], "responses": ["rush"]}
	var d := Profile.design
	var levels: Array = Levels.ALL.keys().filter(func(id: String) -> bool: return not Operation.modes_for(id).is_empty())
	_m._title("Design your own", "Three rounds as you like them, with Supply and tools as always. It pays money, and no commendations.")
	var row := _m._row()
	row.add_theme_constant_override("separation", 22)
	for i in 3:
		var r: Array = d.rounds[i]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		box.custom_minimum_size.x = 400
		row.add_child(box)
		box.add_child(_round_line(r, ORDINALS[i]))
		_m._button("Level: %s" % Levels.ALL[r[0]].name, func() -> void:
			r[0] = levels[(levels.find(r[0]) + 1) % levels.size()]
			if r[1] not in Operation.modes_for(r[0]):
				r[1] = Operation.modes_for(r[0])[0]
			show_design(), false, box).name = "level_%d" % i
		_m._button("Mode: %s" % Modes.ALL[r[1]].name, func() -> void:
			var modes := Operation.modes_for(r[0])
			r[1] = modes[(modes.find(r[1]) + 1) % modes.size()]
			show_design(), false, box).name = "mode_%d" % i
	_m._gap(8)
	_m._box.add_child(_m._label("What the enemy does, in every round", 22, GOLD))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 10)
	_m._box.add_child(grid)
	for r: Dictionary in Operation.table().responses:
		var on: bool = r.id in d.responses
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 400
		grid.add_child(box)
		var b := _m._button("%s: %s" % [r.name, "yes" if on else "no"], func() -> void:
			if on:
				d.responses.erase(r.id)
			else:
				d.responses.append(r.id)
			show_design(), false, box)
		b.name = "with_" + r.id
		if on:
			b.add_theme_color_override("font_color", GOOD)
		box.add_child(_words(r.blurb, 15, DIM, 400))
	_m._gap(8)
	var price := int(Operation.table().own_price)
	var foot := _m._row()
	var go := _m._button("Play it for %s" % praise(price), chosen.emit.bind(Operation.OWN), true, foot)
	go.name = "own"
	go.disabled = Profile.commendations < price
	_m._button("Back", func() -> void:
		Profile.save()
		show_offers(), false, foot)
	if go.disabled:
		_m._note("You have no commendations to spend yet.", GOLD)
	_m.show()


func _any_to_get() -> bool:
	return Operation.table().specialties.any(func(r: Dictionary) -> bool: return Profile.can_get_specialty(r.id))


func specialty_button(into: Container, back: Callable) -> void:
	var text := "Specialty: %s" % (Operation.row("specialties", Profile.specialty).name if Profile.specialty else "none")
	if _any_to_get():
		text = "Choose a free specialty" if Profile.specialties.is_empty() and Profile.seasoned else "New specialty"
	_m._button(text, show_specialties.bind(back), _any_to_get(), into, false).name = "specialties"


## What commendations buy, and which one goes along on the next operation.
func show_specialties(back: Callable) -> void:
	_m._screen = show_specialties.bind(back)
	_m._clear()
	_m._darken(.76, .76)
	var free := Profile.seasoned and Profile.specialties.is_empty()
	_m._title("Specialties", "Your first operation is done, so the first one is free. Pick any." if free else
			"You take one along for a whole operation, and it always costs you something. You choose before the first round.")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 18)
	_m._box.add_child(grid)
	for r: Dictionary in Operation.table().specialties:
		_specialty(r, grid, back)
	_m._gap(6)
	var note := "You have %s." % praise(Profile.commendations)
	if not Profile.seasoned and Profile.specialties.is_empty():
		note += " Play one operation to its end and your first specialty is free."
	_m._note(note, GOLD)
	_m._button("Back", back)
	_m.show()


func _specialty_box(r: Dictionary, into: Container, device := "device") -> Container:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = 400
	into.add_child(box)
	box.add_child(_m._label(r.name, 32, GOOD if r.id in Profile.specialties else Color(.94, .95, .93)))
	box.add_child(_words(r.blurb + _keys(r.id, device), 19, Color(.94, .95, .93), 400))
	var cost := _words("Costs you: %s" % (r.cost[0].to_lower() + r.cost.substr(1)), 17, GOLD, 400)
	cost.custom_minimum_size.y = 50  # two lines, so that the buttons are level
	box.add_child(cost)
	return box


func _specialty(r: Dictionary, into: Container, back: Callable) -> void:
	var box := _specialty_box(r, into)
	var mine: bool = r.id in Profile.specialties
	var price := Profile.specialty_price(r.id)
	var taken: bool = Profile.specialty == r.id
	var text := "Take it for free" if price == 0 else "Get it for %s" % praise(price)
	if mine:
		text = "Going along. Leave it behind" if taken else "Take it along"
	var b := _m._button(text, func() -> void:
		if mine:
			Profile.take_specialty("" if taken else r.id)
		elif Profile.get_specialty(r.id):
			Sfx.play_ui("level_up", -8)
		handed.emit()
		show_specialties(back), not mine and Profile.can_get_specialty(r.id), box, false)
	b.name = r.id
	b.disabled = not mine and not Profile.can_get_specialty(r.id)
	if taken and r.id == "two_rifles":
		_rifle_button(box, show_specialties.bind(back))


## Which gun the specialty of two rifles brings beside the first.
func _rifle_button(into: Container, back: Callable) -> void:
	var gun := Profile.rifle_two()
	var b := _m._button("Second gun: %s" % Armory.weapon(gun).name if gun else "Second gun: buy one in the armory", func() -> void:
		Profile.next_rifle_two()
		handed.emit()
		back.call(), false, into)
	b.name = "rifle_two"
	b.disabled = gun == ""


## What there is to look forward to, for the report.
func _next_unlock() -> String:
	if Profile.seasoned and Profile.specialties.is_empty():
		var all: Array = Operation.table().specialties.map(func(r: Dictionary) -> String: return r.name)
		return "Your first specialty is free: %s or %s." % [", ".join(all.slice(0, -1)), all[-1]]
	var next := Profile.next_specialty()
	if next == "":
		return "You have every specialty there is so far. Commendations are kept for the next ones."
	var missing := Profile.specialty_price(next) - Profile.commendations
	var r := Operation.row("specialties", next)
	return "Next specialty: %s. %s." % [r.name, "You can get it now" if missing <= 0 else "%s to go" % praise(missing)]


func _offer(id: String, into: Container) -> void:
	var o := Operation.row("operations", id)
	var b := _m._button("", chosen.emit.bind(id), false, into)
	b.name = id
	b.custom_minimum_size = Vector2(440, 520)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 18)
	box.add_theme_constant_override("separation", 10)
	b.add_child(box)
	box.add_child(_m._label(o.name, 32))
	for i in 3:
		box.add_child(_round_line(o.rounds[i], ORDINALS[i]))
	var known := Operation.row("responses", o.known_for)
	box.add_child(_m._label("Enemy known for: %s" % known.name, 19, GOLD))
	box.add_child(_words(known.blurb, 16, DIM, 400))
	_let_through(box)


## A small picture of a level, with its name and how it is played.
func _round_line(plan: Array, what: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var p := TextureRect.new()
	p.texture = load("res://pictures/%s.jpg" % plan[0])
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.custom_minimum_size = Vector2(150, 92)
	row.add_child(p)
	var words := VBoxContainer.new()
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(_m._label(what, 15, DIM))
	words.add_child(_m._label(Levels.ALL[plan[0]].name, 21))
	words.add_child(_m._label(Modes.ALL[plan[1]].name, 16, DIM))
	return row


## Clicks go to the button behind.
func _let_through(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in c.get_children():
		_let_through(child)


func _words(text: String, px: int, color: Color, wide: int) -> Label:
	var l := _m._label(text, px, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = wide
	return l


## The stop between two rounds: what the last one brought, tools to buy, and the way on.
func show_stop(o: Operation, lost := false) -> void:
	_m._screen = show_stop.bind(o, lost)
	_m._clear()
	_m._darken(.80, .72)
	var last: Dictionary = o.results[-1]
	var under := "Round %d %s." % [o.results.size(), "won" if last.won else "lost"]
	if last.missed:
		under = "You were not there for round %d, so it brings you nothing." % o.results.size()
	elif last.quit:
		under = "You left round %d, so it counts as lost and brings no Supply." % o.results.size()
	else:
		under += "  It brought %d Supply%s." % [last.supply, _change(last.stake)]
	if o.specialty:
		under += "  Along: %s." % _names("specialties", o.along())
	_m._title("%s: resupply" % o.title(), under)
	var halves := _m._halves()
	var left := halves[0]
	left.add_child(_m._label("Supply  %d" % o.supply, 30, GOLD))
	left.add_child(_words("For this operation only. What is left at the end becomes $%d each." % Operation.table().supply.cash_each, 16, DIM, 560))
	for t: Dictionary in Operation.table().tools:
		_tool(o, t, left)
	var right := halves[1]
	right.add_child(_m._label("%s next" % ORDINALS[o.number()], 30))
	right.add_child(_round_line(o.plan(), Modes.goal(o.plan()[1]) if o.plan()[1] == "points" else "First team to %d kills wins." % Operation.table().limits.kills))
	right.add_child(_m._label("Your own design: it pays money only" if o.id == Operation.OWN else "You hold %s" % praise(o.held), 22, GOLD))
	for road: String in o.roads():
		_road(o, road, right)
	if _guest():
		_wait_for_host(o, right)
	elif _m.session.active():
		_who_is_ready(right)
	if o.stage == "resupply_2" and not _guest():
		_m._button("Withdraw and keep %s" % praise(o.held) if o.held else "End it here", func() -> void:
			if o.withdraw():
				Profile.keep_operation(o)
				show_report(o), false, right)
	_m._gap(4)
	var foot := _m._row()
	_m._armory_button(foot)
	for gun: String in [Profile.equipped]:
		var many := Profile.setup_count(gun)
		if many > 1:
			_m._button("%s: setup %d of %d" % [Armory.weapon(gun).name, Profile.setup_at(gun) + 1, many], func() -> void:
				Profile.use_setup(gun, (Profile.setup_at(gun) + 1) % many)
				handed.emit()
				Sfx.play_ui("mag_in", -10)
				show_stop(o, lost), false, foot).name = "setup"
	if "two_rifles" in o.along():
		_rifle_button(foot, show_stop.bind(o, lost))
	if _guest():
		_m._button("Leave the game", _m.session.leave, false, foot)
		_m.show()
		return
	_m._button("Back to the lobby, go on later" if _m.session.active() else "Main menu, go on later", closed.emit, false, foot)
	_m._button("Sure? You lose what you hold" if _sure else "Give up", func() -> void:
		if not _sure:
			_sure = true
			show_stop(o, lost)
		elif o.give_up():
			Profile.keep_operation(o)
			show_report(o), false, foot)
	_m.show()


func _change(n: int) -> String:
	return "" if n == 0 else (" and %s" % praise(n) if n > 0 else " and cost you %s" % praise(-n))


func _tool(o: Operation, t: Dictionary, into: Container) -> void:
	var have: bool = t.id in o.tools
	var row := _m._row(into)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(_m._label(t.name, 22, GOOD if have else Color(.94, .95, .93)))
	var others := Profile.specialties.filter(func(s: String) -> bool: return s not in o.along() and Operation.goes_with(s, o.specialty))
	var none_left: bool = t.id == "second" and not have and others.is_empty()
	var more: String = t.blurb + _keys(t.id)
	if t.id == "second" and (have or none_left):
		more = "%s goes along as well" % Operation.row("specialties", o.second).name if have else "For when you own another one that can go with it. Commendations buy them"
	words.add_child(_words(more, 16, DIM, 400))
	var b := _m._button("Yours" if have else "%d Supply" % t.price, func() -> void:
		if t.id == "second":
			show_second(o)
		elif o.buy(t.id):
			Sfx.play_ui("level_up", -8)
			Profile.keep_operation(o)
			handed.emit()
			_sure = false
			show_stop(o), false, row)
	b.name = t.id
	b.disabled = none_left or not o.can_buy(t.id)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.x = 140


## Which of the others goes along from here on.
func show_second(o: Operation) -> void:
	_m._screen = show_second.bind(o)
	_m._clear()
	_m._darken(.76, .76)
	_m._title("Second specialty", "%d Supply, for the rest of this operation. It costs you what it always does." % Operation.row("tools", "second").price)
	var row := _m._row()
	row.add_theme_constant_override("separation", 22)
	for r: Dictionary in Operation.table().specialties:
		if r.id not in Profile.specialties or not Operation.goes_with(r.id, o.specialty):
			continue
		var box := _specialty_box(r, row, "device_2" if _has_device(o.specialty) else "device")
		_m._button("Take it along", func() -> void:
			if o.buy_second(r.id):
				Sfx.play_ui("level_up", -8)
				Profile.keep_operation(o)
				handed.emit()
			show_stop(o), true, box, false).name = "second_" + r.id
	_m._gap(6)
	_m._button("Back", show_stop.bind(o))
	_m.show()


func _has_device(id: String) -> bool:
	return Operation.row("specialties", id).has("carried")


func _keys(tool: String, device := "device") -> String:
	match tool:
		"pouch": return ". %s throws smoke, %s a flash" % [KeyBindings.key("special"), KeyBindings.key("use")]
		"plates": return ". %s fits one" % KeyBindings.key("plate")
		"decoy": return ". Hold and let go %s to throw it" % KeyBindings.key(device)
		"trade": return ". %s does it" % KeyBindings.key("trade")
		"second": return ""
		"beacon": return ". %s sets it up in front of you" % KeyBindings.key(device)
		"quiet", "two_rifles": return ""
		"sapper": return ". %s lays one in front of you" % KeyBindings.key(device)
		"spotter": return ". It happens by itself while you aim"
	return ". Hold %s to aim it" % KeyBindings.key("airstrike")


## A guest says when they are done.
func _wait_for_host(o: Operation, into: Container) -> void:
	var done := _ready_at == o.key + o.stage
	into.add_child(_m._label("%s hosts, and chooses the road for everyone." % _m.session.lobby.people[0].name, 17, DIM))
	_m._button("Ready. Not yet after all?" if done else "I am ready", func() -> void:
		_ready_at = "" if done else o.key + o.stage
		_m.session.send_ready(not done)
		show_stop(o), not done, into).name = "ready"


func _who_is_ready(into: Container) -> void:
	var others: Array = _m.session.lobby.people.slice(1)
	var waiting := others.filter(func(p: Dictionary) -> bool: return not p.ready).map(func(p: Dictionary) -> String: return p.name)
	if others:
		into.add_child(_m._label("Still choosing: %s" % ", ".join(waiting) if waiting else "Everyone is ready.", 19, GOLD if waiting else GOOD))


## One way on: what it can bring and cost, and what the enemy will do.
func _road(o: Operation, road: String, into: Container) -> void:
	var stake := o.risk(road)
	var b := _m._button("", went.emit.bind(road), road != "hard", into, road != "hard" and not _guest())
	b.name = road
	b.disabled = _guest()
	var ink := Color(.08, .07, .05) if road != "hard" and not _guest() else Color(.94, .95, .93)
	var soft := Color(ink, .85)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	box.add_theme_constant_override("separation", 1)
	b.add_child(box)
	box.add_child(_m._label({"safe": "Safe road" if o.id != Operation.OWN else "Play round 2", "hard": "Hard road", "final": "Play the final"}[road], 23, ink))
	var risk := mini(o.held, -stake[1])
	if o.id != Operation.OWN:
		box.add_child(_m._label("Win and gain %s.  Lose and %s" % [praise(stake[0]), "give back %d" % risk if risk else "it costs nothing"], 17, soft))
	var new := o.answers(road)
	var lines := []
	for id: String in new:
		var r := Operation.row("responses", id)
		lines.append("%s: %s. %s" % [r.name, r.blurb, r.opens])
	if new.is_empty() and o.id != Operation.OWN:
		lines.append("The enemy changes nothing%s" % ("" if o.way() or road == "hard" else ", as they won"))
	if o.responses:
		lines.append("Still: %s" % " and ".join(o.responses.map(func(id: String) -> String: return Operation.row("responses", id).name)))
	for l: String in lines:
		box.add_child(_words(l, 15, soft, 540))
	b.custom_minimum_size.y = (84 if o.id != Operation.OWN else 60) + 42 * new.size() + (22 if new.is_empty() and o.id != Operation.OWN else 0) + (22 if o.responses else 0)
	_let_through(box)


func show_report(o: Operation) -> void:
	_m._screen = show_report.bind(o)
	_m._clear()
	_m._darken(.80, .72)
	var pay := o.payout()
	_m._title("%s: report" % o.title(), "Your specialt%s: %s." % ["ies" if o.second else "y", _names("specialties", o.along())] if o.along() else "")
	for i in o.results.size():
		var r: Dictionary = o.results[i]
		var plan: Array = o.about().rounds[i]
		var line := _m._row()
		line.add_theme_constant_override("separation", 26)
		var outcome := _m._label("Missed" if r.missed else "Left" if r.quit else "Won" if r.won else "Lost", 24, GOOD if r.won else BAD)
		outcome.custom_minimum_size.x = 84
		line.add_child(outcome)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		line.add_child(words)
		words.add_child(_m._label("%s:  %s on %s,  %d kill%s" % [ORDINALS[i], Modes.ALL[plan[1]].name, Levels.ALL[plan[0]].name, r.kills, "" if r.kills == 1 else "s"], 20))
		var parts := []
		if r.tools:
			parts.append("You brought %s." % _names("tools", r.tools))
		if r.responses:
			parts.append("They brought %s." % _names("responses", r.responses))
		if parts:
			words.add_child(_m._label("  ".join(parts), 16, DIM))
	_m._gap(8)
	var got := [] if o.id == Operation.OWN else [praise(pay.commendations)]
	if pay.money or got.is_empty():
		got.append("%s for %d Supply left" % [Money.text(pay.money), o.supply])
	_m._box.add_child(_m._label("+" + ",  ".join(got), 28, GOLD))
	_m._box.add_child(_m._label("You have %s in all.  %s" % [praise(Profile.commendations), _next_unlock()], 20))
	_m._box.add_child(_m._label("On the table next: %s." % ",  ".join(Profile.offers.map(func(id: String) -> String:
		var next := Operation.row("operations", id)
		return "%s (%s)" % [next.name, Operation.row("responses", next.known_for).name])), 18, DIM))
	_m._gap(8)
	specialty_button(_m._box, show_report.bind(o))
	if not _guest():
		_m._button("Choose the next operation", func() -> void:
			Profile.close_operation()
			opened.emit(), not _any_to_get())
	_m._button("Back to the lobby" if _m.session.active() else "Main menu", func() -> void:
		Profile.close_operation()
		closed.emit())
	_m.show()


func _names(group: String, ids: Array) -> String:
	return " and ".join(ids.map(func(id: String) -> String: return Operation.row(group, id).name.to_lower()))
