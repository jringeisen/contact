shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Small puffs, as from a bullet. They leave the depth map alone, which costs the graphics card a copy.

#include "res://scripts/view/puffs.gdshaderinc"
