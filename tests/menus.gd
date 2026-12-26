extends Node3D
## Pictures of the menus for playing together.
## Run: godot --path . --resolution 1600x900 res://tests/menus.tscn -- <folder>

var folder := ""


func shot(named: String) -> void:
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg(folder.path_join(named + ".jpg"), .9)


func _ready() -> void:
	folder = OS.get_cmdline_user_args()[0]
	Profile.path = "user://test_menus.json"
	Settings.quality = 0
	Settings.level = Levels.known(OS.get_environment("LEVEL"))
	Settings.mode = Modes.known(OS.get_environment("MODE"))
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null:
		await get_tree().process_frame
	get_viewport().disable_3d = true  # only the menus matter here
	Settings.player_name = "Jon"
	await shot("start")
	game.menu.show_levels()
	await shot("levels")
	game.menu.show_together()
	await shot("together_looking")
	game.session.finder._heard("192.168.1.20", JSON.stringify({"name": "Sam", "port": 24650, "key": 7, "version": Session.version()}))
	await shot("together_found")
	game.menu.show_together("The host closed the game, or the connection was lost.")
	await shot("together_problem")
	for together: bool in [true, false]:
		Settings.together = together
		game.session.host()
		game.menu.show_lobby()
		game.session.lobby.people.append({"name": "Sam", "team": 0 if together else 1})
		if together:
			game.session.far_code = "7K2QX-0M4TD"
		else:
			game.session.far_state = "Your internet provider shares one address between homes, so friends cannot reach this computer directly."
		game.menu.show_lobby()
		await shot("lobby_bots" if together else "lobby_versus")
		var l := game.session.lobby
		game.session.hosting = false
		game.session.lobby = l
		game.menu.show_lobby()
		await shot("lobby_joined_%s" % together)
		game.session.hosting = true
		game.session.leave()
	get_tree().quit()
