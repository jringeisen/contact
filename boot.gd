extends Node
## Starts the game: straight in the window, or on a very large screen in a picture of half its size.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	BigScreen.hold(self).add_child(load("res://main.tscn").instantiate())
