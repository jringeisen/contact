class_name FrameInfo
extends Label
## Frame rate and drawing size in the top left corner. F3 shows or hides it.


func _ready() -> void:
	position = Vector2(20, 14)
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	add_theme_constant_override("outline_size", 5)
	hide()


func _process(_delta: float) -> void:
	if not visible:
		return
	var vp := get_viewport()
	var full := Vector2(vp.size)
	var drawn := full * vp.scaling_3d_scale
	text = "%d fps, limit %d\n%d x %d drawn, %d x %d shown\n%s graphics, %s" % [Engine.get_frames_per_second(), Engine.max_fps,
			drawn.x, drawn.y, full.x, full.y, Settings.QUALITY_NAMES[Settings.quality], RenderingServer.get_current_rendering_driver_name()]
