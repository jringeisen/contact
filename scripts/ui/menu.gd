class_name Menu
extends Control
## Start, pause and end-of-round screens, with settings.

signal play_pressed
signal resume_pressed
signal quit_round_pressed
signal armory_pressed
signal level_picked
signal card_changed  ## what others see of the player, see Ranks

var session: Session
var operations := OperationScreens.new(self)
var operation_on := Callable()  ## gives the operation being played, or null
var _shade := TextureRect.new()  ## darkens the level behind the menu
var _margin := MarginContainer.new()
var _box: VBoxContainer
var _found: VBoxContainer  ## games on this network, while looking for one
var _version: HBoxContainer  ## the version, and the button to update
var _progress: ProgressBar  ## while updating or moving
var _progress_text: Label
var _screen := Callable()  ## rebuilds what is showing
var _came := "-"  ## the screen that faded in last
var _asking := []  ## waiting for a new key: the action, which of its keys, and the screen to go back to


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.texture = GradientTexture2D.new()
	_shade.texture.gradient = Gradient.new()
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_margin.add_theme_constant_override("margin_left", 110)
	for side: String in ["right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, 24)
	add_child(_margin)
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.custom_minimum_size.x = 460
	_box.add_theme_constant_override("separation", 12)
	_margin.add_child(_box)
	_margin.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	Updates.found.connect(_fill_version)
	Updates.progressed.connect(_show_progress)


## Fills the height of the screen. A screen with too much on it is drawn smaller, so that nothing is cut off.
func _fit() -> void:
	var need := _margin.get_combined_minimum_size()
	var share := minf(1, minf(size.x / need.x, size.y / need.y))
	_margin.scale = Vector2.ONE * share
	_margin.size = Vector2(need.x, size.y / share)


## Darkens the level behind evenly, or on the left more than on the right.
func _darken(left: float, right: float) -> void:
	var g: Gradient = (_shade.texture as GradientTexture2D).gradient
	g.set_color(0, Color(.03, .035, .04, left))
	g.set_color(1, Color(.03, .035, .04, right))


## For a screen with one column: the level stays in view beside it.
func _shade_side() -> void:
	_darken(.86, .12)


func _clear() -> void:
	_darken(.62, .62)
	_come_in()
	_asking = []
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


## Another screen than before fades in. The same one with new values does not, or it would blink.
func _come_in() -> void:
	var screen := "%s" % [_screen.get_method()] if _screen.is_valid() else ""
	if screen == _came:
		return
	_came = screen
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, .1)


## Shows the last screen again, with current values.
func refresh() -> void:
	if _screen.is_valid():
		_screen.call()


## Only what a player does next. How the round is set up and the settings have screens of their own.
func show_start() -> void:
	_screen = show_start
	_clear()
	_shade_side()
	_box.add_child(_label("CONTACT", 104))
	_gap(10)
	_match_card()
	_button("Play", show_sides.bind(show_start), true).custom_minimum_size.y = 64
	_gap(10)
	_button("Operation" if Profile.operation == null else "Go on with %s" % Profile.operation.title(), operations.opened.emit)
	_button("Play together", show_together)
	_armory_button()
	_button("Rank and badges", show_record.bind(show_start))
	_button("Settings and controls", show_settings.bind(show_start))
	_gap(10)
	_version_line()
	var last := _row()
	last.add_theme_constant_override("separation", 28)
	_quiet_button("Credits", show_credits, last)
	_quiet_button("Quit", get_tree().quit, last)
	show()


## What the next round is. Pressing it changes that.
func _match_card() -> void:
	var b := _button("", show_match)
	b.name = "match"
	b.custom_minimum_size = Vector2(580, 92)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 18)
	b.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(_label(Levels.ALL[Settings.level].name, 26))
	words.add_child(_label("%s,  %s" % [Modes.ALL[Settings.kind()].name, _against()], 18, Color(.8, .82, .8)))
	row.add_child(_label("Change", 18, Color(.96, .76, .36)))
	for c: Control in [row, words] + row.get_children() + words.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE


## How many take part, in a few words.
func _against() -> String:
	match Settings.kind():
		"royale": return "%d squads of %d" % [Royale.SQUADS, Royale.SQUAD]
		"walk": return "nobody else"
	return "%d against %d" % [Settings.teammates + 1, Settings.enemies]


