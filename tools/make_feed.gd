extends Node3D
## Draws the outline of each gun, white on nothing, for the list of who shot whom: textures/feed/<id>.png.
## They come from the guns' own models, so a new gun in data/weapons.json only needs this run again.
## Run with a screen: godot --path . res://tools/make_feed.tscn, then import.

const TALL := 22.0  ## most that a gun takes up in the list, in the units of the screen
const TIMES := 4  ## pictures are this many times larger, for large screens
const FINE := 2  ## and drawn larger still, then made smaller


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("res://textures/feed")
	var view := SubViewport.new()
	view.size = Vector2i(1024, 512)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position.x = 5.0
	cam.rotation.y = PI / 2  # the muzzle to the right, towards who was hit
	view.add_child(cam)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	for row: Dictionary in Armory.table().weapons:
		var gun := RifleModel.new(false, row.id)
		view.add_child(gun)
		await get_tree().process_frame
		var box := AABB()
		for m: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
			m.material_override = white
			if m.is_visible_in_tree():
				var b := gun.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
				box = b if box.size == Vector3.ZERO else box.merge(b)
		var wide := 34.0 + 46.0 * box.size.z  # long guns look longer, but a pistol is not tiny
		wide *= minf(1.0, TALL / (wide * box.size.y / box.size.z))
		view.size = Vector2i(ceili(wide), ceili(wide * box.size.y / box.size.z)) * TIMES * FINE
		cam.size = box.size.y
		cam.position = Vector3(5.0, box.get_center().y, box.get_center().z)
		for i in 3:
			await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		picture.convert(Image.FORMAT_RGBA8)
		for y in picture.get_height():  # only how much it covers counts
			for x in picture.get_width():
				picture.set_pixel(x, y, Color(1, 1, 1, picture.get_pixel(x, y).a))
		picture.resize(picture.get_width() / FINE, picture.get_height() / FINE, Image.INTERPOLATE_LANCZOS)
		picture.save_png("res://textures/feed/%s.png" % row.id)
		print(row.id, " ", picture.get_size())
		gun.queue_free()
	get_tree().quit()
