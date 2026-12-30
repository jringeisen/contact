extends Node3D
## Checks that every menu fits on displays of all sizes and shapes, with nothing cut off.
## Run: godot --headless --path . res://tests/fits.tscn
## With `-- <folder>` and a screen, it also takes pictures of the first screen.

const SIZES: Array[Vector2i] = [
	Vector2i(1024, 640), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1440, 900),
	Vector2i(2560, 1600), Vector2i(2560, 1664), Vector2i(3024, 1890), Vector2i(3456, 2234),  # laptops
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(5120, 2880),  # monitors
	Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(5120, 1440),  # wide ones
	Vector2i(1024, 768), Vector2i(1080, 1920),
]

var game: Game
var failed := 0


func _ready() -> void:
	Profile.path = "user://test_fits.json"
	Settings.quality = 0
	game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null:
		await get_tree().process_frame
	get_viewport().disable_3d = true  # only the menus matter here
	var menu := game.menu
	var session := game.session
	var folder := OS.get_cmdline_user_args()
	var problem := "Your internet provider shares one address between homes, so friends cannot reach this computer directly."
	var card := {"rank": 22, "badges": [["wins", 3], ["kills", 2], ["run", 1]]}
	var lobby := func(together: bool, people: int) -> void:
		Settings.together = together
		if not session.hosting:
			session.host()
		session.lobby.together = together
		session.far_state = problem
		session.lobby.people.resize(1)
		for i in range(1, people):
			session.lobby.people.append({"name": "Sixteen letters%d" % (i % 10), "team": 0 if together else i % 2, "card": card})
		menu.show_lobby()
	# The most there can be: twelve people, everything done and three badges.
	var teams := []
	for side: Dictionary in Sides.ALL.values():
		var people := []
		for i in 6:
			people.append({"name": "Sixteen letters%d" % i, "card": card, "kills": 20, "deaths": 11, "you": i == 0})
		teams.append({"side": side.name, "score": 200, "people": people})
	var gained := {}
	for key: String in Ranks.table().earn:
		gained[key] = [10, 1000]
	var report := {"before": 0, "after": 50000, "gained": gained, "badges": card.badges}
	var screens := {
		"start": menu.show_start,
		"start with an update": func() -> void:
			Updates.newest = {"version": "99.0.0"}
			menu.show_start(),
		"match": func() -> void:
			Settings.level = "nightjar"
			menu.show_match(),
		"match on the island": func() -> void:
			Settings.level = "island"
			menu.show_match(),
		"settings": menu.show_settings,
		"pause": menu.show_pause,
		"end": menu.show_end.bind(true, 30, 20, 12, 5, 1500, report, teams),
		"after the live range": menu.show_practice.bind(20, 11, {"fights": 30, "between": 9.5, "kills": 20, "to_kill": .6}),
		"operations": menu.operations.show_offers,
		"resupply": menu.operations.show_stop.bind(_operation("resupply_1")),
		"resupply before the final": menu.operations.show_stop.bind(_operation("resupply_2")),
		"specialties": func() -> void:
			Profile.seasoned = true
			menu.operations.show_specialties(menu.show_start),
		"operation report": menu.operations.show_report.bind(_operation("report")),
		"rank and badges": menu.show_record,
		"sides": menu.show_sides,
		"levels": menu.show_levels,
		"keys": menu.show_keys.bind(menu.show_start),
		"keys after a change": menu.show_keys.bind(menu.show_pause, "Middle click is now \"Pistol or launcher\" instead of \"Pistol or launcher\". \"Pistol or launcher\" has no key any more."),
		"credits": menu.show_credits,
		"play together": menu.show_together.bind(problem),
		"lobby against bots": lobby.bind(true, 6),
		"lobby against each other": lobby.bind(false, 12),
	}
	for named: String in screens:
		var smallest := 1.0
		for s in SIZES:
			get_window().size = s
			screens[named].call()
			for i in 4:
				await get_tree().process_frame
			smallest = minf(smallest, menu._margin.scale.x)
			_look(menu._box, "%s at %d x %d" % [named, s.x, s.y])
			if folder and named in ["start", "match", "settings", "pause", "keys"]:
				get_viewport().get_texture().get_image().save_jpg(folder[0].path_join("%s_%dx%d.jpg" % [named, s.x, s.y]), .9)
		print("%s: drawn at %d%% or more" % [named, roundi(smallest * 100)])
		if named in ["start", "start with an update", "match", "settings", "pause"] and smallest < 1:
			failed += 1
			print("FAIL  %s has to be made smaller to fit" % named)
	session.leave()
	menu.hide()
	for s in SIZES:
		get_window().size = s
		game.armory.open()
		for i in 4:
			await get_tree().process_frame
		_look(game.armory, "armory at %d x %d" % [s.x, s.y])
	print("%d failed" % failed if failed else "All menus fit.")
	get_tree().quit(1 if failed else 0)


## One that has come as far as this, with as much to say as there can be.
func _operation(stage: String) -> Operation:
	var o := Operation.begin("long_night", "test", "spotter")
	while o.stage != stage:
		if o.at_stop():
			o.go(o.roads()[-1 if stage == "report" else 0])
		o.finish(true, {"kills": 30, "assists": 9})
		if o.at_stop() and stage == "report":
			for t: Dictionary in Operation.table().tools:
				o.buy(t.id)
	return o


## Fails for the first thing under `c` that reaches past an edge.
func _look(c: Control, where: String) -> bool:
	var whole := get_viewport().get_visible_rect().grow(.5)
	var at := c.get_global_transform() * Rect2(Vector2.ZERO, c.size)
	if not whole.encloses(at):
		failed += 1
		print("FAIL  %s: %s %s reaches past %s" % [where, c.get_class(), at, whole])
		return false
	if c is ScrollContainer:
		return true
	for child in c.get_children():
		if child is Control and child.visible and not _look(child, where):
			return false
	return true