## Level, mode and bots for the next round. The level is only built on leaving, so looking through them is quick.
func show_match(on_mode := false) -> void:
	_screen = show_match.bind(on_mode)
	_clear()
	_darken(.76, .76)
	_title("Set up the match", Modes.goal(Settings.kind()))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_box.add_child(grid)
	for id: String in Levels.ALL:
		var b := _level_tile(id, grid)
		if id == Settings.level and not on_mode:
			b.grab_focus.call_deferred()
	_gap(4)
	var modes := _row()
	for id: String in Levels.modes(Settings.level):
		var b := _button(Modes.ALL[id].name, _set_up.bind("mode", id), false, modes)
		_mark(b, id == Settings.kind())
		if id == Settings.kind() and on_mode:
			b.grab_focus.call_deferred()
	if Settings.kind() == "royale":
		_note(_crowd())
	elif Settings.kind() != "walk":
		var bots := _row()
		bots.add_theme_constant_override("separation", 40)
		for one: Array in [["Enemies", "enemies", 1, 6], ["Teammates", "teammates", 0, 5]]:
			_slider(one[0], one[1], one[2], one[3], 1, func(v: float) -> String: return str(int(v)), [], bots, 100)
	if Settings.kind() != "walk":
		_slider("Bot skill", "bot_skill", 0, 1, .1, func(v: float) -> String: return "%d%%" % roundi(v * 100), [], _box, 100)
	_gap(4)
	_button("Done", func() -> void:
		show_start()
		level_picked.emit(), true, _box, false)
	show()


func _set_up(key: String, to: String) -> void:
	Settings.set(key, to)
	Settings.save()
	show_match(key == "mode")


## A small card for a level: its picture from edge to edge, and its name.
func _level_tile(id: String, into: Container) -> Button:
	var b := _button("", _set_up.bind("level", id), false, into)
	b.name = id
	b.custom_minimum_size = Vector2(264, 188)
	b.tooltip_text = Levels.ALL[id].about
	_mark(b, id == Settings.level)
	var picture := TextureRect.new()
	picture.texture = load("res://pictures/%s.jpg" % id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 3)
	picture.offset_bottom = -40
	b.add_child(picture)
	var l := _label(Levels.ALL[id].name, 19)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	l.offset_top = -35
	l.offset_bottom = -7
	b.add_child(l)
	for c: Control in [picture, l]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
	return b


## An amber edge round the one that is chosen.
func _mark(b: Button, on: bool) -> void:
	if not on:
		return
	for state: String in ["normal", "hover", "pressed"]:
		var s: StyleBoxFlat = b.get_theme_stylebox(state)
		s.set_border_width_all(3)
		s.border_color = Color(.86, .56, .17)


## Settings, and what every key does.
func show_settings(back := show_start) -> void:
	_screen = show_settings.bind(back)
	_clear()
	_darken(.76, .76)
	_title("Settings and controls", "")
	var halves := _halves()
	_settings(halves[0])
	_keys_table(halves[1])
	_note("Ladder: walk into it to climb, back away to go down. Kills in a row earn support: recon at 3, airstrike at 5, helicopter at 7 and artillery at 10.")
	_gap(4)
	_button("Back", back)
	show()


func _keys_table(into: Container) -> void:
	_heading("Controls", true, into)
	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation", 18)
	table.add_theme_constant_override("v_separation", 6)
	into.add_child(table)
	var actions := KeyBindings.ACTIONS.keys()
	var half := ceili(actions.size() / 2.0)
	for i in half * 2:  # down the left side first, then the right
		@warning_ignore("integer_division")
		var at := i / 2 + (i % 2) * half
		if at >= actions.size():
			break
		table.add_child(_label(KeyBindings.ACTIONS[actions[at]].name, 17, Color(.8, .82, .8)))
		table.add_child(_label(KeyBindings.every(actions[at]), 17))


## This version and, when a newer one is out, the button to get it.
func _version_line() -> void:
	_version = _row()
	_fill_version()
	Updates.look()


func _fill_version() -> void:
	if not is_instance_valid(_version):
		return
	for c in _version.get_children():
		_version.remove_child(c)
		c.queue_free()
	var out: String = Updates.newest.get("version", "")
	var text := Updates.news if Updates.news else "Version %s" % Session.version()
	Updates.news = ""
	var l := _label("%s.  Version %s is out." % [text, out] if out else text, 18, Color(.8, .82, .8))
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	_version.add_child(l)
	if out:
		var b := _button("Update Now", show_move if Updates.misplaced() else show_update, true, _version, false)
		b.size_flags_horizontal = SIZE_SHRINK_BEGIN
		b.custom_minimum_size = Vector2(170, 44)
		b.add_theme_font_size_override("font_size", 19)


## Gets the newest version. The game restarts at the end.
func show_update() -> void:
	_show_work("Updating", "To version %s. The game restarts by itself when it is done." % Updates.newest.version)
	_button("Cancel", func() -> void:
		Updates.cancel()
		show_start())
	_try(Updates.update, "Not updated", show_update)


## Offers to put the game in the Applications folder, where it can update itself.
func show_move() -> void:
	_screen = show_move
	_clear()
	var there := await Updates.installed()
	if _screen != show_move:
		return
	_clear()
	var move := func() -> void:
		_show_work("Moving to Applications", "The game opens again by itself when it is done.")
		_try(Updates.move, "Not moved", show_move)
	if there and not Updates.newer(Session.version(), there.version):
		_title("Already in Applications", "Version %s is in your Applications folder. This is the copy you downloaded, version %s." % [there.version, Session.version()])
		_button("Open the one in Applications", func() -> void:
			_show_work("Opening", "This copy closes and the other one opens.")
			_try(Updates.open_installed, "Not opened", show_move), true)
		if there.version == Session.version():  # it may be a test build, or damaged
			_button("Replace it with this copy", move)
	else:
		_title("Move to Applications?", "Contact can only update itself from your Applications folder." +
				(" The older version %s there is replaced." % there.version if there else ""))
		_button("Move to Applications", move, true)
	_note("Your money, guns and settings stay as they are.")
	_button("Not now", show_start)
	show()


