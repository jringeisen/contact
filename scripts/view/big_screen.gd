class_name BigScreen
extends SubViewportContainer
## Draws the game at half size on a very large screen, and stretches that picture over the window.
## Filling every pixel of a 6K screen left the graphics card too little time to spare, and frames were dropped
## in bursts, for no sharper 3D picture. Laptop screens are small enough to be filled pixel for pixel, so there
## the game goes straight into the window and none of this is used.
## The game is laid out as in the window: 900 units high, and wider than 1600 on a wider screen.

const TALLEST := 2500  ## pixels; a screen or window higher than this is drawn at half size
const LAYOUT := Vector2(1600, 900)  ## as `display/window/size` in the project settings
## Settings of the window's own picture that the project sets, and the picture inside must have too.
const COPIED: Array[StringName] = [&"screen_space_aa", &"msaa_2d", &"msaa_3d", &"use_taa", &"use_debanding", &"use_occlusion_culling",
	&"mesh_lod_threshold", &"positional_shadow_atlas_size", &"positional_shadow_atlas_16_bits", &"positional_shadow_atlas_quad_0",
	&"positional_shadow_atlas_quad_1", &"positional_shadow_atlas_quad_2", &"positional_shadow_atlas_quad_3", &"scaling_3d_mode",
	&"scaling_3d_scale", &"fsr_sharpness", &"texture_mipmap_bias", &"anisotropic_filtering_level", &"use_hdr_2d", &"snap_2d_transforms_to_pixel",
	&"snap_2d_vertices_to_pixel", &"canvas_item_default_texture_filter", &"canvas_item_default_texture_repeat", &"sdf_oversize", &"sdf_scale"]

static var shown: SubViewport  ## what the game is drawn in when a BigScreen is in use, else null

var view := SubViewport.new()


## True if this screen is large enough to need it. BIG_SCREEN=1 or 0 in the environment decides it instead, for tests.
static func wanted() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_environment("BIG_SCREEN"):
		return OS.get_environment("BIG_SCREEN") == "1"
	# The screen and not the window, which only reaches its full-screen size some time after launch.
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y > TALLEST


## Gives the node to put the game in: `host` itself, or on a very large screen the smaller picture, which is added to `host`.
static func hold(host: Node) -> Node:
	if not wanted():
		return host
	var big := BigScreen.new()
	host.add_child(big)
	return big.view


## What the game is drawn in, for a node outside it such as an autoload.
static func view_of(asker: Node) -> Viewport:
	return shown if is_instance_valid(shown) else asker.get_viewport()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # or a paused game would get no keys and no mouse
	var window := get_window()
	for setting in COPIED:
		view.set(setting, window.get(setting))
	view.audio_listener_enable_3d = true
	view.audio_listener_enable_2d = true
	view.gui_embed_subwindows = true  # tooltips are laid out with the game
	view.handle_input_locally = false
	view.size_2d_override_stretch = true
	add_child(view)
	shown = view
	# This node is measured in pixels, and the layout of 1600 by 900 moves from the window to the picture inside.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.disable_3d = true
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.size_changed.connect(_fit)
	_fit()


func _exit_tree() -> void:
	if shown == view:
		shown = null


func _fit() -> void:
	var all := Vector2(get_window().size)
	if all.x < 1.0 or all.y < 1.0:
		return
	stretch_shrink = 2 if all.y > TALLEST else 1  # a small window on a large screen is filled as it is
	# As the window does it with `canvas_items` and `expand`: the layout fits inside, and grows along the longer side.
	view.size_2d_override = Vector2i((all / minf(all.x / LAYOUT.x, all.y / LAYOUT.y)).floor())
