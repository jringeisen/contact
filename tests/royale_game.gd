extends Node
## Closing Ground in the whole game, with a bot at the player's keys, from the menu to the result. Finds what breaks in
## the views and the screen. Run: godot --headless --fixed-fps 60 --path . res://tests/royale_game.tscn [-- rounds]

func _ready() -> void:
	Profile.path = "user://test_royale.json"
	Settings.level = "island"
	Settings.mode = "royale"
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null or not game.level.walkable():
		await get_tree().process_frame
	var fails := 0
	var args := OS.get_cmdline_user_args()
	for i in int(args[0]) if args else 1:
		game.start_round()
		while game.current == null:
			await get_tree().process_frame
		var m := game.current
		var p := game.player
		m.brains[p] = RoyaleBrain.new(p, m, .9)
		var won := [-2]
		m.finished.connect(func(w: int) -> void: won[0] = w)
		var moves := {}
		var slow := []
		var total := 0.0
		while not m.over and m.tick < 60 * 600:
			var began := Time.get_ticks_usec()
			await get_tree().process_frame
			var took := (Time.get_ticks_usec() - began) / 1000.0
			total += took
			if took > 25.0:
				slow.append([m.tick, roundi(took)])
			moves[PlayerState.Move.keys()[p.state.move]] = true
			if m.tick % 600 == 0:
				game.input.map_open = not game.input.map_open
		for n in 200:
			await get_tree().process_frame
		var ok: bool = won[0] >= 0 or m.royale.places.has(p.state.team)
		fails += int(not ok)
		print("%s round %d: squad %d won after %d s, ours came in at %s with %d kills; %s; %.1f ms a frame, %d over 25 ms: %s" % ["ok   " if ok else "FAIL ", i + 1, won[0], m.tick / 60.0, m.royale.places.get(p.state.team), p.state.kills, moves.keys(), total / m.tick, slow.size(), slow.slice(0, 40)])
		game.leave_round()
		await get_tree().process_frame
	print("%d failures" % fails)
	get_tree().quit(1 if fails else 0)