## A screen with a bar, for something that ends with a restart.
func _show_work(title: String, under: String) -> void:
	_screen = Callable()
	_clear()
	_title(title, under)
	_progress_text = _label("", 18, Color(.8, .82, .8))
	_box.add_child(_progress_text)
	_progress = _bar(14)
	_progress.custom_minimum_size.x = 700
	_box.add_child(_progress)
	_gap(8)
	show()


func _bar(high: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1
	bar.step = .001
	bar.show_percentage = false
	bar.custom_minimum_size.y = high
	for part: Array in [["background", Color(.20, .22, .23, .9)], ["fill", Color(.86, .56, .17)]]:
		var s := StyleBoxFlat.new()
		s.bg_color = part[1]
		s.set_corner_radius_all(3)
		bar.add_theme_stylebox_override(part[0], s)
	return bar


func _show_progress(what: String, share: float) -> void:
	if is_instance_valid(_progress):
		_progress_text.text = what
		_progress.indeterminate = share < 0
		_progress.value = share


## Starts it, and says so if it fails.
func _try(work: Callable, title: String, again: Callable) -> void:
	for c in Updates.failed.get_connections():
		Updates.failed.disconnect(c.callable)
	Updates.failed.connect(func(why: String) -> void:
		_screen = Callable()
		_clear()
		_title(title, why)
		_note("The game you have is unchanged and still works.")
		_button("Try again", again, true)
		_button("Open the download page", OS.shell_open.bind(Updates.PAGE))
		_button("Back", show_start), CONNECT_ONE_SHOT)
	work.call()


## The artists whose models are in the game, which their license requires, and who made the recordings.
func show_credits() -> void:
	_screen = show_credits
	_clear()
	var credits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/credits.json"))
	_title("Credits", "Gun, soldier and vehicle models, changed for this game. License: %s, %s" % [credits.license, credits.license_url])
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1200, 600)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	_box.add_child(scroll)
	for m: Dictionary in credits.models:
		list.add_child(_label("%s:  \"%s\" by %s" % [m.gun, m.title, m.author], 19))
		list.add_child(_label("%s.  %s" % [m.changes, m.url], 13, Color(.70, .73, .71)))
	for r: Dictionary in credits.sounds:
		list.add_child(_label("Sounds:  \"%s\" by %s" % [r.title, r.author], 19))
		list.add_child(_label("%s. Public domain (CC0).  %s" % [r.use, r.url], 13, Color(.70, .73, .71)))
	list.add_child(_label("Movement:  Carnegie Mellon University motion capture database", 19))
	list.add_child(_label(credits.motion, 13, Color(.70, .73, .71)))
	list.add_child(_label("Lettering:  Barlow by Jeremy Tribby", 19))
	list.add_child(_label(credits.lettering, 13, Color(.70, .73, .71)))
	list.add_child(_label("Surfaces:  Poly Haven", 19))
	list.add_child(_label(credits.surfaces, 13, Color(.70, .73, .71)))
	list.add_child(_label(credits.objects, 13, Color(.70, .73, .71)))
	for line: Label in list.get_children():
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gap(4)
	_button("Back", show_start)
	show()


