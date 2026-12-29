extends Node3D
## Changing levels in the running game, back and forth, in the menu and between rounds.
## Run: godot --headless --path . res://tests/levels.tscn

var fails := 0
func check(ok: bool, w: String) -> void:
	print(("ok    " if ok else "FAIL  ") + w); fails += int(not ok)
func wait(n: int) -> void:
	for i in n: await get_tree().process_frame
func _ready() -> void:
	Profile.path = "user://test_levels.json"; Profile.reset()
	Settings.level = "kestrel"
	var g: Game = load("res://main.tscn").instantiate()
	add_child(g)
	while g.level == null or not g.menu.visible or g.menu._box.get_child_count() < 5: await get_tree().process_frame
	for turn in 3:
		for id: String in Levels.ALL.keys().slice(1) + ["kestrel"] if turn == 0 else ["crash", "silo", "kestrel"]:
			g.menu.show_levels()
			await wait(2)
			var card: Button = g.menu._box.find_child(id, true, false)
			card.pressed.emit()
			await wait(4)
			check(g.level.id == id and get_child_count() == 1 and g.find_children("*", "Level", false, false).size() == 1, "%s is up, alone" % id)
			if turn == 1:
				g.start_round()
				check(g.current != null, "a round starts at once")
				await wait(20)
				g.current.over = true
				Settings.level = "crash" if id == "kestrel" else "kestrel"
				g.start_round()
				await wait(6)
				check(g.level.id != id and g.current != null and g.player.global_position.y > -1, "picked at the end of a round, the next one is on the other")
				await wait(200)
				check(g.current.rescues == 0, "nobody fell through")
				Settings.level = id
				g.leave_round()
				await wait(4)
				check(g.level.id == id, "back in the menu the picked one is up")
			await wait(randi() % 40)
	while g.level.survey == null: await get_tree().process_frame
	var spots: int = g.level.survey.spots.size()
	check(g.level.id == "kestrel" and spots == 749, "Kestrel Yard measured as when alone: %d" % spots)
	var links := NavigationServer3D.map_get_links(get_world_3d().navigation_map).size()
	check(links == g.level.survey.ways.size() and NavigationServer3D.map_get_regions(get_world_3d().navigation_map).size() == 1, "no ways left over (%d links, %d ways)" % [links, g.level.survey.ways.size()])
	Settings.level = "island"
	Settings.mode = "walk"
	g.start_round()
	await wait(8)
	check(g.level.id == "island" and g.current.soldiers.size() == 1, "nobody else on the island")
	var was := g.player.global_position
	g._next_stop()
	await wait(3)
	check(g.player.global_position.distance_to(was) > 50 and g.player.global_position.distance_to(g.level.stop(1)[1]) < 1, "N goes to the next place")
	g.leave_round()
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)
