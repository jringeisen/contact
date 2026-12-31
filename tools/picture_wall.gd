extends Node3D
## Takes the picture that field walls on Gannet Island show from further away, of the stones that they have close by.
## Run after changing IslandWalls._pile or the rock on it: godot --path . res://tools/picture_wall.tscn

const OUT := "res://textures/island/wall_far.jpg"


func _ready() -> void:
	GannetIsland.bare = true
	var level: GannetIsland = Levels.make("island")
	add_child(level)
	var walls: IslandWalls = level._walls
	var wall := MeshInstance3D.new()
	wall.mesh = walls._pile(1)
	add_child(wall)
	var all := Vector3(0, 300, 0)
	wall.position = all
	for s: float in [-1.0, 1.0]:  # no gaps at its ends
		var more: MeshInstance3D = wall.duplicate()
		add_child(more)
		more.position = all + Vector3(s * IslandWalls.SIZE.x, 0, 0)
	level.sun.visible = false
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .45
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.12, .12, .12)
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = IslandWalls.SIZE.y
	var view := SubViewport.new()
	view.size = Vector2i(1296, 416)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	view.add_child(cam)
	cam.global_position = all + Vector3(0, 0, 3)
	cam.make_current()
	var light := DirectionalLight3D.new()
	light.light_energy = .62
	light.rotation_degrees = Vector3(-24, 0, 0)
	add_child(light)
	for i in 8:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT), .9)
	get_tree().quit()