## Which side to fight for. Picking one starts the round.
func show_sides(back := show_start) -> void:
	_screen = show_sides.bind(back)
	_clear()
	_title("Choose your side", "Your team fights as this side, against the other.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_box.add_child(row)
	for side: String in Sides.ALL:
		row.add_child(_side_card(side))
	_gap(8)
	_button("Back", back)
	show()


## Which level to play. Picking one goes back.
func show_levels(back := show_start) -> void:
	_screen = show_levels.bind(back)
	_clear()
	_title("Choose a level", "")
	var row := GridContainer.new()
	row.columns = 4
	row.add_theme_constant_override("h_separation", 18)
	row.add_theme_constant_override("v_separation", 18)
	_box.add_child(row)
	for id: String in Levels.ALL:
		var info: Dictionary = Levels.ALL[id]
		var b := _card(id, Vector2(332, 276), "res://pictures/%s.jpg" % id, info.name, info.about)
		row.add_child(b)
		b.pressed.connect(func() -> void:
			Settings.level = id
			Settings.save()
			back.call()
			level_picked.emit())
		if id == Settings.level:
			b.grab_focus.call_deferred()
	_gap(8)
	_button("Back", back)
	show()


func _level_button(back: Callable, into: Container = _box) -> void:
	_button("Level: %s" % Levels.ALL[Settings.level].name, show_levels.bind(back), false, into)


func _crowd() -> String:
	return "%d soldiers in %d squads of %d. Bots fill every place." % [Royale.SQUADS * Royale.SQUAD, Royale.SQUADS, Royale.SQUAD]


## Goes on to the next kind of round. Lobbies hear of it.
func _mode_button(back: Callable, into: Container = _box) -> void:
	_button("Mode: %s" % Modes.ALL[Settings.kind()].name, func() -> void:
		Settings.mode = Modes.after(Settings.kind(), Settings.level)
		Settings.save()
		if session.hosting:
			session.share_lobby()
		back.call(), false, into)


func _side_card(side: String) -> Button:
	var info: Dictionary = Sides.ALL[side]
	var b := _card(side, Vector2(300, 470), "res://models/%s_card.png" % info.model, info.name, info.unit)
	b.pressed.connect(func() -> void:
		Settings.side = side
		Settings.save()
		play_pressed.emit())
	if side == Settings.side:
		b.grab_focus.call_deferred()
	return b


## A large button with a picture above two lines.
func _card(id: String, size_: Vector2, image: String, title: String, line_: String) -> Button:
	var b := Button.new()
	b.name = id
	b.custom_minimum_size = size_
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(3)
		s.bg_color = Color(.28, .30, .31, .95) if state == "hover" else Color(.20, .22, .23, .9)
		if state == "focus":
			s.draw_center = false
			s.set_border_width_all(3)
			s.border_color = Color(.86, .56, .17)
		b.add_theme_stylebox_override(state, s)
	var picture := TextureRect.new()
	picture.texture = load(image)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_top = 12
	picture.offset_bottom = -92
	b.add_child(picture)
	for line: Array in [[title, 26, Color(.94, .95, .93), -84], [line_, 18, Color(.8, .82, .8), -46]]:
		var l := _label(line[0], line[1], line[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = line[3]
		l.offset_bottom = line[3] + 36
		b.add_child(l)
	for c: Control in b.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func show_pause() -> void:
	_screen = show_pause
	_clear()
	_shade_side()
	_title("Paused" if not session.active() else "Menu", "" if not session.active() else "The round goes on without you.")
	_button("Resume", resume_pressed.emit, true).custom_minimum_size = Vector2(580, 64)
	_gap(10)
	_armory_button()
	_button("Settings and controls", show_settings.bind(show_pause))
	_button("Back to %s, for everyone" % ("resupply, which loses the round" if _in_operation() else "lobby") if session.hosting else "Leave round, which loses it" if _in_operation() else "Leave round", quit_round_pressed.emit)
	show()


## After Closing Ground: where the player's squad finished.
func show_placed(place: int, kills: int, earned: int, report := {}, squads := [], praise := 0, fresh := true) -> void:
	_screen = show_placed.bind(place, kills, earned, report, squads, praise, false)
	_clear()
	var how := "%s of %d squads. You had %d kill%s." % [_nth(place), Royale.SQUADS, kills, "" if kills == 1 else "s"]
	if praise:
		how += "  +%s." % OperationScreens.praise(praise)
	_title("Last squad standing" if place == 1 else "Your squad is out", how)
	_after_round(earned, report, squads, fresh)


static func _nth(n: int) -> String:
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n, "th")]


func show_end(won: bool, mine: int, theirs: int, kills: int, deaths: int, earned: int, report := {}, teams := [], fresh := true) -> void:
	_screen = show_end.bind(won, mine, theirs, kills, deaths, earned, report, teams, false)
	_clear()
	_title("You won" if won else "You lost", "%d to %d. You had %d kills and %d deaths." % [mine, theirs, kills, deaths])
	_after_round(earned, report, teams, fresh)


func _after_round(earned: int, report: Dictionary, teams: Array, fresh: bool) -> void:
	var halves := _halves()
	var left := halves[0]
	if report:
		_progress_made(report, left, fresh)
	left.add_child(_label("You earned %s this round." % Money.text(earned), 20, Color(.96, .76, .36)))
	if teams:
		var board := Scoreboard.new()
		board.fill(teams)
		halves[1].add_child(board)
	_what_next(left)
	show()


## After the live range: how the fights went, and nothing earned.
func show_practice(kills: int, deaths: int, went: Dictionary) -> void:
	_screen = show_practice.bind(kills, deaths, went)
	_clear()
	_title("Time is up", "You dropped %d and were dropped %d time%s." % [kills, deaths, "" if deaths == 1 else "s"])
	var lines := []
	if went.fights:
		lines.append("A new fight usually began after %.1f seconds." % went.between)
	if went.kills:
		lines.append("Your first hit usually came %.1f seconds before the kill." % went.to_kill)
	lines.append("Was that fun with nothing to earn? Would you play five more minutes?")
	for l: String in lines:
		_note(l)
	_what_next(_box)
	show()


## Whether the round going on, or just over, is part of one.
func _in_operation() -> bool:
	return operation_on.is_valid() and operation_on.call() != null


## The way on from the end of a round.
func _what_next(left: Container) -> void:
	if _in_operation():
		_button(OperationScreens.next_step(operation_on.call()), quit_round_pressed.emit, true, left)
		return
	if session.active() and not session.hosting:
		left.add_child(_label("Waiting for the host to start the next round.", 20))
		var own := _row(left)
		_armory_button(own)
		_button("Rank and badges", show_record.bind(_screen), false, own)
		_button("Leave", quit_round_pressed.emit, false, left)
	else:
		_button("Play again", play_pressed.emit, true, left)
		var what := _row(left)
		_level_button(_screen, what)
		_mode_button(_screen, what)
		var own := _row(left)
		_armory_button(own)
		_button("Rank and badges", show_record.bind(_screen), false, own)
		var last := _row(left)
		if not session.hosting:
			_button("Change side", show_sides.bind(_screen), false, last)
		_button("Back to lobby" if session.hosting else "Main menu", quit_round_pressed.emit, false, last)


## The player's rank, how far it is to the next one, and what this round did for it; see Tally.report.
func _progress_made(report: Dictionary, into: Container, fresh: bool) -> void:
	var step := Ranks.step_for(report.after)
	var up := step - Ranks.step_for(report.before)
	var bar := _rank_line(report.after, 92, into, "Promoted to %s" % Ranks.title(step) if up else "")
	if fresh:
		var to := bar.value
		bar.value = 0.0 if up else Ranks.share(report.before)
		var tw := bar.create_tween()
		tw.tween_interval(.4)
		tw.tween_property(bar, "value", to, 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", 20)
	table.add_theme_constant_override("v_separation", 1)
	into.add_child(table)
	for key: String in Ranks.table().earn:
		if report.gained.has(key):
			var row: Array = report.gained[key]
			var what := _label(Ranks.table().earn_names[key] + ("  x%d" % row[0] if row[0] > 1 else ""), 17, Color(.8, .82, .8))
			what.size_flags_horizontal = SIZE_EXPAND_FILL
			table.add_child(what)
			var xp := _label("+%s XP" % _number(row[1]), 17)
			xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			table.add_child(xp)
	var best := {}  # only the highest tier of each
	for b: Array in report.badges:
		best[b[0]] = b[1]
	if best:
		into.add_child(_label("New badge" if best.size() == 1 else "New badges", 18, Color(.96, .76, .36)))
		var won := HFlowContainer.new()
		won.add_theme_constant_override("h_separation", 16)
		into.add_child(won)
		for id: String in best:
			var one := HBoxContainer.new()
			won.add_child(one)
			one.add_child(Insignia.shown(Insignia.badge(id, best[id]), 44))
			one.add_child(_label("%s, %s" % [Ranks.badge(id).name, Ranks.TIERS[best[id]].to_lower()], 17))


## A rank's picture and name, with a bar to the next. Returns the bar.
func _rank_line(xp: int, px: float, into: Container, title := "") -> ProgressBar:
	var step := Ranks.step_for(xp)
	var row := _row(into)
	row.add_theme_constant_override("separation", 18)
	row.add_child(Insignia.shown(Insignia.rank(step), px))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(_label(title if title else Ranks.title(step), 26, Color(.96, .76, .36) if title else Color(.94, .95, .93)))
	var bar := _bar(10)
	bar.value = Ranks.share(xp)
	words.add_child(bar)
	words.add_child(_label("The highest rank there is" if step == Ranks.top_step() else "%s XP to %s" % [_number(Ranks.xp_at(step + 1) - xp), Ranks.title(step + 1)], 17, Color(.8, .82, .8)))
	return bar


static func _number(n: int) -> String:
	return Money.text(n).trim_prefix("$")


## The player's rank, all the ranks, and the badges, of which they pick the ones others see.
func show_record(back := show_start) -> void:
	_screen = show_record.bind(back)
	_clear()
	_title("Rank and badges", "Everything you do in a round counts. For show only: it never makes anyone stronger.")
	_rank_line(Profile.rank_xp, 100, _box)
	var all := _row()
	all.add_theme_constant_override("separation", 6)
	var grades := int(Ranks.table().grades)
	for n: int in Ranks.table().ranks.size():
		var reached := Profile.rank() >= n * grades
		var one := VBoxContainer.new()
		one.size_flags_horizontal = SIZE_EXPAND_FILL
		one.modulate.a = 1.0 if reached else .38
		all.add_child(one)
		var picture := Insignia.shown(Insignia.rank(n * grades), 48)
		picture.size_flags_horizontal = SIZE_SHRINK_CENTER
		one.add_child(picture)
		var named := _label(Ranks.table().ranks[n], 14)
		named.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		named.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		named.custom_minimum_size.x = 112
		one.add_child(named)
	_gap(2)
	_box.add_child(_label("Badges   Pick up to %d that others see beside your name" % int(Ranks.table().most_shown), 20, Color(.96, .76, .36)))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_box.add_child(grid)
	for b: Dictionary in Ranks.table().badges:
		grid.add_child(_badge_card(b))
	_gap(2)
	_button("Back", back)
	show()


func _badge_card(b: Dictionary) -> Button:
	var id: String = b.id
	var tier := Profile.badge_tier(id)
	var count := int(Profile.feats.get(id, 0))
	var on := id in Profile.shown
	var card := _button("", func() -> void:
		Profile.toggle_shown(id)
		card_changed.emit()
		refresh(), false, _box)
	_box.remove_child(card)
	card.name = id
	card.disabled = tier == 0
	card.custom_minimum_size = Vector2(334, 106)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(3)
		s.bg_color = Color(.28, .30, .31, .95) if state == "hover" else Color(.20, .22, .23, .9 if tier else .55)
		if on:
			s.set_border_width_all(2)
			s.border_color = Color(.86, .56, .17)
		card.add_theme_stylebox_override(state, s)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 10)
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.add_child(Insignia.shown(Insignia.badge(id, tier), 72))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 1)
	row.add_child(words)
	words.add_child(_label(b.name + ("   shown" if on else ""), 19, Color(.96, .76, .36) if on else Color(.94, .95, .93)))
	var about := _label(b.about, 14, Color(.8, .82, .8))
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(about)
	words.add_child(_label("Gold.  %s" % _number(count) if tier == 3 else "%s of %s for %s" % [_number(count), _number(b.need[tier]), Ranks.TIERS[tier + 1].to_lower()], 14, Color(.94, .95, .93)))
	for c: Control in [row, words] + row.get_children() + words.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE
	return card


## Host a game or join one.
func show_together(problem := "") -> void:
	_screen = show_together.bind(problem)
	_clear()
	_title("Play together", "One of you hosts and the others join. Everyone needs version %s." % Session.version())
	if problem:
		_note(problem, Color(.95, .55, .40))
		Updates.look(true)  # it may be that a new version is out
	_version_line()
	var name_box := _field("Your name", Settings.player_name, 16)
	name_box.text_changed.connect(func(t: String) -> void: Settings.player_name = t)
	_button("Host a game", func() -> void:
		Settings.save()
		var wrong := session.host()
		if wrong:
			show_together(wrong)
		else:
			show_lobby(), true)
	_gap(10)
	_box.add_child(_label("Games on this Wi-Fi", 22))
	_found = VBoxContainer.new()
	_box.add_child(_found)
	if not session.finder.changed.is_connected(_list_found):
		session.finder.changed.connect(_list_found)
	session.finder.look()
	_list_found()
	_gap(10)
	var code := _field("Or enter a code", "", 14)
	code.placeholder_text = "XXXXX-XXXXX"
	var go := func() -> void:
		var to := Invite.decode(code.text)
		if to.is_empty():
			show_together("That is not a code. It has ten letters and digits, like 1A2B3-C4D5E.")
		else:
			_join(to, "the host")
	code.text_submitted.connect(func(_t: String) -> void: go.call())
	_button("Join with code", go)
	_gap(10)
	_button("Back", show_start)
	show()


func _list_found() -> void:
	if not is_instance_valid(_found):
		return
	for c in _found.get_children():
		_found.remove_child(c)
		c.queue_free()
	for g: Dictionary in session.finder.games.values():
		_button("Join %s" % g.name, _join.bind(g, g.name), false, _found)
	if session.finder.games.is_empty():
		_found.add_child(_label("Looking…  If macOS asks about devices on your local network, allow it.", 16, Color(.8, .82, .8)))


func _join(to: Dictionary, host_name: String) -> void:
	Settings.save()
	_screen = Callable()
	_clear()
	_title("Joining", "Connecting to %s…" % host_name)
	_button("Cancel", session.leave)
	session.join(to.address, to.port, to.key)


## Who is here and what will be played. Only the host can change it.
func show_lobby() -> void:
	_screen = show_lobby
	_clear()
	var l := session.lobby
	var host := session.hosting
	_title("Lobby", "%s hosts." % l.people[0].name if not host else "Your friends join you here.")
	if host:
		if session.code:
			_note("Same Wi-Fi: they open Play together and pick your name, or enter %s" % session.code)
		if session.far_code:
			_note("Somewhere else: they enter %s" % session.far_code, Color(.96, .76, .36))
			_button("Copy that code", func() -> void: DisplayServer.clipboard_set(session.far_code))
		elif session.far_state:
			_note(session.far_state)
		if not session.far_code and session.far_state != "Asking your router…":
			_button("Invite someone on another network", session.open_to_internet)
		_gap(6)
	var side: String = l.side
	var teams := _row()
	for team in (1 if l.together else 2):
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.custom_minimum_size.x = 0 if l.together else 440
		teams.add_child(column)
		var info: Dictionary = Sides.ALL[side if team == 0 else Sides.other(side)]
		column.add_child(_label(info.name, 22, Color(.96, .76, .36)))
		for i in l.people.size():
			if int(l.people[i].team) != team:
				continue
			var row := _row(column)
			var card := Ranks.allowed_card(l.people[i].get("card"))
			if card:
				row.add_child(Insignia.shown(Insignia.rank(card.rank), 34))
			if host and not l.together:
				_button("%s   (switch team)" % l.people[i].name, session.switch_team.bind(i), false, row)
			else:
				row.add_child(_label(l.people[i].name, 20))
			for b: Array in card.get("badges", []):
				row.add_child(Insignia.shown(Insignia.badge(b[0], b[1]), 32))
	_gap(6)
	if host:
		var choices := _row()
		_button("Playing: together against bots" if l.together else "Playing: against each other", func() -> void:
			Settings.together = not Settings.together
			Settings.save()
			session.share_lobby(), false, choices)
		_button("%s: %s" % ["Your side" if l.together else "First team", Sides.ALL[side].name], func() -> void:
			Settings.side = Sides.other(Settings.side)
			Settings.save()
			session.share_lobby(), false, choices)
		var what := _row()
		_level_button(show_lobby, what)
		_mode_button(show_lobby, what)
		if Settings.kind() == "royale":
			_note(_crowd())
		elif l.together:
			_slider("Enemies", "enemies", 1, 6, 1, func(v: float) -> String: return str(int(v)))
			_slider("Bot teammates", "teammates", 0, 5, 1, func(v: float) -> String: return str(int(v)))
		else:
			_slider("Bots on each team", "bots_each", 0, 5, 1, func(v: float) -> String: return str(int(v)))
		_slider("Bot skill", "bot_skill", 0, 1, .1, func(v: float) -> String: return "%d%%" % roundi(v * 100))
		_gap(6)
		var start := _row()
		_button("Start", play_pressed.emit, true, start)
		if l.together:
			_button("Play an operation" if Profile.operation == null else "Go on with %s" % Profile.operation.title(), operations.opened.emit, false, start)
	else:
		_note("You play together against bots." if l.together else "You play against each other.")
		_note("Level: %s." % Levels.ALL[Levels.known(l.level)].name)
		_note("%s. %s" % [Modes.ALL[Modes.known(l.mode)].name, Modes.goal(Modes.known(l.mode))])
		_note("A round is on. You join the next one." if l.playing else "Waiting for the host to start.")
	var last := _row()
	if l.together and not host:
		operations.specialty_button(last, show_lobby)
	_armory_button(last)
	_button("Rank and badges", show_record.bind(show_lobby), false, last)
	_button("Close the game" if host else "Leave", session.leave, false, last)
	show()


func at_lobby() -> bool:
	return visible and _screen == show_lobby


## Redraws the lobby if it is showing, or the stop of an operation, which says who is ready.
func refresh_lobby() -> void:
	if session.in_lobby() and (at_lobby() or session.hosting and operations.showing()):
		_screen.call()


func _note(text: String, color := Color(.8, .82, .8)) -> void:
	var l := _label(text, 18, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 700
	_box.add_child(l)


func _field(text: String, value: String, longest: int) -> LineEdit:
	var row := HBoxContainer.new()
	var l := _label(text, 18)
	l.custom_minimum_size.x = 170
	var e := LineEdit.new()
	e.text = value
	e.max_length = longest
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", 20)
	row.add_child(l)
	row.add_child(e)
	_box.add_child(row)
	return e


func show_loading() -> void:
	_clear()
	_title("Contact", "Building the level…")
	show()


func _armory_button(into: Container = _box) -> void:
	_button("Armory   %s" % Money.text(Profile.money), armory_pressed.emit, false, into)


func _row(into: Container = _box) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	into.add_child(row)
	return row


## Two columns side by side: what to do on the left, settings on the right.
func _halves() -> Array[VBoxContainer]:
	var row := _row()
	row.add_theme_constant_override("separation", 56)
	var both: Array[VBoxContainer] = []
	for i in 2:
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 580
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 12)
		row.add_child(column)
		both.append(column)
	return both


func _label(text: String, px: int, color := Color(.94, .95, .93)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if px >= Lettering.LARGE:
		l.add_theme_font_override("font", Lettering.large())
	return l


func _title(text: String, under: String) -> void:
	_box.add_child(_label(text, 72))
	if under:
		_box.add_child(_label(under, 20, Color(.8, .82, .8)))
	_gap(14)


func _gap(px: int) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = px
	_box.add_child(c)


func _button(text: String, action: Callable, primary := false, into: Container = _box, take_focus := primary) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54 if primary else 44)
	b.add_theme_font_size_override("font_size", 28 if primary else 19)
	if primary:
		b.add_theme_font_override("font", Lettering.large())
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(2)
		var base := Color(.86, .56, .17) if primary else Color(.235, .26, .275, .86)
		s.bg_color = base.lightened(.12) if state == "hover" else base.darkened(.15) if state == "pressed" else base
		if state in ["hover", "pressed"] and not primary:  # an amber edge under the pointer
			s.border_width_left = 4
			s.border_color = Color(.86, .56, .17)
		if state == "focus":
			s.draw_center = false
			s.set_border_width_all(2)
			s.border_color = Color(.94, .95, .93)
		b.add_theme_stylebox_override(state, s)
	if primary:
		for n: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(n, Color(.08, .07, .05))
	if action.is_valid():
		b.pressed.connect(action)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	into.add_child(b)
	if take_focus:
		(func() -> void:
			if is_instance_valid(b) and b.is_inside_tree():
				b.grab_focus()).call_deferred()
	return b


## A button that is only words, for what is seldom needed.
func _quiet_button(text: String, action: Callable, into: Container) -> void:
	var b := _button(text, action, false, into)
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	b.custom_minimum_size.y = 36
	b.add_theme_color_override("font_color", Color(.8, .82, .8))
	for state: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _settings(into: Container) -> void:
	_heading("Settings", false, into)
	_slider("Mouse sensitivity", "sensitivity", .1, 3, .05, func(v: float) -> String: return "%.2f" % v, [], into)
	_slider("Aim", "toggle_aim", 0, 1, 1, func(v: float) -> String: return ["Hold", "Click"][int(v)], [false, true], into)
	_slider("Field of view", "fov", 70, 110, 1, func(v: float) -> String: return "%d°" % int(v), [], into)
	_slider("Volume", "volume", 0, 1, .05, func(v: float) -> String: return "%d%%" % roundi(v * 100), [], into)
	_slider("Graphics", "quality", 0, 2, 1, func(v: float) -> String: return Settings.QUALITY_NAMES[int(v)], [], into)


## The name of a column, with the button to change keys beside it.
func _heading(text: String, with_keys: bool, into: Container) -> void:
	var top := _row(into)
	top.custom_minimum_size.y = 44
	var l := _label(text, 22, Color(.96, .76, .36))
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(l)
	if with_keys:
		_button("Change keys", show_keys.bind(_screen), false, top).size_flags_stretch_ratio = .6


## Slider for one setting. With `choices`, it picks from that list by position.
func _slider(text: String, key: String, lo: float, hi: float, step: float, show_value: Callable, choices := [], into: Container = _box, wide := 170) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	var l := _label(text, 18)
	l.custom_minimum_size.x = wide
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = choices.find(Settings.get(key)) if choices else Settings.get(key)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := _label(show_value.call(s.value), 18)
	v.custom_minimum_size.x = 78
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float) -> void:
		Settings.set(key, choices[int(x)] if choices else int(x) if typeof(Settings.get(key)) == TYPE_INT else x)
		v.text = show_value.call(x)
		Settings.save())
	row.add_child(l)
	row.add_child(s)
	row.add_child(v)
	into.add_child(row)


## Every action with its keys. Pressing one asks for another. `said` is shown on top, and `at` is the button to be on.
func show_keys(back: Callable, said := "", at := "") -> void:
	_screen = show_keys.bind(back)
	_clear()
	_title("Keys", said if said else "Pick one, then press the new key or mouse button. Esc keeps the old one, Delete leaves it empty.")
	var halves := _halves()
	var actions := KeyBindings.ACTIONS.keys()
	for i in actions.size():
		var action: String = actions[i]
		var row := _row(halves[0 if i < ceili(actions.size() / 2.0) else 1])
		var codes := KeyBindings.codes(action)
		var l := _label(KeyBindings.ACTIONS[action].name, 18, Color(.94, .95, .93) if codes else Color(.96, .76, .36))
		l.custom_minimum_size.x = 210
		row.add_child(l)
		for slot in KeyBindings.SLOTS:
			var b := _button(KeyBindings.title(codes[slot]) if slot < codes.size() else "–", Callable(), false, row)
			b.name = "%s_%d" % [action, slot]
			b.custom_minimum_size = Vector2(170, 38)
			b.clip_text = true
			b.pressed.connect(_ask_key.bind(b, action, slot, back))
			if b.name == at:
				b.grab_focus.call_deferred()
	_note("The mouse wheel also switches guns. Whether one click keeps aiming or you hold it is \"Aim\" under Settings.")
	var last := _row()
	_button("Back", back, false, last)
	_button("Put all keys back", func() -> void:
		Settings.keys = {}
		Settings.save()
		show_keys(back, "All keys are as they were at first."), false, last)
	show()


func _ask_key(b: Button, action: String, slot: int, back: Callable) -> void:
	if _asking:
		return
	_asking = [action, slot, back]
	b.text = "Press a key…"


## While a new key is asked for, nothing else gets to see what is pressed.
func _input(event: InputEvent) -> void:
	if _asking.is_empty() or not visible or not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.is_echo():
		return
	var action: String = _asking[0]
	var slot: int = _asking[1]
	var back: Callable = _asking[2]
	var at := "%s_%d" % [action, slot]
	var code: int = event.physical_keycode if event is InputEventKey else -event.button_index
	if code == KEY_ESCAPE:
		show_keys(back, "", at)
		return
	if code in [KEY_DELETE, KEY_BACKSPACE]:
		code = KEY_NONE
	elif not KeyBindings.allowed(code):
		if code > 0:
			show_keys(back, "%s cannot be used here." % KeyBindings.title(code), at)
		return  # the wheel; keep waiting
	var had := KeyBindings.action_of(code)
	Settings.keys = KeyBindings.with(action, slot, code)
	Settings.save()
	var said := ""
	if had and had != action:
		said = "%s is now \"%s\" instead of \"%s\"." % [KeyBindings.title(code), KeyBindings.ACTIONS[action].name, KeyBindings.ACTIONS[had].name]
		if not KeyBindings.codes(had):
			said += " \"%s\" has no key any more." % KeyBindings.ACTIONS[had].name
	show_keys(back, said, at)
